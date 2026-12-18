// Measures web build load time in Edge/Chrome (puppeteer-core): navigation -> game prints DUNE_READY.
// Serves build/web with brotli (like itch.io/CDNs do). Usage: node measure.js [--runs=3] [--profile=none|4g|3g] [--mobile]
const http = require('http'), fs = require('fs'), path = require('path'), zlib = require('zlib');
const puppeteer = require('puppeteer-core');
const root = path.resolve(__dirname, '../../build/web');
const args = Object.fromEntries(process.argv.slice(2).map(a => { const [k, v] = a.replace(/^--/, '').split('='); return [k, v ?? true]; }));
const runs = parseInt(args.runs || '3');
const mime = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const cache = {};
function body(f, enc) { const k = f + enc; if (!cache[k]) { const b = fs.readFileSync(f); cache[k] = enc === 'br' ? zlib.brotliCompressSync(b, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 5 } }) : enc === 'gzip' ? zlib.gzipSync(b, { level: 6 }) : b; } return cache[k]; }
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]); if (p === '/') p = '/index.html';
  const f = path.join(root, p);
  if (!f.startsWith(root) || !fs.existsSync(f)) { res.writeHead(404); return res.end(); }
  const ae = String(req.headers['accept-encoding'] || ''); const enc = ae.includes('br') ? 'br' : ae.includes('gzip') ? 'gzip' : 'identity';
  const out = body(f, enc); const h = { 'Content-Type': mime[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store', 'Content-Length': out.length }; if (enc !== 'identity') h['Content-Encoding'] = enc;
  res.writeHead(200, h); res.end(out);
});
const profiles = { none: null, '4g': { download: 9e6 / 8, upload: 3e6 / 8, latency: 40 }, '3g': { download: 1.6e6 / 8, upload: 0.75e6 / 8, latency: 150 } };
const edge = ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Google/Chrome/Application/chrome.exe'].find(fs.existsSync);
(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  const results = [];
  for (let i = 0; i < runs; i++) {
    const browser = await puppeteer.launch({ executablePath: edge, headless: 'new', args: ['--no-sandbox', '--use-gl=angle', '--enable-unsafe-swiftshader'] });
    const page = await browser.newPage();
    if (args.mobile) { await page.emulate({ viewport: { width: 915, height: 412, deviceScaleFactor: 2.6, isMobile: true, hasTouch: true, isLandscape: true }, userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36' }); }
    const client = await page.createCDPSession();
    await client.send('Network.enable'); await client.send('Network.setCacheDisabled', { cacheDisabled: true });
    const prof = profiles[args.profile || 'none'];
    if (prof) await client.send('Network.emulateNetworkConditions', { offline: false, downloadThroughput: prof.download, uploadThroughput: prof.upload, latency: prof.latency });
    if (args.cpu) await client.send('Emulation.setCPUThrottlingRate', { rate: parseFloat(args.cpu) });
    let t0 = 0, ready = null, errors = [];
    page.on('console', m => { const t = m.text(); if (args.debug) console.error('[console]', m.type(), t.slice(0, 200)); if (t.startsWith('DUNE_READY')) ready = Date.now() - t0; if (m.type() === 'error') errors.push(t.slice(0, 160)); });
    page.on('pageerror', e => errors.push('pageerror: ' + String(e).slice(0, 160)));
    t0 = Date.now();
    await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: 'domcontentloaded' });
    const deadline = Date.now() + (parseInt(args.timeout || '90') * 1000);
    while (ready === null && Date.now() < deadline) await new Promise(r => setTimeout(r, 100));
    results.push({ ready_ms: ready, errors: errors.length, first_error: errors[0] || '' });
    if (i === 0 && args.shot) await page.screenshot({ path: args.shot });
    results[results.length - 1].encoding_used = 'negotiated';
    await browser.close();
  }
  if (args.shot) { /* screenshot taken in first run */ }
  const ok = results.filter(r => r.ready_ms !== null).map(r => r.ready_ms).sort((a, b) => a - b);
  console.log(JSON.stringify({ browser: edge, profile: args.profile || 'none', mobile: !!args.mobile, cpu: args.cpu || 1, runs: results, median_ms: ok.length ? ok[Math.floor(ok.length / 2)] : null }));
  server.close();
})();
