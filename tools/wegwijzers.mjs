#!/usr/bin/env node
/* HS Godot – bewegwijzering (ontwerp 3: zwart, schuin wit vlak, HS-streep), lezer en lampjes van de poortjes, HS-Kaart en kaartje (borden/).
   Welk spoor waar ligt, komt uit het routebestand; tweetalig NL/FR in het gewest Rutledge (in HS Net ligt de bordtaal daar niet vast).
   CHROME=… node tools/wegwijzers.mjs */
import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module";
const { chromium } = createRequire(import.meta.url)("playwright");
const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), ".."), UIT = path.join(ROOT, "borden");
const font = (g) => "data:font/ttf;base64," + fs.readFileSync(path.join(ROOT, "fonts", `Outfit-${g}.ttf`)).toString("base64");
const CSS = `@font-face{font-family:Outfit;font-weight:400;src:url(${font("Regular")})}@font-face{font-family:Outfit;font-weight:700;src:url(${font("Bold")})}body{margin:0;font-family:Outfit;background:transparent}#x{display:inline-block}
.b{position:relative;height:200px;background:#0a0e18;color:#fff;display:flex;align-items:center;gap:34px;padding:0 44px;box-sizing:border-box}.b>i{position:absolute;left:0;right:0;bottom:0;height:12px;background:linear-gradient(104deg,#ff4136 0 33.3%,#4d7cff 33.3% 66.6%,#a5a8ab 66.6%)}
.n{background:#fff;color:#0a0e18;transform:skewX(-14deg);padding:4px 26px;font-size:104px;line-height:1.1}.w{line-height:1.05}.w b{display:block;font-size:66px}.w span{display:block;font-size:54px;color:#a5b0c8}.v{flex:1}`;
const logo = (h) => `<svg viewBox="0 0 48 30" height="${h}"><path d="M10 2h12L14 28H2z" fill="#ff4136"/><path d="M24 2h12l-8 26H16z" fill="#4d7cff"/><path d="M38 2h8l-8 26h-8z" fill="#a5a8ab"/></svg>`;
const pijl = (d, h, k = "#fff") => `<svg viewBox="0 0 100 100" height="${h}" style="transform:rotate(${d}deg)"><path d="M50 8L88 46 76 58 58 40V92H42V40L24 58 12 46z" fill="${k}"/></svg>`;
const woord = (nl, fr, twee) => `<div class="w"><b>${nl}</b>${twee ? `<span>${fr}</span>` : ""}</div>`, num = (t) => `<b class="n">${t}</b>`;
const kaart = (fr) => `<div style="position:relative;overflow:hidden;width:856px;height:540px;border-radius:34px;box-sizing:border-box;padding:42px 46px;background:#0a1536;color:#eef3fc">
<div style="position:absolute;right:-40px;top:0;bottom:0;width:400px;display:flex;transform:skewX(-14deg)"><i style="flex:1;background:#ff4136"></i><i style="flex:1;background:#4d7cff"></i><i style="flex:1;background:#a5a8ab"></i></div>
<div style="position:relative;display:flex;align-items:center;gap:20px">${logo(62)}<b style="font-size:56px;letter-spacing:-1px">${fr ? "Carte CFH" : "HS-Kaart"}</b></div>
<div style="position:relative;margin-top:16px;display:inline-block;background:#ffc917;color:#101418;font-weight:700;font-size:30px;padding:6px 24px;transform:skewX(-14deg)"><span style="display:block;transform:skewX(14deg)">${fr ? "Personnel" : "Personeel"}</span></div>
<div style="position:absolute;left:46px;bottom:42px"><div style="font-size:28px;opacity:.7">${fr ? "Conducteur de train" : "Machinist"}</div><div style="font-size:46px;font-weight:700">${fr ? "Personnel CFH" : "HS-Personeel"}</div><div style="font-size:32px;margin-top:8px;letter-spacing:2px">0000 0000</div></div></div>`;
const kaartje = (van, naar, fr) => `<div style="position:relative;width:856px;height:400px;border-radius:16px;box-sizing:border-box;padding:34px 40px;background:#f7f4ea;color:#101a30;overflow:hidden"><div style="display:flex;align-items:center;gap:18px">${logo(50)}<b style="font-size:42px">${fr ? "Aller simple" : "Enkele reis"}</b></div>
<div style="margin-top:26px;font-size:46px;font-weight:700;line-height:1.2">${van}<br>${naar}</div><div style="margin-top:20px;font-size:30px">31-12-2026 · ${fr ? "2e classe" : "2e klas"}</div><div style="position:absolute;right:0;top:0;bottom:0;width:90px;background:#ffc917"></div></div>`;
const b = await chromium.launch(process.env.CHROME ? { executablePath: process.env.CHROME } : {}), p = await b.newPage({ viewport: { width: 1300, height: 700 } });
let n = 0; const plaatje = async (naam, x) => { await p.setContent(`<style>${CSS}</style><div id="x">${x}</div>`); await p.evaluate(() => document.fonts.ready); await p.locator("#x").screenshot({ path: path.join(UIT, naam + ".png"), omitBackground: true }); n++; };

