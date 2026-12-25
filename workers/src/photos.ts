import {
  buildCouplePhotoPublicId,
  contentTypeForFormat,
  destroyAuthenticatedPhoto,
  detectSupportedImageFormat,
  fetchAuthenticatedPhoto,
  getCloudinaryConfig,
  MAX_PHOTO_BYTES,
  type SupportedImageFormat,
  uploadAuthenticatedPhoto,
} from './cloudinary';
import {
  coupleMembersCacheKey,
  edgeCacheDelete,
  edgeCacheGetBinary,
  edgeCachePutBinary,
  edgeCachePutJson,
  photoCacheKey,
} from './edge_cache';
import { sendFcmNotification } from './fcm';
import {
  cleanupCoupleEvents,
  commitPhotoUploadBatch,
  deleteCouplePhotoDoc,
  getCachedCoupleMembers,
  getCouplePhotoDoc,
  getDocument,
  getLatestCouplePhoto,
  extractMemberUids,
  isValidDocId,
  listCouplePhotos,
  patchCoupleLatestPhoto,
  pickEarliestNextNudgeDueAtIso,
  pruneDeviceToken,
  resolvePartnerDeliveryProfile,
  stripHtmlTags,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import type { Env } from './types';

const PHOTO_EDGE_CACHE_TTL_SECONDS = 7 * 24 * 60 * 60; // 7 days (photoId is immutable)
const COUPLE_MEMBERS_TTL_SECONDS = 60;
export const PHOTO_PREVIEW_TTL_SECONDS = 60 * 60; // 1 hour
const PREVIEW_DOMAIN_SEPARATOR = 'brb-photo-preview-v1';

export interface ParsedPhotoRoute {
  coupleId: string;
  photoId: string;
}

export function parsePhotoRoute(pathname: string): ParsedPhotoRoute | null {
  const match = /^\/api\/photos\/([^/]+)\/([^/]+)$/.exec(pathname);
  if (!match) return null;
  const coupleId = decodeURIComponent(match[1]);
  const photoId = decodeURIComponent(match[2]);
  if (!isValidDocId(coupleId) || !isValidDocId(photoId)) return null;
  return { coupleId, photoId };
}

export function parsePhotoPreviewRoute(pathname: string): ParsedPhotoRoute | null {
  const match = /^\/api\/photos\/preview\/([^/]+)\/([^/]+)$/.exec(pathname);
  if (!match) return null;
  const coupleId = decodeURIComponent(match[1]);
  const photoId = decodeURIComponent(match[2]);
  if (!isValidDocId(coupleId) || !isValidDocId(photoId)) return null;
  return { coupleId, photoId };
}

function getPreviewSigningSecret(env: Env): string {
  return (
    env.PHOTO_PREVIEW_SECRET?.trim() ||
    env.CLOUDINARY_API_SECRET?.trim() ||
    ''
  );
}

function constantTimeHexEquals(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function computePhotoPreviewSignature(params: {
  secret: string;
  coupleId: string;
  photoId: string;
  expSec: number;
}): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(params.secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const message = `${PREVIEW_DOMAIN_SEPARATOR}:${params.coupleId}:${params.photoId}:${params.expSec}`;
  const sigBuf = await crypto.subtle.sign('HMAC', key, encoder.encode(message));
  const bytes = new Uint8Array(sigBuf);
  let hex = '';
  for (let i = 0; i < bytes.length; i += 1) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

export async function signPhotoPreviewUrl(params: {
  workerOrigin: string;
  secret: string;
  coupleId: string;
  photoId: string;
  nowSec?: number;
  ttlSeconds?: number;
}): Promise<string | undefined> {
  const cleanOrigin = params.workerOrigin.trim().replace(/\/+$/, '');
  if (!cleanOrigin.startsWith('https://') || !params.secret) return undefined;
  const nowSec = params.nowSec ?? Math.floor(Date.now() / 1000);
  const ttl = Math.max(
    60,
    Math.min(PHOTO_PREVIEW_TTL_SECONDS, Math.floor(params.ttlSeconds ?? PHOTO_PREVIEW_TTL_SECONDS))
  );
  const expSec = nowSec + ttl;
  const sig = await computePhotoPreviewSignature({
    secret: params.secret,
    coupleId: params.coupleId,
    photoId: params.photoId,
    expSec,
  });
  return `${cleanOrigin}/api/photos/preview/${encodeURIComponent(params.coupleId)}/${encodeURIComponent(params.photoId)}?exp=${expSec}&sig=${sig}`;
}

export async function verifyPhotoPreviewSignature(params: {
  secret: string;
  coupleId: string;
  photoId: string;
  expParam: string | null;
  sigParam: string | null;
  nowSec?: number;
}): Promise<'ok' | 'expired' | 'invalid'> {
  if (!params.secret || !params.expParam || !params.sigParam) return 'invalid';
  if (!/^\d{10,12}$/.test(params.expParam)) return 'invalid';
  if (!/^[a-f0-9]{64}$/.test(params.sigParam)) return 'invalid';

  const expSec = Number(params.expParam);
  const nowSec = params.nowSec ?? Math.floor(Date.now() / 1000);
  if (!Number.isFinite(expSec) || expSec <= 0) return 'invalid';
  if (expSec > nowSec + PHOTO_PREVIEW_TTL_SECONDS + 300) return 'invalid';

  const expectedSig = await computePhotoPreviewSignature({
    secret: params.secret,
    coupleId: params.coupleId,
    photoId: params.photoId,
    expSec,
  });
  if (!constantTimeHexEquals(params.sigParam, expectedSig)) {
    return 'invalid';
  }
  if (nowSec > expSec) {
    return 'expired';
  }
  return 'ok';
}

function generateRandomId(prefix: string, nowMs = Date.now()): string {
  const randBytes = new Uint8Array(6);
  crypto.getRandomValues(randBytes);
  let suffix = '';
  for (let i = 0; i < randBytes.length; i += 1) {
    suffix += randBytes[i].toString(16).padStart(2, '0');
  }
  return `${prefix}_${nowMs}_${suffix}`;
}

function todayDateKeyForOffset(nowMs = Date.now(), offsetMinutes = 420): string {
  const clamped = Number.isFinite(offsetMinutes)
    ? Math.max(-720, Math.min(840, Math.round(offsetMinutes)))
    : 420;
  const local = new Date(nowMs + clamped * 60 * 1000);
  const y = local.getUTCFullYear().toString().padStart(4, '0');
  const m = (local.getUTCMonth() + 1).toString().padStart(2, '0');
  const d = local.getUTCDate().toString().padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export async function handlePhotoUpload(
  request: Request,
  env: Env,
  ctx: ExecutionContext,
  uid: string,
  cors: Record<string, string>
): Promise<Response> {
  const json = (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json', ...cors },
    });

  const cloudinary = getCloudinaryConfig(env);
  if (!cloudinary) {
    return json(
      { error: 'Fitur foto lagi belum siap. Coba lagi nanti ya.' },
      503
    );
  }

  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return json({ error: 'Format upload harus multipart/form-data.' }, 400);
  }

  const coupleId = String(form.get('coupleId') ?? '').trim();
  const rawCaption = String(form.get('caption') ?? '');
  const rawDisplayName = String(form.get('displayName') ?? '');
  const rawTzOffset = Number(form.get('timezoneOffsetMinutes') ?? 420);
  const fileEntry = form.get('photo') as unknown;

  if (!isValidDocId(coupleId)) {
    return json({ error: 'coupleId tidak valid.' }, 400);
  }
  if (!(fileEntry instanceof Blob)) {
    return json({ error: 'File foto wajib disertakan.' }, 400);
  }
  if (fileEntry.size <= 0 || fileEntry.size > MAX_PHOTO_BYTES) {
    return json(
      { error: 'Ukuran foto maksimal 350 KB. Coba jepret ulang ya.' },
      413
    );
  }

  const bytes = new Uint8Array(await fileEntry.arrayBuffer());
  const format = detectSupportedImageFormat(bytes);
  if (!format) {
    return json(
      { error: 'Format fotonya belum didukung. Coba jepret ulang ya.' },
      415
    );
  }

  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const membership = await getCachedCoupleMembers(env, accessToken, coupleId);
  if (!membership || !membership.memberUids.includes(uid)) {
    return json({ error: 'Kamu nggak punya akses ke foto ini.' }, 403);
  }
  if (
    membership.latestPhotoCreatedAtMs !== null &&
    Date.now() - membership.latestPhotoCreatedAtMs < 3000
  ) {
    return json(
      { error: 'Tunggu sebentar sebelum kirim foto berikutnya ya.' },
      429
    );
  }

  const caption = stripHtmlTags(rawCaption).slice(0, 50);
  const senderName = stripHtmlTags(rawDisplayName).slice(0, 32) || 'Pasangan';
  const nowMs = Date.now();
  const nowIso = new Date(nowMs).toISOString();
  const photoId = generateRandomId('p', nowMs);
  const eventId = generateRandomId('ev', nowMs);
  const publicId = buildCouplePhotoPublicId(coupleId, photoId);
  const nextNudgeDueAtIso = pickEarliestNextNudgeDueAtIso(
    membership.nextNudgeDueAtMs,
    nowMs + 2 * 60 * 60 * 1000
  );
  const nextNudgeDueAtMs = Date.parse(nextNudgeDueAtIso);

  let uploadedToCloudinary = false;
  try {
    await uploadAuthenticatedPhoto(cloudinary, {
      publicId,
      bytes,
      format,
    });
    uploadedToCloudinary = true;

    // Single atomic Firestore :commit writes photo doc + couple metadata + journal event in 1 RTT
    await commitPhotoUploadBatch(env, accessToken, {
      coupleId,
      photoId,
      eventId,
      senderUid: uid,
      senderName,
      caption,
      format,
      byteSize: bytes.byteLength,
      dateKey: todayDateKeyForOffset(nowMs, rawTzOffset),
      nowIso,
      expiresAtIso: new Date(nowMs + 7 * 24 * 60 * 60 * 1000).toISOString(),
      nextNudgeDueAtIso,
    });

    const partnerUid = membership.memberUids.find((id) => id !== uid) ?? null;

    // Background tasks: pre-warm edge cache for instant partner GET, update cooldown cache, & push FCM
    ctx.waitUntil(
      (async () => {
        await Promise.all([
          edgeCachePutBinary(
            photoCacheKey(coupleId, photoId),
            bytes,
            contentTypeForFormat(format),
            PHOTO_EDGE_CACHE_TTL_SECONDS
          ),
          edgeCachePutJson(
            coupleMembersCacheKey(coupleId),
            {
              memberUids: membership.memberUids,
              latestPhotoCreatedAtMs: nowMs,
              nextNudgeDueAtMs,
            },
            COUPLE_MEMBERS_TTL_SECONDS
          ),
        ]);

        if (!partnerUid || !isValidDocId(partnerUid)) return;
        const delivery = await resolvePartnerDeliveryProfile(
          env,
          accessToken,
          partnerUid
        );
        if (delivery.isReceiverPaused || delivery.tokenEntries.length === 0) return;

        const pushTitle = `${senderName} kirim foto`;
        const pushBody = caption || 'Ketuk buat lihat.';
        const previewSecret = getPreviewSigningSecret(env);
        const workerOrigin = new URL(request.url).origin;
        const previewImageUrl = previewSecret
          ? await signPhotoPreviewUrl({
              workerOrigin,
              secret: previewSecret,
              coupleId,
              photoId,
              ttlSeconds: PHOTO_PREVIEW_TTL_SECONDS,
            }).catch(() => undefined)
          : undefined;
        const results = await Promise.all(
          delivery.tokenEntries.map(async (entry) => ({
            entry,
            result: await sendFcmNotification(env, {
              token: entry.token,
              title: pushTitle,
              body: pushBody,
              action: 'photo',
              tag: `brb-photo-${photoId}`,
              imageUrl: previewImageUrl,
              extraData: {
                type: 'photo',
                coupleId,
                photoId,
                senderUid: uid,
                senderName,
                caption,
                createdAtIso: nowIso,
              },
            }).catch(() => ({
              ok: false,
              status: 500,
              body: '',
              isUnregistered: false,
            })),
          }))
        );

        const deadEntries = results.filter((r) => r.result.isUnregistered);
        if (deadEntries.length > 0) {
          await Promise.all(
            deadEntries.map((d) =>
              pruneDeviceToken(env, accessToken, partnerUid, d.entry.deviceKey).catch(
                () => {}
              )
            )
          );
        }
      })()
    );

    return json({
      ok: true,
      photo: {
        id: photoId,
        coupleId,
        senderUid: uid,
        senderName,
        caption,
        format,
        byteSize: bytes.byteLength,
        createdAt: nowIso,
      },
    });
  } catch (err) {
    if (uploadedToCloudinary) {
      await destroyAuthenticatedPhoto(cloudinary, publicId).catch(() => false);
    }
    console.error('Photo upload failed:', err);
    return json({ error: 'Belum berhasil kirim foto. Coba lagi sebentar ya.' }, 502);
  }
}

export async function handlePhotoPreviewGet(
  request: Request,
  env: Env,
  ctx: ExecutionContext,
  route: ParsedPhotoRoute
): Promise<Response> {
  const errJson = (message: string, status: number) =>
    new Response(JSON.stringify({ error: message }), {
      status,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': 'private, no-store',
        'X-Robots-Tag': 'noindex, nofollow',
      },
    });

  const secret = getPreviewSigningSecret(env);
  if (!secret) {
    return errJson('Preview foto belum tersedia.', 503);
  }

  const reqUrl = new URL(request.url);
  const verdict = await verifyPhotoPreviewSignature({
    secret,
    coupleId: route.coupleId,
    photoId: route.photoId,
    expParam: reqUrl.searchParams.get('exp'),
    sigParam: reqUrl.searchParams.get('sig'),
  });
  if (verdict === 'expired') {
    return errJson('Preview foto sudah kedaluwarsa.', 410);
  }
  if (verdict !== 'ok') {
    return errJson('Tautan preview tidak valid.', 403);
  }

  const securityHeaders: Record<string, string> = {
    'Cache-Control': 'private, no-store',
    'X-Robots-Tag': 'noindex, nofollow',
    'X-Content-Type-Options': 'nosniff',
  };

  // Fast path: serve straight from Cloudflare Edge Cache warmed on upload
  const cacheUrl = photoCacheKey(route.coupleId, route.photoId);
  const cachedResp = await edgeCacheGetBinary(cacheUrl);
  if (cachedResp) {
    return new Response(cachedResp.body, {
      status: 200,
      headers: {
        'Content-Type': cachedResp.headers.get('Content-Type') ?? 'image/jpeg',
        'X-Brb-Cache': 'HIT',
        ...securityHeaders,
      },
    });
  }

  const cloudinary = getCloudinaryConfig(env);
  if (!cloudinary) {
    return errJson('Preview foto belum tersedia.', 503);
  }

  // Verify photo doc still exists in Firestore so deleted photos return 404 even on cold colos
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const photoDoc = await getCouplePhotoDoc(
    env,
    accessToken,
    route.coupleId,
    route.photoId
  );
  if (!photoDoc) {
    return errJson('Foto tidak ditemukan.', 404);
  }

  const rawFormat = photoDoc.fields?.format?.stringValue;
  const format: SupportedImageFormat = rawFormat === 'webp' ? 'webp' : 'jpg';
  const publicId = buildCouplePhotoPublicId(route.coupleId, route.photoId);

  try {
    const upstream = await fetchAuthenticatedPhoto(cloudinary, {
      publicId,
      format,
    });
    if (!upstream.ok) {
      return errJson('Foto tidak tersedia.', 404);
    }

    const bodyBuffer = await upstream.arrayBuffer();
    const contentType = contentTypeForFormat(format);
    ctx.waitUntil(
      edgeCachePutBinary(
        cacheUrl,
        bodyBuffer,
        contentType,
        PHOTO_EDGE_CACHE_TTL_SECONDS
      )
    );

    return new Response(bodyBuffer, {
      status: 200,
      headers: {
        'Content-Type': contentType,
        'X-Brb-Cache': 'MISS',
        ...securityHeaders,
      },
    });
  } catch {
    return errJson('Gagal mengambil preview foto.', 502);
  }
}

export async function handlePhotoGet(
  env: Env,
  ctx: ExecutionContext,
  uid: string,
  route: ParsedPhotoRoute,
  cors: Record<string, string>
): Promise<Response> {
  const json = (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json', ...cors },
    });

  const cloudinary = getCloudinaryConfig(env);
  if (!cloudinary) {
    return json({ error: 'Fitur foto lagi belum siap. Coba lagi nanti ya.' }, 503);
  }

  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const membership = await getCachedCoupleMembers(env, accessToken, route.coupleId);
  if (!membership || !membership.memberUids.includes(uid)) {
    return json({ error: 'Kamu nggak punya akses ke foto ini.' }, 403);
  }

  // Fast path: serve immutable photo straight from Cloudflare Edge Cache (0 Firestore reads, 0 Cloudinary egress)
  const cacheUrl = photoCacheKey(route.coupleId, route.photoId);
  const cachedResp = await edgeCacheGetBinary(cacheUrl);
  if (cachedResp) {
    return new Response(cachedResp.body, {
      status: 200,
      headers: {
        'Content-Type': cachedResp.headers.get('Content-Type') ?? 'image/jpeg',
        'Cache-Control': 'private, max-age=604800, immutable',
        'X-Content-Type-Options': 'nosniff',
        'X-Brb-Cache': 'HIT',
        ...cors,
      },
    });
  }

  const photoDoc = await getCouplePhotoDoc(
    env,
    accessToken,
    route.coupleId,
    route.photoId
  );
  if (!photoDoc) {
    return json({ error: 'Foto tidak ditemukan.' }, 404);
  }

  const rawFormat = photoDoc.fields?.format?.stringValue;
  const format: SupportedImageFormat = rawFormat === 'webp' ? 'webp' : 'jpg';
  const publicId = buildCouplePhotoPublicId(route.coupleId, route.photoId);

  try {
    const upstream = await fetchAuthenticatedPhoto(cloudinary, {
      publicId,
      format,
    });
    if (!upstream.ok) {
      return json({ error: 'Foto tidak tersedia di penyimpanan.' }, 404);
    }

    const bodyBuffer = await upstream.arrayBuffer();
    const contentType = contentTypeForFormat(format);
    ctx.waitUntil(
      edgeCachePutBinary(
        cacheUrl,
        bodyBuffer,
        contentType,
        PHOTO_EDGE_CACHE_TTL_SECONDS
      )
    );

    return new Response(bodyBuffer, {
      status: 200,
      headers: {
        'Content-Type': contentType,
        'Cache-Control': 'private, max-age=604800, immutable',
        'X-Content-Type-Options': 'nosniff',
        'X-Brb-Cache': 'MISS',
        ...cors,
      },
    });
  } catch {
    return json({ error: 'Gagal mengambil foto.' }, 502);
  }
}

