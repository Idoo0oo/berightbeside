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
import { sendFcmNotification } from './fcm';
import {
  cleanupCoupleEvents,
  createCoupleEventDoc,
  createCouplePhotoDoc,
  deleteCouplePhotoDoc,
  getCouplePhotoDoc,
  getDocument,
  getLatestCouplePhoto,
  extractMemberUids,
  isValidDocId,
  listCouplePhotos,
  patchCoupleLatestPhoto,
  pruneDeviceToken,
  resolvePartnerPushTarget,
  stripHtmlTags,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import type { Env } from './types';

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

function generatePhotoId(nowMs = Date.now()): string {
  const randBytes = new Uint8Array(6);
  crypto.getRandomValues(randBytes);
  let suffix = '';
  for (let i = 0; i < randBytes.length; i += 1) {
    suffix += randBytes[i].toString(16).padStart(2, '0');
  }
  return `p_${nowMs}_${suffix}`;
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

  const resolved = await resolvePartnerPushTarget(env, coupleId, uid);
  if (!resolved.authorized) {
    return json({ error: 'Kamu nggak punya akses ke foto ini.' }, 403);
  }
  if (
    resolved.latestPhotoCreatedAtMs !== null &&
    Date.now() - resolved.latestPhotoCreatedAtMs < 3000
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
  const photoId = generatePhotoId(nowMs);
  const publicId = buildCouplePhotoPublicId(coupleId, photoId);

  let uploadedToCloudinary = false;
  let createdPhotoDoc = false;
  try {
    await uploadAuthenticatedPhoto(cloudinary, {
      publicId,
      bytes,
      format,
    });
    uploadedToCloudinary = true;

    await createCouplePhotoDoc(env, resolved.accessToken, {
      coupleId,
      photoId,
      senderUid: uid,
      senderName,
      caption,
      format,
      byteSize: bytes.byteLength,
      createdAtIso: nowIso,
    });
    createdPhotoDoc = true;

    await Promise.all([
      patchCoupleLatestPhoto(env, resolved.accessToken, {
        coupleId,
        senderUid: uid,
        latestPhoto: {
          id: photoId,
          senderUid: uid,
          senderName,
          caption,
          format,
          createdAtIso: nowIso,
        },
        nowIso,
      }),
      createCoupleEventDoc(env, resolved.accessToken, {
        coupleId,
        actorUid: uid,
        actorName: senderName,
        type: 'photo',
        emoji: 'camera',
        text: caption ? `Kirim Polaroid: ${caption}` : 'Kirim Polaroid baru',
        dateKey: todayDateKeyForOffset(nowMs, rawTzOffset),
        nowIso,
        expiresAtIso: new Date(nowMs + 7 * 24 * 60 * 60 * 1000).toISOString(),
      }),
    ]);

    if (!resolved.isReceiverPaused && resolved.tokenEntries.length > 0) {
      const pushTitle = `${senderName} kirim foto`;
      const pushBody = caption || 'Ketuk buat lihat.';
      const partnerUid = resolved.partnerUid;

      ctx.waitUntil(
        (async () => {
          const results = await Promise.all(
            resolved.tokenEntries.map(async (entry) => ({
              entry,
              result: await sendFcmNotification(env, {
                token: entry.token,
                title: pushTitle,
                body: pushBody,
                action: 'photo',
                tag: `brb-photo-${photoId}`,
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
          if (deadEntries.length > 0 && partnerUid) {
            await Promise.all(
              deadEntries.map((d) =>
                pruneDeviceToken(
                  env,
                  resolved.accessToken,
                  partnerUid,
                  d.entry.deviceKey
                ).catch(() => {})
              )
            );
          }
        })()
      );
    }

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
    if (createdPhotoDoc) {
      await deleteCouplePhotoDoc(env, resolved.accessToken, coupleId, photoId).catch(
        () => false
      );
    }
    if (uploadedToCloudinary) {
      await destroyAuthenticatedPhoto(cloudinary, publicId).catch(() => false);
    }
    console.error('Photo upload failed:', err);
    return json({ error: 'Belum berhasil kirim foto. Coba lagi sebentar ya.' }, 502);
  }
}

export async function handlePhotoGet(
  env: Env,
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
  const coupleDoc = await getDocument(env, accessToken, 'couples', route.coupleId);
  if (!coupleDoc || !extractMemberUids(coupleDoc).includes(uid)) {
    return json({ error: 'Kamu nggak punya akses ke foto ini.' }, 403);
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

    return new Response(upstream.body, {
      status: 200,
      headers: {
        'Content-Type': contentTypeForFormat(format),
        'Cache-Control': 'private, max-age=3600',
        'X-Content-Type-Options': 'nosniff',
        ...cors,
      },
    });
  } catch {
    return json({ error: 'Gagal mengambil foto.' }, 502);
  }
}

export async function handlePhotoDelete(
  env: Env,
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
    if (cloudinary) {
      await destroyAuthenticatedPhoto(cloudinary, publicId).catch(() => false);
    }
    await deleteCouplePhotoDoc(env, accessToken, route.coupleId, route.photoId);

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
        await deleteCouplePhotoDoc(env, accessToken, coupleId, photo.id).catch(
          () => false
        );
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
