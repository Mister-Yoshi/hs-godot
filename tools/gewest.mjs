#!/usr/bin/env node
/* HS Godot – een heel gewest uit HS Net halen, om er vrij in te rijden (scenes/gewest.tscn, rijweg vragen met de GSM-R).
   Alles komt uit de ECHTE hs-net.js: stations, baanvakken, lengtes, sporen per lijn en de routes tussen elk paar stations. Niets wordt nagerekend.
   Daarna altijd: python3 tools/kaart.py. Dat legt de stations en de bochten op één kaart; elk baanvak blijft zo lang als in HS Net.
   node tools/gewest.mjs --gewest Rutledge --net hsnet.json --engine …/hs-net.js --dmi …/HS_DMI.html */
import fs from "node:fs"; import path from "node:path"; import vm from "node:vm"; import { dmiCab } from "./hsroute.mjs";
const arg = (k, d) => { const i = process.argv.indexOf("--" + k); return i > 0 ? process.argv[i + 1] : d; }, read = async (s) => (/^https?:/.test(s) ? (await fetch(s)).text() : fs.readFileSync(s, "utf8"));
const GW = arg("gewest", "Rutledge"), UIT = arg("uit", "data/gewest-" + GW.toLowerCase().replace(/[^a-z0-9]+/g, "-") + ".json"), r2 = (v) => Math.round(v * 100) / 100;
const ctx = { console, Date, Math, JSON, setTimeout, clearTimeout, fetch }; ctx.window = ctx; ctx.HS = {}; vm.createContext(ctx);
vm.runInContext(await read(arg("engine", "https://mister-yoshi.github.io/hs-net.js")), ctx, { filename: "hs-net.js" }); const H = ctx.HS.net;
const raw = JSON.parse(await read(arg("net", "https://hs-trein.mitchell-middelbosch.workers.dev/?hsnet=1"))); H.use(raw.net || raw); const N = H.get(), DMI = dmiCab(await read(arg("dmi", "https://mister-yoshi.github.io/HS_DMI.html")));
const S = N.st.filter((s) => s.gw === GW), IN = new Set(S.map((s) => s.id)), key = (a, b) => H.segKey(a, b);
/* schemakaart voor het GSM-R-scherm (getekend, 472 × 230); een ander gewest krijgt de plek op de kaart */
const SCHEMA = { Rutledge: { s200: [28, 128], s807: [92, 66], s32: [112, 128], s4: [196, 50], s41: [204, 128], s25: [300, 50], s24: [322, 18], s42: [408, 18], s7: [300, 100], s2: [196, 196], qmx50o550: [268, 152], qmxpcuq0p: [278, 206], qmxy0yscb: [356, 206], s39: [400, 152], s548: [436, 186] } }[GW] || {};
/* welke lijn rijdt rechtstreeks van a naar b (de DMI heeft een lijn nodig): eerst de Nimbus, dan HST, dan de rest */
const rang = (l) => (l.mt === "nimbus" ? 8 : 0) + (l.cat === "HS" ? 4 : 0) + (l.cat === "ICD" ? 2 : 0) + (l.cat === "IC" ? 1 : 0);
/* hoeveel minuten doet deze lijn er in de dienstregeling over (vertrek tot aankomst)? */
const rijtijd = (l, d, a, b) => { for (const t of H.trips(l, new Date("2026-12-31T12:00:00"))) for (let i = 1; i < t.stops.length; i++) if (t.stops[i - 1].s === a && t.stops[i].s === b) return r2(t.stops[i].arr - t.stops[i - 1].dep); return null; };
const lijn = (a, b) => { const C = []; N.ln.forEach((l) => { if (l.bus) return; const s = l.stops; for (let i = 0; i < s.length; i++) for (const d of [1, -1]) if (s[i].s === a && s[i + d] && s[i + d].s === b) { const t = (q) => parseInt(d === 1 ? q.tr : q.tb || q.tr, 10) || 1; C.push({ l, d, van: t(s[i]), naar: t(s[i + d]) }); } });
  C.sort((x, y) => rang(y.l) - rang(x.l)); const c = C[0]; const min = c && rijtijd(c.l, c.d, a, b); return c && { min, line: c.l.id, dir: c.d, label: H.lab ? H.lab(c.l, false) : c.l.cat + " " + c.l.nr, van: c.van, naar: c.naar }; };
