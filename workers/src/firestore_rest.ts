import {
  coupleMembersCacheKey,
  edgeCacheDelete,
  edgeCacheGetJson,
  edgeCachePutJson,
} from './edge_cache';
import {
  getGoogleAccessToken,
  GOOGLE_COMBINED_SCOPES,
  IDENTITY_TOOLKIT_SCOPE,
} from './google_oauth';
import { maxNudgeLevelForIntensity } from './nudge_policy';
import type { Env, NudgeIntensity, QuietHoursConfig } from './types';

export class FirestorePreconditionError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'FirestorePreconditionError';
  }
}

export const FIRESTORE_SCOPE = 'https://www.googleapis.com/auth/datastore';

const SAFE_DOC_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
const SAFE_INVITE_CODE_RE = /^[A-Z0-9]{6}$/;
const SIMPLE_FIELD_SEGMENT_RE = /^[a-zA-Z_][a-zA-Z_0-9]*$/;
const MAX_FCM_TOKENS_PER_USER = 5;

export function isValidDocId(id: string | undefined): id is string {
  return typeof id === 'string' && SAFE_DOC_ID_RE.test(id);
}

/**
 * Formats a dot-separated Firestore REST `fieldPath` so segments starting with
 * digits (e.g. Firebase UIDs like `56Ke...`) or containing hyphens (e.g. device
 * keys) are wrapped in backticks per Firestore's PropertyPath grammar.
 */
export function formatFirestoreFieldPath(rawPath: string): string {
  return rawPath
    .split('.')
    .map((segment) => {
      if (SIMPLE_FIELD_SEGMENT_RE.test(segment)) {
        return segment;
      }
      const escaped = segment.replace(/\\/g, '\\\\').replace(/`/g, '\\`');
      return `\`${escaped}\``;
    })
    .join('.');
}

export interface FirestoreValue {
  stringValue?: string;
  booleanValue?: boolean;
  integerValue?: string;
  doubleValue?: number;
  timestampValue?: string;
  nullValue?: null;
  arrayValue?: { values?: FirestoreValue[] };
  mapValue?: { fields?: Record<string, FirestoreValue> };
}

export interface FirestoreDocument {
  name?: string;
  fields?: Record<string, FirestoreValue>;
  updateTime?: string;
}

export interface FcmTokenEntry {
  deviceKey: string;
  token: string;
}

export interface DenormalizedNudgePrefs {
  pausedUntilMs: number | null;
  idleNudgeEnabled: boolean;
  idleNudgeHours: number;
  intensity: NudgeIntensity;
  quietHours: QuietHoursConfig;
  hasPushTokens: boolean | null;
}

export interface ParsedMemberState {
  uid: string;
  displayName: string;
  mode: 'idle' | 'heads_up';
  statusLabel: string;
  etaMs: number | null;
  lastCheckInMs: number | null;
  nudgeLevel: 0 | 1 | 2 | 3;
  lastNudgeMs: number | null;
  nudgePrefs: DenormalizedNudgePrefs | null;
}

export interface ParsedCoupleDoc {
  coupleId: string;
  memberUids: string[];
  members: Record<string, ParsedMemberState>;
  nextNudgeDueAtMs: number | null;
}

export interface CachedCoupleMembers {
  memberUids: string[];
  latestPhotoCreatedAtMs: number | null;
  nextNudgeDueAtMs: number | null;
}

export interface ParsedUserNudgeProfile {
  uid: string;
  tokens: string[];
  tokenEntries: FcmTokenEntry[];
  pausedUntilMs: number | null;
  idleNudgeEnabled: boolean;
  idleNudgeHours: number;
  intensity: NudgeIntensity;
  quietHours: QuietHoursConfig;
}

function docBaseUrl(env: Env): string {
  return `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)/documents`;
}

export function extractDocId(docName?: string): string {
  if (!docName) return '';
  const parts = docName.split('/');
  return parts[parts.length - 1] ?? '';
}

export function extractMemberUids(doc: FirestoreDocument): string[] {
  const values = doc.fields?.memberUids?.arrayValue?.values ?? [];
  return values
    .map((v) => v.stringValue?.trim() ?? '')
    .filter((uid) => uid.length > 0);
}

export function extractFcmTokenEntries(doc: FirestoreDocument): FcmTokenEntry[] {
  const mapFields = doc.fields?.fcmTokens?.mapValue?.fields ?? {};
  const seenTokens = new Set<string>();
  const entries: FcmTokenEntry[] = [];

  for (const [deviceKey, entry] of Object.entries(mapFields)) {
    if (!isValidDocId(deviceKey)) continue;
    const direct = entry.stringValue?.trim();
    const nested = entry.mapValue?.fields?.token?.stringValue?.trim();
    const token = direct || nested || '';
    if (!token || seenTokens.has(token)) continue;
    seenTokens.add(token);
    entries.push({ deviceKey, token });
    if (entries.length >= MAX_FCM_TOKENS_PER_USER) break;
  }
  return entries;
}

export function extractFcmTokens(doc: FirestoreDocument): string[] {
  return extractFcmTokenEntries(doc).map((e) => e.token);
}

function parseTimestampMs(val?: FirestoreValue): number | null {
  const raw = val?.timestampValue;
  if (!raw) return null;
  const parsed = Date.parse(raw);
  return Number.isFinite(parsed) ? parsed : null;
}

function parseNumber(val?: FirestoreValue, fallback = 0): number {
  if (val?.integerValue !== undefined) {
    const n = Number(val.integerValue);
    return Number.isFinite(n) ? n : fallback;
  }
  if (val?.doubleValue !== undefined && Number.isFinite(val.doubleValue)) {
    return val.doubleValue;
  }
  return fallback;
}

function parseIntensity(raw?: string): NudgeIntensity {
  if (raw === 'gentle' || raw === 'firm') return raw;
  return 'normal';
}

export function parseClockParts(
  hhmm: string | undefined,
  fallbackHour: number,
  fallbackMinute: number
): { hour: number; minute: number } {
  if (!hhmm) return { hour: fallbackHour, minute: fallbackMinute };
  const match = /^(\d{1,2}):(\d{2})$/.exec(hhmm.trim());
  if (!match) return { hour: fallbackHour, minute: fallbackMinute };
  const hour = Number(match[1]);
  const minute = Number(match[2]);
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return { hour: fallbackHour, minute: fallbackMinute };
  }
  return { hour, minute };
}

function parseQuietHoursFields(
  qhFields: Record<string, FirestoreValue>
): QuietHoursConfig {
  const start = parseClockParts(qhFields.start?.stringValue, 23, 0);
  const end = parseClockParts(qhFields.end?.stringValue, 7, 30);
  const offsetMinutes = parseNumber(qhFields.timezoneOffsetMinutes, 420);
  return {
    enabled: qhFields.enabled?.booleanValue ?? true,
    startHour: start.hour,
    startMinute: start.minute,
    endHour: end.hour,
    endMinute: end.minute,
    timezoneOffsetMinutes: offsetMinutes,
  };
}

