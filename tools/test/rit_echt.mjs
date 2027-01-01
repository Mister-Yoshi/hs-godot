#!/usr/bin/env node
/* HS Godot – hele ritten in de game met de ECHTE DMI: Godot (zonder beeld) en HS_DMI.html in een browser, aan elkaar geknoopt via TCP, tien keer zo snel.
   Je stapt als reiziger in een trein van de dienstregeling en de automatische machinist (de ATO van de DMI) rijdt hem naar het eind.
     node tools/test/rit_echt.mjs --site ../mister-yoshi.github.io --godot /pad/naar/godot [--rit flirt@7.72,nimbus@7.9,tc] */
import fs from "node:fs"; import path from "node:path"; import http from "node:http"; import net from "node:net"; import { createRequire } from "node:module"; import { execFileSync, spawn } from "node:child_process";
const { chromium } = createRequire(import.meta.url)("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), "..", ".."), arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; };
const SITE = path.resolve(arg("site", path.join(ROOT, "..", "mister-yoshi.github.io"))), GODOT = arg("godot", process.env.GODOT || "godot");
const NET = JSON.parse(execFileSync("git", ["-C", SITE, "show", "origin/hs-backups:laatste/hsnet.json"], { encoding: "utf8", maxBuffer: 1 << 28 })), HSNET = NET.net || NET;
const srv = http.createServer((q, s) => { fs.readFile(path.join(SITE, decodeURIComponent(q.url.split("?")[0])), (e, b) => { if (e) { s.writeHead(404); return s.end(); } s.writeHead(200, { "content-type": q.url.includes(".html") ? "text/html" : "text/javascript" }); s.end(b); }); });
await new Promise((r) => srv.listen(0, "127.0.0.1", r)); const b = await chromium.launch({ executablePath: process.env.CHROME || undefined, args: ["--autoplay-policy=no-user-gesture-required"] }); let slecht = 0;
for (const rit of arg("rit", "flirt@7.72,mr08@7.72,icmm@7.72,nimbus@7.72,tgvd@7.72,icng8@7.72,tc").split(",")) { console.log("— " + rit);
  const ctx = await b.newContext(); await ctx.route(/^(?!http:\/\/127\.0\.0\.1)/, (r) => r.fulfill({ status: 200, contentType: "application/json", headers: { "access-control-allow-origin": "*" }, body: JSON.stringify(/hsnet/.test(r.request().url()) ? { ok: true, net: HSNET } : { ok: true }) }));
  const p = await ctx.newPage(); let sok = null, wacht = []; p.on("pageerror", (e) => { slecht++; console.log("✗ fout in de DMI: " + e.message); });
  await p.exposeFunction("__naar", (s) => { if (sok) sok.write(s + "\n"); else wacht.push(s); });
  await p.addInitScript(() => { let st = null, t = 0; window.ipc = { postMessage: (s) => { const m = s.slice(0, 40); if (m.includes('"beeld"')) return; if (m.includes('"st"')) { const n = performance.now(); st = s; if (n - t < 30) return; t = n; } window.__naar(s); } }; setInterval(() => { if (st) { window.__naar(st); st = null; } }, 120); });
  const tcp = net.createServer((s) => { sok = s; wacht.forEach((q) => s.write(q + "\n")); wacht = []; let rest = ""; s.on("error", () => {}); s.on("data", (d) => { rest += d; const l = rest.split("\n"); rest = l.pop(); l.forEach((js) => p.evaluate(js).catch(() => {})); }); }); await new Promise((r) => tcp.listen(0, "127.0.0.1", r));
  await p.goto(`http://127.0.0.1:${srv.address().port}/HS_DMI.html?hs3d=1`); await p.evaluate(() => { document.getElementById("mu").value = "10"; });
  const code = await new Promise((r) => { const g = spawn(GODOT, ["--headless", "--path", ROOT, "-s", "res://tests/rit_echt.gd"], { env: { ...process.env, HS_POORT: String(tcp.address().port), HS_RIT: rit } }); const uit = (d) => String(d).split("\n").forEach((l) => /^(✓|✗|   |alles|\d+ FOUT|SCRIPT)|res:\/\/scripts/.test(l) && !/~|Pages in|cleanup/.test(l) && console.log(l)); g.stdout.on("data", uit); g.stderr.on("data", uit); g.on("close", r); });
  if (code) slecht++; if (sok) sok.destroy(); tcp.close(); await ctx.close(); }
await b.close(); srv.close(); console.log(slecht ? "✗ " + slecht + " ritten niet goed" : "✓ alle ritten goed"); process.exit(slecht ? 1 : 0);
