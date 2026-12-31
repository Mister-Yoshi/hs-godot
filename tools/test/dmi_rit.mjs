#!/usr/bin/env node
/* HS Godot – een rit met tussenstops op de ECHTE DMI (browser speelt Godot WRY na): stoppen in Rutledge Airport, weer verder, en springen (from + at).
   Dezelfde berichten als scripts/rijden.gd bij scenes/gewest.tscn. node tools/test/dmi_rit.mjs --site ../mister-yoshi.github.io */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { createRequire } from "node:module"; import { execFileSync } from "node:child_process";
const { chromium } = createRequire(import.meta.url)("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", ".."), arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io"))), R = JSON.parse(fs.readFileSync(path.join(ROOT, "data", "rit-hst151-rutledge-blokum.json"), "utf8"));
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
const S = R.stations;
await naar({ ...R.dmi.start, lang: "nl", at: S[1].x - 1500 }); await p.waitForFunction(() => window.__ipc.some((m) => m.hs3d === "route"));
const rt = await p.evaluate(() => window.__ipc.find((m) => m.hs3d === "route"));
ok(rt.stops.length === S.length && rt.stops.every((q, i) => Math.abs(q.pos - S[i].x) < 1), "de DMI kent alle " + S.length + " haltes, op dezelfde plek als het ritbestand");
let s = await rijNaar(S[1].x, 72); ok(Math.abs(s.pos - S[1].x) < 15 && s.v < 0.5, `gestopt in ${S[1].naam} (${(s.pos - S[1].x).toFixed(1)} m van het stopbord)`);
ok(!!s.on && !s.eb, "tussenstop: de rit loopt door (on), geen noodrem"); await naar({ hs3d: "hold", on: 1 }); await naar({ hs3d: "lv", lv: 1 }); await nu(1500); ok((await stand()).v < 0.5, "vastgehouden: ook met vol vermogen blijft de trein staan");
await nu(2000); const v0 = (await stand()).pos; s = await rijNaar(v0 + 400, 40); ok(s.pos > v0 + 380 && s.on && !ingreep, "weer vertrokken, de DMI telt door vanaf Rutledge Centraal en grijpt niet in");
/* springen, zoals J: from = laatste station, at = 4,5 km voor de volgende halte, wissels verschoven */
await naar({ hs3d: "lv", lv: 0 }); await p.evaluate(() => (window.__ipc = [])); const van = S[1].x;
await naar({ ...R.dmi.start, lang: "nl", from: S[1].id, at: S[2].x - 4500 - van, lim: R.dmi.start.lim.filter((z) => z.b > van).map((z) => ({ a: z.a - van, b: z.b - van, v: z.v })) });
await p.waitForFunction(() => window.__ipc.some((m) => m.hs3d === "route" || m.hs3d === "err")); const r2 = await p.evaluate(() => window.__ipc.find((m) => m.hs3d === "route")); await nu(500); s = await stand();
ok(r2 && Math.abs(r2.stops[1].pos + van - S[2].x) < 1 && Math.abs(s.pos + van - (S[2].x - 4500)) < 2, `gesprongen: 4,5 km voor ${S[2].naam}`);
const w = r2.segs.filter((g) => g.v === 80).map((g) => [Math.round(g.a + van), Math.round(g.b + van)]); ok(w.some((g) => Math.abs(g[1] - S[2].x) < 2), "80 km/h over de wissels van " + S[2].naam);
ok(!errs.length, "geen fouten op de pagina" + (errs.length ? ": " + errs[0] : "")); await b.close(); srv.close(); process.exit(fout ? 1 : 0);