/* geen lijn die aan allebei de kanten stopt: dan rijd je zonder lijn, op spoor 1 (heen) of 2 (terug) */
const vrij = (a, b) => ({ line: null, dir: 1, label: "Vrije rit", van: a < b ? 1 : 2, naar: a < b ? 1 : 2, min: null });
const vakken = []; N.sp.forEach((g) => { if (!IN.has(g.a) || !IN.has(g.b)) return; const A = H.st(g.a), B = H.st(g.b), h = lijn(g.a, g.b), t = lijn(g.b, g.a); if (!h || !t) console.log("· geen lijn die op allebei stopt, dus een vrije rit: " + A.n + " – " + B.n);
  const hsl = g.t === "hsl", len = H.km(A, B) * 1000; vakken.push({ a: g.a, b: g.b, len: r2(len), v: +g.v || (hsl ? 300 : 160), e: g.e || (hsl ? "25" : "3"), p: g.p || (hsl ? "hcts" : "htc"), hsl, heen: h || vrij(g.a, g.b), terug: t || vrij(g.b, g.a) }); });
/* stations met doorrijsporen in het midden (zoals Noorderkempen): IC's en HST's rijden daar zonder stop met baanvaksnelheid langs de perrons */
const DOOR = ["qmxpcuq0p", "qmxy0yscb"].filter((id) => IN.has(id));
/* Technicentre: ligt naast de baan achter de wisselstraat van dit station (scripts/gewest.gd) */
const TC = { station: "s2", naam: "Technicentre Rutledge" };
/* aan welke kant van het station komt een baanvak binnen? Een lijn die er doorheen rijdt, gaat aan de ene kant in en de andere uit */
const kop = (id) => N.ln.every((l) => { const k = l.stops.findIndex((q) => q.s === id); return k < 0 || k === 0 || k === l.stops.length - 1; });
const buren = (id) => vakken.flatMap((v) => (v.a === id ? [v.b] : v.b === id ? [v.a] : []));
const stations = S.filter((s) => buren(s.id).length).map((s) => { const B = buren(s.id), k = kop(s.id), kant = {}, tegen = {};
  N.ln.forEach((l) => { for (let i = 1; i < l.stops.length - 1; i++) if (l.stops[i].s === s.id) { const a = l.stops[i - 1].s, b = l.stops[i + 1].s; if (a !== b) { tegen[a + "|" + b] = (tegen[a + "|" + b] || 0) + 1; tegen[b + "|" + a] = (tegen[b + "|" + a] || 0) + 1; } } });
  /* beste verdeling: zoveel mogelijk doorgaande lijnen zonder kopmaken; bij gelijke stand de richting op de kaart */
  const ri = (id) => { const q = H.st(id), d = Math.hypot(q.x - s.x, q.y - s.y); return [(q.x - s.x) / d, (q.y - s.y) / d]; }; let best = -1e9;
  if (k) B.forEach((b) => (kant[b] = 1)); else for (let m = 0; m < 1 << B.length; m++) { let p = 0; for (let i = 0; i < B.length; i++) for (let j = i + 1; j < B.length; j++) { const w = (m >> i & 1) !== (m >> j & 1), a = ri(B[i]), b = ri(B[j]), c = a[0] * b[0] + a[1] * b[1]; p += w ? (tegen[B[i] + "|" + B[j]] || 0) * 10 - c : c; } if (!(m & 1)) p -= 0.001; if (p > best) { best = p; B.forEach((b, i) => (kant[b] = m >> i & 1 ? 1 : -1)); } }
  return { id: s.id, naam: s.n, naamFr: s.nf || s.n, gewest: s.gw, n: Math.max(+s.sp || 0, 2), kop: k, wv: +s.wv === 100 ? 100 : 80, kaart: [r2(s.x), r2(s.y)], schema: SCHEMA[s.id] || null, kant }; });
