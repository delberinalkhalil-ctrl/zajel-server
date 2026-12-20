import { test } from 'node:test';
import assert from 'node:assert/strict';
import { distanceKm, flightMs, coarse, validLatLon } from '../geo';
import { checkText, normalize } from '../moderation';
import { fromGoogleLang, toGoogleLang, isLang, LANGS } from '../config';
import { fmt } from '../notify';
import { numericUid, playAccountId } from '../common';

test('distance Baghdad to Toronto is about 9,700 km', () => {
  const km = distanceKm({ lat: 33.31, lon: 44.36 }, { lat: 43.65, lon: -79.38 });
  assert.ok(km > 9500 && km < 9900, String(km));
});

test('flight time is clamped and fast pigeons take 30 minutes', () => {
  assert.equal(flightMs(0, false), 3000);
  assert.ok(flightMs(10, false) >= 3000 && flightMs(10, false) < 3100);
  assert.equal(flightMs(20015, false), 15000);
  assert.equal(flightMs(40000, false), 15000);
  assert.ok(flightMs(9000, false) > 8000 && flightMs(9000, false) < 9000);
  assert.equal(flightMs(9000, true), 3000);
});

test('coordinates are stored at city precision', () => {
  assert.equal(coarse(33.31234), 33.3);
  assert.ok(validLatLon({ lat: 1, lon: 2 }));
  assert.ok(!validLatLon({ lat: 91, lon: 2 }));
  assert.ok(!validLatLon(null));
});

test('text checks block links and phone numbers only when strict', () => {
  assert.equal(checkText('', 400, true), 'empty');
  assert.equal(checkText('a'.repeat(401), 400, true), 'too_long');
  assert.equal(checkText('see t.me/abc', 400, true), 'link');
  assert.equal(checkText('call +964 770 123 4567', 400, true), 'phone');
  assert.equal(checkText('call +964 770 123 4567', 400, false), null);
  assert.equal(checkText('مرحباً من بغداد', 400, true), null);
  assert.equal(checkText('hello friend.com', 400, true), 'link');
  assert.equal(normalize('  a \n\n\n\n b  '), 'a \n\n b');
});

test('language codes', () => {
  assert.equal(LANGS.length, 15);
  assert.ok(isLang('ku') && !isLang('xx'));
  assert.equal(toGoogleLang('zh'), 'zh-CN');
  assert.equal(fromGoogleLang('zh-TW'), 'zh');
  assert.equal(fromGoogleLang('iw'), 'he');
  assert.equal(fromGoogleLang('pt-BR'), 'pt');
});

test('every push text exists in every language', () => {
  for (const l of LANGS) {
    for (const k of ['landed_t', 'landed_b', 'caught_t', 'caught_b', 'call_t', 'voice', 'video', 'expired_t', 'expired_b'] as const) {
      const s = fmt(l, k, { city: 'X', country: 'Y', name: 'Z' });
      assert.ok(s && !s.includes('{'), `${l}.${k}`);
    }
  }
});

test('ids are stable', () => {
  assert.equal(numericUid('abc'), numericUid('abc'));
  assert.ok(numericUid('abc') >= 1 && numericUid('abc') < 2 ** 31);
  assert.equal(playAccountId('u1').length, 64);
});

import { cleanName, imageExt, isChatMediaUrl, mediaExt } from '../media';

test('media: images are recognised by their bytes, not their name', () => {
  const jpg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(20)]);
  const png = Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), Buffer.alloc(20)]);
  const fake = Buffer.from('<?php echo 1; ?>  padding padding');
  assert.equal(imageExt(jpg), 'jpg');
  assert.equal(imageExt(png), 'png');
  assert.equal(imageExt(fake), null);
  assert.equal(mediaExt('image', fake, 'photo.jpg', 'image/jpeg'), null);
});

test('media: only harmless file types are stored', () => {
  const b = Buffer.alloc(32);
  assert.equal(mediaExt('file', b, 'report.PDF', ''), 'pdf');
  assert.equal(mediaExt('file', b, 'shell.php', ''), null);
  assert.equal(mediaExt('file', b, 'page.html', ''), null);
  assert.equal(mediaExt('file', b, 'image.svg', ''), null);
  assert.equal(mediaExt('file', b, 'app.apk', ''), null);
  assert.equal(mediaExt('file', b, 'noext', ''), null);
  assert.equal(mediaExt('audio', b, 'voice.m4a', ''), 'm4a');
  assert.equal(mediaExt('audio', b, 'voice', 'audio/mp4'), 'm4a');
  assert.equal(mediaExt('audio', b, 'x.php', 'text/html'), null);
});

test('media: links must point to this chat', () => {
  process.env.MEDIA_URL = 'https://example.com/media';
  const ok = 'https://example.com/media/chat/abc123/0123456789abcdef01234567.jpg';
  assert.equal(isChatMediaUrl('abc123', ok), true);
  assert.equal(isChatMediaUrl('other1', ok), false);
  assert.equal(isChatMediaUrl('abc123', 'https://evil.com/media/chat/abc123/0123456789abcdef01234567.jpg'), false);
  assert.equal(isChatMediaUrl('abc123', 'https://example.com/media/chat/abc123/../x.jpg'), false);
  assert.equal(cleanName('../../etc/passwd'), 'passwd');
  assert.equal(cleanName('my "report" <v2>.pdf'), 'my report v2.pdf');
});

test('limits: one person cannot flood calls, and uploads are capped per day', async () => {
  const { Limiter, CALL_LIMITS, MEDIA_BYTES_PER_DAY } = await import('../limits');
  let t = 1_000_000;
  const l = new Limiter(() => t);
  const [max] = CALL_LIMITS.sendMessage;
  for (let i = 0; i < max; i++) assert.equal(l.allow('a', 'sendMessage'), true);
  assert.equal(l.allow('a', 'sendMessage'), false);
  assert.equal(l.allow('b', 'sendMessage'), true, 'other people are not affected');
  t += 61_000;
  assert.equal(l.allow('a', 'sendMessage'), true, 'the window slides');
  assert.equal(l.addBytes('a', MEDIA_BYTES_PER_DAY - 10), true);
  assert.equal(l.addBytes('a', 100), false);
  t += 864e5;
  assert.equal(l.addBytes('a', 100), true, 'a new day starts fresh');
});

test('welcome week: day counting and pack', async () => {
  const { welcomeDay, welcomePack, WELCOME_GIFT, WELCOME_DAYS } = await import('../welcome');
  const now = Date.UTC(2026, 11, 20, 12);
  const pack = welcomePack(now);
  assert.equal(pack.giftPigeons, WELCOME_GIFT);
  assert.equal(pack.goldUntil.toMillis() - now, 7 * 864e5);
  assert.equal(welcomeDay(pack as any, now), 1);
  assert.equal(welcomeDay(pack as any, now + 864e5), 2);
  assert.equal(welcomeDay(pack as any, now + 6.5 * 864e5), 7);
  assert.equal(welcomeDay({} as any, now), 0);
  assert.deepEqual(Object.keys(WELCOME_DAYS).map(Number), [2, 4, 7]);
});
