#!/usr/bin/env python3
"""HS Godot: de open wereld. Legt alle stations en baanvakken van data/gewest-….json op één kaart die helemaal sluit.
   - De lengtes komen uit HS Net en blijven precies kloppen; de stations liggen zoals op de kaart van HS Net, iets dichter bij elkaar
     (de baan maakt bochten, dus hij is langer dan de rechte lijn).
   - Een station ligt recht. Voorbij de wisselstraat takken de lijnen af: de middelste rechtdoor, de andere met een boog naar links of rechts.
   Uitkomst: per station `plek` [x, y, richting], per baanvak `bogen` (langs het spoor, vanaf station a) en `tak` (−1 rechts, 0, 1 links; per kant).
     python3 tools/kaart.py [data/gewest-rutledge.json]                 (na tools/gewest.mjs) """
import json, math, sys
import numpy as np
from scipy.optimize import least_squares
F = sys.argv[1] if len(sys.argv) > 1 else "data/gewest-rutledge.json"
D = json.load(open(F)); S = {s["id"]: s for s in D["stations"]}; V = D["vakken"]; IDS = list(S)
SCHAAL, KRIMP, STEL = 3000.0, .955, 202.0
J, ZONE = 1050.0, 420.0          # hier begint de aftakking, en zoveel verder liggen de sporen los van elkaar
TC = (D.get("technicentre") or {}).get("station"); J_TC = 1900.0      # naast het Technicentre pas erna naar rechts
R_TAK, O_TAK, L_TAK = 1900.0, 100.0, 520.0
R_MIN, R_HSL = 1900.0, 7000.0
P0 = {i: np.array([S[i]["kaart"][0], -S[i]["kaart"][1]]) * SCHAAL * KRIMP for i in IDS}
mid = sum(P0.values()) / len(P0); P0 = {i: p - mid for i, p in P0.items()}
kant = lambda a, b: int(S[a]["kant"][b])
# een baanvak zonder lijn: aan welke kant? De kant waar de meeste buren in dezelfde richting liggen
for v in V:
    for a, b in ((v["a"], v["b"]), (v["b"], v["a"])):
        if b not in S[a]["kant"]:
            d = P0[b] - P0[a]; w = sum(k * np.dot(P0[c] - P0[a], d) / np.linalg.norm(P0[c] - P0[a]) for c, k in S[a]["kant"].items()); S[a]["kant"][b] = 1 if w >= 0 else -1
hoek = lambda v: math.atan2(v[1], v[0]); nrm = lambda h: (h + math.pi) % (2 * math.pi) - math.pi
# richting van elk station: gemiddeld naar zijn buren aan de voorkant
TH = {}
for i in IDS:
    m = sum((P0[b] - P0[i]) / np.linalg.norm(P0[b] - P0[i]) * k for b, k in S[i]["kant"].items()); TH[i] = hoek(m)
# aftakkingen per kant: van links naar rechts gesorteerd
TAK = {}
for i in IDS:
    for k in (1, -1):
        B = [b for b in S[i]["kant"] if S[i]["kant"][b] == k]; as_ = TH[i] + (0 if k > 0 else math.pi)
        B.sort(key=lambda b: -nrm(hoek(P0[b] - P0[i]) - as_)); n = len(B)          # eerst de meest linkse
        if n < 2: t = [0] * n
        elif n == 2: t = [1, 0] if abs(nrm(hoek(P0[B[1]] - P0[i]) - as_)) < abs(nrm(hoek(P0[B[0]] - P0[i]) - as_)) else [0, -1]
        else: assert n == 3, "meer dan drie lijnen aan één kant van " + S[i]["naam"]; t = [1, 0, -1]
        for b, q in zip(B, t): TAK[i, b] = q