export function parseCoupleDocument(doc: FirestoreDocument): ParsedCoupleDoc {
  const coupleId = extractDocId(doc.name);
  const memberUids = extractMemberUids(doc);
  const membersFields = doc.fields?.members?.mapValue?.fields ?? {};
  const members: Record<string, ParsedMemberState> = {};

  for (const [uid, memberVal] of Object.entries(membersFields)) {
    const f = memberVal.mapValue?.fields ?? {};
    const rawLevel = Math.max(0, Math.min(3, Math.round(parseNumber(f.nudgeLevel, 0))));
    const prefFields = f.nudgePrefs?.mapValue?.fields;
    let nudgePrefs: DenormalizedNudgePrefs | null = null;
    if (prefFields) {
      const qhFields = prefFields.quietHours?.mapValue?.fields ?? {};
      nudgePrefs = {
        pausedUntilMs: parseTimestampMs(prefFields.pausedUntil),
        idleNudgeEnabled: prefFields.idleNudgeEnabled?.booleanValue ?? true,
        idleNudgeHours: parseNumber(prefFields.idleNudgeHours, 4),
        intensity: parseIntensity(prefFields.intensity?.stringValue),
        quietHours: parseQuietHoursFields(qhFields),
        hasPushTokens:
          prefFields.hasPushTokens?.booleanValue !== undefined
            ? prefFields.hasPushTokens.booleanValue
            : null,
      };
    }

    members[uid] = {
      uid,
      displayName: f.displayName?.stringValue?.trim() || 'Kamu',
      mode: f.mode?.stringValue === 'heads_up' ? 'heads_up' : 'idle',
      statusLabel: f.statusLabel?.stringValue?.trim() || '',
      etaMs: parseTimestampMs(f.etaAt),
      lastCheckInMs: parseTimestampMs(f.lastCheckInAt),
      nudgeLevel: rawLevel as 0 | 1 | 2 | 3,
      lastNudgeMs: parseTimestampMs(f.lastNudgeAt),
      nudgePrefs,
    };
  }

  const nextNudgeDueAtMs = parseTimestampMs(doc.fields?.nextNudgeDueAt);
  return { coupleId, memberUids, members, nextNudgeDueAtMs };
}

export function parseUserNudgeProfile(
  uid: string,
  doc: FirestoreDocument | null
): ParsedUserNudgeProfile {
  const qhFields = doc?.fields?.quietHours?.mapValue?.fields ?? {};
  const nsFields = doc?.fields?.nudgeSettings?.mapValue?.fields ?? {};
  const tokenEntries = doc ? extractFcmTokenEntries(doc) : [];

  return {
    uid,
    tokens: tokenEntries.map((e) => e.token),
    tokenEntries,
    pausedUntilMs: parseTimestampMs(nsFields.pausedUntil),
    idleNudgeEnabled: nsFields.idleNudgeEnabled?.booleanValue ?? true,
    idleNudgeHours: parseNumber(nsFields.idleNudgeHours, 4),
    intensity: parseIntensity(nsFields.intensity?.stringValue),
    quietHours: parseQuietHoursFields(qhFields),
  };
}

export async function getDocument(
  env: Env,
  accessToken: string,
  collection: 'couples' | 'users' | 'inviteCodes',
  docId: string
): Promise<FirestoreDocument | null> {
  if (!isValidDocId(docId)) {
    throw new Error(`Invalid Firestore document ID for ${collection}`);
  }
  const url = `${docBaseUrl(env)}/${collection}/${encodeURIComponent(docId)}`;
  const response = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (response.status === 404) return null;
  if (!response.ok) {
    throw new Error(`Firestore GET ${collection}/${docId} failed (${response.status})`);
  }
  return (await response.json()) as FirestoreDocument;
}

export async function deleteDocument(
  env: Env,
  accessToken: string,
  collection: 'couples' | 'users' | 'inviteCodes' | 'broadcasts',
  docId: string
): Promise<boolean> {
  if (!isValidDocId(docId)) return false;
  const url = `${docBaseUrl(env)}/${collection}/${encodeURIComponent(docId)}`;
  const resp = await fetch(url, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  await resp.body?.cancel();
  return resp.ok || resp.status === 404;
}

export async function deleteOwnedInviteCode(
  env: Env,
  accessToken: string,
  code: string,
  ownerUid: string
): Promise<boolean> {
  if (!SAFE_INVITE_CODE_RE.test(code) || !isValidDocId(ownerUid)) return false;
  const inviteDoc = await getDocument(env, accessToken, 'inviteCodes', code);
  if (!inviteDoc) return false;
  const creatorUid = inviteDoc.fields?.creatorUid?.stringValue?.trim() ?? '';
  if (creatorUid !== ownerUid) return false;
  return deleteDocument(env, accessToken, 'inviteCodes', code);
}

export async function patchDocumentFields(
  env: Env,
  accessToken: string,
  collection: 'couples' | 'users' | 'inviteCodes' | 'supporters' | 'broadcasts',
  docId: string,
  fieldPaths: string[],
  fields: Record<string, FirestoreValue>,
  expectedUpdateTime?: string
): Promise<void> {
  if (!isValidDocId(docId)) {
    throw new Error(`Invalid docId for PATCH ${collection}`);
  }
  const maskQuery = fieldPaths
    .map((p) => `updateMask.fieldPaths=${encodeURIComponent(formatFirestoreFieldPath(p))}`)
    .join('&');
  const preconditionQuery = expectedUpdateTime
    ? `&currentDocument.updateTime=${encodeURIComponent(expectedUpdateTime)}`
    : '';
  const url = `${docBaseUrl(env)}/${collection}/${encodeURIComponent(docId)}?${maskQuery}${preconditionQuery}`;
  const response = await fetch(url, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ fields }),
  });
  if (!response.ok) {
    const errText = await response.text();
    if (
      expectedUpdateTime &&
      (response.status === 400 ||
        response.status === 409 ||
        response.status === 412 ||
        errText.includes('FAILED_PRECONDITION') ||
        errText.includes('does not match'))
    ) {
      throw new FirestorePreconditionError(
        `Firestore precondition mismatch on ${collection}/${docId}`
      );
    }
    throw new Error(`Firestore PATCH ${collection}/${docId} failed (${response.status}): ${errText}`);
  }
  await response.body?.cancel();
}

const COUPLE_MEMBERS_CACHE_TTL_SECONDS = 60;
const MINUTE_MS = 60 * 1000;
const HOUR_MS = 60 * MINUTE_MS;

/**
 * Picks the earlier timestamp between an existing couple `nextNudgeDueAt`
 * and a new member's candidate due time so one member's check-in/photo
 * never delays the partner's already-sooner nudge schedule.
 */
export function pickEarliestNextNudgeDueAtIso(
  existingDueMs: number | null,
  candidateDueMs: number
): string {
  if (existingDueMs !== null && existingDueMs < candidateDueMs) {
    return new Date(existingDueMs).toISOString();
  }
  return new Date(candidateDueMs).toISOString();
}

export async function invalidateCoupleMembersCache(coupleId: string): Promise<void> {
  if (!isValidDocId(coupleId)) return;
  await edgeCacheDelete(coupleMembersCacheKey(coupleId));
}

export async function getCachedCoupleMembers(
  env: Env,
  accessToken: string,
  coupleId: string
): Promise<CachedCoupleMembers | null> {
  if (!isValidDocId(coupleId)) return null;
  const key = coupleMembersCacheKey(coupleId);
  const cached = await edgeCacheGetJson<CachedCoupleMembers>(key);
  if (cached && Array.isArray(cached.memberUids)) {
    return {
      memberUids: cached.memberUids,
      latestPhotoCreatedAtMs: cached.latestPhotoCreatedAtMs ?? null,
      nextNudgeDueAtMs: cached.nextNudgeDueAtMs ?? null,
    };
  }

  const coupleDoc = await getDocument(env, accessToken, 'couples', coupleId);
  if (!coupleDoc) return null;

  const entry: CachedCoupleMembers = {
    memberUids: extractMemberUids(coupleDoc),
    latestPhotoCreatedAtMs: parseTimestampMs(
      coupleDoc.fields?.latestPhoto?.mapValue?.fields?.createdAt
    ),
    nextNudgeDueAtMs: parseTimestampMs(coupleDoc.fields?.nextNudgeDueAt),
  };
  await edgeCachePutJson(key, entry, COUPLE_MEMBERS_CACHE_TTL_SECONDS);
  return entry;
}

