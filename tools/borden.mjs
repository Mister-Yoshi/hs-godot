#!/usr/bin/env node
/* HS Godot – stationsborden als plaatjes (borden/), gemaakt door de ECHTE code van de site, niets nagetekend:
   - naambord:   hs-bord.js (HS-Diensten > Stationsbord), standaardstijl A, taal van het gewest
     In het gewest Rutledge (in HS Net geen vaste taal) wisselen de perrons elkaar af: spoor 1|2 NL, 3|4 FR, 5|6 NL …
   - perronbord: hs_reisinformatie.html?hs=<station>&m=pq&t=<spoor>&tv=1, met HS Net, op het tijdstip van de scène (07:42)
   node tools/borden.mjs [--site ../mister-yoshi.github.io] [--net hsnet.json] [--dag 2026-12-31] [--tijd 07:42] [--station s2,…]
   HS Net: standaard de laatste back-up (branch hs-backups van de site). Welke stations: alle stations uit data/route-*.json en data/gewest-*.json. */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { execFileSync } from "node:child_process"; import { createRequire } from "node:module";
const require = createRequire(import.meta.url); const { chromium } = require("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), ".."), arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io"))), DAG = arg("dag", "2026-12-31"), TIJD = arg("tijd", "07:42"), UIT = path.join(ROOT, "borden");
const raw = JSON.parse(arg("net", "") ? fs.readFileSync(arg("net", ""), "utf8") : execFileSync("git", ["-C", SITE, "show", "origin/hs-backups:laatste/hsnet.json"], { encoding: "utf8", maxBuffer: 1 << 28 })), NET = raw.net || raw;
fs.mkdirSync(UIT, { recursive: true });
const ST = new Map(); for (const f of fs.readdirSync(path.join(ROOT, "data")).filter((f) => /^(route|gewest)-.*\.json$/.test(f))) { const R = JSON.parse(fs.readFileSync(path.join(ROOT, "data", f), "utf8")); (R.stations || [R.van, R.naar]).forEach((s) => ST.set(s.id, s)); }
if (arg("station", "")) { const w = arg("station", "").split(","); [...ST.keys()].forEach((k) => w.includes(k) || ST.delete(k)); }
const TWEE = (s) => s.gewest === "Rutledge", FRSPOOR = (s, t) => TWEE(s) && ((t - 1) >> 1) % 2 === 1;
const TYPE = { ".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".css": "text/css", ".svg": "image/svg+xml", ".woff2": "font/woff2", ".json": "application/json", ".png": "image/png" };
const srv = http.createServer((q, s) => { const f = path.join(SITE, decodeURIComponent(q.url.split("?")[0]));
  if (q.url === "/leeg") { s.writeHead(200, { "content-type": "text/html" }); return s.end("<!doctype html><body>"); }
  fs.readFile(f, (e, b) => { if (e) { s.writeHead(404); return s.end(); }
    if (/hs-bord\.js/.test(q.url)) b = Buffer.from(String(b).replace(/\}\)\(\);\s*$/, "window.__bord={S:S,font:font,svg:svg};})();")); /* alleen een luikje naar de tekenfunctie */
    s.writeHead(200, { "content-type": TYPE[path.extname(f)] || "application/octet-stream" }); s.end(b); }); });
await new Promise((r) => srv.listen(0, r)); const BASE = `http://127.0.0.1:${srv.address().port}/`;
const o = {}; if (process.env.CHROME) o.executablePath = process.env.CHROME; const b = await chromium.launch(o);
const nieuw = async (v) => { const c = await b.newContext({ viewport: v, deviceScaleFactor: v.height > 300 ? 0.75 : 1, timezoneId: "Europe/Amsterdam", locale: "nl-NL" });
  await c.route(/^(?!http:\/\/127\.0\.0\.1)/, (r) => r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: NET } : { ok: true }) })); return c; };

