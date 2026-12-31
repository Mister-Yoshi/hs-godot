#!/usr/bin/env node
/* HS Godot – het hele gewest op de ECHTE DMI (browser speelt Godot WRY na): elk baanvak heen en terug, over de HSL, stoppen en verder.
   Dezelfde berichten als scripts/rijden.gd bij scenes/gewest.tscn. node tools/test/dmi_rit.mjs --site ../mister-yoshi.github.io */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { createRequire } from "node:module"; import { execFileSync } from "node:child_process";
const { chromium } = createRequire(import.meta.url)("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", ".."), arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io"))), R = JSON.parse(fs.readFileSync(path.join(ROOT, "data", "gewest-rutledge.json"), "utf8"));
const NET = JSON.parse(execFileSync("git", ["-C", SITE, "show", "origin/hs-backups:laatste/hsnet.json"], { encoding: "utf8", maxBuffer: 1 << 28 })).net;
let fout = 0; const ok = (c, t) => { console.log((c ? "✓ " : "✗ ") + t); if (!c) fout++; };
const srv = http.createServer((q, s) => { const f = path.join(SITE, decodeURIComponent(q.url.split("?")[0])); fs.readFile(f, (e, b) => { if (e) { s.writeHead(404); return s.end(); } s.writeHead(200, { "content-type": f.endsWith(".html") ? "text/html" : f.endsWith(".js") ? "text/javascript" : "application/octet-stream" }); s.end(b); }); });
await new Promise((r) => srv.listen(0, r)); const o = { args: ["--autoplay-policy=no-user-gesture-required"] }; if (process.env.CHROME) o.executablePath = process.env.CHROME;
const b = await chromium.launch(o), ctx = await b.newContext();
await ctx.route(/^(?!http:\/\/127\.0\.0\.1)/, (r) => r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: NET } : { ok: true }) }));
await ctx.addInitScript(() => { window.__ipc = []; window.ipc = { postMessage: (s) => { const m = JSON.parse(s); if (m.hs3d === "st") window.__st = m; else window.__ipc.push(m); } }; });
const p = await ctx.newPage(), errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.goto(`http://127.0.0.1:${srv.address().port}/HS_DMI.html?hs3d=1`);
const naar = (m) => p.evaluate(`window.postMessage(${JSON.stringify(m)},location.origin)`), stand = () => p.evaluate(() => window.__st), nu = (t) => new Promise((r) => setTimeout(r, t));
await p.waitForFunction(() => window.__ipc.some((m) => m.hs3d === "ready"), null, { timeout: 20000 });
/* een rustige machinist: rijdt naar `doel` (m, zoals de DMI telt) en stopt daar */
let ingreep = false; const rijNaar = async (doel, vmax) => { await naar({ hs3d: "hold", on: 0 }); for (let i = 0; i < 1500; i++) { const s = await stand(), d = doel - s.pos; if (s.eb) ingreep = true; if (s.ack) await naar({ hs3d: "ack" });
    if (d < 12 && s.v < 0.5) return s; const w = Math.min(vmax, Math.sqrt(2 * 0.45 * Math.max(0, d - 2)) * 3.6), lv = d < 3 ? -1 : Math.max(-1, Math.min(1, (w - s.v) / 6)); await naar({ hs3d: "lv", lv }); await nu(100); } return stand(); };
