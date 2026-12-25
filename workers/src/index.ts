import { hasCloudinarySecrets } from './cloudinary';
import { runScheduledNudges } from './cron';
import { sendFcmNotification } from './fcm';
import { verifyFirebaseIdToken } from './firebase_auth';
import {
  createFeedbackDoc,
  deleteUserAccountPermanently,
  getCachedCoupleMembers,
  getUserFcmTokensByUid,
  isValidDocId,
  joinCoupleWithInviteCode,
  normalizeFeedbackCategory,
  parseBagiBagiWebhookPayload,
  pruneDeviceToken,
  resolvePartnerDeliveryProfile,
  saveSupporterDonation,
  unpairCoupleForUser,
  verifyUserOwnsToken,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import {
  cleanupCoupleSubcollections,
  handlePhotoDelete,
  handlePhotoGet,
  handlePhotoPreviewGet,
  handlePhotoUpload,
  parsePhotoPreviewRoute,
  parsePhotoRoute,
} from './photos';
import { checkRateLimit } from './rate_limit';
import {
  handleAdminBroadcast,
  handleAdminStats,
  handleAndroidDownloadRedirect,
  handleAppReleaseGet,
} from './release';
import type { Env } from './types';

const ALLOWED_ORIGINS = new Set([
  'https://brb.mhmmditto.my.id',
  'https://berightbeside-app.web.app',
  'https://berightbeside.web.app',
  'https://berightbeside.firebaseapp.com',
]);

function resolveAllowedOrigin(request: Request, env: Env): string {
  const configured = env.ALLOWED_ORIGIN?.trim();
  const reqOrigin = request.headers.get('Origin')?.trim() ?? '';
  if (reqOrigin && (ALLOWED_ORIGINS.has(reqOrigin) || reqOrigin === configured)) {
    return reqOrigin;
  }
  return configured || 'https://brb.mhmmditto.my.id';
}

function corsHeaders(request: Request, env: Env): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': resolveAllowedOrigin(request, env),
    'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Webhook-Secret',
    // Cache CORS preflight for 24h in browsers/PWA (eliminates repeated OPTIONS RTT)
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function jsonResponse(
  request: Request,
  env: Env,
  body: Record<string, unknown>,
  status = 200,
  extraHeaders?: Record<string, string>
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      ...corsHeaders(request, env),
      ...extraHeaders,
    },
  });
}