export async function resolvePartnerDeliveryProfile(
  env: Env,
  accessToken: string,
  partnerUid: string
): Promise<{
  tokenEntries: FcmTokenEntry[];
  isReceiverPaused: boolean;
}> {
  if (!isValidDocId(partnerUid)) {
    return { tokenEntries: [], isReceiverPaused: false };
  }
  const partnerDoc = await getDocument(env, accessToken, 'users', partnerUid);
  if (!partnerDoc) {
    return { tokenEntries: [], isReceiverPaused: false };
  }
  const profile = parseUserNudgeProfile(partnerUid, partnerDoc);
  const isReceiverPaused =
    profile.pausedUntilMs !== null && Date.now() < profile.pausedUntilMs;
  return {
    tokenEntries: profile.tokenEntries,
    isReceiverPaused,
  };
}

/**
 * Computes the earliest timestamp (ms) when a member could plausibly need
 * their next automated nudge. Used to index `couples.nextNudgeDueAt` so Cron
 * queries only due couples instead of full-scanning the entire collection.
 */
export function computeMemberNextNudgeDueMs(
  member: ParsedMemberState,
  nowMs: number
): number | null {
  if (member.lastCheckInMs === null) return null;
  const prefs = member.nudgePrefs;
  if (prefs?.hasPushTokens === false) return null;

  const maxLevel = maxNudgeLevelForIntensity(prefs?.intensity);
  if (member.nudgeLevel >= maxLevel) return null;

  const pausedUntil = prefs?.pausedUntilMs ?? null;
  let candidateMs: number | null = null;

  if (member.mode === 'heads_up' && member.etaMs !== null) {
    if (member.nudgeLevel === 0) {
      candidateMs = member.etaMs + 5 * MINUTE_MS;
    } else if (member.nudgeLevel === 1) {
      candidateMs = Math.max(
        member.etaMs + 45 * MINUTE_MS,
        (member.lastNudgeMs ?? nowMs) + 35 * MINUTE_MS
      );
    } else {
      candidateMs = Math.max(
        member.etaMs + 120 * MINUTE_MS,
        (member.lastNudgeMs ?? nowMs) + 75 * MINUTE_MS
      );
    }
  } else if (prefs?.idleNudgeEnabled !== false) {
    const idleHours = Math.max(2, Math.min(8, Math.round(prefs?.idleNudgeHours ?? 4)));
    const baseMs = member.lastCheckInMs + idleHours * HOUR_MS;
    if (member.nudgeLevel === 0) {
      candidateMs = baseMs;
    } else if (member.nudgeLevel === 1) {
      candidateMs = Math.max(
        baseMs + 90 * MINUTE_MS,
        (member.lastNudgeMs ?? nowMs) + 75 * MINUTE_MS
      );
    } else {
      candidateMs = Math.max(
        baseMs + 240 * MINUTE_MS,
        (member.lastNudgeMs ?? nowMs) + 120 * MINUTE_MS
      );
    }
  }

  if (candidateMs === null) return null;
  if (pausedUntil !== null && pausedUntil > candidateMs) {
    candidateMs = pausedUntil;
  }
  return candidateMs;
}

export function computeCoupleNextNudgeDueAtIso(
  couple: ParsedCoupleDoc,
  nowMs: number
): string | null {
  let earliestMs: number | null = null;
  for (const uid of couple.memberUids) {
    const member = couple.members[uid];
    if (!member) continue;
    const dueMs = computeMemberNextNudgeDueMs(member, nowMs);
    if (dueMs === null) continue;
    if (earliestMs === null || dueMs < earliestMs) {
      earliestMs = dueMs;
    }
  }
  if (earliestMs === null) return null;
  // Never schedule in the immediate past loop when already evaluated (e.g. quiet hours active)
  const safeMs = earliestMs <= nowMs ? nowMs + 30 * MINUTE_MS : earliestMs;
  return new Date(safeMs).toISOString();
}

