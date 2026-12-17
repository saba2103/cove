// Loads a URL in headless Chrome over the DevTools protocol (Node's built-in
// WebSocket, nothing to install), prints every console line, and waits for
// the expected text on the first screen.
// Usage: node tool/web_smoke.mjs <chrome> <url> <timeoutSec> <text>[|<text>...]
// Exit 0: a text appeared and no console error. Exit 1 otherwise.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [chrome, url, timeoutSec, wanted, shot] = process.argv.slice(2);
const texts = wanted.split('|');
const profile = mkdtempSync(join(tmpdir(), 'cove-smoke-'));
const proc = spawn(chrome, [
  '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`,
  '--no-first-run', '--no-default-browser-check', '--window-size=393,852',
  'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe'] });

const wsUrl = await new Promise((resolve, reject) => {
  let buf = '';
  proc.stderr.on('data', (d) => {
    buf += d;
    const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
    if (m) resolve(m[1]);
  });
  setTimeout(() => reject(new Error('Chrome did not start')), 15000);
});
const browserWs = new WebSocket(wsUrl);
await new Promise((r) => browserWs.addEventListener('open', r));

let id = 0;
const pending = new Map();
const errors = [];
let sessionId;
function send(method, params = {}, sid = sessionId) {
  const msg = { id: ++id, method, params };
  if (sid) msg.sessionId = sid;
  browserWs.send(JSON.stringify(msg));
  return new Promise((resolve) => pending.set(id, resolve));
}
browserWs.addEventListener('message', (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    pending.get(msg.id)(msg.result ?? msg);
    pending.delete(msg.id);
    return;
  }
  if (msg.method === 'Runtime.consoleAPICalled') {
    const text = msg.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
    console.log(`[console.${msg.params.type}] ${text}`);
    if (msg.params.type === 'error') errors.push(text);
  } else if (msg.method === 'Runtime.exceptionThrown') {
    const d = msg.params.exceptionDetails;
    const text = d.exception?.description ?? d.text;
    console.log(`[exception] ${text}`);
    errors.push(text);
  } else if (msg.method === 'Log.entryAdded') {
    const e = msg.params.entry;
    console.log(`[log.${e.level}] ${e.text} ${e.url ?? ''}`);
    if (e.level === 'error') errors.push(e.text);
  }
});

const { targetId } = await send('Target.createTarget', { url: 'about:blank' }, null);
({ sessionId } = await send('Target.attachToTarget', { targetId, flatten: true }, null));
await send('Runtime.enable');
await send('Log.enable');
await send('Page.enable');
await send('Page.navigate', { url });

// Flutter draws on a canvas; its words reach the DOM through the semantics
// tree, which the hidden "Enable accessibility" placeholder switches on.
const probe = `(() => {
  const ph = document.querySelector('flt-semantics-placeholder');
  if (ph) ph.click();
  const splash = !!document.getElementById('loading-splash');
  const parts = [];
  const walk = (n) => {
    if (!n) return;
    if (n.nodeType === 3) parts.push(n.textContent);
    if (n.getAttribute) { const l = n.getAttribute('aria-label'); if (l) parts.push(l); }
    if (n.shadowRoot) walk(n.shadowRoot);
    for (const c of n.childNodes) walk(c);
  };
  walk(document.body);
  const view = !!document.querySelector('flutter-view, flt-glass-pane');
  const sodium = window.sodium ? Object.keys(window.sodium).slice(0, 4).join(',') : 'none';
  return JSON.stringify({ splash, view, sodium, text: parts.join(' ') });
})()`;

const deadline = Date.now() + Number(timeoutSec) * 1000;
let found = null;
let last = { splash: true, text: '' };
while (Date.now() < deadline) {
  const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true });
  last = JSON.parse(r.result?.value ?? '{"splash":true,"text":""}');
  found = texts.find((t) => last.text.includes(t));
  if (found && !last.splash) break;
  await new Promise((r) => setTimeout(r, 500));
}
if (shot) {
  const { data } = await send('Page.captureScreenshot', { format: 'png' });
  const { writeFileSync } = await import('node:fs');
  writeFileSync(shot, Buffer.from(data, 'base64'));
}
const exited = new Promise((r) => proc.once('exit', r));
proc.kill();
await exited;
try { rmSync(profile, { recursive: true, force: true }); } catch (_) {}

console.log(`[smoke] splash still on page: ${last.splash}; flutter view: ${last.view}; window.sodium keys: ${last.sodium}`);
console.log(`[smoke] first screen text: ${last.text.replace(/\s+/g, ' ').trim().slice(0, 300)}`);
let ok = true;
if (!found || last.splash) {
  console.log(`[smoke] FAIL: none of "${wanted}" appeared within ${timeoutSec}s`);
  ok = false;
} else {
  console.log(`[smoke] found "${found}"`);
}
if (errors.length) {
  console.log(`[smoke] FAIL: ${errors.length} console error(s)`);
  ok = false;
}
process.exit(ok ? 0 : 1);