const nm = Object.fromEntries(R.stations.map((q) => [q.id, q.naam])), wacht = (f) => p.waitForFunction(f, null, { timeout: 15000 });
const start = async (v, heen, extra = {}) => { const l = heen ? v.heen : v.terug, [a, b] = heen ? [v.a, v.b] : [v.b, v.a]; await p.evaluate(() => (window.__ipc = [])); await naar({ hs3d: "start", line: l.line, ...(l.line ? {} : { vrij: 1 }), dir: l.dir, from: a, to: b, train: "nimbus", lim: [], lang: "nl", ...extra }); await wacht(() => window.__ipc.some((m) => m.hs3d === "route" || m.hs3d === "err")); return p.evaluate(() => window.__ipc.find((m) => m.hs3d === "route" || m.hs3d === "err")); };
/* elk baanvak, heen en terug: neemt de DMI het aan, en is het even lang met dezelfde snelheid, spanning en beveiliging? */
let goed = 0; const mis = []; for (const v of R.vakken) for (const heen of [true, false]) { const m = await start(v, heen), g = m.segs || []; if (m.hs3d === "route" && m.stops.length === 2 && Math.abs(m.stops[1].pos - v.len) < 1 && (v.hsl ? g.length === 3 && [g[0], g[2]].every((q) => q.p === "htc" && String(q.e) === "3" && Math.abs(q.b - q.a - R.hslz) < 1) && g[1].v === v.v && String(g[1].e) === "25" && g[1].p === "hcts" : g.every((q) => q.v === v.v && String(q.e) === v.e && q.p === v.p))) goed++; else mis.push([nm[v.a], nm[v.b], heen, m]); }
ok(!mis.length, `de DMI rijdt alle ${goed} stukken (${R.vakken.length} baanvakken, heen en terug)` + (mis.length ? " mis: " + JSON.stringify(mis[0]) : ""));
/* over de HSL naar Adlersbrunn Centraal, stoppen, en verder op HTC, zoals rijweg.gd dat doet */
const vk = (a, b) => R.vakken.find((v) => (nm[v.a] === a && nm[v.b] === b) || (nm[v.a] === b && nm[v.b] === a)), H = vk("Rutledge Airport", "Adlersbrunn Centraal"), h1 = nm[H.a] === "Rutledge Airport";
await start(H, h1, { at: H.len / 2 }); await nu(400); { const q = await stand(); ok(q.lvl === "HCTS" && q.vs == 25, `midden op de HSL: ${q.lvl} en ${q.vs} kV`); }
await start(H, h1, { at: H.len - 1500, lim: [{ a: H.len - 900, b: H.len + 400, v: 80 }] }); await nu(400); let s = await stand(); ok(s.lvl === "HTC" && s.vs == 3, `bij het station: de DMI staat op ${s.lvl} en ${s.vs} kV`);
s = await rijNaar(H.len, 70); ok(Math.abs(s.pos - H.len) < 15 && !s.on, `gestopt in Adlersbrunn Centraal (${(s.pos - H.len).toFixed(1)} m), het stuk is klaar`); ok(!ingreep, "zonder ingreep van de DMI");
const V = vk("Adlersbrunn Centraal", "Turnhout"), v1 = nm[V.a] === "Adlersbrunn Centraal"; await start(V, v1, { lim: [{ a: -400, b: 600, v: 80 }] }); await nu(400); s = await stand(); ok(s.lvl === "HTC" && s.vs == 3 && s.pos < 1, `volgende stuk: ${s.lvl} en ${s.vs} kV, de DMI telt weer vanaf 0`);
await nu(1000); ok((await stand()).v < 0.5, "hij blijft staan tot het vertrek"); s = await rijNaar(300, 40); ok(s.pos > 280 && s.on && !s.eb, "en rijdt daarna weg");
/* rangeren naar het Technicentre, zoals rijweg.gd dat vraagt */
await p.evaluate(() => (window.__ipc = [])); await naar({ hs3d: "hold", on: 1 }); await naar({ hs3d: "lv", lv: -1 }); await nu(6000); await naar({ hs3d: "lv", lv: 0 }); await naar({ hs3d: "start", rang: { len: 1746, van: "Rutledge Centraal", naar: "Technicentre Rutledge" }, train: "nimbus", lang: "nl" }); await wacht(() => window.__ipc.some((m) => m.hs3d === "route" || m.hs3d === "err"));
{ const m = await p.evaluate(() => window.__ipc.find((m) => m.hs3d === "route" || m.hs3d === "err")); await nu(300); s = await stand(); ok(m.hs3d === "route" && m.stops[1].pos === 1746 && s.lvl === "HTC" && s.cab.v === 40, `rangeren: de DMI neemt het aan, cabinesein ${s.cab.v}`); s = await rijNaar(150, 30); ok(s.pos > 130 && s.on && !s.eb, "en rijdt stapvoets"); }
ok(!errs.length, "geen fouten op de pagina" + (errs.length ? ": " + errs[0] : "")); await b.close(); srv.close(); process.exit(fout ? 1 : 0);
