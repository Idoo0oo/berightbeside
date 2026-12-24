import { describe, expect, it } from 'vitest';
import { evaluateMemberNudge, isWithinQuietHours } from '../src/nudge_policy';
import type { MemberNudgeSnapshot, QuietHoursConfig } from '../src/types';

const DEFAULT_QUIET: QuietHoursConfig = {
  enabled: true,
  startHour: 23,
  startMinute: 0,
  endHour: 7,
  endMinute: 30,
  timezoneOffsetHours: 7, // Asia/Jakarta (WIB)
};

function makeSnapshot(overrides: Partial<MemberNudgeSnapshot>): MemberNudgeSnapshot {
  // 2026-12-13 15:00:00 WIB (08:00:00 UTC)
  const baseNow = Date.UTC(2026, 11, 13, 8, 0, 0);
  return {
    nowMs: baseNow,
    mode: 'idle',
    etaMs: null,
    lastCheckInMs: baseNow - 60 * 60 * 1000,
    currentNudgeLevel: 0,
    lastNudgeMs: null,
    pausedUntilMs: null,
    idleNudgeEnabled: true,
    idleNudgeHours: 4,
    quietHours: DEFAULT_QUIET,
    ...overrides,
  };
}

describe('Quiet Hours (WIB overnight)', () => {
  it('blocks nudges at 23:30 WIB and 06:45 WIB', () => {
    const lateNightUtc = Date.UTC(2026, 11, 13, 16, 30, 0); // 23:30 WIB
    const earlyMorningUtc = Date.UTC(2026, 11, 13, 23, 45, 0); // 06:45 WIB
    const afternoonUtc = Date.UTC(2026, 11, 13, 8, 0, 0); // 15:00 WIB

    expect(isWithinQuietHours(lateNightUtc, DEFAULT_QUIET)).toBe(true);
    expect(isWithinQuietHours(earlyMorningUtc, DEFAULT_QUIET)).toBe(true);
    expect(isWithinQuietHours(afternoonUtc, DEFAULT_QUIET)).toBe(false);
  });
});

