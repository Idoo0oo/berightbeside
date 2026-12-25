import {
  cacheKeyUrl,
  edgeCacheDelete,
  edgeCacheGetJson,
  edgeCachePutJson,
} from './edge_cache';
import { sendFcmNotification } from './fcm';
import {
  claimReleaseBroadcastTag,
  countCollectionDocs,
  deleteDocument,
  listUserPushTargets,
  pruneDeviceToken,
  sanitizeBroadcastDocId,
  updateReleaseBroadcastStats,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import type { Env } from './types';

const DEFAULT_GITHUB_REPO = 'Idoo0oo/berightbeside';
const RELEASE_CACHE_KEY = cacheKeyUrl('/app-release/v1');
const RELEASE_CACHE_TTL_SECONDS = 900; // 15 minutes
const MAX_RELEASES = 10;
const MAX_FCM_PER_INVOCATION = 30;
const MAX_PRUNES_PER_INVOCATION = 10;

export interface AppReleaseEntry {
  version: string;
  tag: string;
  name: string;
  publishedAt: string;
  notes: string;
  apkUrl: string | null;
  releaseUrl: string;
}

export interface AppReleasePayload {
  latestVersion: string;
  latestTag: string;
  publishedAt: string;
  apkUrl: string | null;
  releaseUrl: string;
  releaseNotes: string;
  releases: AppReleaseEntry[];
  fetchedAt: string;
  degraded?: boolean;
}

function constantTimeEquals(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export function normalizeVersionFromTag(tag: string): string {
  const cleaned = tag.trim().replace(/^[vV]/, '');
  const match = cleaned.match(/^(\d+\.\d+\.\d+)/);
  return match ? match[1] : cleaned;
}

export function cleanReleaseNotes(raw: string): string {
  return raw
    .replace(/\r\n/g, '\n')
    .replace(/^#{1,6}\s*/gm, '')
    .replace(/\*\*(.*?)\*\*/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\n{3,}/g, '\n\n')
    .trim()
    .slice(0, 1200);
}

export function sanitizeReleaseSummary(raw: string, maxLen = 150): string {
  const firstLines = cleanReleaseNotes(raw)
    .split('\n')
    .map((line) => line.replace(/^[-*•]\s*/, '').trim())
    .filter((line) => line.length > 0);
  if (firstLines.length === 0) {
    return 'Ada versi baru brb!. Ketuk buat lihat apa yang berubah dan update.';
  }
  return firstLines.slice(0, 2).join(' · ').slice(0, maxLen);
}

interface GitHubAssetLike {
  name?: unknown;
  browser_download_url?: unknown;
  download_count?: unknown;
}

interface GitHubReleaseLike {
  tag_name?: unknown;
  name?: unknown;
  body?: unknown;
  draft?: unknown;
  prerelease?: unknown;
  published_at?: unknown;
  html_url?: unknown;
  assets?: unknown;
}

export function parseGitHubReleases(
  raw: unknown,
  repo = DEFAULT_GITHUB_REPO,
  nowIso = new Date().toISOString()
): AppReleasePayload | null {
  if (!Array.isArray(raw)) return null;

  const entries: AppReleaseEntry[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const rel = item as GitHubReleaseLike;
    if (rel.draft === true || rel.prerelease === true) continue;

    const tag = typeof rel.tag_name === 'string' ? rel.tag_name.trim() : '';
    if (!tag) continue;
    const version = normalizeVersionFromTag(tag);
    if (!version) continue;

    const name =
      typeof rel.name === 'string' && rel.name.trim().length > 0
        ? rel.name.trim().slice(0, 80)
        : `brb! v${version}`;
    const publishedAt =
      typeof rel.published_at === 'string' ? rel.published_at.trim() : '';
    const releaseUrl =
      typeof rel.html_url === 'string' && rel.html_url.startsWith('https://')
        ? rel.html_url
        : `https://github.com/${repo}/releases/tag/${encodeURIComponent(tag)}`;
    const notes = cleanReleaseNotes(
      typeof rel.body === 'string' ? rel.body : ''
    );

    let apkUrl: string | null = null;
    if (Array.isArray(rel.assets)) {
      for (const rawAsset of rel.assets) {
        if (!rawAsset || typeof rawAsset !== 'object') continue;
        const asset = rawAsset as GitHubAssetLike;
        const assetName =
          typeof asset.name === 'string' ? asset.name.toLowerCase() : '';
        const dlUrl =
          typeof asset.browser_download_url === 'string'
            ? asset.browser_download_url.trim()
            : '';
        if (assetName.endsWith('.apk') && dlUrl.startsWith('https://')) {
          apkUrl = dlUrl;
          break;
        }
      }
    }

    entries.push({
      version,
      tag,
      name,
      publishedAt,
      notes,
      apkUrl,
      releaseUrl,
    });

    if (entries.length >= MAX_RELEASES) break;
  }

  if (entries.length === 0) return null;
  const latest = entries[0];
  return {
    latestVersion: latest.version,
    latestTag: latest.tag,
    publishedAt: latest.publishedAt,
    apkUrl: latest.apkUrl,
    releaseUrl: latest.releaseUrl,
    releaseNotes: latest.notes,
    releases: entries,
    fetchedAt: nowIso,
  };
}

async function loadLatestAppRelease(
  env: Env
): Promise<{ payload: AppReleasePayload; cacheStatus: 'HIT' | 'MISS' }> {
  const cached = await edgeCacheGetJson<AppReleasePayload>(RELEASE_CACHE_KEY);
  if (cached) {
    return { payload: cached, cacheStatus: 'HIT' };
  }

  const repo = env.GITHUB_REPO?.trim() || DEFAULT_GITHUB_REPO;
  const fallback: AppReleasePayload = {
    latestVersion: '1.0.0',
    latestTag: 'v1.0.0',
    publishedAt: '',
    apkUrl: null,
    releaseUrl: `https://github.com/${repo}/releases/latest`,
    releaseNotes: '',
    releases: [],
    fetchedAt: new Date().toISOString(),
    degraded: true,
  };

  try {
    const resp = await fetch(
      `https://api.github.com/repos/${repo}/releases?per_page=${MAX_RELEASES}`,
      {
        headers: {
          Accept: 'application/vnd.github+json',
          'User-Agent': 'brb-worker/1.0',
        },
      }
    );
    if (!resp.ok) {
      await resp.body?.cancel();
      return { payload: fallback, cacheStatus: 'MISS' };
    }

    const raw = (await resp.json()) as unknown;
    const parsed = parseGitHubReleases(raw, repo);
    if (!parsed) {
      return { payload: fallback, cacheStatus: 'MISS' };
    }

    await edgeCachePutJson(RELEASE_CACHE_KEY, parsed, RELEASE_CACHE_TTL_SECONDS);
    return { payload: parsed, cacheStatus: 'MISS' };
  } catch {
    return { payload: fallback, cacheStatus: 'MISS' };
  }
}

export function resolveAndroidDownloadTarget(
  payload: AppReleasePayload,
  repo = DEFAULT_GITHUB_REPO
): string {
  if (payload.apkUrl && payload.apkUrl.startsWith('https://')) {
    return payload.apkUrl;
  }
  return `https://github.com/${repo}/releases/latest`;
}

export async function handleAppReleaseGet(
  env: Env,
  corsHeaders: Record<string, string>
): Promise<Response> {
  const { payload, cacheStatus } = await loadLatestAppRelease(env);
  const maxAge = payload.degraded ? 60 : 300;
  return new Response(JSON.stringify(payload), {
    status: 200,
    headers: {
      'Content-Type': 'application/json',
      'Cache-Control': `public, max-age=${maxAge}`,
      'X-Brb-Cache': cacheStatus,
      ...corsHeaders,
    },
  });
}

export async function handleAndroidDownloadRedirect(
  env: Env
): Promise<Response> {
  const repo = env.GITHUB_REPO?.trim() || DEFAULT_GITHUB_REPO;
  const { payload, cacheStatus } = await loadLatestAppRelease(env);
  const targetUrl = resolveAndroidDownloadTarget(payload, repo);
  const maxAge = payload.degraded ? 60 : 300;
  return new Response(null, {
    status: 302,
    headers: {
      Location: targetUrl,
      'Cache-Control': `public, max-age=${maxAge}`,
      'X-Brb-Cache': cacheStatus,
    },
  });
}

export interface BroadcastRequestBody {
  releaseTag?: string;
  title?: string;
  body?: string;
  dryRun?: boolean;
  force?: boolean;
  pageToken?: string;
}

export async function handleAdminBroadcast(
  request: Request,
  env: Env,
  corsHeaders: Record<string, string>
): Promise<Response> {
  const respond = (payload: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(payload), {
      status,
      headers: { 'Content-Type': 'application/json', ...corsHeaders },
    });

  const expectedSecret = env.ADMIN_BROADCAST_SECRET?.trim() ?? '';
  if (!expectedSecret) {
    return respond({ error: 'ADMIN_BROADCAST_SECRET belum dikonfigurasi.' }, 503);
  }

  const providedSecret = request.headers.get('X-Admin-Secret')?.trim() ?? '';
  if (!constantTimeEquals(providedSecret, expectedSecret)) {
    return respond({ error: 'Unauthorized broadcast.' }, 401);
  }

  let payload: BroadcastRequestBody;
  try {
    payload = (await request.json()) as BroadcastRequestBody;
  } catch {
    return respond({ error: 'JSON body tidak valid.' }, 400);
  }

  const releaseTag = (payload.releaseTag ?? '').trim().slice(0, 64);
  if (!releaseTag) {
    return respond({ error: 'Field releaseTag wajib diisi.' }, 400);
  }

  const versionLabel = normalizeVersionFromTag(releaseTag);
  const title =
    (payload.title ?? '').trim().slice(0, 120) ||
    `brb! v${versionLabel} udah keluar`;
  const body = sanitizeReleaseSummary(payload.body ?? '', 220);
  const dryRun = payload.dryRun === true;
  const force = payload.force === true;
  const pageToken = payload.pageToken?.trim() || undefined;

  let claimedNewTag = false;
  let cachedAccessToken: string | null = null;
  try {
    if (!dryRun && !pageToken) {
      await edgeCacheDelete(RELEASE_CACHE_KEY);
    }
    const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
    cachedAccessToken = accessToken;

    if (!dryRun && !force && !pageToken) {
      const claimed = await claimReleaseBroadcastTag(env, accessToken, releaseTag, {
        title,
        body,
      });
      if (!claimed) {
        return respond({
          ok: true,
          skipped: true,
          reason: 'already_broadcast',
          releaseTag,
        });
      }
      claimedNewTag = true;
    }

    // Page size 6 guarantees <= 30 tokens per page (6 users * max 5 tokens)
    // so every token in a Firestore page fits in one invocation with zero drops.
    const { targets, nextPageToken } = await listUserPushTargets(
      env,
      accessToken,
      { pageSize: 6, pageToken }
    );

    const batch = targets.slice(0, MAX_FCM_PER_INVOCATION);
    const hasMore = nextPageToken !== null;

    if (dryRun) {
      return respond({
        ok: true,
        dryRun: true,
        releaseTag,
        title,
        body,
        targeted: batch.length,
        hasMore,
        nextPageToken,
      });
    }

    const notifTag = `brb-release-${sanitizeBroadcastDocId(releaseTag)}`;
    const results = await Promise.all(
      batch.map(async (target) => ({
        target,
        result: await sendFcmNotification(env, {
          token: target.token,
          title,
          body,
          action: 'update',
          tag: notifTag,
          extraData: { releaseTag },
        }).catch(() => ({
          ok: false,
          status: 500,
          body: '',
          isUnregistered: false,
        })),
      }))
    );

    const sent = results.filter((r) => r.result.ok).length;
    const failed = results.length - sent;
    const deadTargets = results
      .filter((r) => r.result.isUnregistered)
      .slice(0, MAX_PRUNES_PER_INVOCATION);

    if (deadTargets.length > 0) {
      await Promise.all(
        deadTargets.map((item) =>
          pruneDeviceToken(
            env,
            accessToken,
            item.target.uid,
            item.target.deviceKey
          ).catch(() => {})
        )
      );
    }

    if (!force && !pageToken) {
      await updateReleaseBroadcastStats(env, accessToken, releaseTag, {
        sent,
        failed,
        pruned: deadTargets.length,
        hasMore,
      }).catch(() => {});
    }

    return respond({
      ok: true,
      releaseTag,
      targeted: batch.length,
      sent,
      failed,
      pruned: deadTargets.length,
      hasMore,
      nextPageToken,
    });
  } catch (err) {
    if (claimedNewTag && cachedAccessToken) {
      await deleteDocument(
        env,
        cachedAccessToken,
        'broadcasts',
        sanitizeBroadcastDocId(releaseTag)
      ).catch(() => {});
    }
    const detail =
      err instanceof Error ? err.message.slice(0, 300) : String(err).slice(0, 300);
    return respond({ error: 'Gagal mengirim broadcast update.', detail }, 500);
  }
}

export interface ApkReleaseDownloadStat {
  tag: string;
  assetName: string;
  downloads: number;
}

export function summarizeGitHubApkDownloads(raw: unknown): {
  totalDownloads: number;
  byRelease: ApkReleaseDownloadStat[];
} {
  if (!Array.isArray(raw)) {
    return { totalDownloads: 0, byRelease: [] };
  }
  const byRelease: ApkReleaseDownloadStat[] = [];
  let totalDownloads = 0;

  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const rel = item as GitHubReleaseLike;
    if (rel.draft === true) continue;
    const tag = typeof rel.tag_name === 'string' ? rel.tag_name.trim() : '';
    if (!tag || !Array.isArray(rel.assets)) continue;

    for (const rawAsset of rel.assets) {
      if (!rawAsset || typeof rawAsset !== 'object') continue;
      const asset = rawAsset as GitHubAssetLike;
      const assetName = typeof asset.name === 'string' ? asset.name.trim() : '';
      if (!assetName.toLowerCase().endsWith('.apk')) continue;
      const rawCount = Number(asset.download_count ?? 0);
      const downloads =
        Number.isFinite(rawCount) && rawCount >= 0 ? Math.floor(rawCount) : 0;
      totalDownloads += downloads;
      byRelease.push({ tag, assetName, downloads });
    }
  }

  return { totalDownloads, byRelease };
}

export async function handleAdminStats(
  request: Request,
  env: Env,
  corsHeaders: Record<string, string>
): Promise<Response> {
  const respond = (payload: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(payload), {
      status,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-store',
        ...corsHeaders,
      },
    });

  const expectedSecret = env.ADMIN_BROADCAST_SECRET?.trim() ?? '';
  if (!expectedSecret) {
    return respond({ error: 'ADMIN_BROADCAST_SECRET belum dikonfigurasi.' }, 503);
  }

  const providedSecret = request.headers.get('X-Admin-Secret')?.trim() ?? '';
  if (!constantTimeEquals(providedSecret, expectedSecret)) {
    return respond({ error: 'Unauthorized stats.' }, 401);
  }

  const repo = env.GITHUB_REPO?.trim() || DEFAULT_GITHUB_REPO;

  try {
    const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
    const [users, couples, supporters, feedback, ghResp] = await Promise.all([
      countCollectionDocs(env, accessToken, 'users'),
      countCollectionDocs(env, accessToken, 'couples'),
      countCollectionDocs(env, accessToken, 'supporters'),
      countCollectionDocs(env, accessToken, 'feedback'),
      fetch(`https://api.github.com/repos/${repo}/releases?per_page=20`, {
        headers: {
          Accept: 'application/vnd.github+json',
          'User-Agent': 'brb-worker/1.0',
        },
      }).catch(() => null),
    ]);

    let apkDownloads: {
      totalDownloads: number;
      byRelease: ApkReleaseDownloadStat[];
    } = { totalDownloads: 0, byRelease: [] };

    if (ghResp && ghResp.ok) {
      const rawReleases = (await ghResp.json()) as unknown;
      apkDownloads = summarizeGitHubApkDownloads(rawReleases);
    } else if (ghResp) {
      await ghResp.body?.cancel();
    }

    return respond({
      ok: true,
      generatedAt: new Date().toISOString(),
      app: { users, couples, supporters, feedback },
      apkDownloads,
    });
  } catch (err) {
    const detail =
      err instanceof Error ? err.message.slice(0, 300) : String(err).slice(0, 300);
    return respond({ error: 'Gagal memuat statistik.', detail }, 500);
  }
}
