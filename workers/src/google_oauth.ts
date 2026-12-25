import { cacheKeyUrl, edgeCacheGetJson, edgeCachePutJson } from './edge_cache';
import type { Env } from './types';

export const GOOGLE_COMBINED_SCOPES = [
  'https://www.googleapis.com/auth/datastore',
  'https://www.googleapis.com/auth/firebase.messaging',
];

export const IDENTITY_TOOLKIT_SCOPE =
  'https://www.googleapis.com/auth/identitytoolkit';

export const GOOGLE_JWT_BEARER_GRANT_TYPE =
  'urn:ietf:params:oauth:grant-type:jwt-bearer';

const OAUTH_TTL_SECONDS = 50 * 60;
const tokenCache = new Map<string, { token: string; expiresAtMs: number }>();
const inFlightCache = new Map<string, Promise<string>>();

function toBase64Url(input: ArrayBuffer | Uint8Array | string): string {
  const bytes =
    typeof input === 'string'
      ? new TextEncoder().encode(input)
      : input instanceof Uint8Array
      ? input
      : new Uint8Array(input);
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function pemToArrayBuffer(rawPem: string): ArrayBuffer {
  const normalized = rawPem.replace(/\\n/g, '\n');
  const body = normalized
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function exchangeOAuthToken(env: Env, scopes: string[]): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const header = toBase64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = toBase64Url(
    JSON.stringify({
      iss: env.FIREBASE_CLIENT_EMAIL,
      scope: scopes.join(' '),
      aud: 'https://oauth2.googleapis.com/token',
      iat: nowSec,
      exp: nowSec + 3600,
    })
  );

  const signingInput = `${header}.${claim}`;
  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(env.FIREBASE_PRIVATE_KEY),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign']
  );

  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(signingInput)
  );
  const assertion = `${signingInput}.${toBase64Url(signature)}`;

  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: GOOGLE_JWT_BEARER_GRANT_TYPE,
      assertion,
    }),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`OAuth2 token exchange failed (${response.status}): ${errText}`);
  }

  const data = (await response.json()) as { access_token?: string };
  if (!data.access_token) {
    throw new Error('Missing access_token in Google OAuth2 response');
  }
  return data.access_token;
}

export async function getGoogleAccessToken(
  env: Env,
  scopes: string[] = GOOGLE_COMBINED_SCOPES
): Promise<string> {
  const sortedScopes = [...scopes].sort();
  const scopeKey = `${env.FIREBASE_PROJECT_ID}:${sortedScopes.join(' ')}`;

  const cached = tokenCache.get(scopeKey);
  if (cached && Date.now() < cached.expiresAtMs) {
    return cached.token;
  }

  const existingInFlight = inFlightCache.get(scopeKey);
  if (existingInFlight) {
    return existingInFlight;
  }

  const edgeKey = cacheKeyUrl(`/oauth/${encodeURIComponent(scopeKey)}`);
  const pending = (async () => {
    const edgeCached = await edgeCacheGetJson<{ token?: string; expiresAtMs?: number }>(
      edgeKey
    );
    if (
      edgeCached?.token &&
      typeof edgeCached.expiresAtMs === 'number' &&
      Date.now() < edgeCached.expiresAtMs - 30_000
    ) {
      tokenCache.set(scopeKey, {
        token: edgeCached.token,
        expiresAtMs: edgeCached.expiresAtMs,
      });
      return edgeCached.token;
    }

    const token = await exchangeOAuthToken(env, sortedScopes);
    const expiresAtMs = Date.now() + OAUTH_TTL_SECONDS * 1000;
    tokenCache.set(scopeKey, { token, expiresAtMs });
    await edgeCachePutJson(edgeKey, { token, expiresAtMs }, OAUTH_TTL_SECONDS);
    return token;
  })().finally(() => {
    inFlightCache.delete(scopeKey);
  });

  inFlightCache.set(scopeKey, pending);
  return pending;
}