describe('Dual-Trigger Nudge Policy', () => {
  it('steps Heads-up ETA overdue strictly 0 -> 1 -> 2 -> 3 with spacing and never skips levels', () => {
    const baseNow = Date.UTC(2026, 11, 13, 8, 0, 0);

    // Even if ETA is 90m overdue, level 0 MUST step to level 1 (never jump to 3)
    const firstStep = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 90 * 60 * 1000,
        currentNudgeLevel: 0,
      })
    );
    expect(firstStep.shouldNotify).toBe(true);
    expect(firstStep.nextLevel).toBe(1);
    expect(firstStep.reason).toBe('eta');

    // Too soon after L1 (only 10m ago) -> waits for spacing
    const tooSoonForL2 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 40 * 60 * 1000,
        currentNudgeLevel: 1,
        lastNudgeMs: baseNow - 10 * 60 * 1000,
      })
    );
    expect(tooSoonForL2.shouldNotify).toBe(false);

    // After spacing >= 20m -> L2
    const level2 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 40 * 60 * 1000,
        currentNudgeLevel: 1,
        lastNudgeMs: baseNow - 22 * 60 * 1000,
      })
    );
    expect(level2.shouldNotify).toBe(true);
    expect(level2.nextLevel).toBe(2);

    // After spacing >= 25m and >= 60m overdue -> L3
    const level3 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 65 * 60 * 1000,
        currentNudgeLevel: 2,
        lastNudgeMs: baseNow - 26 * 60 * 1000,
      })
    );
    expect(level3.shouldNotify).toBe(true);
    expect(level3.nextLevel).toBe(3);

    // Hard stop after L3
    const afterLevel3 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 180 * 60 * 1000,
        currentNudgeLevel: 3,
      })
    );
    expect(afterLevel3.shouldNotify).toBe(false);
  });

  it('prevents 07:35 WIB wake-up spike after overnight quiet hours', () => {
    // 07:35 WIB = 00:35 UTC; last check-in was 22:00 WIB previous night (9.5h ago)
    const morning0735Utc = Date.UTC(2026, 11, 14, 0, 35, 0);
    const wakeUpDecision = evaluateMemberNudge(
      makeSnapshot({
        nowMs: morning0735Utc,
        mode: 'idle',
        lastCheckInMs: morning0735Utc - 9.5 * 60 * 60 * 1000,
        currentNudgeLevel: 0,
      })
    );
    expect(wakeUpDecision.shouldNotify).toBe(false);

    // After 90m peaceful morning grace (09:05 WIB = 02:05 UTC), starts gently at Level 1
    const morning0905Utc = Date.UTC(2026, 11, 14, 2, 5, 0);
    const afterGrace = evaluateMemberNudge(
      makeSnapshot({
        nowMs: morning0905Utc,
        mode: 'idle',
        lastCheckInMs: morning0905Utc - 11 * 60 * 60 * 1000,
        currentNudgeLevel: 0,
      })
    );
    expect(afterGrace.shouldNotify).toBe(true);
    expect(afterGrace.nextLevel).toBe(1);
    expect(afterGrace.reason).toBe('idle');
  });

  it('never nudges when user paused nudges or during quiet hours', () => {
    const baseNow = Date.UTC(2026, 11, 13, 8, 0, 0);
    const paused = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 90 * 60 * 1000,
        pausedUntilMs: baseNow + 30 * 60 * 1000,
      })
    );
    expect(paused.shouldNotify).toBe(false);

    const lateNight = Date.UTC(2026, 11, 13, 17, 0, 0); // 00:00 WIB
    const quiet = evaluateMemberNudge(
      makeSnapshot({
        nowMs: lateNight,
        mode: 'heads_up',
        etaMs: lateNight - 90 * 60 * 1000,
      })
    );
    expect(quiet.shouldNotify).toBe(false);
  });

  it('respects gentle/firm intensity and non-WIB dynamic timezone offsets (WITA UTC+8)', () => {
    const baseNow = Date.UTC(2026, 11, 13, 8, 0, 0);

    // Gentle stops permanently after Level 1
    const gentleAfterL1 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 90 * 60 * 1000,
        currentNudgeLevel: 1,
        lastNudgeMs: baseNow - 40 * 60 * 1000,
        intensity: 'gentle',
      })
    );
    expect(gentleAfterL1.shouldNotify).toBe(false);

    // Firm triggers L1 earlier (+5m overdue)
    const firmL1 = evaluateMemberNudge(
      makeSnapshot({
        nowMs: baseNow,
        mode: 'heads_up',
        etaMs: baseNow - 6 * 60 * 1000,
        currentNudgeLevel: 0,
        intensity: 'firm',
      })
    );
    expect(firmL1.shouldNotify).toBe(true);
    expect(firmL1.nextLevel).toBe(1);

    // WITA (UTC+8 = +480m): 15:30 UTC = 23:30 WITA -> inside quiet hours!
    const witaQuiet: QuietHoursConfig = {
      enabled: true,
      startHour: 23,
      startMinute: 0,
      endHour: 7,
      endMinute: 30,
      timezoneOffsetMinutes: 480,
    };
    expect(isWithinQuietHours(Date.UTC(2026, 11, 13, 15, 30, 0), witaQuiet)).toBe(true);
    expect(isWithinQuietHours(Date.UTC(2026, 11, 13, 14, 30, 0), witaQuiet)).toBe(false);
  });

  it('keeps reminder nudge copy calm: no emojis and <= 5 words per title', () => {
    const baseNow = Date.UTC(2026, 11, 13, 8, 0, 0);
    const emojiRe = /\p{Extended_Pictographic}/u;
    const decisions = [
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'heads_up',
          etaMs: baseNow - 15 * 60 * 1000,
          currentNudgeLevel: 0,
        })
      ),
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'heads_up',
          etaMs: baseNow - 40 * 60 * 1000,
          currentNudgeLevel: 1,
          lastNudgeMs: baseNow - 25 * 60 * 1000,
        })
      ),
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'heads_up',
          etaMs: baseNow - 70 * 60 * 1000,
          currentNudgeLevel: 2,
          lastNudgeMs: baseNow - 30 * 60 * 1000,
        })
      ),
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'idle',
          lastCheckInMs: baseNow - 5 * 60 * 60 * 1000,
          currentNudgeLevel: 0,
        })
      ),
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'idle',
          lastCheckInMs: baseNow - 6 * 60 * 60 * 1000,
          currentNudgeLevel: 1,
          lastNudgeMs: baseNow - 45 * 60 * 1000,
        })
      ),
      evaluateMemberNudge(
        makeSnapshot({
          nowMs: baseNow,
          mode: 'idle',
          lastCheckInMs: baseNow - 7 * 60 * 60 * 1000,
          currentNudgeLevel: 2,
          lastNudgeMs: baseNow - 45 * 60 * 1000,
        })
      ),
    ];

    for (const d of decisions) {
      expect(d.shouldNotify).toBe(true);
      expect(d.title).toBeTruthy();
      expect(d.body).toBeTruthy();
      expect(emojiRe.test(d.title!)).toBe(false);
      expect(emojiRe.test(d.body!)).toBe(false);
      expect(d.title!.trim().split(/\s+/).length).toBeLessThanOrEqual(5);
    }
  });
});