/* naamborden */
{ const c = await nieuw({ width: 1280, height: 200 }), p = await c.newPage(); await p.goto(BASE + "leeg");
  await p.addScriptTag({ url: BASE + "hs-net.js" }); await p.evaluate((n) => { window.$ = (i) => document.getElementById(i); window.TX = (a) => a; window.HS.net.use(n); }, NET); await p.addScriptTag({ url: BASE + "hs-bord.js" });
  for (const s of ST.values()) for (const fr of TWEE(s) ? [false, true] : [/frans|wallon|waals/i.test(s.gewest)]) {
    await p.evaluate(async ([naam, lang]) => { const B = window.__bord; Object.assign(B.S, { st: naam, lang, sty: "A", font: "ss3", fmt: "lang" }); await B.font("ss3"); const v = B.svg(true);
      document.body.style.margin = 0; document.body.innerHTML = `<div id="b" style="width:1280px;height:${Math.round(1280 * v.h / v.w)}px">` + v.s.replace(/width="\d+" height="\d+" viewBox/, 'width="100%" height="100%" viewBox') + "</div>"; }, [fr ? s.naamFr : s.naam, fr ? "fr" : "nl"]);
    await p.waitForTimeout(250); await p.locator("#b").screenshot({ path: path.join(UIT, "naam-" + s.id + (TWEE(s) && fr ? "-fr" : "") + ".png"), omitBackground: true }); console.log("✓ naambord " + s.naam); }
  await c.close(); }

/* perronborden */
let n = 0; for (const s of ST.values()) { const c = await nieuw({ width: 1280, height: 720 }), p = await c.newPage(); await p.clock.install({ time: new Date(`${DAG}T${TIJD}:00+01:00`) });
  for (let t = 1; t <= s.n; t++) { await p.goto(`${BASE}hs_reisinformatie.html?hs=${encodeURIComponent(s.id)}&m=pq&t=${t}&tv=1${FRSPOOR(s, t) ? "&l=fr" : ""}`);
    for (let i = 0; i < 40; i++) { await p.clock.runFor(250); if (await p.evaluate(() => { const q = document.getElementById("pq"); return q && !q.classList.contains("hid") && q.innerText.trim().length > 12; })) break; await p.waitForTimeout(100); }
    await p.clock.runFor(1500); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(150);
    await p.evaluate(() => document.querySelectorAll("body *").forEach((e) => { if (/^OK\s*menu/.test(e.textContent.trim())) e.style.display = "none"; })); /* bediening voor de tv hoort niet op het perron */
    await p.screenshot({ path: path.join(UIT, `spoor-${s.id}-${t}.jpg`), type: "jpeg", quality: 82 }); n++; }
  if (s.kop && s.n >= 8) { await p.goto(`${BASE}hs_reisinformatie.html?hs=${encodeURIComponent(s.id)}&m=ov&tv=1`); for (let i = 0; i < 14; i++) { await p.clock.runFor(250); await p.waitForTimeout(100); } await p.evaluate(() => document.querySelectorAll("body *").forEach((e) => { if (/^OK\s*menu/.test(e.textContent.trim())) e.style.display = "none"; })); await p.screenshot({ path: path.join(UIT, "overzicht-" + s.id + ".jpg"), type: "jpeg", quality: 86 }); console.log("✓ vertrekoverzicht " + s.naam); }
  console.log("✓ " + s.naam + ": " + s.n + " perronborden"); await c.close(); }
/* scherm van de kaartjesautomaat (de echte pagina) */
{ const c = await b.newContext({ viewport: { width: 620, height: 950 }, deviceScaleFactor: 0.75, locale: "nl-NL" }); await c.route(/^(?!http:\/\/127\.0\.0\.1)/, (r) => r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: NET } : { ok: true }) }));
  const p = await c.newPage(); await p.goto(BASE + "hs_automaat.html?st=s2"); await p.waitForTimeout(2500); await p.screenshot({ path: path.join(UIT, "automaat.jpg"), type: "jpeg", quality: 82 }); await c.close(); console.log("✓ kaartjesautomaat"); }
await b.close(); srv.close(); console.log("✓ " + n + " perronborden, " + DAG + " " + TIJD);
