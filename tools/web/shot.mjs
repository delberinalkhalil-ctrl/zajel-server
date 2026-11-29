// Screenshots of the web build for checking it in CI: node shot.mjs <url> <out.png> <width> <height>
import puppeteer from 'puppeteer-core';
const [,, url, out, w = '390', h = '844'] = process.argv;
const b = await puppeteer.launch({ executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox', '--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--lang=ar'] });
const p = await b.newPage();
await p.setViewport({ width: +w, height: +h, deviceScaleFactor: 1 });
p.on('pageerror', e => console.log('PAGEERR', e.message));
p.on('console', m => { if (m.type() === 'error') console.log('CONSOLE', m.text().slice(0, 300)); });
await p.goto(url, { waitUntil: 'networkidle2', timeout: 60000 });
await new Promise(r => setTimeout(r, 9000));
await p.screenshot({ path: out, type: 'jpeg', quality: 70 });
await b.close();
