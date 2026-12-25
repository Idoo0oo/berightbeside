import { sendFcmNotification } from './fcm';
import {
  computeCoupleNextNudgeDueAtIso,
  getDocument,
  isValidDocId,
  listAllCouples,
  parseUserNudgeProfile,
  patchCoupleMemberHasPushTokens,
  patchCoupleMemberNudge,
  patchCoupleNextNudgeDueAt,
  pruneDeviceToken,
  queryCouplesDueForNudge,
  type FcmTokenEntry,
  type ParsedCoupleDoc,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import { evaluateMemberNudge, maxNudgeLevelForIntensity } from './nudge_policy';
import type { Env } from './types';

const MINUTE_MS = 60 * 1000;
const MIN_IDLE_MS = 2 * 60 * MINUTE_MS;
const MAX_DUE_COUPLES_PER_RUN = 18;

export interface CronRunSummary {
  couplesChecked: number;
  userReads: number;
  nudgesSent: number;
  tokensPruned: number;
  legacyBackfilled: number;
}

export async function runScheduledNudges(
  env: Env,
  nowMs = Date.now()
): Promise<CronRunSummary> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const nowIso = new Date(nowMs).toISOString();

  // Indexed query: ONLY reads couples whose nextNudgeDueAt <= now (0 reads for sleeping/idle couples!)
  const dueCouples = await queryCouplesDueForNudge(
    env,
    accessToken,
    nowIso,
    MAX_DUE_COUPLES_PER_RUN
  );

  // Hourly lightweight backfill (1 small page) so pre-migration couple docs without
  // `nextNudgeDueAt` automatically pick up the index without full-scanning every 5 min.
  let legacyBackfilled = 0;
  const seenIds = new Set(dueCouples.map((c) => c.coupleId));
  const candidates: ParsedCoupleDoc[] = [...dueCouples];
  const isHourlyBackfillWindow = new Date(nowMs).getUTCMinutes() < 5;

  if (isHourlyBackfillWindow && candidates.length < MAX_DUE_COUPLES_PER_RUN) {
    const sample = await listAllCouples(env, accessToken, 1, 20).catch(() => []);
    for (const c of sample) {
      if (candidates.length >= MAX_DUE_COUPLES_PER_RUN) break;
      if (c.nextNudgeDueAtMs !== null || seenIds.has(c.coupleId)) continue;
      seenIds.add(c.coupleId);
      candidates.push(c);
      legacyBackfilled += 1;
    }
  }

  let couplesChecked = 0;
  let userReads = 0;
  let nudgesSent = 0;
  let tokensPruned = 0;

  for (const couple of candidates) {
    if (couple.memberUids.length < 2 || !isValidDocId(couple.coupleId)) {
      if (couple.nextNudgeDueAtMs !== null && isValidDocId(couple.coupleId)) {
        await patchCoupleNextNudgeDueAt(env, accessToken, couple.coupleId, null).catch(
          () => {}
        );
      }
      continue;
    }
    couplesChecked += 1;

    for (const uid of couple.memberUids) {
      try {
        if (!isValidDocId(uid)) continue;
        const member = couple.members[uid];
        if (!member || member.lastCheckInMs === null) continue;

        const preMaxLevel = maxNudgeLevelForIntensity(member.nudgePrefs?.intensity);
        if (member.nudgeLevel >= preMaxLevel) continue;
        if (member.nudgePrefs?.hasPushTokens === false) continue;

        let decision;
        if (member.nudgePrefs) {
          decision = evaluateMemberNudge({
            nowMs,
            mode: member.mode,
            etaMs: member.etaMs,
            lastCheckInMs: member.lastCheckInMs,
            currentNudgeLevel: member.nudgeLevel,
            lastNudgeMs: member.lastNudgeMs,
            pausedUntilMs: member.nudgePrefs.pausedUntilMs,
            idleNudgeEnabled: member.nudgePrefs.idleNudgeEnabled,
            idleNudgeHours: member.nudgePrefs.idleNudgeHours,
            intensity: member.nudgePrefs.intensity,
            quietHours: member.nudgePrefs.quietHours,
          });
          if (!decision.shouldNotify) continue;
        } else {
          if (member.mode === 'heads_up' && member.etaMs !== null) {
            if (nowMs < member.etaMs + 5 * MINUTE_MS) continue;
          } else if (nowMs - member.lastCheckInMs < MIN_IDLE_MS) {
            continue;
          }
        }

        userReads += 1;
        const userDoc = await getDocument(env, accessToken, 'users', uid);
        const profile = parseUserNudgeProfile(uid, userDoc);

        if (profile.tokenEntries.length === 0) {
          await patchCoupleMemberHasPushTokens(
            env,
            accessToken,
            couple.coupleId,
            uid,
            false
          ).catch(() => {});
          if (member.nudgePrefs) {
            member.nudgePrefs.hasPushTokens = false;
          }
          continue;
        }

        decision = evaluateMemberNudge({
          nowMs,
          mode: member.mode,
          etaMs: member.etaMs,
          lastCheckInMs: member.lastCheckInMs,
          currentNudgeLevel: member.nudgeLevel,
          lastNudgeMs: member.lastNudgeMs,
          pausedUntilMs: profile.pausedUntilMs,
          idleNudgeEnabled: profile.idleNudgeEnabled,
          idleNudgeHours: profile.idleNudgeHours,
          intensity: profile.intensity,
          quietHours: profile.quietHours,
        });

        if (
          !decision.shouldNotify ||
          !decision.reason ||
          !decision.title ||
          !decision.body
        ) {
          continue;
        }

        const results = await Promise.all(
          profile.tokenEntries.map(async (entry: FcmTokenEntry) => ({
            entry,
            result: await sendFcmNotification(env, {
              token: entry.token,
              title: decision.title!,
              body: decision.body!,
              action: 'extend',
              tag: `brb-nudge-${decision.reason}-${decision.nextLevel}`,
            }),
          }))
        );

        const deadEntries = results.filter((r) => r.result.isUnregistered);
        if (deadEntries.length > 0) {
          await Promise.all(
            deadEntries.map((d) =>
              pruneDeviceToken(env, accessToken, uid, d.entry.deviceKey).catch(
                () => {}
              )
            )
          );
          tokensPruned += deadEntries.length;
          if (deadEntries.length >= profile.tokenEntries.length) {
            await patchCoupleMemberHasPushTokens(
              env,
              accessToken,
              couple.coupleId,
              uid,
              false
            ).catch(() => {});
            if (member.nudgePrefs) {
              member.nudgePrefs.hasPushTokens = false;
            }
          }
        }

        const anyDelivered = results.some((r) => r.result.ok);
        if (!anyDelivered) {
          console.error(
            `Cron FCM delivery failed for couple=${couple.coupleId} uid=${uid}`
          );
          continue;
        }

        await patchCoupleMemberNudge(env, accessToken, {
          coupleId: couple.coupleId,
          uid,
          nextLevel: decision.nextLevel,
          reason: decision.reason,
          nowIso,
          petMood: decision.nextLevel >= 2 ? 'lonely' : 'sleepy',
        });

        member.nudgeLevel = decision.nextLevel;
        member.lastNudgeMs = nowMs;
        nudgesSent += 1;
      } catch (err) {
        console.error(`Cron nudge member error uid=${uid}:`, err);
      }
    }

    // Advance nextNudgeDueAt so this couple is skipped (0 reads) until truly due again
    const nextDueIso = computeCoupleNextNudgeDueAtIso(couple, nowMs);
    await patchCoupleNextNudgeDueAt(
      env,
      accessToken,
      couple.coupleId,
      nextDueIso
    ).catch(() => {});
  }

  return { couplesChecked, userReads, nudgesSent, tokensPruned, legacyBackfilled };
}
