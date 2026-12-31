#!/usr/bin/env node
/* HS Godot – de Nimbus TGV van de site als modellen/nimbus.glb, met interieur, cabine en animaties, plus de maten in modellen/nimbus.json.
   Alles komt uit de site: hs-3dexport.js maak() (zelfde als de pagina HS 3D-export). Hier wordt niets aan de trein gebouwd.
     node tools/nimbus-export.mjs [--site ../mister-yoshi.github.io]      (CHROME=/pad/naar/chrome als Playwright geen browser heeft) */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { createRequire } from "node:module";
const A = process.argv.slice(2), arg = (k, d) => { const i = A.indexOf("--" + k); return i >= 0 && A[i + 1] ? A[i + 1] : d; };
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), ".."), SITE = path.resolve(arg("site", path.join(ROOT, "../mister-yoshi.github.io"))), UIT = path.join(ROOT, "modellen/nimbus.glb");
const { chromium } = createRequire(import.meta.url)("playwright");
if (!fs.existsSync(path.join(SITE, "hs-3dexport.js"))) { console.error("hs-3dexport.js niet gevonden in " + SITE + " (gebruik --site)"); process.exit(1); }
const V = (fs.readFileSync(path.join(SITE, "hs-3dexport.js"), "utf8").match(/hs-nimbus3d\.js(\?v=\w+)/) || ["", ""])[1];
const TYPES = { ".js": "text/javascript", ".png": "image/png", ".ttf": "font/ttf" };
const PAGE = `<!doctype html><meta charset="utf-8"><style>@font-face{font-family:Outfit;font-weight:100 500;src:url(/_fonts/Outfit-Regular.ttf)}@font-face{font-family:Outfit;font-weight:600 900;src:url(/_fonts/Outfit-Bold.ttf)}</style><script type="module">
try {
  await Promise.all([document.fonts.load("500 40px Outfit"), document.fonts.load("700 40px Outfit")]);
  const { maak } = await import("./hs-3dexport.js"), { buildNimbus, DIM, COMP } = await import("./hs-nimbus3d.js${V}"), { EYE, PD } = await import("./hs-nimbus-vorm.js${V}");
  const { BISTRO } = await import("./hs-nimbus-binnen.js${V}");
  const m = buildNimbus(), u = m.userData, r = await maak({ wat: "stel", binnen: true, anim: true });
  window.__maten = { bron: "hs-nimbus3d.js en hs-3dexport.js (mister-yoshi.github.io)", lengte: u.length, gap: DIM.GAP, oog: [EYE.x, EYE.y, EYE.z], personeelsdeur: PD, bistro: BISTRO, info: r.info,
    rijtuigen: u.cars.map((c, i) => ({ nr: i + 1, x: c.userData.x0, lengte: c.userData.L, gedraaid: c.rotation.z !== 0, klasse: COMP[i].k, bistro: !!COMP[i].b, stilte: !!COMP[i].s, stoelen: COMP[i].n })) };
  const b = new Uint8Array(r.data); let s = ""; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000)); window.__glb = btoa(s);
} catch (e) { window.__err = String(e && e.stack || e); }
</script>`;
const srv = http.createServer((q, r) => { const u = decodeURIComponent(q.url.split("?")[0]); if (u === "/") { r.writeHead(200, { "content-type": "text/html" }); return r.end(PAGE); }
  const p = u.startsWith("/_fonts/") ? path.join(ROOT, "fonts", path.basename(u)) : path.join(SITE, u);
  if (!(p.startsWith(SITE) || p.startsWith(path.join(ROOT, "fonts"))) || !fs.existsSync(p)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { "content-type": TYPES[path.extname(p)] || "application/octet-stream" }); fs.createReadStream(p).pipe(r); });
await new Promise((ok) => srv.listen(0, "127.0.0.1", ok));
const b = await chromium.launch(process.env.CHROME ? { executablePath: process.env.CHROME } : {}), p = await b.newPage(); p.on("pageerror", (e) => console.error("pagina:", e.message));
await p.goto("http://127.0.0.1:" + srv.address().port + "/"); await p.waitForFunction(() => window.__glb || window.__err, null, { timeout: 240000 });
const res = await p.evaluate(() => ({ glb: window.__glb, err: window.__err, m: window.__maten })); await b.close(); srv.close();
if (res.err) { console.error("export mislukt: " + res.err); process.exit(1); }
fs.mkdirSync(path.dirname(UIT), { recursive: true }); fs.writeFileSync(UIT, Buffer.from(res.glb, "base64")); fs.writeFileSync(UIT.replace(".glb", ".json"), JSON.stringify(res.m, null, 1) + "\n");
console.log(`✓ modellen/nimbus.glb: ${res.m.lengte.toFixed(1)} m, ${(fs.statSync(UIT).size / 1048576).toFixed(1)} MB, ${res.m.info.driehoeken} driehoeken, animaties: ${res.m.info.animaties.join(", ")}`);
