#!/usr/bin/env node
// Cool Head for Chrome's own load: runs a test Chrome (Chrome for Testing) holding only the extension, on a throwaway
// profile, with the mock host playing a running Cool Head, opens tabs of a local test site and brings one forward every
// 15 seconds, as a person moves between tabs, and reads the extension's own process every 5 seconds. Judges its CPU
// against Cool Head's own limits, read from Sources/CoolHeadCore/Overhead.swift so they're written in one place, and
// prints its memory, which has no limit of its own yet. Never touches your own Chrome.
//   CFT=<Chrome for Testing binary> node tools/measure-load.mjs <scratch folder> [seconds] [tabs]
// On Linux CI, CFT_NO_SANDBOX=1 adds --no-sandbox, which the runner's kernel needs; the profile only opens local pages.
import { spawn, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const EXT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const ROOT = path.resolve(EXT, '../..');
const ID = 'idncmcjhcnoknfiomdkjidgmjkglmghl';
const CFT = process.env.CFT;
const [scratchArg, secondsArg = '300', tabsArg = '10'] = process.argv.slice(2);
const SECONDS = Number(secondsArg), TABS = Number(tabsArg);
if (!CFT || !scratchArg || !Number.isFinite(SECONDS) || SECONDS < 60 || !Number.isInteger(TABS) || TABS < 1 || TABS > 50) {
  console.error('Usage: CFT=<Chrome for Testing binary> node tools/measure-load.mjs <scratch folder> [seconds, 60 or more] [tabs, 1 to 50]');
  process.exit(2);
}
const SCRATCH = path.resolve(scratchArg);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Cool Head's limits, from the one place they're written; a missing one is an error, never a default
function limit(name) {
  const m = fs.readFileSync(path.join(ROOT, 'Sources/CoolHeadCore/Overhead.swift'), 'utf8')
    .match(new RegExp(`public static let ${name} = ([0-9.]+)\\s*$`, 'm'));
  const v = m ? Number(m[1]) : NaN;
  if (!Number.isFinite(v) || v <= 0) { console.error(`Could not read ${name} from Overhead.swift.`); process.exit(1); }
  return v;
}
const AVERAGE = limit('averageCPU'), MINUTE = limit('minuteCPU');

// a local test site; nothing leaves the machine
const server = http.createServer((req, res) => {
  const n = (new URL(req.url, 'http://127.0.0.1').searchParams.get('n') || '0').replace(/[^0-9]/g, '');
  res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
  res.end(`<!doctype html><meta charset="utf-8"><title>Page ${n}</title><p>Test page ${n}</p>`);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${server.address().port}`;

// a throwaway profile with the mock host in its own folder, never in ~/Library
const data = path.join(SCRATCH, `cft-load-${process.pid}`);
fs.mkdirSync(path.join(data, 'NativeMessagingHosts'), { recursive: true });
const scenarioFile = path.join(SCRATCH, `mock-load-${process.pid}.json`);
fs.writeFileSync(scenarioFile, JSON.stringify({ app: 'running', memory: 'fine', everyMs: 10000 }));
fs.writeFileSync(path.join(data, 'NativeMessagingHosts', 'io.github.thephildiamond.coolhead.json'), JSON.stringify({
  name: 'io.github.thephildiamond.coolhead', description: 'Mock Cool Head link host, for tests',
  path: path.join(EXT, 'tools/mock-host.mjs'), type: 'stdio', allowed_origins: [`chrome-extension://${ID}/`],
}));
// Chrome's own built-in extensions are turned off, so the one extension process is ours
const chrome = spawn(CFT, [`--user-data-dir=${data}`, `--load-extension=${EXT}`, `--disable-extensions-except=${EXT}`,
  '--disable-component-extensions-with-background-pages', '--remote-debugging-port=0', '--no-proxy-server', '--no-first-run',
  '--no-default-browser-check', '--headless=new', ...(process.env.CFT_NO_SANDBOX ? ['--no-sandbox'] : []), 'about:blank'],
{ env: { ...process.env, COOLHEAD_MOCK_FILE: scenarioFile, PATH: `${path.dirname(process.execPath)}:${process.env.PATH}` },
  stdio: 'ignore', detached: true });
// Chrome and every process it starts are in a group of their own, so all of them end with it
const quit = () => { try { process.kill(-chrome.pid, 'SIGKILL'); } catch { /* gone */ } server.close(); };
process.on('exit', quit);
for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(sig, () => { quit(); process.exit(130); });

async function waitFor(what, fn, ms = 30000) {
  const end = Date.now() + ms;
  while (Date.now() < end) { const v = await fn().catch(() => null); if (v) return v; await sleep(250); }
  console.error(`Timed out waiting for ${what}.`);
  process.exit(1);
}
const port = await waitFor('Chrome to start', async () => {
  const f = path.join(data, 'DevToolsActivePort');
  return fs.existsSync(f) ? fs.readFileSync(f, 'utf8').split('\n')[0] : null;
});
const json = (p, method = 'GET') => fetch(`http://127.0.0.1:${port}${p}`, { method }).then((r) => r.json());
await waitFor('the extension to start', async () => (await json('/json/list')).find((t) => t.type === 'service_worker' && t.url.startsWith(`chrome-extension://${ID}/`)));

