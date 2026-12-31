#!/usr/bin/env node
/* HS Godot – de ECHTE DMI over de systeemgrens laten rijden met de berichten van scripts/rijden.gd (at, pan, ack, lv):
   HTC -> HCTS en 3 -> 25 kV, met de stroomafnemer neer in het spanningsloze stuk. Tijd in de DMI ×5.
   node tools/test/dmi_grens.mjs --site ../mister-yoshi.github.io */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { execFileSync } from "node:child_process"; import { createRequire } from "node:module";
const require = createRequire(import.meta.url); const { chromium } = require("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", ".."), arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io"))), R = JSON.parse(fs.readFileSync(path.join(ROOT, "data", "route-delft-ziche-alpe.json"), "utf8"));
const NET = JSON.parse(execFileSync("git", ["-C", SITE, "show", "origin/hs-backups:laatste/hsnet.json"], { encoding: "utf8", maxBuffer: 1 << 28 })).net;
let fout = 0; const ok = (c, t) => { console.log((c ? "✓ " : "✗ ") + t); if (!c) fout++; };
const srv = http.createServer((q, s) => fs.readFile(path.join(SITE, decodeURIComponent(q.url.split("?")[0])), (e, b) => { if (e) { s.writeHead(404); return s.end(); } s.writeHead(200, { "content-type": /html/.test(q.url) ? "text/html" : "text/javascript" }); s.end(b); }));
await new Promise((r) => srv.listen(0, r));
const o = { args: ["--autoplay-policy=no-user-gesture-required"] }; if (process.env.CHROME) o.executablePath = process.env.CHROME;
const b = await chromium.launch(o);
async function rit(neer) {
  const ctx = await b.newContext({ viewport: { width: 640, height: 480 } });
  await ctx.route(/^(?!http:\/\/127\.0\.0\.1)/, (r) => r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: NET } : { ok: true }) }));
  await ctx.addInitScript(() => { window.__m = []; window.ipc = { postMessage: (s) => window.__m.push(JSON.parse(s)) }; });
  const p = await ctx.newPage(), naar = (m) => p.evaluate(`window.postMessage(${JSON.stringify(m)},location.origin)`), st = () => p.evaluate(() => window.__m.filter((m) => m.hs3d === "st").at(-1));
  await p.goto(`http://127.0.0.1:${srv.address().port}/HS_DMI.html?hs3d=1`); await p.waitForFunction(() => window.__m.some((m) => m.hs3d === "ready"));
  const G = R.grenzen[0].x, at = G - 4000; await naar({ ...R.dmi.start, lang: "nl", at }); await p.waitForFunction(() => window.__m.some((m) => m.hs3d === "route"));
  await p.evaluate(() => { document.getElementById("mu").value = "5"; }); await naar({ hs3d: "hold", on: 0 }); await naar({ hs3d: "lv", lv: 1 });
  const L = { at: (await st()).pos - at, rem: false, foto: false }; const t0 = Date.now(); let pan = 1;
  while (Date.now() - t0 < 150000) { const s = await st();
    if (s.tr && L.tr === undefined) L.tr = [s.tr.to, G - s.pos]; if (s.tc && L.tc === undefined) L.tc = [s.tc.to, G - s.pos];
    if (s.tc && s.tc.ph === 1) { L.sectie = true; L.ppMax = Math.max(L.ppMax || 0, s.pp); L.lvl = s.lvl; }
    if (neer && s.tc && s.tc.ph === 0 && s.tc.d < 600 && pan) { pan = 0; await naar({ hs3d: "pan", on: 0 }); }
    if (!pan && !s.tc && s.vs === 25) { pan = 1; await naar({ hs3d: "pan", on: 1 }); L.op = s.pos - G; }
    const w = s.pos < G + 400 && s.v > 132 ? 0 : 1; if (w !== L.gas) { L.gas = w; await naar({ hs3d: "lv", lv: w }); } /* cabinesein 140: niet te hard, anders grijpt de DMI terecht in */
    if (s.ack && neer) await naar({ hs3d: "ack" });
    if (s.pos > G && s.v < L.v0 - 40) L.rem = true; if (s.pos <= G) L.v0 = s.v;
    if (s.pos > G + 1500 || (s.pos > G && s.v < 1)) { L.eind = s; break; }
    await p.waitForTimeout(60); }
  await ctx.close(); return L; }
const A = await rit(true);
ok(Math.abs(A.at) < 5, "de rit begint 4 km voor de grens");
ok(A.tr && A.tr[0] === "HCTS" && A.tr[1] > 1800, "overgang naar HCTS " + Math.round(A.tr?.[1]) + " m van tevoren aangekondigd");
ok(A.tc && A.tc[0] === 25 && A.tc[1] > 1800, "spanningswissel naar 25 kV " + Math.round(A.tc?.[1]) + " m van tevoren gemeld");
ok(A.sectie && A.ppMax < 0.05 && A.lvl === "HCTS", "in het spanningsloze stuk: stroomafnemer neer, DMI in HCTS");
ok(A.op >= R.spanningsloos && A.op < R.spanningsloos + 150, "25 kV vanaf " + Math.round(A.op) + " m na de grens (bord 'op' staat op " + R.spanningsloos + ")");
ok(A.eind && A.eind.vs === 25 && A.eind.lvl === "HCTS" && A.eind.pp > 0.95 && !A.rem, "daarna 25 kV, HCTS en stroomafnemer op, zonder remingreep (" + Math.round(A.eind?.v) + " km/h)");
const B = await rit(false); ok(B.rem, "stroomafnemer niet neer en niet bevestigd: de DMI remt");
await b.close(); srv.close(); process.exit(fout ? 1 : 0);