export async function handlePhotoDelete(
  env: Env,
  ctx: ExecutionContext,
  uid: string,
  route: ParsedPhotoRoute,
  cors: Record<string, string>
): Promise<Response> {
  const json = (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json', ...cors },
    });

  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const coupleDoc = await getDocument(env, accessToken, 'couples', route.coupleId);
  if (!coupleDoc || !extractMemberUids(coupleDoc).includes(uid)) {
    return json({ error: 'Kamu nggak punya akses ke foto ini.' }, 403);
  }

  const cloudinary = getCloudinaryConfig(env);
  const publicId = buildCouplePhotoPublicId(route.coupleId, route.photoId);

  try {
    await Promise.all([
      cloudinary
        ? destroyAuthenticatedPhoto(cloudinary, publicId).catch(() => false)
        : Promise.resolve(false),
      deleteCouplePhotoDoc(env, accessToken, route.coupleId, route.photoId),
      edgeCacheDelete(photoCacheKey(route.coupleId, route.photoId)),
    ]);

    const latestId =
      coupleDoc.fields?.latestPhoto?.mapValue?.fields?.id?.stringValue ?? '';
    if (latestId === route.photoId) {
      const fallback = await getLatestCouplePhoto(
        env,
        accessToken,
        route.coupleId
      );
      await patchCoupleLatestPhoto(env, accessToken, {
        coupleId: route.coupleId,
        latestPhoto: fallback
          ? {
              id: fallback.id,
              senderUid: fallback.senderUid,
              senderName: fallback.senderName,
              caption: fallback.caption,
              format: fallback.format,
              createdAtIso: fallback.createdAtIso,
            }
          : null,
      });
    }

    return json({ ok: true, deleted: true });
  } catch {
    return json({ error: 'Belum berhasil hapus foto. Coba lagi ya.' }, 500);
  }
}

