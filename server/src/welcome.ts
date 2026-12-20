import { onCall } from './runtime';
import { logger } from './runtime';
import { db, fail, FieldValue, requireUid, Timestamp, UserDoc } from './common';

/** Gift pigeons in the welcome box every new account opens. */
export const WELCOME_GIFT = 10;
/** Days a new account may fly the gold pigeon (otherwise a VIP colour), counted from opening the box. */
export const WELCOME_GOLD_DAYS = 7;
/** First-week gifts: day of the week (day 1 is the sign-up day) → gift pigeons. Day 7 also earns the "postman" badge. */
export const WELCOME_DAYS: Record<number, number> = { 2: 2, 4: 3, 7: 5 };
/** A gift not opened by then is gone. */
const LAST_DAY = 10;
const DAY = 864e5;

/** Marks a brand-new account for the welcome week; the gifts themselves come when the box is opened. */
export function welcomeStart(now = Date.now()) {
  return { welcomeAt: Timestamp.fromMillis(now), welcomeDays: [] as number[] };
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

/** What is waiting in the gift box right now: the welcome pack and any first-week days not yet opened. */
export function giftsDue(u: Partial<UserDoc>, now = Date.now()) {
  const day = welcomeDay(u, now);
  const claimed = new Set<number>(((u as any).welcomeDays ?? []) as number[]);
  if (!day || day > LAST_DAY) return { day, pack: false, days: [] as number[], pigeons: 0, claimed };
  const pack = !(u as any).welcomeOpened;
  const days = Object.keys(WELCOME_DAYS).map(Number).filter(d => d <= day && !claimed.has(d));
  const pigeons = (pack ? WELCOME_GIFT : 0) + days.reduce((a, d) => a + WELCOME_DAYS[d], 0);
  return { day, pack, days, pigeons, claimed };
}

function nextGift(day: number, claimed: Set<number>) {
  const next = Object.keys(WELCOME_DAYS).map(Number).find(d => d > day && !claimed.has(d));
  return next ? { nextDay: next, nextPigeons: WELCOME_DAYS[next] } : {};
}

/** Called when the app opens: is there a gift box to show? Changes nothing. */
export const welcomeCheckIn = onCall(async req => {
  const uid = requireUid(req);
  const s = await db().doc(`users/${uid}`).get();
  if (!s.exists) fail('no_profile');
  const g = giftsDue(s.data() as UserDoc);
  return { day: g.day, pack: g.pack, days: g.days, pigeons: g.pigeons, postman: g.days.includes(7), ...nextGift(g.day, g.claimed) };
});

/** The person tapped the gift box: hand out everything in it. Opening twice gives nothing more. */
export const openGift = onCall(async req => {
  const uid = requireUid(req);
  const ref = db().doc(`users/${uid}`);
  let out: Record<string, unknown> = {};
  await db().runTransaction(async tx => {
    const s = await tx.get(ref);
    if (!s.exists) fail('no_profile');
    const u = s.data() as UserDoc;
    const g = giftsDue(u);
    if (!g.pigeons) { out = { pigeons: 0, pack: false, gold: false, postman: false }; return; }
    const now = Date.now();
    tx.update(ref, {
      giftPigeons: FieldValue.increment(g.pigeons),
      ...(g.days.length ? { welcomeDays: FieldValue.arrayUnion(...g.days) } : {}),
      ...(g.pack ? { welcomeOpened: Timestamp.fromMillis(now), goldUntil: Timestamp.fromMillis(now + WELCOME_GOLD_DAYS * DAY), 'settings.pigeonColor': 'gold' } : {}),
    });
    g.days.forEach(d => g.claimed.add(d));
    out = { pigeons: g.pigeons, pack: g.pack, gold: g.pack, goldDays: WELCOME_GOLD_DAYS, postman: g.days.includes(7), ...nextGift(g.day, g.claimed) };
  });
  if ((out.pigeons as number) > 0) logger.info('gift opened', { uid, ...out });
  return out;
});