export async function queryCouplesDueForNudge(
  env: Env,
  accessToken: string,
  nowIso: string,
  limit = 20
): Promise<ParsedCoupleDoc[]> {
  const safeLimit = Math.max(1, Math.min(50, Math.round(limit)));
  const url = `${docBaseUrl(env)}:runQuery`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'couples' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'nextNudgeDueAt' },
            op: 'LESS_THAN_OR_EQUAL',
            value: { timestampValue: nowIso },
          },
        },
        orderBy: [{ field: { fieldPath: 'nextNudgeDueAt' }, direction: 'ASCENDING' }],
        limit: safeLimit,
      },
    }),
  });
  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore due couples query failed (${response.status}): ${errText}`);
  }
  const rows = (await response.json()) as Array<{ document?: FirestoreDocument }>;
  const couples: ParsedCoupleDoc[] = [];
  for (const row of rows) {
    if (row.document) {
      couples.push(parseCoupleDocument(row.document));
    }
  }
  return couples;
}

export async function patchCoupleNextNudgeDueAt(
  env: Env,
  accessToken: string,
  coupleId: string,
  nextNudgeDueAtIso: string | null
): Promise<void> {
  if (!isValidDocId(coupleId)) return;
  await patchDocumentFields(
    env,
    accessToken,
    'couples',
    coupleId,
    ['nextNudgeDueAt'],
    {
      nextNudgeDueAt: nextNudgeDueAtIso
        ? { timestampValue: nextNudgeDueAtIso }
        : { nullValue: null },
    }
  );
}

export async function listAllCouples(
  env: Env,
  accessToken: string,
  maxPages = 10,
  pageSize = 100
): Promise<ParsedCoupleDoc[]> {
  const couples: ParsedCoupleDoc[] = [];
  let pageToken: string | undefined;
  const clampedPageSize = Math.max(1, Math.min(100, pageSize));

  for (let page = 0; page < maxPages; page += 1) {
    const query = pageToken
      ? `?pageSize=${clampedPageSize}&pageToken=${encodeURIComponent(pageToken)}`
      : `?pageSize=${clampedPageSize}`;
    const url = `${docBaseUrl(env)}/couples${query}`;
    const response = await fetch(url, {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    if (!response.ok) {
      throw new Error(`Firestore LIST couples failed (${response.status})`);
    }
    const data = (await response.json()) as {
      documents?: FirestoreDocument[];
      nextPageToken?: string;
    };
    for (const doc of data.documents ?? []) {
      couples.push(parseCoupleDocument(doc));
    }
    if (!data.nextPageToken) break;
    pageToken = data.nextPageToken;
  }

  return couples;
}

export async function pruneDeviceToken(
  env: Env,
  accessToken: string,
  uid: string,
  deviceKey: string
): Promise<void> {
  if (!isValidDocId(uid) || !isValidDocId(deviceKey)) return;
  // In Firestore REST v1, specifying a path in updateMask without including it in `fields` deletes it.
  await patchDocumentFields(
    env,
    accessToken,
    'users',
    uid,
    [`fcmTokens.${deviceKey}`],
    {}
  );
}

export async function patchCoupleMemberNudge(
  env: Env,
  accessToken: string,
  params: {
    coupleId: string;
    uid: string;
    nextLevel: 0 | 1 | 2 | 3;
    reason: 'eta' | 'idle';
    nowIso: string;
    petMood: 'sleepy' | 'lonely';
  }
): Promise<void> {
  const { coupleId, uid, nextLevel, reason, nowIso, petMood } = params;
  await patchDocumentFields(
    env,
    accessToken,
    'couples',
    coupleId,
    [
      `members.${uid}.nudgeLevel`,
      `members.${uid}.nudgeReason`,
      `members.${uid}.lastNudgeAt`,
      'pet.mood',
    ],
    {
      members: {
        mapValue: {
          fields: {
            [uid]: {
              mapValue: {
                fields: {
                  nudgeLevel: { integerValue: String(nextLevel) },
                  nudgeReason: { stringValue: reason },
                  lastNudgeAt: { timestampValue: nowIso },
                },
              },
            },
          },
        },
      },
      pet: {
        mapValue: {
          fields: {
            mood: { stringValue: petMood },
          },
        },
      },
    }
  );
}

export async function verifyUserOwnsToken(
  env: Env,
  uid: string,
  token: string
): Promise<boolean> {
  if (!isValidDocId(uid) || !token) return false;
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const userDoc = await getDocument(env, accessToken, 'users', uid);
  if (!userDoc) return false;
  return extractFcmTokens(userDoc).includes(token);
}

export async function resolvePartnerPushTarget(
  env: Env,
  coupleId: string,
  senderUid: string
): Promise<{
  authorized: boolean;
  partnerUid: string | null;
  tokenEntries: FcmTokenEntry[];
  isReceiverPaused: boolean;
  latestPhotoCreatedAtMs: number | null;
  accessToken: string;
}> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  if (!isValidDocId(coupleId) || !isValidDocId(senderUid)) {
    return {
      authorized: false,
      partnerUid: null,
      tokenEntries: [],
      isReceiverPaused: false,
      latestPhotoCreatedAtMs: null,
      accessToken,
    };
  }

  const coupleDoc = await getDocument(env, accessToken, 'couples', coupleId);
  if (!coupleDoc) {
    return {
      authorized: false,
      partnerUid: null,
      tokenEntries: [],
      isReceiverPaused: false,
      latestPhotoCreatedAtMs: null,
      accessToken,
    };
  }

  const memberUids = extractMemberUids(coupleDoc);
  if (!memberUids.includes(senderUid)) {
    return {
      authorized: false,
      partnerUid: null,
      tokenEntries: [],
      isReceiverPaused: false,
      latestPhotoCreatedAtMs: null,
      accessToken,
    };
  }

  const latestPhotoCreatedAtMs = parseTimestampMs(
    coupleDoc.fields?.latestPhoto?.mapValue?.fields?.createdAt
  );

  const partnerUid = memberUids.find((uid) => uid !== senderUid) ?? null;
  if (!partnerUid || !isValidDocId(partnerUid)) {
    return {
      authorized: true,
      partnerUid: null,
      tokenEntries: [],
      isReceiverPaused: false,
      latestPhotoCreatedAtMs,
      accessToken,
    };
  }

  const partnerDoc = await getDocument(env, accessToken, 'users', partnerUid);
  if (!partnerDoc) {
    return {
      authorized: true,
      partnerUid,
      tokenEntries: [],
      isReceiverPaused: false,
      latestPhotoCreatedAtMs,
      accessToken,
    };
  }

  const partnerProfile = parseUserNudgeProfile(partnerUid, partnerDoc);
  const isReceiverPaused =
    partnerProfile.pausedUntilMs !== null && Date.now() < partnerProfile.pausedUntilMs;

  return {
    authorized: true,
    partnerUid,
    tokenEntries: partnerProfile.tokenEntries,
    isReceiverPaused,
    latestPhotoCreatedAtMs,
    accessToken,
  };
}

export async function joinCoupleWithInviteCode(
  env: Env,
  params: { uid: string; displayName: string; rawCode: string }
): Promise<{ ok: true; coupleId: string } | { ok: false; status: number; error: string }> {
  const { uid } = params;
  const code = params.rawCode.replace(/[^A-Za-z0-9]/g, '').toUpperCase();
  if (!SAFE_INVITE_CODE_RE.test(code)) {
    return { ok: false, status: 400, error: 'Kode undangan harus 6 huruf/angka.' };
  }
  if (!isValidDocId(uid)) {
    return { ok: false, status: 400, error: 'Akunmu perlu masuk ulang dulu ya.' };
  }

  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const inviteDoc = await getDocument(env, accessToken, 'inviteCodes', code);
  if (!inviteDoc?.fields) {
    return { ok: false, status: 404, error: 'Kode undangan tidak ditemukan.' };
  }

  const f = inviteDoc.fields;
  if (f.used?.booleanValue === true) {
    return { ok: false, status: 409, error: 'Kode undangan ini sudah terpakai.' };
  }
  const expiresMs = parseTimestampMs(f.expiresAt);
  if (expiresMs !== null && Date.now() > expiresMs) {
    return { ok: false, status: 410, error: 'Kode undangan sudah kedaluwarsa.' };
  }
  const creatorUid = f.creatorUid?.stringValue?.trim() ?? '';
  if (creatorUid === uid) {
    return {
      ok: false,
      status: 400,
      error: 'Ini kode buatanmu sendiri. Kirim ke pasanganmu ya.',
    };
  }

  const coupleId = f.coupleId?.stringValue?.trim() ?? '';
  if (!isValidDocId(coupleId)) {
    return {
      ok: false,
      status: 404,
      error: 'Kode ini nggak nyambung ke akun mana pun. Minta kode baru ya.',
    };
  }

  const coupleDoc = await getDocument(env, accessToken, 'couples', coupleId);
  if (!coupleDoc) {
    return {
      ok: false,
      status: 404,
      error: 'Kode ini nggak nyambung ke akun mana pun. Minta kode baru ya.',
    };
  }

  // Verify invite belongs to a couple actually owned by creatorUid (blocks forged invite hijack)
  const memberUids = extractMemberUids(coupleDoc);
  if (!memberUids.includes(creatorUid)) {
    return {
      ok: false,
      status: 403,
      error: 'Kodenya udah nggak cocok. Minta pasanganmu bikin kode baru ya.',
    };
  }
  if (memberUids.length >= 2 || memberUids.includes(uid)) {
    return { ok: false, status: 409, error: 'Kode ini udah dipakai pasangan lain.' };
  }

  // Block already-paired users & delete only caller-owned stale invite/couple
  const myUserDoc = await getDocument(env, accessToken, 'users', uid);
  const oldCoupleId = myUserDoc?.fields?.coupleId?.stringValue?.trim();
  if (oldCoupleId && oldCoupleId !== coupleId && isValidDocId(oldCoupleId)) {
    const oldCouple = await getDocument(env, accessToken, 'couples', oldCoupleId);
    if (oldCouple) {
      const oldMembers = extractMemberUids(oldCouple);
      if (oldMembers.includes(uid) && oldMembers.length >= 2) {
        return {
          ok: false,
          status: 409,
          error: 'Lepas koneksi pasangan saat ini dulu ya.',
        };
      }
      if (oldMembers.includes(uid) && oldMembers.length <= 1) {
        await deleteDocument(env, accessToken, 'couples', oldCoupleId);
      }
    }
  }

  const oldInviteCode = myUserDoc?.fields?.activeInviteCode?.stringValue?.trim();
  if (oldInviteCode && SAFE_INVITE_CODE_RE.test(oldInviteCode) && oldInviteCode !== code) {
    await deleteOwnedInviteCode(env, accessToken, oldInviteCode, uid);
  }

  const nowIso = new Date().toISOString();
  const cleanName = params.displayName.trim().slice(0, 32) || 'Kamu';
  const nextMemberUids = [...memberUids, uid];

  // Atomically claim the invite code first using optimistic CAS precondition
  try {
    await patchDocumentFields(
      env,
      accessToken,
      'inviteCodes',
      code,
      ['used'],
      { used: { booleanValue: true } },
      inviteDoc.updateTime
    );
  } catch (err) {
    if (err instanceof FirestorePreconditionError) {
      return { ok: false, status: 409, error: 'Kode undangan ini baru saja terpakai.' };
    }
    throw err;
  }

  const joinerProfile = parseUserNudgeProfile(uid, myUserDoc);
  const qhStart = `${String(joinerProfile.quietHours.startHour).padStart(2, '0')}:${String(joinerProfile.quietHours.startMinute).padStart(2, '0')}`;
  const qhEnd = `${String(joinerProfile.quietHours.endHour).padStart(2, '0')}:${String(joinerProfile.quietHours.endMinute).padStart(2, '0')}`;
  const tzMin = joinerProfile.quietHours.timezoneOffsetMinutes ?? 420;

  // Add second member to couple with optimistic CAS precondition & initialized nudgePrefs
  try {
    await patchDocumentFields(
      env,
      accessToken,
      'couples',
      coupleId,
      ['memberUids', `members.${uid}`],
      {
        memberUids: {
          arrayValue: {
            values: nextMemberUids.map((id) => ({ stringValue: id })),
          },
        },
        members: {
          mapValue: {
            fields: {
              [uid]: {
                mapValue: {
                  fields: {
                    displayName: { stringValue: cleanName },
                    mode: { stringValue: 'idle' },
                    statusEmoji: { stringValue: 'wave' },
                    statusLabel: { stringValue: 'Baru terhubung berdua' },
                    etaAt: { nullValue: null },
                    lastCheckInAt: { timestampValue: nowIso },
                    nudgeLevel: { integerValue: '0' },
                    nudgeReason: { nullValue: null },
                    extendedCount: { integerValue: '0' },
                    nudgePrefs: {
                      mapValue: {
                        fields: {
                          pausedUntil: joinerProfile.pausedUntilMs !== null
                            ? { timestampValue: new Date(joinerProfile.pausedUntilMs).toISOString() }
                            : { nullValue: null },
                          idleNudgeEnabled: { booleanValue: joinerProfile.idleNudgeEnabled },
                          idleNudgeHours: { integerValue: String(joinerProfile.idleNudgeHours) },
                          intensity: { stringValue: joinerProfile.intensity },
                          hasPushTokens: { booleanValue: joinerProfile.tokenEntries.length > 0 },
                          quietHours: {
                            mapValue: {
                              fields: {
                                enabled: { booleanValue: joinerProfile.quietHours.enabled },
                                start: { stringValue: qhStart },
                                end: { stringValue: qhEnd },
                                timezoneOffsetMinutes: { integerValue: String(tzMin) },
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
          },
        },
      },
      coupleDoc.updateTime
    );
  } catch (err) {
    if (err instanceof FirestorePreconditionError) {
      return { ok: false, status: 409, error: 'Kode ini udah dipakai pasangan lain.' };
    }
    throw err;
  }

  await patchDocumentFields(
    env,
    accessToken,
    'users',
    uid,
    ['coupleId', 'activeInviteCode', 'updatedAt'],
    {
      coupleId: { stringValue: coupleId },
      activeInviteCode: { nullValue: null },
      updatedAt: { timestampValue: nowIso },
    }
  );

  await invalidateCoupleMembersCache(coupleId);
  return { ok: true, coupleId };
}

export async function unpairCoupleForUser(
  env: Env,
  uid: string
): Promise<{ ok: true; unpaired: boolean; cleanedCoupleId?: string }> {
  if (!isValidDocId(uid)) return { ok: true, unpaired: false };
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const userDoc = await getDocument(env, accessToken, 'users', uid);
  const coupleId = userDoc?.fields?.coupleId?.stringValue?.trim();
  const activeInviteCode = userDoc?.fields?.activeInviteCode?.stringValue?.trim();

  const nowIso = new Date().toISOString();
  if (activeInviteCode && SAFE_INVITE_CODE_RE.test(activeInviteCode)) {
    await deleteOwnedInviteCode(env, accessToken, activeInviteCode, uid);
  }

  if (!coupleId || !isValidDocId(coupleId)) {
    return { ok: true, unpaired: false };
  }

  const coupleDoc = await getDocument(env, accessToken, 'couples', coupleId);
  const memberUids = coupleDoc ? extractMemberUids(coupleDoc) : [uid];
  if (coupleDoc && !memberUids.includes(uid)) {
    return { ok: true, unpaired: false };
  }

  // Clear coupleId for BOTH members & delete couples/{coupleId} first so unpair never hits
  // Cloudflare's 50-subrequest ceiling before core account decoupling succeeds.
  await Promise.all([
    ...memberUids.filter(isValidDocId).map((memberUid) =>
      patchDocumentFields(
        env,
        accessToken,
        'users',
        memberUid,
        ['coupleId', 'activeInviteCode', 'updatedAt'],
        {
          coupleId: { nullValue: null },
          activeInviteCode: { nullValue: null },
          updatedAt: { timestampValue: nowIso },
        }
      )
    ),
    deleteDocument(env, accessToken, 'couples', coupleId),
    invalidateCoupleMembersCache(coupleId),
  ]);

  return { ok: true, unpaired: true, cleanedCoupleId: coupleId };
}

export interface StoredCouplePhotoMeta {
  id: string;
  senderUid: string;
  senderName: string;
  caption: string;
  format: 'jpg' | 'webp';
  createdAtIso: string;
}

export interface PhotoUploadBatchParams {
  coupleId: string;
  photoId: string;
  eventId: string;
  senderUid: string;
  senderName: string;
  caption: string;
  format: 'jpg' | 'webp';
  byteSize: number;
  dateKey: string;
  nowIso: string;
  expiresAtIso: string;
  nextNudgeDueAtIso: string;
}

/**
 * Builds an atomic Firestore REST `documents:commit` payload that writes
 * photos/{photoId}, updates couples/{coupleId}, and creates events/{eventId}
 * in a SINGLE HTTP round-trip (replacing 3 separate writes across 2 serial steps).
 */
export function buildPhotoUploadCommitBody(
  projectId: string,
  params: PhotoUploadBatchParams
): { writes: unknown[] } {
  const root = `projects/${projectId}/databases/(default)/documents`;
  const couplePath = `${root}/couples/${params.coupleId}`;
  const photoPath = `${couplePath}/photos/${params.photoId}`;
  const eventPath = `${couplePath}/events/${params.eventId}`;

  return {
    writes: [
      {
        update: {
          name: photoPath,
          fields: {
            senderUid: { stringValue: params.senderUid },
            senderName: { stringValue: params.senderName },
            caption: { stringValue: params.caption },
            format: { stringValue: params.format },
            byteSize: { integerValue: String(params.byteSize) },
            createdAt: { timestampValue: params.nowIso },
          },
        },
      },
      {
        update: {
          name: couplePath,
          fields: {
            latestPhoto: {
              mapValue: {
                fields: {
                  id: { stringValue: params.photoId },
                  senderUid: { stringValue: params.senderUid },
                  senderName: { stringValue: params.senderName },
                  caption: { stringValue: params.caption },
                  format: { stringValue: params.format },
                  createdAt: { timestampValue: params.nowIso },
                },
              },
            },
            members: {
              mapValue: {
                fields: {
                  [params.senderUid]: {
                    mapValue: {
                      fields: {
                        lastCheckInAt: { timestampValue: params.nowIso },
                        nudgeLevel: { integerValue: '0' },
                        nudgeReason: { nullValue: null },
                      },
                    },
                  },
                },
              },
            },
            pet: {
              mapValue: {
                fields: {
                  mood: { stringValue: 'happy' },
                  vitality: { integerValue: '94' },
                  lastInteractionAt: { timestampValue: params.nowIso },
                },
              },
            },
            nextNudgeDueAt: { timestampValue: params.nextNudgeDueAtIso },
          },
        },
        updateMask: {
          fieldPaths: [
            'latestPhoto',
            `members.${params.senderUid}.lastCheckInAt`,
            `members.${params.senderUid}.nudgeLevel`,
            `members.${params.senderUid}.nudgeReason`,
            'pet.mood',
            'pet.vitality',
            'pet.lastInteractionAt',
            'nextNudgeDueAt',
          ].map(formatFirestoreFieldPath),
        },
      },
      {
        update: {
          name: eventPath,
          fields: {
            actorUid: { stringValue: params.senderUid },
            actorName: { stringValue: params.senderName },
            type: { stringValue: 'photo' },
            emoji: { stringValue: 'camera' },
            text: {
              stringValue: params.caption
                ? `Kirim Polaroid: ${params.caption}`
                : 'Kirim Polaroid baru',
            },
            etaAt: { nullValue: null },
            dateKey: { stringValue: params.dateKey },
            expiresAt: { timestampValue: params.expiresAtIso },
            createdAt: { timestampValue: params.nowIso },
          },
        },
      },
    ],
  };
}

export async function commitPhotoUploadBatch(
  env: Env,
  accessToken: string,
  params: PhotoUploadBatchParams
): Promise<void> {
  if (
    !isValidDocId(params.coupleId) ||
    !isValidDocId(params.photoId) ||
    !isValidDocId(params.eventId) ||
    !isValidDocId(params.senderUid)
  ) {
    throw new Error('Invalid IDs for photo upload batch');
  }

  const url = `${docBaseUrl(env)}:commit`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(buildPhotoUploadCommitBody(env.FIREBASE_PROJECT_ID, params)),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore atomic photo commit failed (${response.status}): ${errText}`);
  }
  await response.body?.cancel();
}

