import { cacheKeyUrl, edgeCacheGetJson, edgeCachePutJson } from './edge_cache';

export interface RateLimitResult {
  allowed: boolean;
  remaining: number;
  retryAfterSeconds: number;
}

interface CounterRecord {
  count: number;
  resetAtMs: number;
}

const MAX_MEMORY_ENTRIES = 500;
const memoryCounters = new Map<string, CounterRecord>();

function pruneMemoryCounters(nowMs: number): void {
  if (memoryCounters.size <= MAX_MEMORY_ENTRIES) return;
  for (const [k, rec] of memoryCounters.entries()) {
    if (nowMs >= rec.resetAtMs || memoryCounters.size > MAX_MEMORY_ENTRIES) {
      memoryCounters.delete(k);
    }
    if (memoryCounters.size <= MAX_MEMORY_ENTRIES / 2) break;
  }
}

/**
 * Lightweight fixed-window edge rate limiter using Cloudflare Cache API
 * with an isolate in-memory fallback (zero KV/Durable Object cost).
 */
export async function checkRateLimit(params: {
  bucket: string;
  key: string;
  limit: number;
  windowSeconds: number;
  nowMs?: number;
}): Promise<RateLimitResult> {
  const nowMs = params.nowMs ?? Date.now();
  const windowMs = Math.max(1, params.windowSeconds) * 1000;
  const windowId = Math.floor(nowMs / windowMs);
  const resetAtMs = (windowId + 1) * windowMs;
  const retryAfterSeconds = Math.max(1, Math.ceil((resetAtMs - nowMs) / 1000));
  const compositeKey = `${params.bucket}:${params.key}:${windowId}`;
  const url = cacheKeyUrl(`/rl/${encodeURIComponent(compositeKey)}`);

  const edgeRecord = await edgeCacheGetJson<CounterRecord>(url);
  const memRecord = memoryCounters.get(compositeKey);
  const currentCount = Math.max(
    edgeRecord?.count ?? 0,
    memRecord && nowMs < memRecord.resetAtMs ? memRecord.count : 0
  );

  if (currentCount >= params.limit) {
    return {
      allowed: false,
      remaining: 0,
      retryAfterSeconds,
    };
  }

  const nextRecord: CounterRecord = {
    count: currentCount + 1,
    resetAtMs,
  };
  memoryCounters.set(compositeKey, nextRecord);
  pruneMemoryCounters(nowMs);
  await edgeCachePutJson(url, nextRecord, retryAfterSeconds);

  return {
    allowed: true,
    remaining: Math.max(0, params.limit - nextRecord.count),
    retryAfterSeconds,
  };
}

export function resetInMemoryRateLimitsForTests(): void {
  memoryCounters.clear();
}
