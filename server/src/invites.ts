import { onCall } from './runtime';
import { logger } from './runtime';
import { bad, db, fail, FieldValue, requireUid, Timestamp, UserDoc } from './common';
import { fmt, pushTo } from './notify';

/** Gift pigeons each side gets when a new person joins with an invite code. */
export const INVITE_GIFT = 5;
/** Invites that still earn the inviter a gift (more are counted, without a gift). */
export const INVITE_REWARD_CAP = 20;
/** A new account can enter a code during its first week. */
export const INVITE_WINDOW_DAYS = 7;

// No 0/O or 1/I, so codes are easy to read out and type.
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const randomCode = () => Array.from({ length: 6 }, () => ALPHABET[Math.floor(Math.random() * ALPHABET.length)]).join('');
export const cleanCode = (v: unknown) => String(v ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 10);

/** Returns my invite code (made on first use), how many joined with it, and whether I can still enter someone's code. */
export const myInvite = onCall(async req => {
  const uid = requireUid(req);
  const ref = db().doc(`users/${uid}`);
  const snap = await ref.get();
  if (!snap.exists) fail('no_profile');
  const u = snap.data() as UserDoc;
  let code = typeof u.inviteCode === 'string' ? u.inviteCode : '';
  if (!code) {
    for (let i = 0; i < 6 && !code; i++) {
      const c = randomCode();
      const taken = await db().doc(`invites/${c}`).get();
      if (!taken.exists) {
        await db().doc(`invites/${c}`).create({ uid, createdAt: Timestamp.now() }).then(() => { code = c; }).catch(() => undefined);
      }
    }
    if (!code) fail('try_again');
    await ref.update({ inviteCode: code });
  }
  const created = u.createdAt?.toMillis?.() ?? 0;
  const canRedeem = !u.invitedBy && Date.now() - created < INVITE_WINDOW_DAYS * 864e5;
  return { code, invites: Number(u.invites ?? 0), gift: INVITE_GIFT, canRedeem };
});

/** A new account enters a friend's code: both get gift pigeons. Once per account, during its first week. */
export const redeemInvite = onCall(async req => {
  const uid = requireUid(req);
  const code = cleanCode(req.data?.code);
  if (code.length < 4) bad('bad_code');
  const inv = await db().doc(`invites/${code}`).get();
  if (!inv.exists) bad('bad_code');
  const from = String(inv.data()!.uid);
  if (from === uid) bad('own_code');

  const meRef = db().doc(`users/${uid}`);
  const himRef = db().doc(`users/${from}`);
  let rewarded = false;
  let inviter!: UserDoc;
  await db().runTransaction(async tx => {
    const [m, h] = await Promise.all([tx.get(meRef), tx.get(himRef)]);
    if (!m.exists) fail('no_profile');
    if (!h.exists) bad('bad_code');
    const me = m.data() as UserDoc;
    inviter = h.data() as UserDoc;
    if (me.invitedBy) fail('already_invited');
    if (Date.now() - (me.createdAt?.toMillis?.() ?? 0) > INVITE_WINDOW_DAYS * 864e5) fail('invite_too_late');
    if (inviter.banned) bad('bad_code');
    rewarded = Number(inviter.invites ?? 0) < INVITE_REWARD_CAP;
    tx.update(meRef, { invitedBy: from, giftPigeons: FieldValue.increment(INVITE_GIFT) });
    tx.update(himRef, { invites: FieldValue.increment(1), ...(rewarded ? { giftPigeons: FieldValue.increment(INVITE_GIFT) } : {}) });
  });
  logger.info('invite redeemed', { uid, from, rewarded });
  if (rewarded) {
    await pushTo(from, { title: fmt(inviter.lang, 'invite_t'), body: fmt(inviter.lang, 'invite_b', { n: String(INVITE_GIFT) }), data: { type: 'gift' } }, 'system');
  }
  return { ok: true, gift: INVITE_GIFT };
});
