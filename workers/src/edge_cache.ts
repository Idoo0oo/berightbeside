/**
 * Thin wrapper around Cloudflare Workers Cache API (`caches.default`)
 * that degrades cleanly to no-op in Node/Vitest unit-test environments.
 *
 * Security rule: All cache keys live under a synthetic internal origin
 * (`https://cache.brb.internal/...`) and MUST ONLY be accessed after
 * Worker authentication & authorization checks succeed.
 */

const CACHE_ORIGIN = 'https://cache.brb.internal';

function getDefaultCache(): Cache | null {
  const globalCaches = (globalThis as { caches?: { default?: Cache } }).caches;
  return globalCaches?.default ?? null;
}

export function cacheKeyUrl(path: string): string {
  const cleanPath = path.startsWith('/') ? path : `/${path}`;
  return `${CACHE_ORIGIN}${cleanPath}`;
}

export function photoCacheKey(coupleId: string, photoId: string): string {
  return cacheKeyUrl(
    `/photo/${encodeURIComponent(coupleId)}/${encodeURIComponent(photoId)}`
  );
}

export function coupleMembersCacheKey(coupleId: string): string {
  return cacheKeyUrl(`/couple-members/${encodeURIComponent(coupleId)}`);
}

export async function edgeCacheGetJson<T>(url: string): Promise<T | null> {
  const cache = getDefaultCache();
  if (!cache) return null;
  try {
    const hit = await cache.match(url);
    if (!hit) return null;
    return (await hit.json()) as T;
  } catch {
    return null;
  }
}

export async function edgeCachePutJson(
  url: string,
  data: unknown,
  ttlSeconds: number
): Promise<void> {
  const cache = getDefaultCache();
  if (!cache || ttlSeconds <= 0) return;
  try {
    const resp = new Response(JSON.stringify(data), {
      status: 200,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': `public, max-age=${Math.floor(ttlSeconds)}`,
      },
    });
    await cache.put(url, resp);
  } catch {
    // Ignore cache write failures cleanly
  }
}

export async function edgeCacheGetBinary(url: string): Promise<Response | null> {
  const cache = getDefaultCache();
  if (!cache) return null;
  try {
    const hit = await cache.match(url);
    return hit ?? null;
  } catch {
    return null;
  }
}

export async function edgeCachePutBinary(
  url: string,
  bytes: ArrayBuffer | Uint8Array,
  contentType: string,
  ttlSeconds: number
): Promise<void> {
  const cache = getDefaultCache();
  if (!cache || ttlSeconds <= 0) return;
  try {
    const copy =
      bytes instanceof Uint8Array
        ? new Uint8Array(bytes).buffer
        : bytes.slice(0);
    const resp = new Response(copy, {
      status: 200,
      headers: {
        'Content-Type': contentType,
        'Cache-Control': `public, max-age=${Math.floor(ttlSeconds)}, immutable`,
      },
    });
    await cache.put(url, resp);
  } catch {
    // Ignore cache write failures cleanly
  }
}

export async function edgeCacheDelete(url: string): Promise<void> {
  const cache = getDefaultCache();
  if (!cache) return;
  try {
    await cache.delete(url);
  } catch {
    // Ignore cache delete failures cleanly
  }
}
