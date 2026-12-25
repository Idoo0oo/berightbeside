import { describe, expect, it } from 'vitest';
import {
  cleanReleaseNotes,
  handleAdminBroadcast,
  handleAdminStats,
  normalizeVersionFromTag,
  parseGitHubReleases,
  resolveAndroidDownloadTarget,
  sanitizeReleaseSummary,
  summarizeGitHubApkDownloads,
} from '../src/release';
import { sanitizeBroadcastDocId } from '../src/firestore_rest';
import { GOOGLE_JWT_BEARER_GRANT_TYPE } from '../src/google_oauth';
import type { Env } from '../src/types';

const baseEnv: Env = {
  FIREBASE_PROJECT_ID: 'berightbeside',
  FIREBASE_CLIENT_EMAIL: 'svc@test.iam.gserviceaccount.com',
  FIREBASE_PRIVATE_KEY: 'unused',
  ADMIN_BROADCAST_SECRET: 'super-secret-release-key',
};

describe('release metadata parser', () => {
  it('normalizes version tags cleanly', () => {
    expect(normalizeVersionFromTag('v1.1.0')).toBe('1.1.0');
    expect(normalizeVersionFromTag('V2.10.3-beta')).toBe('2.10.3');
    expect(normalizeVersionFromTag('1.0.0')).toBe('1.0.0');
  });

  it('filters draft/prerelease and extracts direct APK asset url', () => {
    const parsed = parseGitHubReleases(
      [
        {
          tag_name: 'v1.2.0-rc1',
          draft: false,
          prerelease: true,
          body: 'rc',
          assets: [],
        },
        {
          tag_name: 'v1.1.0',
          name: 'brb! v1.1.0',
          draft: false,
          prerelease: false,
          published_at: '2026-12-25T12:00:00Z',
          html_url: 'https://github.com/Idoo0oo/berightbeside/releases/tag/v1.1.0',
          body: '## Apa yang baru\n- **Kirim foto** jauh lebih cepat\n- Cache lokal di Android',
          assets: [
            {
              name: 'checksums.txt',
              browser_download_url: 'https://github.com/Idoo0oo/berightbeside/releases/download/v1.1.0/checksums.txt',
            },
            {
              name: 'brb-v1.1.0.apk',
              browser_download_url: 'https://github.com/Idoo0oo/berightbeside/releases/download/v1.1.0/brb-v1.1.0.apk',
            },
          ],
        },
      ],
      'Idoo0oo/berightbeside',
      '2026-12-25T13:00:00Z'
    );

    expect(parsed).not.toBeNull();
    expect(parsed?.latestVersion).toBe('1.1.0');
    expect(parsed?.latestTag).toBe('v1.1.0');
    expect(parsed?.apkUrl).toBe(
      'https://github.com/Idoo0oo/berightbeside/releases/download/v1.1.0/brb-v1.1.0.apk'
    );
    expect(parsed?.releases).toHaveLength(1);
    expect(parsed?.releaseNotes).toContain('Kirim foto jauh lebih cepat');
    expect(parsed?.releaseNotes).not.toContain('##');
  });

  it('produces clean one-line summary for push notifications', () => {
    const raw = '## Perubahan\n- **Foto lebih cepat**\n- Hemat kuota Firestore';
    expect(cleanReleaseNotes(raw)).not.toContain('**');
    expect(sanitizeReleaseSummary(raw)).toBe(
      'Perubahan · Foto lebih cepat'
    );
    expect(sanitizeReleaseSummary('')).toContain('Ada versi baru brb!');
  });

  it('uses RFC 7523 grant_type for Google OAuth2 JWT exchange', () => {
    expect(GOOGLE_JWT_BEARER_GRANT_TYPE).toBe(
      'urn:ietf:params:oauth:grant-type:jwt-bearer'
    );
  });

  it('sanitizes broadcast doc id safely', () => {
    expect(sanitizeBroadcastDocId('v1.1.0')).toBe('v1_1_0');
    expect(sanitizeBroadcastDocId('  ')).toBe('release');
  });

  it('resolves direct APK URL or falls back cleanly to GitHub latest release page', () => {
    expect(
      resolveAndroidDownloadTarget(
        {
          latestVersion: '1.1.0',
          latestTag: 'v1.1.0',
          publishedAt: '2026-12-25T12:00:00Z',
          apkUrl:
            'https://github.com/Idoo0oo/berightbeside/releases/download/v1.1.0/brb-v1.1.0.apk',
          releaseUrl:
            'https://github.com/Idoo0oo/berightbeside/releases/tag/v1.1.0',
          releaseNotes: '',
          releases: [],
          fetchedAt: '2026-12-25T13:00:00Z',
        },
        'Idoo0oo/berightbeside'
      )
    ).toBe(
      'https://github.com/Idoo0oo/berightbeside/releases/download/v1.1.0/brb-v1.1.0.apk'
    );

    expect(
      resolveAndroidDownloadTarget(
        {
          latestVersion: '1.1.0',
          latestTag: 'v1.1.0',
          publishedAt: '',
          apkUrl: null,
          releaseUrl: 'https://github.com/Idoo0oo/berightbeside/releases/latest',
          releaseNotes: '',
          releases: [],
          fetchedAt: '2026-12-25T13:00:00Z',
          degraded: true,
        },
        'Idoo0oo/berightbeside'
      )
    ).toBe('https://github.com/Idoo0oo/berightbeside/releases/latest');
  });
});

