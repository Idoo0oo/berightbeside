import { describe, expect, it } from 'vitest';
import {
  buildCouplePhotoPublicId,
  buildPrivateDownloadUrl,
  detectSupportedImageFormat,
  MAX_PHOTO_BYTES,
  signCloudinaryParams,
} from '../src/cloudinary';
import {
  parsePhotoPreviewRoute,
  parsePhotoRoute,
  signPhotoPreviewUrl,
  verifyPhotoPreviewSignature,
} from '../src/photos';

describe('cloudinary security & signing helpers', () => {
  it('validates authentic JPEG magic bytes and rejects oversized payloads', () => {
    const validJpeg = new Uint8Array(64);
    validJpeg[0] = 0xff;
    validJpeg[1] = 0xd8;
    validJpeg[2] = 0xff;
    expect(detectSupportedImageFormat(validJpeg)).toBe('jpg');

    const oversized = new Uint8Array(MAX_PHOTO_BYTES + 1);
    oversized[0] = 0xff;
    oversized[1] = 0xd8;
    oversized[2] = 0xff;
    expect(detectSupportedImageFormat(oversized)).toBeNull();
  });

  it('validates authentic WebP magic bytes and rejects spoofed HTML/SVG/PNG', () => {
    const validWebp = new Uint8Array([
      0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
      0x56, 0x50, 0x38, 0x20,
    ]);
    expect(detectSupportedImageFormat(validWebp)).toBe('webp');

    const svgBytes = new TextEncoder().encode('<svg onload="alert(1)"></svg>');
    expect(detectSupportedImageFormat(svgBytes)).toBeNull();

    const pngBytes = new Uint8Array([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
    ]);
    expect(detectSupportedImageFormat(pngBytes)).toBeNull();
  });

  it('computes deterministic SHA-256 Cloudinary API signature sorting keys alphabetically', async () => {
    const sig1 = await signCloudinaryParams(
      {
        type: 'authenticated',
        timestamp: '1735689600',
        public_id: 'brb_couples/cpl_1/p_123',
        file: 'ignored',
        api_key: 'ignored',
        empty: '',
      },
      'test_secret_123'
    );
    const sig2 = await signCloudinaryParams(
      {
        public_id: 'brb_couples/cpl_1/p_123',
        timestamp: '1735689600',
        type: 'authenticated',
      },
      'test_secret_123'
    );

    expect(sig1).toHaveLength(64);
    expect(sig1).toMatch(/^[a-f0-9]{64}$/);
    expect(sig1).toBe(sig2);
  });

  it('builds authenticated private download URL with expiry and signature', async () => {
    const url = await buildPrivateDownloadUrl(
      {
        cloudName: 'demo-cloud',
        apiKey: 'key_abc',
        apiSecret: 'secret_xyz',
      },
      {
        publicId: buildCouplePhotoPublicId('cpl_1', 'p_42'),
        format: 'jpg',
        nowSeconds: 1700000000,
        ttlSeconds: 300,
      }
    );

    const parsed = new URL(url);
    expect(parsed.origin).toBe('https://api.cloudinary.com');
    expect(parsed.pathname).toBe('/v1_1/demo-cloud/image/download');
    expect(parsed.searchParams.get('public_id')).toBe('brb_couples/cpl_1/p_42');
    expect(parsed.searchParams.get('type')).toBe('authenticated');
    expect(parsed.searchParams.get('expires_at')).toBe('1700000300');
    expect(parsed.searchParams.get('signature')).toMatch(/^[a-f0-9]{64}$/);
  });

  it('parses valid photo routes and blocks traversal attempts', () => {
    expect(parsePhotoRoute('/api/photos/cpl_abc/p_123_ff')).toEqual({
      coupleId: 'cpl_abc',
      photoId: 'p_123_ff',
    });
    expect(parsePhotoRoute('/api/photos/..%2Fadmin/p_123')).toBeNull();
    expect(parsePhotoRoute('/api/photos/cpl_abc/p_123/extra')).toBeNull();
    expect(parsePhotoRoute('/api/photos/upload')).toBeNull();
  });

  it('signs and verifies short-lived HMAC notification photo preview URLs', async () => {
    const secret = 'preview_test_secret_abc';
    const nowSec = 1766700000;
    const signedUrl = await signPhotoPreviewUrl({
      workerOrigin: 'https://kabar-worker.berightbeside.workers.dev',
      secret,
      coupleId: 'cpl_123',
      photoId: 'p_999',
      nowSec,
      ttlSeconds: 3600,
    });

    expect(signedUrl).toBeDefined();
    const parsed = new URL(signedUrl!);
    expect(parsePhotoPreviewRoute(parsed.pathname)).toEqual({
      coupleId: 'cpl_123',
      photoId: 'p_999',
    });

    const exp = parsed.searchParams.get('exp');
    const sig = parsed.searchParams.get('sig');
    expect(exp).toBe(String(nowSec + 3600));
    expect(sig).toMatch(/^[a-f0-9]{64}$/);

    // Valid within TTL
    expect(
      await verifyPhotoPreviewSignature({
        secret,
        coupleId: 'cpl_123',
        photoId: 'p_999',
        expParam: exp,
        sigParam: sig,
        nowSec: nowSec + 1800,
      })
    ).toBe('ok');

    // Rejected if photoId or coupleId is tampered
    expect(
      await verifyPhotoPreviewSignature({
        secret,
        coupleId: 'cpl_123',
        photoId: 'p_other',
        expParam: exp,
        sigParam: sig,
        nowSec: nowSec + 100,
      })
    ).toBe('invalid');

    // Rejected as expired after 1 hour
    expect(
      await verifyPhotoPreviewSignature({
        secret,
        coupleId: 'cpl_123',
        photoId: 'p_999',
        expParam: exp,
        sigParam: sig,
        nowSec: nowSec + 3601,
      })
    ).toBe('expired');
  });
});
