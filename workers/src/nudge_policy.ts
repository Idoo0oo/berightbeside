import type {
  MemberNudgeSnapshot,
  NudgeDecision,
  NudgeIntensity,
  QuietHoursConfig,
} from './types';

const MINUTE_MS = 60 * 1000;
const HOUR_MS = 60 * MINUTE_MS;

export function resolveTimezoneOffsetMinutes(qh: QuietHoursConfig): number {
  if (
    typeof qh.timezoneOffsetMinutes === 'number' &&
    Number.isFinite(qh.timezoneOffsetMinutes)
  ) {
    return Math.max(-720, Math.min(840, Math.round(qh.timezoneOffsetMinutes)));
  }
  if (
    typeof qh.timezoneOffsetHours === 'number' &&
    Number.isFinite(qh.timezoneOffsetHours)
  ) {
    return Math.round(qh.timezoneOffsetHours * 60);
  }
  return 420; // Default Asia/Jakarta (WIB, UTC+7)
}

export function maxNudgeLevelForIntensity(intensity?: NudgeIntensity): 1 | 3 {
  return intensity === 'gentle' ? 1 : 3;
}

export function isWithinQuietHours(nowMs: number, qh: QuietHoursConfig): boolean {
  if (!qh.enabled) return false;

  const offsetMin = resolveTimezoneOffsetMinutes(qh);
  const localDate = new Date(nowMs + offsetMin * MINUTE_MS);
  const currentMinutes = localDate.getUTCHours() * 60 + localDate.getUTCMinutes();
  const startMinutes = qh.startHour * 60 + qh.startMinute;
  const endMinutes = qh.endHour * 60 + qh.endMinute;

  if (startMinutes === endMinutes) return false;
  if (startMinutes > endMinutes) {
    return currentMinutes >= startMinutes || currentMinutes < endMinutes;
  }
  return currentMinutes >= startMinutes && currentMinutes < endMinutes;
}

/**
 * Returns how many minutes have elapsed since quiet hours ended today (local time).
 * Returns null if quiet hours are disabled or currently active.
 */
function minutesSinceQuietHoursEnded(nowMs: number, qh: QuietHoursConfig): number | null {
  if (!qh.enabled || isWithinQuietHours(nowMs, qh)) return null;
  const offsetMin = resolveTimezoneOffsetMinutes(qh);
  const localDate = new Date(nowMs + offsetMin * MINUTE_MS);
  const currentMinutes = localDate.getUTCHours() * 60 + localDate.getUTCMinutes();
  const endMinutes = qh.endHour * 60 + qh.endMinute;
  const diff = currentMinutes - endMinutes;
  return diff >= 0 ? diff : diff + 24 * 60;
}

function hasMinSpacing(
  nowMs: number,
  lastNudgeMs: number | null,
  minSpacingMinutes: number
): boolean {
  if (lastNudgeMs === null) return true;
  return nowMs - lastNudgeMs >= minSpacingMinutes * MINUTE_MS;
}

