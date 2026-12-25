import { describe, expect, it } from 'vitest';
import { isUnregisteredFcmResponse } from '../src/fcm';
import {
  buildPhotoUploadCommitBody,
  computeCoupleNextNudgeDueAtIso,
  extractFcmTokenEntries,
  extractFcmTokens,
  extractMemberUids,
  FirestorePreconditionError,
  formatFirestoreFieldPath,
  isValidDocId,
  normalizeFeedbackCategory,
  parseBagiBagiWebhookPayload,
  parseClockParts,
  parseCoupleDocument,
  parseUserNudgeProfile,
  pickEarliestNextNudgeDueAtIso,
  type FirestoreDocument,
} from '../src/firestore_rest';
import { checkRateLimit, resetInMemoryRateLimitsForTests } from '../src/rate_limit';

describe('Document ID path-traversal validation', () => {
  it('accepts safe Firestore IDs and rejects traversal payloads', () => {
    expect(isValidDocId('cpl_abc123-XYZ')).toBe(true);
    expect(isValidDocId('../users/attacker')).toBe(false);
    expect(isValidDocId('foo/bar')).toBe(false);
    expect(isValidDocId('')).toBe(false);
    expect(isValidDocId(undefined)).toBe(false);
  });
});

describe('Firestore REST parsers', () => {
  it('extracts memberUids cleanly', () => {
    const doc: FirestoreDocument = {
      fields: {
        memberUids: {
          arrayValue: {
            values: [{ stringValue: 'uid-a' }, { stringValue: 'uid-b' }],
          },
        },
      },
    };
    expect(extractMemberUids(doc)).toEqual(['uid-a', 'uid-b']);
  });

  it('extracts nested and direct FCM tokens without duplicates', () => {
    const doc: FirestoreDocument = {
      fields: {
        fcmTokens: {
          mapValue: {
            fields: {
              ios_pwa: {
                mapValue: {
                  fields: {
                    token: { stringValue: 'token-ios-1' },
                    platform: { stringValue: 'ios_pwa' },
                  },
                },
              },
              android: {
                mapValue: {
                  fields: {
                    token: { stringValue: 'token-android-2' },
                  },
                },
              },
              dup: {
                stringValue: 'token-ios-1',
              },
            },
          },
        },
      },
    };

    expect(extractFcmTokens(doc)).toEqual(['token-ios-1', 'token-android-2']);
  });

  it('parses user quiet hours and nudge settings with safe defaults', () => {
    expect(parseClockParts('22:45', 23, 0)).toEqual({ hour: 22, minute: 45 });
    expect(parseClockParts('invalid', 23, 0)).toEqual({ hour: 23, minute: 0 });

    const profile = parseUserNudgeProfile('uid-a', {
      fields: {
        quietHours: {
          mapValue: {
            fields: {
              enabled: { booleanValue: true },
              start: { stringValue: '22:30' },
              end: { stringValue: '07:00' },
            },
          },
        },
        nudgeSettings: {
          mapValue: {
            fields: {
              idleNudgeEnabled: { booleanValue: true },
              idleNudgeHours: { integerValue: '3' },
              pausedUntil: { timestampValue: '2026-12-14T12:00:00Z' },
            },
          },
        },
      },
    });

    expect(profile.quietHours.startHour).toBe(22);
    expect(profile.quietHours.startMinute).toBe(30);
    expect(profile.quietHours.endHour).toBe(7);
    expect(profile.idleNudgeHours).toBe(3);
    expect(profile.pausedUntilMs).toBe(Date.parse('2026-12-14T12:00:00Z'));
  });

  it('parses couple document members for Cron evaluation', () => {
    const parsed = parseCoupleDocument({
      name: 'projects/berightbeside/databases/(default)/documents/couples/cpl_123',
      fields: {
        memberUids: {
          arrayValue: {
            values: [{ stringValue: 'u1' }, { stringValue: 'u2' }],
          },
        },
        members: {
          mapValue: {
            fields: {
              u1: {
                mapValue: {
                  fields: {
                    displayName: { stringValue: 'Dito' },
                    mode: { stringValue: 'heads_up' },
                    statusLabel: { stringValue: 'Fokus ngoding' },
                    etaAt: { timestampValue: '2026-12-14T10:00:00Z' },
                    lastCheckInAt: { timestampValue: '2026-12-14T08:00:00Z' },
                    nudgeLevel: { integerValue: '1' },
                    nudgePrefs: {
                      mapValue: {
                        fields: {
                          idleNudgeEnabled: { booleanValue: true },
                          idleNudgeHours: { integerValue: '4' },
                          intensity: { stringValue: 'gentle' },
                          hasPushTokens: { booleanValue: false },
                        },
                      },
                    },
                  },
                },
              },
            },
          },
        },
      },
    });

    expect(parsed.coupleId).toBe('cpl_123');
    expect(parsed.members.u1.mode).toBe('heads_up');
    expect(parsed.members.u1.nudgeLevel).toBe(1);
    expect(parsed.members.u1.etaMs).toBe(Date.parse('2026-12-14T10:00:00Z'));
    expect(parsed.members.u1.nudgePrefs?.hasPushTokens).toBe(false);
    expect(parsed.members.u1.nudgePrefs?.intensity).toBe('gentle');
    expect(new FirestorePreconditionError('conflict')).toBeInstanceOf(Error);
  });

  it('caps FCM token entries at 5 devices and detects UNREGISTERED FCM errors', () => {
    const doc: FirestoreDocument = {
      fields: {
        fcmTokens: {
          mapValue: {
            fields: {
              d1: { stringValue: 't1' },
              d2: { stringValue: 't2' },
              d3: { stringValue: 't3' },
              d4: { stringValue: 't4' },
              d5: { stringValue: 't5' },
              d6: { stringValue: 't6' },
            },
          },
        },
      },
    };
    const entries = extractFcmTokenEntries(doc);
    expect(entries.length).toBe(5);
    expect(entries[0]).toEqual({ deviceKey: 'd1', token: 't1' });

    expect(isUnregisteredFcmResponse(404, '{"error":{"status":"NOT_FOUND"}}')).toBe(true);
    expect(isUnregisteredFcmResponse(400, 'UNREGISTERED token')).toBe(true);
    expect(isUnregisteredFcmResponse(500, 'INTERNAL')).toBe(false);
  });

  it('parses BagiBagi webhook payloads safely and normalizes feedback categories', () => {
    const nested = parseBagiBagiWebhookPayload({
      event: 'donation',
      data: {
        transaction_id: 'BB-2026-001',
        donor_name: '<b>Raka</b>',
        amount: 25000,
        message: 'Biar servernya awet!',
        created_at: '2026-12-14T10:00:00Z',
      },
    });
    expect(nested?.transactionId).toBe('BB-2026-001');
    expect(nested?.name).toBe('bRaka/b');
    expect(nested?.amount).toBe(25000);
    expect(nested?.message).toBe('Biar servernya awet!');

    const flat = parseBagiBagiWebhookPayload({
      name: 'Nadia',
      nominal: '15000',
      note: 'Mantap brb!',
    });
    expect(flat?.name).toBe('Nadia');
    expect(flat?.amount).toBe(15000);
    expect(flat?.message).toBe('Mantap brb!');

    expect(normalizeFeedbackCategory('IDE')).toBe('ide');
    expect(normalizeFeedbackCategory('bug')).toBe('bug');
    expect(normalizeFeedbackCategory('random')).toBe('lainnya');
  });

  it('builds a single atomic Firestore :commit payload for photo uploads', () => {
    const body = buildPhotoUploadCommitBody('berightbeside', {
      coupleId: 'cpl_1',
      photoId: 'p_123',
      eventId: 'ev_123',
      senderUid: 'u1',
      senderName: 'Ditto',
      caption: 'Lagi ngopi',
      format: 'jpg',
      byteSize: 42000,
      dateKey: '2026-12-25',
      nowIso: '2026-12-25T03:00:00.000Z',
      expiresAtIso: '2027-01-01T03:00:00.000Z',
      nextNudgeDueAtIso: '2026-12-25T05:00:00.000Z',
    });

    expect(body.writes).toHaveLength(3);
    const serialized = JSON.stringify(body.writes);
    expect(serialized).toContain('couples/cpl_1/photos/p_123');
    expect(serialized).toContain('couples/cpl_1/events/ev_123');
    expect(serialized).toContain('nextNudgeDueAt');
  });

  it('quotes digit-prefixed UIDs and hyphenated device keys in Firestore fieldPaths', () => {
    expect(formatFirestoreFieldPath('latestPhoto')).toBe('latestPhoto');
    expect(formatFirestoreFieldPath('members.abc123.lastCheckInAt')).toBe(
      'members.abc123.lastCheckInAt'
    );
    expect(
      formatFirestoreFieldPath('members.56KeQbMpRacCEmCtBZINYDPa4T12.lastCheckInAt')
    ).toBe('members.`56KeQbMpRacCEmCtBZINYDPa4T12`.lastCheckInAt');
    expect(formatFirestoreFieldPath('fcmTokens.android-dev1')).toBe(
      'fcmTokens.`android-dev1`'
    );

    const digitUidBody = buildPhotoUploadCommitBody('berightbeside', {
      coupleId: 'cpl_1',
      photoId: 'p_999',
      eventId: 'ev_999',
      senderUid: '56KeQbMpRacCEmCtBZINYDPa4T12',
      senderName: 'Bella',
      caption: '',
      format: 'jpg',
      byteSize: 32000,
      dateKey: '2026-12-25',
      nowIso: '2026-12-25T16:46:00.000Z',
      expiresAtIso: '2027-01-01T16:46:00.000Z',
      nextNudgeDueAtIso: '2026-12-25T18:46:00.000Z',
    });
    const coupleWrite = digitUidBody.writes[1] as {
      updateMask: { fieldPaths: string[] };
    };
    expect(coupleWrite.updateMask.fieldPaths).toContain(
      'members.`56KeQbMpRacCEmCtBZINYDPa4T12`.lastCheckInAt'
    );
    expect(coupleWrite.updateMask.fieldPaths).toContain(
      'members.`56KeQbMpRacCEmCtBZINYDPa4T12`.nudgeLevel'
    );
  });

  it('computes earliest nextNudgeDueAt for indexed Cron queries', () => {
    const nowMs = Date.parse('2026-12-25T10:00:00.000Z');
    const couple = parseCoupleDocument({
      name: 'projects/berightbeside/databases/(default)/documents/couples/cpl_due',
      fields: {
        memberUids: {
          arrayValue: {
            values: [{ stringValue: 'u1' }, { stringValue: 'u2' }],
          },
        },
        members: {
          mapValue: {
            fields: {
              u1: {
                mapValue: {
                  fields: {
                    mode: { stringValue: 'heads_up' },
                    etaAt: { timestampValue: '2026-12-25T11:00:00.000Z' },
                    lastCheckInAt: { timestampValue: '2026-12-25T09:30:00.000Z' },
                    nudgeLevel: { integerValue: '0' },
                  },
                },
              },
              u2: {
                mapValue: {
                  fields: {
                    mode: { stringValue: 'idle' },
                    lastCheckInAt: { timestampValue: '2026-12-25T09:00:00.000Z' },
                    nudgeLevel: { integerValue: '0' },
                    nudgePrefs: {
                      mapValue: {
                        fields: {
                          idleNudgeEnabled: { booleanValue: true },
                          idleNudgeHours: { integerValue: '4' },
                        },
                      },
                    },
                  },
                },
              },
            },
          },
        },
      },
    });

    // u1 heads_up ETA 11:00 + 5m = 11:05 is earlier than u2 idle 09:00 + 4h = 13:00
    expect(computeCoupleNextNudgeDueAtIso(couple, nowMs)).toBe(
      '2026-12-25T11:05:00.000Z'
    );

    // Preserves partner's earlier due time instead of overwriting with a later candidate
    const partnerDueMs = Date.parse('2026-12-25T11:05:00.000Z');
    const laterCandidateMs = Date.parse('2026-12-25T12:30:00.000Z');
    expect(pickEarliestNextNudgeDueAtIso(partnerDueMs, laterCandidateMs)).toBe(
      '2026-12-25T11:05:00.000Z'
    );
    expect(pickEarliestNextNudgeDueAtIso(null, laterCandidateMs)).toBe(
      '2026-12-25T12:30:00.000Z'
    );
  });

  it('enforces fixed-window edge rate limiting cleanly', async () => {
    resetInMemoryRateLimitsForTests();
    const t0 = 1_700_000_000_000;
    const r1 = await checkRateLimit({ bucket: 'pair_join', key: 'u1', limit: 2, windowSeconds: 60, nowMs: t0 });
    const r2 = await checkRateLimit({ bucket: 'pair_join', key: 'u1', limit: 2, windowSeconds: 60, nowMs: t0 + 1000 });
    const r3 = await checkRateLimit({ bucket: 'pair_join', key: 'u1', limit: 2, windowSeconds: 60, nowMs: t0 + 2000 });
    const rNextWindow = await checkRateLimit({ bucket: 'pair_join', key: 'u1', limit: 2, windowSeconds: 60, nowMs: t0 + 65_000 });

    expect(r1.allowed).toBe(true);
    expect(r2.allowed).toBe(true);
    expect(r3.allowed).toBe(false);
    expect(r3.retryAfterSeconds).toBeGreaterThan(0);
    expect(rNextWindow.allowed).toBe(true);
  });
});