begin = lambda i, b: J_TC if i == TC and TAK[i, b] < 0 else J
recht = lambda i: (J_TC if i == TC else J) + ZONE + 60
STAP = 10.0
def krommes(v):
    """Vakjes met een onbekende kromming, plus de vaste bogen van de aftakkingen (x vanaf de stopplaats in a)."""
    L = v["len"]; a, b = v["a"], v["b"]; vast = []; ja, jb = begin(a, b), begin(b, a)
    if TAK[a, b]: vast.append((ja, ja + L_TAK, TAK[a, b] / R_TAK, O_TAK))
    if TAK[b, a]: # van a naar b gereden keert de kromming van die tak om
        vast.append((L - STEL - jb - L_TAK, L - STEL - jb, -TAK[b, a] / R_TAK, O_TAK))
    # rechtdoor: recht tot voorbij de aftakkingen (en het Technicentre), want die liggen in de maten van het rechte stuk
    x0 = (ja + L_TAK if TAK[a, b] else recht(a)) + 30; x1 = L - STEL - (jb + L_TAK if TAK[b, a] else recht(b)) - 30
    if v["hsl"]:      # bij de stations krap, op de HSL ruim
        z = 4200.0; r = np.concatenate([np.linspace(x0, z, 3), np.linspace(z, L - z, 9)[1:], np.linspace(L - z, x1, 3)[1:]])
    else: n = int(np.clip((x1 - x0) / 2600.0, 5, 16)); r = np.linspace(x0, x1, n + 1)
    vak = [(r[i], r[i + 1], min(260.0, (r[i + 1] - r[i]) * .3)) for i in range(len(r) - 1)]
    lim = [1 / R_HSL if v["hsl"] and 4100 < q[0] and q[1] < L - 4100 else 1 / R_MIN for q in vak]
    return vast, vak, np.array(lim)
class Vak:
    def __init__(s, v):
        s.v = v; s.vast, s.vak, s.lim = krommes(v); s.L = v["len"]; n = int(s.L / STAP) + 2; X = np.arange(n) * STAP
        tr = lambda a, b, o: np.clip(np.minimum(X - a, b - X) / o, 0, 1)
        s.B = np.array([tr(*q) for q in s.vak]); s.K0 = sum((k * tr(a, b, o) for a, b, k, o in s.vast), np.zeros(n))
    def eind(s, c):
        """Eindpunt en richting vanaf (0, 0), richting 0: dezelfde rekenstappen als scripts/baan.gd."""
        K = s.K0 + c @ s.B; H = np.concatenate([[0], np.cumsum((K[:-1] + K[1:]) * .5 * STAP)]); M = H[:-1] + (K[:-1] * 3 + K[1:]) * .125 * STAP
        i = int(s.L / STAP); x = np.sum(np.cos(M[:i])) * STAP; y = np.sum(np.sin(M[:i])) * STAP; d = s.L - i * STAP
        h = H[i] + K[i] * d + (K[i + 1] - K[i]) * d * d / (2 * STAP); m = H[i] + K[i] * d * .5; return np.array([x + math.cos(m) * d, y + math.sin(m) * d, h])
    def lijn(s, c, stap=5):
        K = s.K0 + c @ s.B; H = np.concatenate([[0], np.cumsum((K[:-1] + K[1:]) * .5 * STAP)]); M = H[:-1] + (K[:-1] * 3 + K[1:]) * .125 * STAP
        return np.concatenate([[[0, 0]], np.stack([np.cumsum(np.cos(M)), np.cumsum(np.sin(M))], 1) * STAP])[::stap]
W = [Vak(v) for v in V]
def houding(i, buur, P, T):
    """Stopplaats (neus) en richting bij het vertrek van i naar buur."""
    k = kant(i, buur); h = T + (0 if k > 0 else math.pi); return P + np.array([math.cos(h), math.sin(h)]) * STEL / 2 + np.array([-math.sin(h), math.cos(h)]) * 2.25, h      # het midden van een station ligt tussen de twee sporen
def aankomst(i, buur, P, T):
    k = kant(i, buur); h = T + (math.pi if k > 0 else 0); return P + np.array([math.cos(h), math.sin(h)]) * STEL / 2 + np.array([-math.sin(h), math.cos(h)]) * 2.25, h
nS = len(IDS); of = [0]
for w in W: of.append(of[-1] + len(w.vak))
def uit(z):
    P = {i: P0[i] + z[3 * k:3 * k + 2] * 1000 for k, i in enumerate(IDS)}; T = {i: TH[i] + z[3 * k + 2] for k, i in enumerate(IDS)}
    return P, T, [z[3 * nS + of[j]:3 * nS + of[j + 1]] * 1e-4 for j in range(len(W))]
def mis(w, c, P, T):
    a, b = w.v["a"], w.v["b"]; p, h = houding(a, b, P[a], T[a]); q, g = aankomst(b, a, P[b], T[b]); e = w.eind(c)
    r = p + np.array([math.cos(h) * e[0] - math.sin(h) * e[1], math.sin(h) * e[0] + math.cos(h) * e[1]]); return np.array([r[0] - q[0], r[1] - q[1], nrm(h + e[2] - g) * 8000])
