import { env, httpJson, logger } from './runtime';

// Translation provider, chosen by environment:
//   GOOGLE_TRANSLATE_KEY set -> Google Cloud Translation (needs a billing account)
//   DEEPL_KEY set            -> DeepL
//   otherwise                -> MyMemory (free; set MYMEMORY_EMAIL for 50,000 characters a day)
// A failure never blocks a conversation: the original text is used instead.

const MM: Record<string, string> = { zh: 'zh-CN', he: 'he', ku: 'ku', fa: 'fa', hi: 'hi' };

function chunks(text: string, max = 450): string[] {
  if (text.length <= max) return [text];
  const out: string[] = [];
  let cur = '';
  for (const part of text.split(/(?<=[.!?؟。\n])\s*/)) {
    if ((cur + ' ' + part).length > max && cur) { out.push(cur); cur = part; } else cur = cur ? cur + ' ' + part : part;
    while (cur.length > max) { out.push(cur.slice(0, max)); cur = cur.slice(max); }
  }
  if (cur) out.push(cur);
  return out;
}

async function myMemory(text: string, from: string, to: string): Promise<string> {
  const parts: string[] = [];
  for (const c of chunks(text)) {
    const u = new URL('https://api.mymemory.translated.net/get');
    u.searchParams.set('q', c);
    u.searchParams.set('langpair', `${from === AUTO ? 'Autodetect' : MM[from] ?? from}|${MM[to] ?? to}`);
    const email = env('MYMEMORY_EMAIL');
    if (email) u.searchParams.set('de', email);
    const { json: j } = await httpJson<{ responseStatus?: number | string; responseData?: { translatedText?: string } }>(u, { timeoutMs: 8000 });
    const t = j?.responseData?.translatedText;
    if (Number(j?.responseStatus) !== 200 || !t || /MYMEMORY WARNING/i.test(t)) throw new Error('mymemory ' + j.responseStatus);
    parts.push(t);
  }
  return parts.join(' ');
}

async function deepl(text: string, from: string, to: string): Promise<string> {
  const key = env('DEEPL_KEY');
  const host = key.endsWith(':fx') ? 'api-free.deepl.com' : 'api.deepl.com';
  const { status, json: j } = await httpJson<{ translations?: { text: string }[] }>(`https://${host}/v2/translate`, {
    method: 'POST', timeoutMs: 8000,
    headers: { Authorization: `DeepL-Auth-Key ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ text: [text], target_lang: to === 'pt' ? 'PT-BR' : to === 'zh' ? 'ZH-HANS' : to.toUpperCase(), ...(from === AUTO ? {} : { source_lang: from.toUpperCase() }) }),
  });
  if (!j?.translations?.[0]) throw new Error('deepl ' + status);
  return j.translations[0].text;
}

async function google(text: string, from: string, to: string): Promise<string> {
  const { status, json: j } = await httpJson<{ data?: { translations?: { translatedText: string }[] } }>(`https://translation.googleapis.com/language/translate/v2?key=${env('GOOGLE_TRANSLATE_KEY')}`, {
    method: 'POST', timeoutMs: 8000, headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ q: text, ...(from === AUTO ? {} : { source: from === 'zh' ? 'zh-CN' : from }), target: to === 'zh' ? 'zh-CN' : to, format: 'text' }),
  });
  const t = j?.data?.translations?.[0]?.translatedText;
  if (!t) throw new Error('google ' + status);
  return t;
}

const engine = () => (env('GOOGLE_TRANSLATE_KEY') ? google : env('DEEPL_KEY') ? deepl : myMemory);

/** Let the translation service find the language itself. */
export const AUTO = 'auto';
const LATIN = new Set(['en', 'fr', 'tr', 'es', 'pt', 'ku', 'de', 'it']);

/**
 * The language a message is really written in. People often keep the app in one language and
 * type in another (app in English, message in Turkish), so the sender's app language is only a
 * hint: when the letters do not fit it, the script decides, or the service detects it.
 */
export function guessSource(text: string, hint?: string): string {
  const letters = text.replace(/[\s\d\p{P}\p{S}]/gu, '');
  if (!letters) return hint || AUTO;
  const share = (re: RegExp) => (letters.match(re) ?? []).length / letters.length;
  const h = hint || '';
  if (share(/[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/g) > 0.5)
    return ['ar', 'fa'].includes(h) ? h : /[پچژگڤڕۆێە]/.test(text) ? (/[ڕۆێە]/.test(text) ? AUTO : 'fa') : 'ar';
  if (share(/[\u0590-\u05FF]/g) > 0.5) return 'he';
  if (share(/[\u0900-\u097F]/g) > 0.5) return 'hi';
  if (share(/[\u3040-\u30FF]/g) > 0.1) return AUTO;                    // Japanese kana
  if (share(/[\uAC00-\uD7AF\u1100-\u11FF]/g) > 0.5) return AUTO;       // Korean
  if (share(/[\u4E00-\u9FFF]/g) > 0.5) return 'zh';
  if (share(/[\u0400-\u04FF]/g) > 0.5) return ['ru', 'uk'].includes(h) ? h : /[іїєґ]/i.test(text) ? 'uk' : 'ru';
  if (share(/[A-Za-z\u00C0-\u024F]/g) > 0.5) return LATIN.has(h) ? h : AUTO;
  return h || AUTO;
}

const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();

/** Translate `text` into every language in `targets`; `from` is the sender's app language (a hint only). */
export async function translateAll(text: string, targets: string[], from?: string): Promise<{ src: string; tr: Record<string, string> }> {
  let src = guessSource(text, from);
  const out: Record<string, string> = {};
  for (const t of [...new Set(targets)]) {
    if (t === src) { out[t] = text; continue; }
    try {
      let r = await engine()(text, src, t);
      // Unchanged text usually means the guessed language was wrong: let the service detect it.
      if (src !== AUTO && same(r, text) && text.length > 3) r = await engine()(text, AUTO, t);
      out[t] = r;
    } catch (e) {
      logger.warn('translate failed', src, t, String(e));
      try {
        out[t] = src === AUTO ? text : await engine()(text, AUTO, t);
      } catch {
        out[t] = text;
      }
    }
  }
  if (src === AUTO) src = from || 'und';
  return { src, tr: out };
}