export async function createCouplePhotoDoc(
  env: Env,
  accessToken: string,
  params: {
    coupleId: string;
    photoId: string;
    senderUid: string;
    senderName: string;
    caption: string;
    format: 'jpg' | 'webp';
    byteSize: number;
    createdAtIso: string;
  }
): Promise<void> {
  if (!isValidDocId(params.coupleId) || !isValidDocId(params.photoId)) {
    throw new Error('Invalid coupleId or photoId');
  }
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(params.coupleId)}/photos/${encodeURIComponent(params.photoId)}`;
  const response = await fetch(url, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        senderUid: { stringValue: params.senderUid },
        senderName: { stringValue: params.senderName },
        caption: { stringValue: params.caption },
        format: { stringValue: params.format },
        byteSize: { integerValue: String(params.byteSize) },
        createdAt: { timestampValue: params.createdAtIso },
      },
    }),
  });
  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore photo write failed (${response.status}): ${errText}`);
  }
  await response.body?.cancel();
}

export async function getCouplePhotoDoc(
  env: Env,
  accessToken: string,
  coupleId: string,
  photoId: string
): Promise<FirestoreDocument | null> {
  if (!isValidDocId(coupleId) || !isValidDocId(photoId)) return null;
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}/photos/${encodeURIComponent(photoId)}`;
  const response = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (response.status === 404) return null;
  if (!response.ok) {
    throw new Error(`Firestore GET photo failed (${response.status})`);
  }
  return (await response.json()) as FirestoreDocument;
}

export async function deleteCouplePhotoDoc(
  env: Env,
  accessToken: string,
  coupleId: string,
  photoId: string
): Promise<boolean> {
  if (!isValidDocId(coupleId) || !isValidDocId(photoId)) return false;
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}/photos/${encodeURIComponent(photoId)}`;
  const resp = await fetch(url, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  await resp.body?.cancel();
  return resp.ok || resp.status === 404;
}