describe('handleAdminBroadcast guards', () => {
  it('returns 503 when ADMIN_BROADCAST_SECRET is not configured', async () => {
    const req = new Request('https://worker.test/api/admin/broadcast', {
      method: 'POST',
      body: JSON.stringify({ releaseTag: 'v1.1.0' }),
    });
    const resp = await handleAdminBroadcast(
      req,
      { ...baseEnv, ADMIN_BROADCAST_SECRET: undefined },
      {}
    );
    expect(resp.status).toBe(503);
  });

  it('rejects missing or wrong X-Admin-Secret with 401', async () => {
    const req = new Request('https://worker.test/api/admin/broadcast', {
      method: 'POST',
      headers: { 'X-Admin-Secret': 'wrong-secret' },
      body: JSON.stringify({ releaseTag: 'v1.1.0' }),
    });
    const resp = await handleAdminBroadcast(req, baseEnv, {});
    expect(resp.status).toBe(401);
  });

  it('validates releaseTag before touching Firestore', async () => {
    const req = new Request('https://worker.test/api/admin/broadcast', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Admin-Secret': 'super-secret-release-key',
      },
      body: JSON.stringify({ title: 'Halo' }),
    });
    const resp = await handleAdminBroadcast(req, baseEnv, {});
    expect(resp.status).toBe(400);
  });

  it('guards /api/admin/stats and summarizes GitHub APK download counts', async () => {
    const unauthReq = new Request('https://worker.test/api/admin/stats', {
      method: 'GET',
      headers: { 'X-Admin-Secret': 'wrong' },
    });
    expect((await handleAdminStats(unauthReq, baseEnv, {})).status).toBe(401);
    expect(
      (
        await handleAdminStats(
          unauthReq,
          { ...baseEnv, ADMIN_BROADCAST_SECRET: undefined },
          {}
        )
      ).status
    ).toBe(503);

    const summary = summarizeGitHubApkDownloads([
      {
        tag_name: 'v1.1.0',
        draft: false,
        assets: [
          { name: 'brb-v1.1.0.apk', download_count: 14 },
          { name: 'checksums.txt', download_count: 99 },
        ],
      },
      {
        tag_name: 'v1.0.0',
        draft: false,
        assets: [{ name: 'brb-android.apk', download_count: 8 }],
      },
      {
        tag_name: 'v1.2.0-draft',
        draft: true,
        assets: [{ name: 'brb-draft.apk', download_count: 50 }],
      },
    ]);

    expect(summary.totalDownloads).toBe(22);
    expect(summary.byRelease).toEqual([
      { tag: 'v1.1.0', assetName: 'brb-v1.1.0.apk', downloads: 14 },
      { tag: 'v1.0.0', assetName: 'brb-android.apk', downloads: 8 },
    ]);
  });
});
