import { cacheKeyUrl, edgeCacheGetJson, edgeCachePutJson } from './edge_cache';
import type { Env } from './types';

interface GoogleJwk {
  kid: string;
  kty: string;
  alg: string;
  use: string;
  n: string;
  e: string;
}

interface VerifiedFirebaseUser {
  uid: string;
  email?: string;
}

const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const JWKS_EDGE_CACHE_KEY = cacheKeyUrl('/google-jwks-v1');
const JWKS_TTL_SECONDS = 60 * 60;
const JWKS_FORCE_REFRESH_COOLDOWN_MS = 60 * 1000;

let cachedJwks: { keys: GoogleJwk[]; expiresAtMs: number } | null = null;
let lastForceRefreshMs = 0;

function decodeBase64UrlToBytes(input: string): Uint8Array {
  const padded = input.replace(/-/g, '+').replace(/_/g, '/');
  const padLen = (4 - (padded.length % 4)) % 4;
  const binary = atob(padded + '='.repeat(padLen));
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function decodeBase64UrlJson<T>(input: string): T {
  const text = new TextDecoder().decode(decodeBase64UrlToBytes(input));
  return JSON.parse(text) as T;
}

async function fetchGoogleJwks(forceRefresh = false): Promise<GoogleJwk[]> {
  if (!forceRefresh && cachedJwks && Date.now() < cachedJwks.expiresAtMs) {
    return cachedJwks.keys;
  }

  if (!forceRefresh) {
    const edgeCached = await edgeCacheGetJson<{ keys?: GoogleJwk[] }>(
      JWKS_EDGE_CACHE_KEY
    );
    if (edgeCached?.keys && edgeCached.keys.length > 0) {
      cachedJwks = {
        keys: edgeCached.keys,
        expiresAtMs: Date.now() + JWKS_TTL_SECONDS * 1000,
      };
      return edgeCached.keys;
    }
  }

  const response = await fetch(GOOGLE_JWKS_URL);
  if (!response.ok) {
    throw new Error(`Failed to fetch Google JWKS (${response.status})`);
  }
  const data = (await response.json()) as { keys?: GoogleJwk[] };
  const keys = data.keys ?? [];
  cachedJwks = {
    keys,
    expiresAtMs: Date.now() + JWKS_TTL_SECONDS * 1000,
  };
  await edgeCachePutJson(JWKS_EDGE_CACHE_KEY, { keys }, JWKS_TTL_SECONDS);
  return keys;
}

export async function verifyFirebaseIdToken(
  env: Env,
  idToken: string
): Promise<VerifiedFirebaseUser | null> {
  const parts = idToken.split('.');
  if (parts.length !== 3) return null;

  try {
    const [headerB64, payloadB64, signatureB64] = parts;
    const header = decodeBase64UrlJson<{ alg?: string; kid?: string }>(headerB64);
    if (header.alg !== 'RS256' || !header.kid) return null;

    const payload = decodeBase64UrlJson<{
      aud?: string;
      iss?: string;
      sub?: string;
      exp?: number;
      iat?: number;
      email?: string;
    }>(payloadB64);

    const nowSec = Math.floor(Date.now() / 1000);
    const expectedIssuer = `https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`;

    if (
      payload.aud !== env.FIREBASE_PROJECT_ID ||
      payload.iss !== expectedIssuer ||
      !payload.sub ||
      !payload.exp ||
      payload.exp <= nowSec
    ) {
      return null;
    }

    let jwks = await fetchGoogleJwks(false);
    let jwk = jwks.find((k) => k.kid === header.kid);
    if (!jwk && Date.now() - lastForceRefreshMs >= JWKS_FORCE_REFRESH_COOLDOWN_MS) {
      lastForceRefreshMs = Date.now();
      jwks = await fetchGoogleJwks(true);
      jwk = jwks.find((k) => k.kid === header.kid);
    }
    if (!jwk) return null;

    const cryptoKey = await crypto.subtle.importKey(
      'jwk',
      jwk,
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['verify']
    );

    const signedData = new TextEncoder().encode(`${headerB64}.${payloadB64}`);
    const signatureBytes = decodeBase64UrlToBytes(signatureB64);

    const isValid = await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5',
      cryptoKey,
      signatureBytes,
      signedData
    );

    if (!isValid) return null;
    return { uid: payload.sub, email: payload.email };
  } catch {
    return null;
  }
}
