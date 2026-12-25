import { getGoogleAccessToken, GOOGLE_COMBINED_SCOPES } from './google_oauth';
import type { Env, FcmNotificationPayload, FcmSendResult } from './types';

const DEFAULT_APP_ORIGIN = 'https://brb.mhmmditto.my.id';
export const ANDROID_NOTIFICATION_CHANNEL_ID = 'brb_checkins';

export function isUnregisteredFcmResponse(status: number, body: string): boolean {
  if (status === 404) return true;
  if (body.includes('UNREGISTERED')) return true;
  if (status === 400 && body.includes('registration token is not a valid')) {
    return true;
  }
  return false;
}

export async function sendFcmNotification(
  env: Env,
  payload: FcmNotificationPayload
): Promise<FcmSendResult> {
  const accessToken = await getGoogleAccessToken(env, GOOGLE_COMBINED_SCOPES);
  const endpoint = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/messages:send`;

  const appOrigin = (env.ALLOWED_ORIGIN || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const action = payload.action ?? 'home';
  const tag = payload.tag ?? 'brb-notification';
  const clickLink =
    action === 'extend'
      ? `${appOrigin}/?action=extend`
      : action === 'photo'
      ? `${appOrigin}/?action=photo`
      : action === 'update'
      ? `${appOrigin}/?action=update`
      : `${appOrigin}/`;

  const safeImageUrl =
    payload.imageUrl && payload.imageUrl.startsWith('https://')
      ? payload.imageUrl
      : undefined;

  const mergedData: Record<string, string> = {
    ...(payload.extraData ?? {}),
    title: payload.title,
    body: payload.body,
    action,
    tag,
    ...(safeImageUrl ? { imageUrl: safeImageUrl } : {}),
  };

  // Web/iOS PWA stays data-only so native SW 'push' listener reliably calls showNotification()
  // with renotify: true; Android receives native high-priority notification on brb_checkins channel.
  const message = {
    message: {
      token: payload.token,
      data: mergedData,
      android: {
        priority: 'HIGH',
        notification: {
          title: payload.title,
          body: payload.body,
          tag,
          sound: 'default',
          channel_id: ANDROID_NOTIFICATION_CHANNEL_ID,
          ...(safeImageUrl ? { image: safeImageUrl } : {}),
        },
      },
      webpush: {
        headers: {
          Urgency: 'high',
          TTL: '3600',
        },
        fcm_options: {
          link: clickLink,
        },
      },
    },
  };

  const response = await fetch(endpoint, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(message),
  });

  const body = await response.text();
  return {
    ok: response.ok,
    status: response.status,
    body,
    isUnregistered: !response.ok && isUnregisteredFcmResponse(response.status, body),
  };
}
