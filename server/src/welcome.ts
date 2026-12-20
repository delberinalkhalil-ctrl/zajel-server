import { onCall } from './runtime';
import { logger } from './runtime';
import { db, fail, FieldValue, requireUid, Timestamp, UserDoc } from './common';

/** Gift pigeons every new account gets at sign-up. */
export const WELCOME_GIFT = 10;
/** Days a new account may fly the gold pigeon (otherwise a VIP colour). */
export const WELCOME_GOLD_DAYS = 7;
/** First-week rewards: day of the week (day 1 is the sign-up day) → gift pigeons. Day 7 also earns the "postman" badge. */
export const WELCOME_DAYS: Record<number, number> = { 2: 2, 4: 3, 7: 5 };
const DAY = 864e5;

/** What a brand-new account gets, merged into its first users document. */
export function welcomePack(now = Date.now()) {
  return {
    giftPigeons: WELCOME_GIFT,
    welcomeAt: Timestamp.fromMillis(now),
    goldUntil: Timestamp.fromMillis(now + WELCOME_GOLD_DAYS * DAY),
    welcomeDays: [] as number[],
  };
}

export const hasGold = (u: Partial<UserDoc>) => {
  const g = (u as any).goldUntil as Timestamp | undefined;
  return !!g && g.toMillis() > Date.now();
};

/** Day of the first week the account is on (1 = sign-up day), or 0 when it has no welcome week. */
export function welcomeDay(u: Partial<UserDoc>, now = Date.now()) {
  const at = ((u as any).welcomeAt as Timestamp | undefined)?.toMillis?.();
  if (!at) return 0;
  return Math.floor((now - at) / DAY) + 1;
}

/**
 * Called when the app opens. Hands out the first-week rewards that are due and not yet given
 * (a missed day is still given later in the week), and says what comes next.
 */
export const welcomeCheckIn = onCall(async req => {
  const uid = requireUid(req);
  const ref = db().doc(`users/${uid}`);
  let out: Record<string, unknown> = { rewards: [] };
  await db().runTransaction(async tx => {
    const s = await tx.get(ref);
    if (!s.exists) fail('no_profile');
    const u = s.data() as UserDoc;
    const day = welcomeDay(u);
    if (!day) { out = { rewards: [], active: false }; return; }
    const claimed = new Set<number>(((u as any).welcomeDays ?? []) as number[]);
    const due = Object.keys(WELCOME_DAYS).map(Number).filter(d => d <= day && day <= 7 + 3 && !claimed.has(d));
    const pigeons = due.reduce((a, d) => a + WELCOME_DAYS[d], 0);
    if (due.length) {
      tx.update(ref, { giftPigeons: FieldValue.increment(pigeons), welcomeDays: FieldValue.arrayUnion(...due) });
      due.forEach(d => claimed.add(d));
    }
    const next = Object.keys(WELCOME_DAYS).map(Number).find(d => d > day && !claimed.has(d));
    out = {
      active: day <= 7, day, rewards: due.map(d => ({ day: d, pigeons: WELCOME_DAYS[d] })), pigeons,
      postman: due.includes(7), ...(next ? { nextDay: next, nextPigeons: WELCOME_DAYS[next] } : {}),
    };
  });
  if ((out.pigeons as number) > 0) logger.info('welcome reward', { uid, ...out });
  return out;
});
