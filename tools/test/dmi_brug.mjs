#!/usr/bin/env node
/* HS Godot – controle van de brug naar de ECHTE DMI, zonder Godot: een browser speelt Godot WRY na
   (window.ipc.postMessage), laadt HS_DMI.html?hs3d=1 van de site en stuurt dezelfde berichten als scripts/rijden.gd. HS Net komt uit de testkopie van de site (tests/fixtures/net.json).
   node tools/test/dmi_brug.mjs --site ../mister-yoshi.github.io */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import { createRequire } from "node:module";
const require = createRequire(import.meta.url); const { chromium } = require("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", "..");
const arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io")));
const R = JSON.parse(fs.readFileSync(path.resolve(arg("route", path.join(ROOT, "data", "route-rutledge-centraal-rutledge-airport.json"))), "utf8"));
import { execFileSync } from "node:child_process";
const NET = JSON.parse(execFileSync("git", ["-C", SITE, "show", "origin/hs-backups:laatste/hsnet.json"], { encoding: "utf8", maxBuffer: 1 << 28 })).net;
let fout = 0; const ok = (c, t) => { console.log((c ? "✓ " : "✗ ") + t); if (!c) fout++; };
const srv = http.createServer((q, s) => { const f = path.join(SITE, decodeURIComponent(q.url.split("?")[0])); fs.readFile(f, (e, b) => { if (e) { s.writeHead(404); return s.end(); } s.writeHead(200, { "content-type": f.endsWith(".html") ? "text/html" : f.endsWith(".js") ? "text/javascript" : "application/octet-stream" }); s.end(b); }); });
await new Promise((r) => srv.listen(0, r));
const o = { args: ["--autoplay-policy=no-user-gesture-required"] }; if (process.env.CHROME) o.executablePath = process.env.CHROME;
const b = await chromium.launch(o); const ctx = await b.newContext();
/* HS Net komt traag binnen (zoals over internet): ready mag pas komen als het net er is */
await ctx.route(/^(?!http:\/\/127\.0\.0\.1)/, async (r) => { if (/hsnet/.test(r.request().url())) await new Promise((t) => setTimeout(t, 3000)); return r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: NET } : { ok: true }) }); });
await ctx.addInitScript(() => { window.__ipc = []; window.ipc = { postMessage: (s) => window.__ipc.push(JSON.parse(s)) }; }); // wat Godot WRY in elke pagina zet
const p = await ctx.newPage(); const errs = []; p.on("pageerror", (e) => errs.push(e.message));
await p.goto(`http://127.0.0.1:${srv.address().port}/HS_DMI.html?hs3d=1`);
const naar = (m) => p.evaluate(`window.postMessage(${JSON.stringify(m)},location.origin)`); // zoals rijden.gd stuur()
const wacht = (f, ms = 20000) => p.waitForFunction(f, null, { timeout: ms }).then(() => true, () => false);
/* geen ping: de DMI meldt zelf ready als HS Net geladen is (rijden.gd vraagt niet, want dan kan HS Net nog leeg zijn) */
ok(await wacht(() => window.__ipc.some((m) => m.hs3d === "ready")), "brug werkt: de DMI meldt uit zichzelf ready via ipc.postMessage");
ok(await p.evaluate(() => HS.net.get().ln.length > 0), "bij ready is HS Net echt geladen (ook als het traag binnenkomt)");
/* lijn-id die niet (meer) bestaat: rijden.gd zoekt dan zelf de lijn in het echte HS Net van de pagina (zoek_lijn) */
await naar({ ...R.dmi.start, line: "bestaat-niet", lang: "nl" });
ok(await wacht(() => window.__ipc.some((m) => m.hs3d === "err" && m.why === "lijn")), "onbekende lijn: de DMI meldt fout (lijn)");
const GD = fs.readFileSync(path.join(ROOT, "scripts", "rijden.gd"), "utf8");
let js = GD.match(/var js := """([\s\S]*?)""" %/)[1]; const ab = [R.dmi.start.from, R.dmi.start.to]; js = js.replace(/%s/g, () => JSON.stringify(ab.shift()));
await p.evaluate(js);
ok(await wacht(() => window.__ipc.some((m) => m.hs3d === "lijn")), "zoek_lijn antwoordt");
const gev = await p.evaluate(() => window.__ipc.find((m) => m.hs3d === "lijn"));
ok(gev.line === R.lijn.id && gev.dir === R.lijn.richting, "zoek_lijn vindt dezelfde lijn als het routebestand (" + gev.line + ", HST " + gev.nr + ")");
await naar({ ...R.dmi.start, lang: "nl" });
ok(await wacht(() => window.__ipc.some((m) => m.hs3d === "route")), "startbericht uit het routebestand: de DMI bouwt de rit (route)");
const rt = await p.evaluate(() => window.__ipc.find((m) => m.hs3d === "route"));
ok(Math.abs(rt.stops.at(-1).pos - R.lengte) < 1, "rit even lang als het routebestand (" + rt.stops.at(-1).pos.toFixed(1) + " m)");
await naar({ hs3d: "hold", on: 0 }); await naar({ hs3d: "lv", lv: 1 });
ok(await wacht(() => { const s = window.__ipc.filter((m) => m.hs3d === "st").at(-1); return s && s.pos > 5 && s.v > 10; }, 60000), "hendel vol gas: de DMI laat de Nimbus rijden (pos en v lopen op)");
const s = await p.evaluate(() => window.__ipc.filter((m) => m.hs3d === "st").at(-1));
ok(typeof s.cab?.t === "string" && "eb" in s && "ack" in s && "on" in s, "stand heeft alles wat rijden.gd leest (pos, v, on, cab.t, eb, ack)");
ok(!errs.length, "geen fouten op de pagina" + (errs.length ? ": " + errs[0] : ""));
await b.close(); srv.close(); process.exit(fout ? 1 : 0);