export async function getLatestCouplePhoto(
  env: Env,
  accessToken: string,
  coupleId: string
): Promise<StoredCouplePhotoMeta | null> {
  if (!isValidDocId(coupleId)) return null;
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}:runQuery`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'photos' }],
        orderBy: [{ field: { fieldPath: 'createdAt' }, direction: 'DESCENDING' }],
        limit: 1,
      },
    }),
  });
  if (response.status === 404) {
    await response.body?.cancel();
    return null;
  }
  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore latest photo query failed (${response.status}): ${errText}`);
  }
  const rows = (await response.json()) as Array<{ document?: FirestoreDocument }>;
  const doc = rows.find((r) => Boolean(r.document))?.document;
  if (!doc) return null;
  const id = extractDocId(doc.name);
  if (!isValidDocId(id)) return null;
  const f = doc.fields ?? {};
  return {
    id,
    senderUid: f.senderUid?.stringValue ?? '',
    senderName: f.senderName?.stringValue ?? 'Pasangan',
    caption: f.caption?.stringValue ?? '',
    format: f.format?.stringValue === 'webp' ? 'webp' : 'jpg',
    createdAtIso: f.createdAt?.timestampValue ?? '',
  };
}

export async function cleanupCoupleEvents(
  env: Env,
  accessToken: string,
  coupleId: string,
  maxEvents = 12
): Promise<void> {
  if (!isValidDocId(coupleId)) return;
  const pageSize = Math.min(50, Math.max(1, maxEvents));
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}/events?pageSize=${pageSize}`;
  const resp = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (resp.status === 404 || !resp.ok) {
    await resp.body?.cancel();
    return;
  }
  const data = (await resp.json()) as { documents?: FirestoreDocument[] };
  const eventIds = (data.documents ?? [])
    .map((d) => extractDocId(d.name))
    .filter(isValidDocId)
    .slice(0, maxEvents);

  const batchSize = 5;
  for (let i = 0; i < eventIds.length; i += batchSize) {
    const slice = eventIds.slice(i, i + batchSize);
    await Promise.all(
      slice.map(async (eventId) => {
        const delUrl = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}/events/${encodeURIComponent(eventId)}`;
        const delResp = await fetch(delUrl, {
          method: 'DELETE',
          headers: { Authorization: `Bearer ${accessToken}` },
        });
        await delResp.body?.cancel();
      })
    );
  }
}