/* routes: HS Net zoekt ze zelf, op alleen de baanvakken waar te rijden is */
const heel = JSON.parse(JSON.stringify(N)), weg = new Set(vakken.map((v) => key(v.a, v.b))); H.use(Object.assign({}, heel, { sp: heel.sp.filter((g) => weg.has(key(g.a, g.b))) }));
const routes = {}; stations.forEach((a) => stations.forEach((b) => { if (a.id === b.id) return; const r = H.route(a.id, b.id); if (r && r.path.every((x) => IN.has(x))) routes[a.id + ">" + b.id] = r.path; }));
/* seinbeelden van de DMI (HTC) bij elke snelheid die voorkomt */
const cab = {}; [40, 80, 100, DMI.htcv, 160, ...vakken.map((v) => v.v)].forEach((v) => { const c = DMI.cabFor(Math.min(v, 450)); cab[v] = { beeld: c.c, cijfer: c.t }; });
const G = { versie: 1, gemaakt: new Date().toISOString(), gewest: GW, begin: { station: "s2", spoor: 8 }, dmiUrl: "https://mister-yoshi.github.io/HS_DMI.html?hs3d=1", doorrij: DOOR, technicentre: IN.has(TC.station) ? { station: TC.station, naam: TC.naam } : null, spanningsloos: DMI.spanningsloos, hslz: DMI.hslz, htcv: DMI.htcv, stations, vakken, routes, cab };
/* de kaart (tools/kaart.py) blijft geldig zolang de stations en lengtes gelijk zijn */
if (fs.existsSync(UIT)) { const O = JSON.parse(fs.readFileSync(UIT, "utf8")), ov = (v) => (O.vakken || []).find((w) => w.a === v.a && w.b === v.b && w.len === v.len && w.hsl === v.hsl && w.tak), os = (s) => (O.stations || []).find((w) => w.id === s.id && w.plek && JSON.stringify(w.kant) === JSON.stringify(s.kant));
  if (O.kaart && vakken.every(ov) && stations.every(os)) { vakken.forEach((v) => { const o = ov(v); v.bogen = o.bogen; v.tak = o.tak; v.af = o.af; }); stations.forEach((s) => (s.plek = os(s).plek)); G.kaart = O.kaart; console.log("✓ kaart overgenomen: kaart.py is niet nodig"); } else console.log("· de kaart is veranderd: draai python3 tools/kaart.py"); }