const klaar = new Set();
for (const f of fs.readdirSync(path.join(ROOT, "data")).filter((f) => /^route-.*\.json$/.test(f))) { const R = JSON.parse(fs.readFileSync(path.join(ROOT, "data", f), "utf8")), s = R.van;
  if (!s.kop || s.n < 8 || klaar.has(s.id)) continue; klaar.add(s.id);
  const twee = s.gewest === "Rutledge", ps = R.perrons.filter((o) => o.station === s.naam), m = (Math.max(...ps.map((o) => o.y1)) + Math.min(...ps.map((o) => o.y0))) / 2;
  const reeks = (q) => { const t = ps.filter((o) => q((o.y0 + o.y1) / 2 - m)).flatMap((o) => o.sporen); return Math.min(...t) + " – " + Math.max(...t); };
  const groot = (x) => `<div class="b" style="width:1200px">${x}<i></i></div>`;
  await plaatje(`weg-${s.id}-links`, groot(pijl(-90, 118) + woord("Spoor", "Voie", twee) + num(reeks((d) => d > 16)) + '<span class="v"></span>'));
  await plaatje(`weg-${s.id}-midden`, groot(pijl(0, 118) + woord("Spoor", "Voie", twee) + num(reeks((d) => Math.abs(d) <= 16)) + '<span class="v"></span>' + logo(74)));
  await plaatje(`weg-${s.id}-rechts`, groot('<span class="v"></span>' + num(reeks((d) => d < -16)) + woord("Spoor", "Voie", twee) + pijl(90, 118)));
  await plaatje(`weg-${s.id}-uitgang`, groot(pijl(0, 118) + woord("Uitgang", "Sortie", twee) + `<span style="font-size:44px;line-height:1.15;color:#a5b0c8">Stationsplein${twee ? "<br>Place de la Gare" : ""}</span><span class="v"></span>` + logo(74)));
  for (const o of ps) for (const [k, a, c] of [["a", o.sporen[0], o.sporen[1]], ["b", o.sporen[1], o.sporen[0]]]) /* a = gezien vanuit de hal, b = vanaf het perron */
    await plaatje(`weg-${s.id}-${o.sporen[0]}${k}`, `<div class="b" style="width:640px;justify-content:space-between;gap:0;padding:0 30px">${pijl(-90, 84)}${num(a)}<span style="width:4px;height:120px;background:#a5b0c8;opacity:.5"></span>${num(c)}${pijl(90, 84)}<i></i></div>`);
  await plaatje("kaartje", kaartje(s.naam, R.naar.naam, false)); await plaatje("kaartje-fr", kaartje(s.naamFr, R.naar.naamFr, true)); }
await plaatje("hs-kaart", kaart(false)); await plaatje("hs-kaart-fr", kaart(true));
await plaatje("poort-goed", `<div style="width:200px;height:200px;background:#05080f;display:grid;place-items:center">${pijl(0, 150, "#1fd38a")}</div>`);
await plaatje("poort-fout", `<div style="width:200px;height:200px;background:#05080f;display:grid;place-items:center"><svg viewBox="0 0 100 100" height="150"><path d="M20 20L80 80M80 20L20 80" stroke="#ff4136" stroke-width="17"/></svg></div>`);
await plaatje("poort-lezer", `<div style="width:300px;height:300px;background:#ffc917;display:grid;place-items:center;align-content:center;gap:14px;color:#101418"><svg viewBox="0 0 100 80" height="112"><g fill="none" stroke="#101418" stroke-width="8" stroke-linecap="round"><path d="M26 56a22 22 0 010-32"/><path d="M42 64a36 36 0 000-48"/><path d="M58 72a50 50 0 000-64"/></g></svg><b style="font-size:38px;line-height:1.05;text-align:center">Kaart hier<br>Carte ici</b></div>`);
await b.close(); console.log("✓ " + n + " plaatjes voor bewegwijzering, poortjes en kaarten");