export async function patchCoupleMemberHasPushTokens(
  env: Env,
  accessToken: string,
  coupleId: string,
  uid: string,
  hasPushTokens: boolean
): Promise<void> {
  if (!isValidDocId(coupleId) || !isValidDocId(uid)) return;
  await patchDocumentFields(
    env,
    accessToken,
    'couples',
    coupleId,
    [`members.${uid}.nudgePrefs.hasPushTokens`],
    {
      members: {
        mapValue: {
          fields: {
            [uid]: {
              mapValue: {
                fields: {
                  nudgePrefs: {
                    mapValue: {
                      fields: {
                        hasPushTokens: { booleanValue: hasPushTokens },
                      },
                    },
                  },
                },
              },
            },
          },
        },
      },
    }
  );
}

export async function listCouplePhotos(
  env: Env,
  accessToken: string,
  coupleId: string,
  maxItems = 200
): Promise<StoredCouplePhotoMeta[]> {
  if (!isValidDocId(coupleId)) return [];
  const items: StoredCouplePhotoMeta[] = [];
  let pageToken: string | undefined;

  while (items.length < maxItems) {
    const pageSize = Math.min(100, maxItems - items.length);
    const query = pageToken
      ? `?pageSize=${pageSize}&pageToken=${encodeURIComponent(pageToken)}`
      : `?pageSize=${pageSize}`;
    const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(coupleId)}/photos${query}`;
    const response = await fetch(url, {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    if (response.status === 404) break;
    if (!response.ok) {
      throw new Error(`Firestore LIST photos failed (${response.status})`);
    }
    const data = (await response.json()) as {
      documents?: FirestoreDocument[];
      nextPageToken?: string;
    };
    for (const doc of data.documents ?? []) {
      const f = doc.fields ?? {};
      const id = extractDocId(doc.name);
      if (!isValidDocId(id)) continue;
      items.push({
        id,
        senderUid: f.senderUid?.stringValue ?? '',
        senderName: f.senderName?.stringValue ?? 'Pasangan',
        caption: f.caption?.stringValue ?? '',
        format: f.format?.stringValue === 'webp' ? 'webp' : 'jpg',
        createdAtIso: f.createdAt?.timestampValue ?? '',
      });
    }
    if (!data.nextPageToken) break;
    pageToken = data.nextPageToken;
  }

  return items;
}

export async function patchCoupleLatestPhoto(
  env: Env,
  accessToken: string,
  params: {
    coupleId: string;
    senderUid?: string;
    latestPhoto: StoredCouplePhotoMeta | null;
    nowIso?: string;
  }
): Promise<void> {
  const { coupleId, senderUid, latestPhoto, nowIso } = params;
  const fieldPaths: string[] = ['latestPhoto'];
  const fields: Record<string, FirestoreValue> = {
    latestPhoto: latestPhoto
      ? {
          mapValue: {
            fields: {
              id: { stringValue: latestPhoto.id },
              senderUid: { stringValue: latestPhoto.senderUid },
              senderName: { stringValue: latestPhoto.senderName },
              caption: { stringValue: latestPhoto.caption },
              format: { stringValue: latestPhoto.format },
              createdAt: { timestampValue: latestPhoto.createdAtIso },
            },
          },
        }
      : { nullValue: null },
  };

  if (senderUid && isValidDocId(senderUid) && nowIso) {
    fieldPaths.push(
      `members.${senderUid}.lastCheckInAt`,
      `members.${senderUid}.nudgeLevel`,
      `members.${senderUid}.nudgeReason`,
      'pet.mood',
      'pet.vitality',
      'pet.lastInteractionAt'
    );
    fields.members = {
      mapValue: {
        fields: {
          [senderUid]: {
            mapValue: {
              fields: {
                lastCheckInAt: { timestampValue: nowIso },
                nudgeLevel: { integerValue: '0' },
                nudgeReason: { nullValue: null },
              },
            },
          },
        },
      },
    };
    fields.pet = {
      mapValue: {
        fields: {
          mood: { stringValue: 'happy' },
          vitality: { integerValue: '94' },
          lastInteractionAt: { timestampValue: nowIso },
        },
      },
    };
  }

  await patchDocumentFields(env, accessToken, 'couples', coupleId, fieldPaths, fields);
}

export async function createCoupleEventDoc(
  env: Env,
  accessToken: string,
  params: {
    coupleId: string;
    actorUid: string;
    actorName: string;
    type: string;
    emoji: string;
    text: string;
    dateKey: string;
    nowIso: string;
    expiresAtIso: string;
  }
): Promise<void> {
  if (!isValidDocId(params.coupleId)) return;
  const url = `${docBaseUrl(env)}/couples/${encodeURIComponent(params.coupleId)}/events`;
  const resp = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        actorUid: { stringValue: params.actorUid },
        actorName: { stringValue: params.actorName },
        type: { stringValue: params.type },
        emoji: { stringValue: params.emoji },
        text: { stringValue: params.text },
        etaAt: { nullValue: null },
        dateKey: { stringValue: params.dateKey },
        expiresAt: { timestampValue: params.expiresAtIso },
        createdAt: { timestampValue: params.nowIso },
      },
    }),
  });
  await resp.body?.cancel();
}

export type FeedbackCategory = 'ide' | 'bug' | 'lainnya';

export function normalizeFeedbackCategory(raw?: string): FeedbackCategory {
  const clean = (raw ?? '').trim().toLowerCase();
  if (clean === 'ide' || clean === 'bug') return clean;
  return 'lainnya';
}

export function stripHtmlTags(raw: string): string {
  return raw.replace(/[<>]/g, '').replace(/\s+/g, ' ').trim();
}

export async function createFeedbackDoc(
  env: Env,
  params: {
    uid: string;
    displayName: string;
    category: FeedbackCategory;
    message: string;
    platform: string;
    appVersion: string;
  }
): Promise<void> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const url = `${docBaseUrl(env)}/feedback`;
  const nowIso = new Date().toISOString();

  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        uid: { stringValue: params.uid },
        displayName: { stringValue: stripHtmlTags(params.displayName).slice(0, 40) || 'Pengguna' },
        category: { stringValue: params.category },
        message: { stringValue: stripHtmlTags(params.message).slice(0, 500) },
        platform: { stringValue: stripHtmlTags(params.platform).slice(0, 32) || 'unknown' },
        appVersion: { stringValue: stripHtmlTags(params.appVersion).slice(0, 24) || '1.0' },
        createdAt: { timestampValue: nowIso },
      },
    }),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore CREATE feedback failed (${response.status}): ${errText}`);
  }
}

export interface ParsedBagiBagiDonation {
  transactionId: string;
  name: string;
  message: string;
  amount: number;
  createdAtIso: string;
}