def fout(z, w_=1.0):
    P, T, C = uit(z); r = [z[:3 * nS] * np.tile([.25, .25, 1.2], nS)]
    for w, c in zip(W, C): r.append(mis(w, c, P, T) * .05 * w_); q = c / w.lim; r.append(q * .5); r.append(np.maximum(0, np.abs(q) - .85) * 30)
    return np.concatenate(r)
rng = np.random.default_rng(151); z0 = np.concatenate([np.zeros(3 * nS), *[np.where(np.arange(len(w.vak)) % 2, 1, -1) * rng.uniform(.6, 1.4) * w.lim * 1e4 * .25 for w in W]])
z = least_squares(fout, z0, x_scale="jac", max_nfev=150).x
P, T, C = uit(z)
# daarna elk baanvak precies laten sluiten (kleinste aanpassing)
for w, j in zip(W, range(len(W))):
    c = C[j]
    for _ in range(12):
        m = mis(w, c, P, T); Jm = np.array([(mis(w, c + e, P, T) - m) / 1e-8 for e in np.eye(len(c)) * 1e-8]).T; c = c - (w.lim ** 2)[:, None] * Jm.T @ np.linalg.solve(Jm * w.lim ** 2 @ Jm.T, m)
    C[j] = c
slecht = 0; LIJN = []
for w, c in zip(W, C):
    a, b = w.v["a"], w.v["b"]; m = mis(w, c, P, T); r = 1 / np.max(np.abs(c)); ok = np.max(np.abs(c) / w.lim) < 1.02 and np.max(np.abs(m)) < .001; slecht += not ok
    print("%s %s – %s: %.1f km, kleinste straal %.0f m, sluit op %.4f mm, tak %d/%d" % ("✓" if ok else "✗", S[a]["naam"], S[b]["naam"], w.L / 1000, r, np.max(np.abs(m[:2])) * 1000, TAK[a, b], TAK[b, a]))
    p, h = houding(a, b, P[a], T[a]); q = w.lijn(c); LIJN.append(np.stack([p[0] + math.cos(h) * q[:, 0] - math.sin(h) * q[:, 1], p[1] + math.sin(h) * q[:, 0] + math.cos(h) * q[:, 1]], 1))
# komen twee baanvakken elkaar ergens te dicht bij (behalve bij hun gezamenlijke station)?
for i in range(len(W)):
    for j in range(i):
        A, B = LIJN[i], LIJN[j]; d = np.sqrt(((A[:, None, :] - B[None, :, :]) ** 2).sum(2)); gem = {W[i].v["a"], W[i].v["b"]} & {W[j].v["a"], W[j].v["b"]}
        for s in gem: ver = lambda X: np.sqrt(((X - P[s]) ** 2).sum(1)) > (3600 if s == TC else 2600); d = np.where(ver(A)[:, None] | ver(B)[None, :], d, 1e9)
        if d.min() < 150: k = np.unravel_index(d.argmin(), d.shape); slecht += 1; print("✗ te dicht: %s–%s en %s–%s, %.0f m" % tuple([S[x]["naam"] for x in (W[i].v["a"], W[i].v["b"], W[j].v["a"], W[j].v["b"])] + [d.min()]))
for i in IDS: S[i]["plek"] = [round(float(P[i][0]), 4), round(float(P[i][1]), 4), round(nrm(T[i]), 9)]; print("  %-22s %.1f km naast de kaart, %.0f° gedraaid" % (S[i]["naam"], np.linalg.norm(P[i] - P0[i]) / 1000, math.degrees(T[i] - TH[i])))
for w, c in zip(W, C):
    w.v["bogen"] = [{"a": a, "b": b, "k": k, "o": o} for a, b, k, o in w.vast] + [{"a": q[0], "b": q[1], "k": float(k), "o": q[2]} for q, k in zip(w.vak, c)]; w.v["bogen"].sort(key=lambda q: q["a"])
    a, b = w.v["a"], w.v["b"]; w.v["tak"] = [TAK[a, b], TAK[b, a]]; w.v["af"] = [begin(a, b), begin(b, a)]
D["kaart"] = {"zone": ZONE, "krimp": KRIMP}; json.dump(D, open(F, "w"), ensure_ascii=False, separators=(",", ":")); print("✓ " + F if not slecht else "✗ %d problemen" % slecht); sys.exit(1 if slecht else 0)