// the extension's processes: this Chrome's descendants started with --extension-process
function extensionPids() {
  const rows = execFileSync('ps', ['-A', '-o', 'pid=,ppid=,args='], { encoding: 'utf8', maxBuffer: 1 << 24 }).split('\n')
    .map((l) => l.trim().match(/^(\d+)\s+(\d+)\s+(.*)$/)).filter(Boolean).map((m) => ({ pid: +m[1], ppid: +m[2], args: m[3] }));
  const mine = new Set([chrome.pid]);
  for (let grew = true; grew;) { grew = false; for (const p of rows) if (!mine.has(p.pid) && mine.has(p.ppid)) { mine.add(p.pid); grew = true; } }
  return rows.filter((p) => mine.has(p.pid) && p.args.includes('--extension-process')).map((p) => p.pid);
}
// one process's CPU seconds and memory, from /proc on Linux, from ps on a Mac; null when it can't be read
const TICK = process.platform === 'linux' ? Number(execFileSync('getconf', ['CLK_TCK'], { encoding: 'utf8' })) : 0;
function usage(pid) {
  try {
    if (process.platform === 'linux') {
      const stat = fs.readFileSync(`/proc/${pid}/stat`, 'utf8');
      const f = stat.slice(stat.lastIndexOf(')') + 2).split(' ');
      const status = fs.readFileSync(`/proc/${pid}/status`, 'utf8');
      const kb = (k) => Number(status.match(new RegExp(`${k}:\\s+(\\d+) kB`))?.[1] ?? NaN);
      return { cpu: (Number(f[11]) + Number(f[12])) / TICK, memory: kb('VmRSS') * 1024, peak: kb('VmHWM') * 1024 };
    }
    // a Mac: ps gives CPU time as [hours:]minutes:seconds and memory in kilobytes
    const [time, rss] = execFileSync('ps', ['-o', 'time=,rss=', '-p', String(pid)], { encoding: 'utf8' }).trim().split(/\s+/);
    const cpu = time.split(':').map(Number).reduce((a, x) => a * 60 + x, 0);
    return { cpu, memory: Number(rss) * 1024, peak: Number(rss) * 1024 };
  } catch { return null; }
}

// tabs opened in the background, then one brought forward every 15 seconds
const tabs = [];
for (let i = 0; i < TABS; i++) tabs.push(await json(`/json/new?${encodeURIComponent(`${BASE}/page?n=${i}`)}`, 'PUT'));
const readings = [];           // { t, used }: CPU seconds the extension had used since the first reading
const last = new Map();        // pid -> its CPU seconds when last read
const seen = new Set();
// unread: readings where a process of the extension was running but could not be read; one that ended between the list
// and its reading is gone, not unread, as when the extension's process starts again
let used = 0, unread = 0, peak = 0, memory = 0, front = 0, next = 0, lastFound = false;
const alive = (pid) => { try { process.kill(pid, 0); return true; } catch (e) { return e.code === 'EPERM'; } };
const began = performance.now();
for (;;) {
  const t = (performance.now() - began) / 1000;
  const pids = extensionPids();
  let mem = 0;
  for (const pid of pids) {
    const u = usage(pid);
    if (!u || !Number.isFinite(u.cpu) || !Number.isFinite(u.memory)) { if (alive(pid)) unread++; continue; }
    // one read before counts what it used since; one new after the first reading counts all it used
    if (last.has(pid)) used += Math.max(0, u.cpu - last.get(pid)); else if (readings.length) used += u.cpu;
    last.set(pid, u.cpu);
    seen.add(pid);
    mem += u.memory;
  }
  // the most at once: the processes' memory added up at each reading
  memory = mem;
  peak = Math.max(peak, mem);
  lastFound = pids.length > 0;
  readings.push({ t, used });
  if (t >= SECONDS) break;
  if (t >= next) { await json(`/json/activate/${tabs[front++ % tabs.length].id}`).catch(() => null); next += 15; }
  await sleep(5000);
}
const span = readings.at(-1).t - readings[0].t;
const average = readings.at(-1).used / span;
let minute = null;
for (let i = 0; i < readings.length; i++) {
  const j = readings.findIndex((r, k) => k > i && r.t - readings[i].t >= 59.5);
  if (j < 0) break;
  minute = Math.max(minute ?? 0, (readings[j].used - readings[i].used) / (readings[j].t - readings[i].t));
}
const pct = (x) => `${(x * 100).toFixed(2)}%`, limitPct = (x) => `${+(x * 100).toFixed(2)}%`;
const mb = (b) => `${Math.round(b / 1048576)} MB`;
console.log(`${(await json('/json/version')).Browser} on ${process.platform}, ${TABS} tabs, ${Math.round(span)} s watched, extension process ${[...seen].join(', ') || 'none'}`);
console.log(`CPU on average: ${pct(average)} of one core (limit ${limitPct(AVERAGE)})`);
console.log(`CPU in its busiest minute: ${minute === null ? 'not measured' : pct(minute)} of one core (limit ${limitPct(MINUTE)})`);
console.log(`Memory (resident): ${mb(memory)} now, ${mb(peak)} at its highest (no limit yet)`);
const why = seen.size === 0 ? 'no extension process was found.'
  : !lastFound ? 'the extension had no process at the last reading.'
    : unread ? `${unread} readings could not read the extension's process.`
    : minute === null ? 'it was watched for under a minute.' : null;
if (why) { console.log(`Not judged: ${why}`); process.exit(1); }
const over = [average >= AVERAGE && `CPU on average ${pct(average)}`, minute >= MINUTE && `CPU in its busiest minute ${pct(minute)}`].filter(Boolean);
console.log(over.length ? `Past a limit: ${over.join('; ')}.` : 'Within its CPU limits.');
process.exit(over.length ? 1 : 0);
