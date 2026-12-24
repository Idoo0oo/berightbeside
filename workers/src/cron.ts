import { sendFcmNotification } from './fcm';
import {
  getDocument,
  isValidDocId,
  listAllCouples,
  parseUserNudgeProfile,
  patchCoupleMemberHasPushTokens,
  patchCoupleMemberNudge,
  pruneDeviceToken,
  type FcmTokenEntry,
} from './firestore_rest';
import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import { evaluateMemberNudge, maxNudgeLevelForIntensity } from './nudge_policy';
import type { Env } from './types';

const MINUTE_MS = 60 * 1000;
const MIN_IDLE_MS = 2 * 60 * MINUTE_MS;

export interface CronRunSummary {
  couplesChecked: number;
  userReads: number;
  nudgesSent: number;
  tokensPruned: number;
}

export async function runScheduledNudges(
  env: Env,
  nowMs = Date.now()
): Promise<CronRunSummary> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const couples = await listAllCouples(env, accessToken);
  const nowIso = new Date(nowMs).toISOString();

  let couplesChecked = 0;
  let userReads = 0;
  let nudgesSent = 0;
  let tokensPruned = 0;

  for (const couple of couples) {
    if (couple.memberUids.length < 2 || !isValidDocId(couple.coupleId)) continue;
    couplesChecked += 1;

    for (const uid of couple.memberUids) {
      try {
        if (!isValidDocId(uid)) continue;
        const member = couple.members[uid];
        if (!member || member.lastCheckInMs === null) continue;

        // Cheap in-memory early-skip before touching users/{uid} (cuts ~80-90% Spark reads)
        const preMaxLevel = maxNudgeLevelForIntensity(member.nudgePrefs?.intensity);
        if (member.nudgeLevel >= preMaxLevel) continue;
        if (member.nudgePrefs?.hasPushTokens === false) continue;

        let decision;
        if (member.nudgePrefs) {
          // Evaluate completely from denormalized couple doc first — 0 users/{uid} reads if no-op!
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
          // Legacy couple doc without denormalized prefs: cheap timing guard before reading users/{uid}
          if (member.mode === 'heads_up' && member.etaMs !== null) {
            if (nowMs < member.etaMs + 5 * MINUTE_MS) continue;
          } else if (nowMs - member.lastCheckInMs < MIN_IDLE_MS) {
            continue;
          }
        }

        // Only read users/{uid} when a nudge is genuinely due (or legacy couple needs prefs)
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
          continue;
        }

        // Re-evaluate against authoritative user profile (covers legacy docs & latest quiet/pause)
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

        // Auto-prune any dead/unregistered FCM tokens to avoid infinite 5-minute retry loops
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

        nudgesSent += 1;
      } catch (err) {
        console.error(`Cron nudge member error uid=${uid}:`, err);
      }
    }
  }

  return { couplesChecked, userReads, nudgesSent, tokensPruned };
}