export function parseBagiBagiWebhookPayload(
  rawBody: unknown,
  nowMs = Date.now()
): ParsedBagiBagiDonation | null {
  if (!rawBody || typeof rawBody !== 'object') return null;
  const root = rawBody as Record<string, unknown>;
  const dataObj =
    root.data && typeof root.data === 'object'
      ? (root.data as Record<string, unknown>)
      : root;
  const senderObj =
    dataObj.sender && typeof dataObj.sender === 'object'
      ? (dataObj.sender as Record<string, unknown>)
      : null;

  const rawName =
    dataObj.donor_name ??
    dataObj.supporter_name ??
    dataObj.name ??
    senderObj?.name ??
    dataObj.from ??
    'Seseorang';
  const rawMessage =
    dataObj.message ??
    dataObj.comment ??
    dataObj.note ??
    senderObj?.message ??
    '';
  const rawAmount = dataObj.amount ?? dataObj.nominal ?? dataObj.price ?? 0;

  const parsedAmount =
    typeof rawAmount === 'number'
      ? Math.round(rawAmount)
      : Math.round(Number(String(rawAmount).replace(/[^0-9.-]/g, '')));
  const amount = Number.isFinite(parsedAmount) && parsedAmount >= 0 ? parsedAmount : 0;

  const rawTx =
    dataObj.transaction_id ??
    dataObj.invoice_id ??
    dataObj.id ??
    root.id ??
    `bb_${nowMs}`;
  const safeTx = String(rawTx)
    .trim()
    .replace(/[^A-Za-z0-9_-]/g, '_')
    .slice(0, 100);
  const transactionId = isValidDocId(safeTx) ? safeTx : `bb_${nowMs}`;

  const rawCreatedAt =
    dataObj.created_at ?? dataObj.payment_at ?? dataObj.timestamp;
  const parsedTime =
    typeof rawCreatedAt === 'string' ? Date.parse(rawCreatedAt) : NaN;
  const createdAtIso = Number.isFinite(parsedTime)
    ? new Date(parsedTime).toISOString()
    : new Date(nowMs).toISOString();

  const name = stripHtmlTags(String(rawName)).slice(0, 40) || 'Seseorang';
  const message = stripHtmlTags(String(rawMessage)).slice(0, 140);

  return {
    transactionId,
    name,
    message,
    amount,
    createdAtIso,
  };
}

export async function saveSupporterDonation(
  env: Env,
  donation: ParsedBagiBagiDonation
): Promise<void> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  await patchDocumentFields(
    env,
    accessToken,
    'supporters',
    donation.transactionId,
    ['name', 'message', 'amount', 'source', 'createdAt'],
    {
      name: { stringValue: donation.name },
      message: { stringValue: donation.message },
      amount: { integerValue: String(donation.amount) },
      source: { stringValue: 'bagibagi' },
      createdAt: { timestampValue: donation.createdAtIso },
    }
  );
}

export async function getUserFcmTokensByUid(
  env: Env,
  uid: string
): Promise<string[]> {
  if (!isValidDocId(uid)) return [];
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const userDoc = await getDocument(env, accessToken, 'users', uid);
  return userDoc ? extractFcmTokens(userDoc) : [];
}

export interface UserPushTarget {
  uid: string;
  deviceKey: string;
  token: string;
}

export function sanitizeBroadcastDocId(releaseTag: string): string {
  const cleaned = releaseTag
    .trim()
    .replace(/[^A-Za-z0-9_-]/g, '_')
    .slice(0, 80);
  return cleaned || 'release';
}

export async function claimReleaseBroadcastTag(
  env: Env,
  accessToken: string,
  releaseTag: string,
  metadata: { title: string; body: string }
): Promise<boolean> {
  const docId = sanitizeBroadcastDocId(releaseTag);
  const url = `${docBaseUrl(env)}/broadcasts?documentId=${encodeURIComponent(docId)}`;
  const nowIso = new Date().toISOString();

  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        releaseTag: { stringValue: releaseTag.trim().slice(0, 64) },
        title: { stringValue: metadata.title.slice(0, 120) },
        body: { stringValue: metadata.body.slice(0, 240) },
        createdAt: { timestampValue: nowIso },
      },
    }),
  });

  if (response.status === 409) {
    await response.body?.cancel();
    return false;
  }
  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore claim broadcast failed (${response.status}): ${errText}`);
  }
  await response.body?.cancel();
  return true;
}

export async function updateReleaseBroadcastStats(
  env: Env,
  accessToken: string,
  releaseTag: string,
  stats: { sent: number; failed: number; pruned: number; hasMore: boolean }
): Promise<void> {
  const docId = sanitizeBroadcastDocId(releaseTag);
  await patchDocumentFields(
    env,
    accessToken,
    'broadcasts',
    docId,
    ['sent', 'failed', 'pruned', 'hasMore', 'completedAt'],
    {
      sent: { integerValue: String(stats.sent) },
      failed: { integerValue: String(stats.failed) },
      pruned: { integerValue: String(stats.pruned) },
      hasMore: { booleanValue: stats.hasMore },
      completedAt: { timestampValue: new Date().toISOString() },
    }
  );
}

export async function listUserPushTargets(
  env: Env,
  accessToken: string,
  options?: { pageSize?: number; pageToken?: string }
): Promise<{ targets: UserPushTarget[]; nextPageToken: string | null }> {
  const pageSize = Math.min(Math.max(Math.floor(options?.pageSize ?? 50), 1), 200);
  const query = options?.pageToken?.trim()
    ? `?pageSize=${pageSize}&pageToken=${encodeURIComponent(options.pageToken.trim())}`
    : `?pageSize=${pageSize}`;

  const url = `${docBaseUrl(env)}/users${query}`;
  const response = await fetch(url, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore LIST users failed (${response.status}): ${errText}`);
  }

  const data = (await response.json()) as {
    documents?: FirestoreDocument[];
    nextPageToken?: string;
  };

  const seenTokens = new Set<string>();
  const targets: UserPushTarget[] = [];

  for (const doc of data.documents ?? []) {
    const uid = extractDocId(doc.name);
    if (!isValidDocId(uid)) continue;
    for (const entry of extractFcmTokenEntries(doc)) {
      if (seenTokens.has(entry.token)) continue;
      seenTokens.add(entry.token);
      targets.push({ uid, deviceKey: entry.deviceKey, token: entry.token });
    }
  }

  return {
    targets,
    nextPageToken: data.nextPageToken?.trim() || null,
  };
}

export async function countCollectionDocs(
  env: Env,
  accessToken: string,
  collection: 'users' | 'couples' | 'supporters' | 'feedback'
): Promise<number> {
  const url = `${docBaseUrl(env)}:runAggregationQuery`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredAggregationQuery: {
        structuredQuery: {
          from: [{ collectionId: collection }],
        },
        aggregations: [{ alias: 'total', count: {} }],
      },
    }),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Firestore COUNT ${collection} failed (${response.status}): ${errText}`);
  }

  const rows = (await response.json()) as Array<{
    result?: {
      aggregateFields?: {
        total?: { integerValue?: string };
      };
    };
  }>;
  const raw = rows[0]?.result?.aggregateFields?.total?.integerValue;
  const parsed = raw ? Number(raw) : 0;
  return Number.isFinite(parsed) && parsed >= 0 ? parsed : 0;
}

export async function deleteUserAccountPermanently(
  env: Env,
  uid: string
): Promise<{ cleanedCoupleId?: string }> {
  if (!isValidDocId(uid)) {
    throw new Error('Invalid uid');
  }
  const firestoreToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const unpairResult = await unpairCoupleForUser(env, uid);
  await deleteDocument(env, firestoreToken, 'users', uid);

  // Permanently delete Firebase Auth record via Identity Toolkit Admin REST
  const authAdminToken = await getGoogleAccessToken(env, [IDENTITY_TOOLKIT_SCOPE]);
  const deleteUrl = `https://identitytoolkit.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/accounts:delete`;
  const resp = await fetch(deleteUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${authAdminToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ localId: uid }),
  });

  if (!resp.ok && resp.status !== 404) {
    const errText = await resp.text();
    throw new Error(`IdentityToolkit delete failed (${resp.status}): ${errText}`);
  }
  await resp.body?.cancel();
  return { cleanedCoupleId: unpairResult.cleanedCoupleId };
}