function hasFirebaseSecrets(env: Env): boolean {
  return Boolean(
    env.FIREBASE_PROJECT_ID &&
      env.FIREBASE_CLIENT_EMAIL &&
      env.FIREBASE_PRIVATE_KEY
  );
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function extractBearerToken(request: Request): string {
  const authHeader = request.headers.get('Authorization') ?? '';
  return authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
}

function clampText(raw: string | undefined, maxLen: number): string {
  return (raw ?? '').trim().slice(0, maxLen);
}

function constantTimeEquals(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export default {
  async fetch(
    request: Request,
    env: Env,
    ctx: ExecutionContext
  ): Promise<Response> {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(request, env) });
    }

    const url = new URL(request.url);

    if (request.method === 'GET' && url.pathname === '/health') {
      return jsonResponse(request, env, {
        ok: true,
        service: 'kabar-worker',
        firebaseConfigured: hasFirebaseSecrets(env),
        cloudinaryConfigured: hasCloudinarySecrets(env),
      });
    }

    if (request.method === 'GET' && url.pathname === '/api/app-release') {
      return handleAppReleaseGet(env, corsHeaders(request, env));
    }

    if (request.method === 'GET' && url.pathname === '/download/android') {
      return handleAndroidDownloadRedirect(env);
    }

    if (!hasFirebaseSecrets(env)) {
      return jsonResponse(
        request,
        env,
        { error: 'Firebase secrets belum diset di Cloudflare Worker.' },
        500
      );
    }

    // Automated release broadcast & admin summary stats (server-to-server via X-Admin-Secret)
    if (request.method === 'POST' && url.pathname === '/api/admin/broadcast') {
      return handleAdminBroadcast(request, env, corsHeaders(request, env));
    }

    if (request.method === 'GET' && url.pathname === '/api/admin/stats') {
      return handleAdminStats(request, env, corsHeaders(request, env));
    }

    // BagiBagi.co Donation Webhook (authenticated via shared BAGIBAGI_WEBHOOK_SECRET)
    if (request.method === 'POST' && url.pathname === '/api/webhook/bagibagi') {
      const expectedSecret = env.BAGIBAGI_WEBHOOK_SECRET?.trim() ?? '';
      if (!expectedSecret) {
        return jsonResponse(
          request,
          env,
          { error: 'Webhook secret belum dikonfigurasi.' },
          503
        );
      }
      const providedSecret =
        request.headers.get('X-Webhook-Secret')?.trim() ||
        url.searchParams.get('secret')?.trim() ||
        '';
      if (!constantTimeEquals(providedSecret, expectedSecret)) {
        return jsonResponse(request, env, { error: 'Unauthorized webhook.' }, 401);
      }

      let rawBody: unknown;
      try {
        rawBody = await request.json();
      } catch {
        return jsonResponse(request, env, { error: 'JSON tidak valid.' }, 400);
      }

      const donation = parseBagiBagiWebhookPayload(rawBody);
      if (!donation) {
        return jsonResponse(request, env, { error: 'Payload donasi tidak valid.' }, 400);
      }

      try {
        await saveSupporterDonation(env, donation);
        if (env.ADMIN_UID && isValidDocId(env.ADMIN_UID)) {
          const adminUid = env.ADMIN_UID;
          ctx.waitUntil(
            (async () => {
              const tokens = await getUserFcmTokensByUid(env, adminUid);
              await Promise.all(
                tokens.map((token) =>
                  sendFcmNotification(env, {
                    token,
                    title: 'Ada dukungan baru di brb!',
                    body: `${donation.name} (Rp ${donation.amount.toLocaleString('id-ID')})${donation.message ? ` · ${donation.message}` : ''}`,
                    action: 'home',
                    tag: `brb-support-${donation.transactionId}`,
                  }).catch(() => {})
                )
              );
            })()
          );
        }
        return jsonResponse(request, env, { ok: true, id: donation.transactionId });
      } catch {
        return jsonResponse(request, env, { error: 'Gagal menyimpan dukungan.' }, 500);
      }
    }

    // Short-lived HMAC-signed photo preview endpoint for Android FCM & Chrome PWA notifications
    const photoPreviewRoute = parsePhotoPreviewRoute(url.pathname);
    if (photoPreviewRoute && request.method === 'GET') {
      const clientIp =
        request.headers.get('CF-Connecting-IP')?.trim() || 'anon';
      const rl = await checkRateLimit({
        bucket: 'photo_preview',
        key: clientIp,
        limit: 60,
        windowSeconds: 60,
      });
      if (!rl.allowed) {
        return new Response(JSON.stringify({ error: 'Terlalu banyak permintaan.' }), {
          status: 429,
          headers: {
            'Content-Type': 'application/json',
            'Retry-After': String(rl.retryAfterSeconds),
          },
        });
      }
      return handlePhotoPreviewGet(request, env, ctx, photoPreviewRoute);
    }

    // Authenticated photo read & delete endpoints (strictly member-only, Edge-cached on GET)
    const photoRoute = parsePhotoRoute(url.pathname);
    if (photoRoute && (request.method === 'GET' || request.method === 'DELETE')) {
      const idToken = extractBearerToken(request);
      if (!idToken) {
        return jsonResponse(request, env, { error: 'Masuk akun dulu ya.' }, 401);
      }
      const verified = await verifyFirebaseIdToken(env, idToken);
      if (!verified) {
        return jsonResponse(request, env, { error: 'Sesi masuknya habis. Coba masuk ulang ya.' }, 401);
      }
      const cors = corsHeaders(request, env);
      if (request.method === 'GET') {
        return handlePhotoGet(env, ctx, verified.uid, photoRoute, cors);
      }
      return handlePhotoDelete(env, ctx, verified.uid, photoRoute, cors);
    }

    // All other POST endpoints require a valid Firebase ID token
    if (request.method === 'POST') {
      const idToken = extractBearerToken(request);
      if (!idToken) {
        return jsonResponse(request, env, { error: 'Masuk akun dulu ya.' }, 401);
      }
      const verified = await verifyFirebaseIdToken(env, idToken);
      if (!verified) {
        return jsonResponse(request, env, { error: 'Sesi masuknya habis. Coba masuk ulang ya.' }, 401);
      }

      // 0. Authenticated Couple Polaroid Photo Upload (Cloudinary type=authenticated + atomic commit)
      if (url.pathname === '/api/photos/upload') {
        const rl = await checkRateLimit({
          bucket: 'photo_upload',
          key: verified.uid,
          limit: 12,
          windowSeconds: 60,
        });
        if (!rl.allowed) {
          return jsonResponse(
            request,
            env,
            { error: 'Terlalu banyak kirim foto. Tunggu sebentar ya.' },
            429,
            { 'Retry-After': String(rl.retryAfterSeconds) }
          );
        }
        return handlePhotoUpload(
          request,
          env,
          ctx,
          verified.uid,
          corsHeaders(request, env)
        );
      }

      // 1. Server-verified Couple Pairing Join (rate-limited to block 6-char invite brute force)
      if (url.pathname === '/api/pair/join') {
        const rl = await checkRateLimit({
          bucket: 'pair_join',
          key: verified.uid,
          limit: 10,
          windowSeconds: 600,
        });
        if (!rl.allowed) {
          return jsonResponse(
            request,
            env,
            { error: 'Terlalu sering mencoba kode. Coba lagi beberapa menit ya.' },
            429,
            { 'Retry-After': String(rl.retryAfterSeconds) }
          );
        }

        let payload: { code?: string; displayName?: string };
        try {
          payload = (await request.json()) as typeof payload;
        } catch {
          return jsonResponse(request, env, { error: 'JSON body tidak valid.' }, 400);
        }

        try {
          const result = await joinCoupleWithInviteCode(env, {
            uid: verified.uid,
            displayName: clampText(payload.displayName, 32) || 'Kamu',
            rawCode: payload.code ?? '',
          });
          if (!result.ok) {
            return jsonResponse(request, env, { error: result.error }, result.status);
          }
          return jsonResponse(request, env, { ok: true, coupleId: result.coupleId });
        } catch {
          return jsonResponse(request, env, { error: 'Belum berhasil nyambung. Coba lagi sebentar ya.' }, 500);
        }
      }

      // 2. Server-verified Couple Unpair
      if (url.pathname === '/api/pair/unpair') {
        try {
          const result = await unpairCoupleForUser(env, verified.uid);
          if (result.cleanedCoupleId) {
            ctx.waitUntil(cleanupCoupleSubcollections(env, result.cleanedCoupleId));
          }
          return jsonResponse(request, env, {
            ok: result.ok,
            unpaired: result.unpaired,
          });
        } catch {
          return jsonResponse(request, env, { error: 'Belum bisa melepas koneksi. Coba lagi sebentar ya.' }, 500);
        }
      }

      // 3. In-app User Feedback -> Firestore `feedback` (admin-only)
      if (url.pathname === '/api/feedback') {
        const rl = await checkRateLimit({
          bucket: 'feedback',
          key: verified.uid,
          limit: 5,
          windowSeconds: 600,
        });
        if (!rl.allowed) {
          return jsonResponse(
            request,
            env,
            { error: 'Masukan kamu barusan udah masuk. Tunggu beberapa menit sebelum kirim lagi ya.' },
            429,
            { 'Retry-After': String(rl.retryAfterSeconds) }
          );
        }

        let payload: {
          category?: string;
          message?: string;
          displayName?: string;
          platform?: string;
          appVersion?: string;
        };
        try {
          payload = (await request.json()) as typeof payload;
        } catch {
          return jsonResponse(request, env, { error: 'JSON body tidak valid.' }, 400);
        }

        const message = clampText(payload.message, 500);
        if (message.length < 3) {
          return jsonResponse(
            request,
            env,
            { error: 'Tulis masukan minimal 3 karakter dulu ya.' },
            400
          );
        }
        const category = normalizeFeedbackCategory(payload.category);

        try {
          await createFeedbackDoc(env, {
            uid: verified.uid,
            displayName: clampText(payload.displayName, 40) || 'Pengguna',
            category,
            message,
            platform: clampText(payload.platform, 32) || 'unknown',
            appVersion: clampText(payload.appVersion, 24) || '1.0',
          });

          if (env.ADMIN_UID && isValidDocId(env.ADMIN_UID)) {
            const adminUid = env.ADMIN_UID;
            ctx.waitUntil(
              (async () => {
                const tokens = await getUserFcmTokensByUid(env, adminUid);
                await Promise.all(
                  tokens.map((token) =>
                    sendFcmNotification(env, {
                      token,
                      title: 'Ada masukan baru di brb!',
                      body: `[${category}] ${message.slice(0, 120)}`,
                      action: 'home',
                      tag: `brb-feedback-${Date.now()}`,
                    }).catch(() => {})
                  )
                );
              })()
            );
          }

          return jsonResponse(request, env, { ok: true });
        } catch {
          return jsonResponse(request, env, { error: 'Masukan belum terkirim. Coba lagi sebentar ya.' }, 500);
        }
      }

      // 4. Permanent Account Deletion (unpair + wipe user doc + delete Firebase Auth user)
      if (url.pathname === '/api/account/delete') {
        try {
          const result = await deleteUserAccountPermanently(env, verified.uid);
          if (result.cleanedCoupleId) {
            ctx.waitUntil(cleanupCoupleSubcollections(env, result.cleanedCoupleId));
          }
          return jsonResponse(request, env, { ok: true, deleted: true });
        } catch {
          return jsonResponse(
            request,
            env,
            { error: 'Belum berhasil menghapus akun. Coba lagi sebentar ya.' },
            500
          );
        }
      }

      // 5. Authenticated self-test push (strictly bound to tokens owned by verified.uid)
      if (url.pathname === '/api/test-push') {
        const rl = await checkRateLimit({
          bucket: 'test_push',
          key: verified.uid,
          limit: 10,
          windowSeconds: 60,
        });
        if (!rl.allowed) {
          return jsonResponse(
            request,
            env,
            { error: 'Terlalu sering kirim tes notif. Tunggu semenit ya.' },
            429,
            { 'Retry-After': String(rl.retryAfterSeconds) }
          );
        }

        let payload: {
          token?: string;
          title?: string;
          body?: string;
          action?: string;
          delaySeconds?: number;
        };
        try {
          payload = (await request.json()) as typeof payload;
        } catch {
          return jsonResponse(request, env, { error: 'JSON body tidak valid.' }, 400);
        }

        const token = payload.token?.trim();
        if (!token || token.length > 512) {
          return jsonResponse(request, env, { error: 'Field token tidak valid.' }, 400);
        }

        const ownsToken = await verifyUserOwnsToken(env, verified.uid, token);
        if (!ownsToken) {
          return jsonResponse(
            request,
            env,
            { error: 'Token bukan milik akun yang sedang login.' },
            403
          );
        }

        const fcmPayload = {
          token,
          title: clampText(payload.title, 120) || 'Tes brb! dari Mochi 🐱',
          body:
            clampText(payload.body, 240) ||
            'Push masuk! Layar kunci berhasil ditembus.',
          action: (payload.action === 'extend' ? 'extend' : 'home') as
            | 'home'
            | 'extend',
          tag: `brb-test-${Date.now()}`,
        };

        const rawDelay = Number(payload.delaySeconds ?? 0);
        const delaySeconds = Number.isFinite(rawDelay)
          ? Math.min(Math.max(Math.round(rawDelay), 0), 15)
          : 0;

        if (delaySeconds > 0) {
          ctx.waitUntil(
            (async () => {
              await sleep(delaySeconds * 1000);
              const res = await sendFcmNotification(env, fcmPayload);
              if (!res.ok) {
                console.error(`Delayed test-push failed (${res.status})`);
              }
            })()
          );
          return jsonResponse(request, env, {
            ok: true,
            scheduled: true,
            delaySeconds,
          });
        }

        try {
          const fcmResult = await sendFcmNotification(env, fcmPayload);
          if (!fcmResult.ok) {
            return jsonResponse(
              request,
              env,
              { error: 'FCM menolak permintaan.', fcmStatus: fcmResult.status },
              502
            );
          }
          return jsonResponse(request, env, { ok: true, delivered: true });
        } catch {
          return jsonResponse(request, env, { error: 'Gagal mengirim push.' }, 500);
        }
      }

      // 6. Authenticated Couple Push endpoint (fast membership verify + non-blocking FCM via waitUntil)
      if (url.pathname === '/api/notify') {
        const rl = await checkRateLimit({
          bucket: 'notify',
          key: verified.uid,
          limit: 30,
          windowSeconds: 60,
        });
        if (!rl.allowed) {
          return jsonResponse(
            request,
            env,
            { error: 'Terlalu banyak notifikasi dalam semenit. Tunggu sebentar ya.' },
            429,
            { 'Retry-After': String(rl.retryAfterSeconds) }
          );
        }

        let payload: {
          coupleId?: string;
          title?: string;
          body?: string;
          action?: string;
          tag?: string;
        };
        try {
          payload = (await request.json()) as typeof payload;
        } catch {
          return jsonResponse(request, env, { error: 'JSON body tidak valid.' }, 400);
        }

        const coupleId = payload.coupleId?.trim();
        const title = clampText(payload.title, 120);
        const body = clampText(payload.body, 240);
        const tag = clampText(payload.tag, 64) || `brb-${Date.now()}`;
        const action: 'home' | 'extend' =
          payload.action === 'extend' ? 'extend' : 'home';

        if (!isValidDocId(coupleId) || !title || !body) {
          return jsonResponse(
            request,
            env,
            { error: 'Field coupleId, title, dan body tidak valid.' },
            400
          );
        }

        try {
          const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
          const membership = await getCachedCoupleMembers(env, accessToken, coupleId);
          if (!membership || !membership.memberUids.includes(verified.uid)) {
            return jsonResponse(
              request,
              env,
              { error: 'Kamu nggak punya akses ke ruang ini.' },
              403
            );
          }

          const partnerUid =
            membership.memberUids.find((id) => id !== verified.uid) ?? null;
          if (!partnerUid || !isValidDocId(partnerUid)) {
            return jsonResponse(request, env, {
              ok: true,
              queued: false,
              note: 'Pasangan belum terhubung.',
            });
          }

          ctx.waitUntil(
            (async () => {
              const delivery = await resolvePartnerDeliveryProfile(
                env,
                accessToken,
                partnerUid
              );
              if (delivery.isReceiverPaused || delivery.tokenEntries.length === 0) {
                return;
              }
              const results = await Promise.all(
                delivery.tokenEntries.map(async (entry) => ({
                  entry,
                  result: await sendFcmNotification(env, {
                    token: entry.token,
                    title,
                    body,
                    action,
                    tag,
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

          return jsonResponse(request, env, { ok: true, queued: true });
        } catch {
          return jsonResponse(request, env, { error: 'Gagal mengirim notifikasi.' }, 500);
        }
      }
    }

    return jsonResponse(request, env, { error: 'Endpoint tidak ditemukan.' }, 404);
  },

  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    if (!hasFirebaseSecrets(env)) {
      return;
    }
    await runScheduledNudges(env, Date.now());
  },
};