fs.writeFileSync(UIT, JSON.stringify(G));
console.log("✓ " + UIT + ": " + stations.length + " stations, " + vakken.length + " baanvakken, " + Math.round(vakken.reduce((q, v) => q + v.len, 0) / 1000) + " km, " + Object.keys(routes).length + " routes");
/* verkeer: alle treinen van HS Net op één dag die door het gewest rijden (HS.net.trips), met hun sporen en tijden (minuten na middernacht).
   Knoop: [station, aankomst, vertrek, spoor]; spoor 0 = rijdt door. Waar een trein het gewest in- of uitgaat staat null. */
{ H.use(raw.net || raw); const DAG = arg("dag", "2027-01-05") /* een gewone dinsdag: op 31 december rijdt er na 20 uur niets */, dag = new Date(DAG + "T12:00:00"), nr = Object.fromEntries(stations.map((s, i) => [s.id, i])), T = [], zonder = new Set(), namen = [], lijnen = [], nmi = (id) => { const q = H.st(id), a = [q.n || id, q.nf || q.n || id]; let i = namen.findIndex((w) => w[0] === a[0]); if (i < 0) i = namen.push(a) - 1; return i; }, lni = (l) => { let i = lijnen.findIndex((w) => w.id === l.id); if (i < 0) i = lijnen.push({ id: l.id, l: H.lab(l, false), cat: l.cat, kl: l.col || "#4d7cff" }) - 1; return i; };
  const soort = (l) => l.mt || ({ "MR08": "mr08", "ICMm": "icmm", "ICNG": "icng", "FLIRT": "flirt", "SNG": "sng", "SLT": "slt" }[(l.mat || "").split(/[ (]/)[0]] || "");
  for (const l of H.get().ln) { if (l.bus) continue; for (const tr of H.trips(l, dag)) { if (tr.cancel || tr.x) continue; const K = []; tr.stops.forEach((s, i) => { if (i) { const v = tr.stops[i - 1], r = H.routeFor ? H.routeFor(l, v.s, s.s) : H.route(v.s, s.s), P = r ? r.path : [v.s, s.s]; let tot = 0; const d = [0]; for (let j = 1; j < P.length; j++) { tot += H.km(H.st(P[j - 1]), H.st(P[j])); d.push(tot); } for (let j = 1; j < P.length - 1; j++) { const t = v.dep + ((s.arr - v.dep) * d[j]) / tot; K.push([P[j], t, t, 0]); } } K.push([s.s, s.arr, s.dep, parseInt(s.tr, 10) || 1]); });
    let nu = null; const uit = []; K.forEach((k, i) => { if (nr[k[0]] == null) { if (nu) { nu.push(null); uit.push(nu); nu = null; } return; } if (!nu) nu = i ? [null] : []; nu.push([nr[k[0]], r2(k[1]), r2(k[2]), k[3]]); }); if (nu) uit.push(nu);
    const mt = soort(l); if (!mt) { zonder.add(H.lab(l, false)); continue; } uit.filter((q) => q.filter(Boolean).length > 1).forEach((q) => T.push({ l: H.lab(l, false), li: lni(l), s: tr.stops.map((w) => nmi(w.s)), nr: String(tr.nr || ""), mt, n: Math.max(1, +l.mtn || 1), k: q })); } }
  /* begin- en eindpunt: een stel dat aankomt, vertrekt weer van hetzelfde spoor (zelfde soort en lengte, binnen anderhalf uur). Dat wordt één trein,
     met de lijnen achter elkaar in l: [vanaf knoop, lijn, treinnummer, nummer in lijnen, alle haltes als nummers in namen] (voor de vertrekborden) */
  T.forEach((t) => (t.l = [[0, t.l, t.nr, t.li, t.s]])); T.forEach((t) => { delete t.nr; delete t.li; delete t.s; }); let paar = 0; const einde = (t) => t.k[t.k.length - 1];
  const begin = T.filter((t) => t.k[0]).sort((a, b) => a.k[0][2] - b.k[0][2]), dicht = T.filter(einde).sort((a, b) => einde(a)[1] - einde(b)[1]);
  for (const b of begin) { const e = dicht.filter((q) => !q.weg && !q.naar && q !== b && einde(q)[0] === b.k[0][0] && einde(q)[3] === b.k[0][3] && q.mt === b.mt && q.n === b.n && einde(q)[1] < b.k[0][2] - 1 && b.k[0][2] - einde(q)[1] < 90).pop(); if (e) { e.naar = b; b.uit = e; paar++; } }
  const heel = []; T.forEach((t) => { if (t.uit) return; let q = t.naar; const r = { mt: t.mt, n: t.n, l: t.l, k: t.k }; while (q) { const m = r.k.length - 1; r.k[m][2] = q.k[0][2]; r.l.push([m, ...q.l[0].slice(1)]); r.k.push(...q.k.slice(1)); q = q.naar; } if (r.k[0]) r.k[0][1] = r.k[0][2] - 12; const z = einde(r); if (z) z[2] = z[1] + 8; heel.push(r); });
  const ritten = T.length; T.length = 0; T.push(...heel);
  const V = UIT.replace("gewest-", "verkeer-"); fs.writeFileSync(V, JSON.stringify({ versie: 1, dag: DAG, gewest: GW, stations: stations.map((s) => s.id), namen, lijnen, treinen: T })); const M = {}; T.forEach((t) => (M[t.mt] = (M[t.mt] || 0) + 1));
  console.log("✓ " + V + ": " + ritten + " treinritten met " + T.length + " treinen op " + DAG + " (" + Object.entries(M).map(([k, n]) => k + " " + n).join(", ") + "), " + paar + " keer gekeerd" + (zonder.size ? "; zonder treintype: " + [...zonder].join(", ") : "")); }
const nm = (id) => stations.find((s) => s.id === id).naam; stations.forEach((s) => console.log("  " + s.naam + (s.kop ? " (kop)" : "") + ": " + [-1, 1].map((k) => Object.keys(s.kant).filter((b) => s.kant[b] === k).map(nm).join(", ") || "–").join("  ◄►  ")));