export function evaluateMemberNudge(snapshot: MemberNudgeSnapshot): NudgeDecision {
  const noOp: NudgeDecision = {
    shouldNotify: false,
    nextLevel: snapshot.currentNudgeLevel,
    reason: null,
  };

  const intensity: NudgeIntensity = snapshot.intensity ?? 'normal';
  const maxLevel = maxNudgeLevelForIntensity(intensity);

  if (snapshot.pausedUntilMs !== null && snapshot.nowMs < snapshot.pausedUntilMs) {
    return noOp;
  }
  if (isWithinQuietHours(snapshot.nowMs, snapshot.quietHours)) {
    return noOp;
  }
  if (snapshot.currentNudgeLevel >= maxLevel) {
    return noOp;
  }

  const etaL1Min = intensity === 'firm' ? 5 : 10;
  const etaL2Min = intensity === 'firm' ? 20 : 30;
  const etaL3Min = intensity === 'firm' ? 40 : 60;
  const etaSpace12 = intensity === 'firm' ? 15 : 20;
  const etaSpace23 = intensity === 'firm' ? 20 : 25;

  // Trigger A: Heads-up ETA expired — step strictly one level at a time
  if (snapshot.mode === 'heads_up' && snapshot.etaMs !== null) {
    const overdueMs = snapshot.nowMs - snapshot.etaMs;

    if (snapshot.currentNudgeLevel === 0 && overdueMs >= etaL1Min * MINUTE_MS) {
      return {
        shouldNotify: true,
        nextLevel: 1,
        reason: 'eta',
        title: 'Udah lewat jamnya nih',
        body: 'Masih sibuk? Ketuk buat perpanjang bentar atau kirim 1 kabar cepat.',
      };
    }
    if (
      maxLevel >= 2 &&
      snapshot.currentNudgeLevel === 1 &&
      overdueMs >= etaL2Min * MINUTE_MS &&
      hasMinSpacing(snapshot.nowMs, snapshot.lastNudgeMs, etaSpace12)
    ) {
      return {
        shouldNotify: true,
        nextLevel: 2,
        reason: 'eta',
        title: 'Masih sibuk ya?',
        body: 'Biar pasanganmu nggak nebak-nebak, kirim 1 kabar cepat atau perpanjang waktumu.',
      };
    }
    if (
      maxLevel >= 3 &&
      snapshot.currentNudgeLevel === 2 &&
      overdueMs >= etaL3Min * MINUTE_MS &&
      hasMinSpacing(snapshot.nowMs, snapshot.lastNudgeMs, etaSpace23)
    ) {
      return {
        shouldNotify: true,
        nextLevel: 3,
        reason: 'eta',
        title: 'Kabar singkat kalau sempat',
        body: 'Satu ketuk udah cukup. Habis ini nggak ada pengingat lagi sampai kamu aktif.',
      };
    }
    return noOp;
  }

  // Trigger B: Idle too long — avoid immediate wake-up blast & step 1 level at a time
  if (snapshot.idleNudgeEnabled && snapshot.idleNudgeHours > 0) {
    const minsAwake = minutesSinceQuietHoursEnded(snapshot.nowMs, snapshot.quietHours);
    const morningGraceMin = intensity === 'firm' ? 60 : 90;
    if (minsAwake !== null && minsAwake < morningGraceMin) {
      return noOp;
    }

    const idleThresholdMs = snapshot.idleNudgeHours * HOUR_MS;
    const silentMs = snapshot.nowMs - snapshot.lastCheckInMs;
    const idleStep2Min = intensity === 'firm' ? 30 : 45;
    const idleStep3Min = intensity === 'firm' ? 60 : 90;
    const idleSpaceMin = intensity === 'firm' ? 25 : 40;

    if (snapshot.currentNudgeLevel === 0 && silentMs >= idleThresholdMs) {
      return {
        shouldNotify: true,
        nextLevel: 1,
        reason: 'idle',
        title: 'Lama belum ada kabar',
        body: 'Kalau lagi sibuk, kirim 1 kabar cepat atau atur jam sibukmu ya.',
      };
    }
    if (
      maxLevel >= 2 &&
      snapshot.currentNudgeLevel === 1 &&
      silentMs >= idleThresholdMs + idleStep2Min * MINUTE_MS &&
      hasMinSpacing(snapshot.nowMs, snapshot.lastNudgeMs, idleSpaceMin)
    ) {
      return {
        shouldNotify: true,
        nextLevel: 2,
        reason: 'idle',
        title: 'Biar dia nggak nebak-nebak',
        body: 'Kalau lagi sempat, kirim 1 kabar cepat ya.',
      };
    }
    if (
      maxLevel >= 3 &&
      snapshot.currentNudgeLevel === 2 &&
      silentMs >= idleThresholdMs + idleStep3Min * MINUTE_MS &&
      hasMinSpacing(snapshot.nowMs, snapshot.lastNudgeMs, idleSpaceMin)
    ) {
      return {
        shouldNotify: true,
        nextLevel: 3,
        reason: 'idle',
        title: 'Kabar singkat kalau sempat',
        body: 'Satu ketuk udah cukup. Habis ini nggak ada pengingat lagi.',
      };
    }
  }

  return noOp;
}
