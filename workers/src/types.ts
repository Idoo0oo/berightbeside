export interface Env {
  FIREBASE_PROJECT_ID: string;
  FIREBASE_CLIENT_EMAIL: string;
  FIREBASE_PRIVATE_KEY: string;
  TELEGRAM_BOT_TOKEN?: string;
  ALLOWED_ORIGIN?: string;
  ADMIN_UID?: string;
  BAGIBAGI_WEBHOOK_SECRET?: string;
  ADMIN_BROADCAST_SECRET?: string;
  GITHUB_REPO?: string;
  CLOUDINARY_CLOUD_NAME?: string;
  CLOUDINARY_API_KEY?: string;
  CLOUDINARY_API_SECRET?: string;
  PHOTO_PREVIEW_SECRET?: string;
}

export type NudgeIntensity = 'gentle' | 'normal' | 'firm';

export interface FcmNotificationPayload {
  token: string;
  title: string;
  body: string;
  action?: 'home' | 'extend' | 'photo' | 'update';
  tag?: string;
  imageUrl?: string;
  extraData?: Record<string, string>;
}

export interface FcmSendResult {
  ok: boolean;
  status: number;
  body: string;
  isUnregistered: boolean;
}

export interface QuietHoursConfig {
  enabled: boolean;
  startHour: number;
  startMinute: number;
  endHour: number;
  endMinute: number;
  /** Legacy hour offset (kept for backwards compatibility; prefer timezoneOffsetMinutes). */
  timezoneOffsetHours?: number;
  /** Dynamic UTC offset in minutes (e.g. +420 for WIB, +480 for WITA, +540 for WIT). */
  timezoneOffsetMinutes?: number;
}

export interface MemberNudgeSnapshot {
  nowMs: number;
  mode: 'idle' | 'heads_up';
  etaMs: number | null;
  lastCheckInMs: number;
  currentNudgeLevel: 0 | 1 | 2 | 3;
  lastNudgeMs: number | null;
  pausedUntilMs: number | null;
  idleNudgeEnabled: boolean;
  idleNudgeHours: number;
  intensity?: NudgeIntensity;
  quietHours: QuietHoursConfig;
}

export interface NudgeDecision {
  shouldNotify: boolean;
  nextLevel: 0 | 1 | 2 | 3;
  reason: 'eta' | 'idle' | null;
  title?: string;
  body?: string;
}