export async function cleanupCouplePhotos(
  env: Env,
  accessToken: string,
  coupleId: string,
  maxPhotos = 15
): Promise<void> {
  if (!isValidDocId(coupleId)) return;
  const photos = await listCouplePhotos(env, accessToken, coupleId, maxPhotos);
  if (photos.length === 0) return;

  const cloudinary = getCloudinaryConfig(env);
  const batchSize = 5;
  for (let i = 0; i < photos.length; i += batchSize) {
    const slice = photos.slice(i, i + batchSize);
    await Promise.all(
      slice.map(async (photo) => {
        if (cloudinary) {
          const publicId = buildCouplePhotoPublicId(coupleId, photo.id);
          await destroyAuthenticatedPhoto(cloudinary, publicId).catch(() => false);
        }
        await Promise.all([
          deleteCouplePhotoDoc(env, accessToken, coupleId, photo.id).catch(
            () => false
          ),
          edgeCacheDelete(photoCacheKey(coupleId, photo.id)),
        ]);
      })
    );
  }
}

export async function cleanupCoupleSubcollections(
  env: Env,
  coupleId: string
): Promise<void> {
  if (!isValidDocId(coupleId)) return;
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  await Promise.all([
    cleanupCouplePhotos(env, accessToken, coupleId, 15).catch(() => {}),
    cleanupCoupleEvents(env, accessToken, coupleId, 12).catch(() => {}),
  ]);
}
