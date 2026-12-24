import type { Env } from './types';

export const MAX_PHOTO_BYTES = 350 * 1024;
export const CLOUDINARY_ROOT_FOLDER = 'brb_couples';

export type SupportedImageFormat = 'jpg' | 'webp';

export interface CloudinaryConfig {
  cloudName: string;
  apiKey: string;
  apiSecret: string;
}

export function getCloudinaryConfig(env: Env): CloudinaryConfig | null {
  const cloudName = env.CLOUDINARY_CLOUD_NAME?.trim() ?? '';
  const apiKey = env.CLOUDINARY_API_KEY?.trim() ?? '';
  const apiSecret = env.CLOUDINARY_API_SECRET?.trim() ?? '';
  if (!cloudName || !apiKey || !apiSecret) return null;
  return { cloudName, apiKey, apiSecret };
}

export function hasCloudinarySecrets(env: Env): boolean {
  return getCloudinaryConfig(env) !== null;
}

/**
 * Validates actual file magic bytes so spoofed HTML/SVG/PNG/scripts are rejected
 * before ever touching Cloudinary.
 */
export function detectSupportedImageFormat(
  bytes: Uint8Array
): SupportedImageFormat | null {
  if (bytes.length < 12 || bytes.length > MAX_PHOTO_BYTES) return null;

  // JPEG: FF D8 FF
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'jpg';
  }

  // WebP: "RIFF" .... "WEBP"
  const isRiff =
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46;
  const isWebp =
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50;
  if (isRiff && isWebp) {
    return 'webp';
  }

  return null;
}

export function contentTypeForFormat(format: SupportedImageFormat): string {
  return format === 'webp' ? 'image/webp' : 'image/jpeg';
}

export function buildCouplePhotoPublicId(
  coupleId: string,
  photoId: string
): string {
  return `${CLOUDINARY_ROOT_FOLDER}/${coupleId}/${photoId}`;
}

async function sha256Hex(input: string): Promise<string> {
  const encoded = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest('SHA-256', encoded);
  const bytes = new Uint8Array(digest);
  let hex = '';
  for (let i = 0; i < bytes.length; i += 1) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

const UNSIGNED_CLOUDINARY_KEYS = new Set([
  'file',
  'cloud_name',
  'resource_type',
  'api_key',
  'signature',
]);

/**
 * Computes Cloudinary Upload/Download/Destroy API SHA-256 signature using Web Crypto.
 * Keys are sorted alphabetically, empty/unsigned keys omitted, joined by '&',
 * concatenated with apiSecret, and hashed with SHA-256.
 */
export async function signCloudinaryParams(
  params: Record<string, string | number | boolean | undefined>,
  apiSecret: string
): Promise<string> {
  const pairs = Object.keys(params)
    .filter((key) => !UNSIGNED_CLOUDINARY_KEYS.has(key))
    .sort()
    .map((key) => {
      const value = params[key];
      if (value === undefined || value === null || value === '') return null;
      return `${key}=${String(value)}`;
    })
    .filter((entry): entry is string => entry !== null);

  return sha256Hex(`${pairs.join('&')}${apiSecret}`);
}

export async function uploadAuthenticatedPhoto(
  config: CloudinaryConfig,
  params: {
    publicId: string;
    bytes: Uint8Array;
    format: SupportedImageFormat;
    nowSeconds?: number;
  }
): Promise<{ publicId: string; format: SupportedImageFormat; byteSize: number }> {
  const timestamp = params.nowSeconds ?? Math.floor(Date.now() / 1000);
  const signable = {
    overwrite: 'true',
    public_id: params.publicId,
    timestamp: String(timestamp),
    type: 'authenticated',
  };
  const signature = await signCloudinaryParams(signable, config.apiSecret);

  const form = new FormData();
  const mime = contentTypeForFormat(params.format);
  const copy = new Uint8Array(params.bytes.byteLength);
  copy.set(params.bytes);
  form.append('file', new Blob([copy], { type: mime }), `polaroid.${params.format}`);
  form.append('api_key', config.apiKey);
  form.append('timestamp', String(timestamp));
  form.append('public_id', params.publicId);
  form.append('type', 'authenticated');
  form.append('overwrite', 'true');
  form.append('signature', signature);

  const endpoint = `https://api.cloudinary.com/v1_1/${encodeURIComponent(config.cloudName)}/image/upload`;
  const resp = await fetch(endpoint, {
    method: 'POST',
    body: form,
  });

  if (!resp.ok) {
    const errText = await resp.text();
    throw new Error(`Cloudinary upload failed (${resp.status}): ${errText}`);
  }

  return {
    publicId: params.publicId,
    format: params.format,
    byteSize: params.bytes.byteLength,
  };
}

export async function buildPrivateDownloadUrl(
  config: CloudinaryConfig,
  params: {
    publicId: string;
    format: SupportedImageFormat;
    nowSeconds?: number;
    ttlSeconds?: number;
  }
): Promise<string> {
  const nowSeconds = params.nowSeconds ?? Math.floor(Date.now() / 1000);
  const expiresAt = nowSeconds + (params.ttlSeconds ?? 300);

  const signable = {
    expires_at: String(expiresAt),
    format: params.format,
    public_id: params.publicId,
    timestamp: String(nowSeconds),
    type: 'authenticated',
  };
  const signature = await signCloudinaryParams(signable, config.apiSecret);

  const query = new URLSearchParams({
    ...signable,
    api_key: config.apiKey,
    signature,
  });
  return `https://api.cloudinary.com/v1_1/${encodeURIComponent(config.cloudName)}/image/download?${query.toString()}`;
}

export async function fetchAuthenticatedPhoto(
  config: CloudinaryConfig,
  params: {
    publicId: string;
    format: SupportedImageFormat;
  }
): Promise<Response> {
  const downloadUrl = await buildPrivateDownloadUrl(config, params);
  return fetch(downloadUrl, { method: 'GET' });
}

export async function destroyAuthenticatedPhoto(
  config: CloudinaryConfig,
  publicId: string,
  nowSeconds = Math.floor(Date.now() / 1000)
): Promise<boolean> {
  const signable = {
    invalidate: 'true',
    public_id: publicId,
    timestamp: String(nowSeconds),
    type: 'authenticated',
  };
  const signature = await signCloudinaryParams(signable, config.apiSecret);

  const form = new FormData();
  form.append('api_key', config.apiKey);
  form.append('timestamp', String(nowSeconds));
  form.append('public_id', publicId);
  form.append('type', 'authenticated');
  form.append('invalidate', 'true');
  form.append('signature', signature);

  const endpoint = `https://api.cloudinary.com/v1_1/${encodeURIComponent(config.cloudName)}/image/destroy`;
  const resp = await fetch(endpoint, {
    method: 'POST',
    body: form,
  });
  await resp.body?.cancel();
  return resp.ok;
}
