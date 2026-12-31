#!/usr/bin/env python3
"""HS Godot: de treingeluiden maken (geluid/*.wav). Alles is berekend, er zitten geen opnames in.
   De DMI-signalen horen hier NIET bij: die komen uit de echte DMI.   python3 tools/geluid.py"""
import os, wave
import numpy as np
SR = 32000; r = np.random.default_rng(151)
UIT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "geluid")

def ruis(sec, vorm):
    """Ruis met een gekozen klankkleur (vorm = sterkte per frequentie). Herhaalt naadloos."""
    n = int(sec * SR); f = np.fft.rfftfreq(n, 1 / SR)
    return norm(np.fft.irfft(np.exp(2j * np.pi * r.random(len(f))) * vorm(np.maximum(f, 1.0)), n))
def norm(x): return x / np.sqrt(np.mean(x ** 2))
def t(sec): return np.arange(int(sec * SR)) / SR
def heel(f, sec): return round(f * sec) / sec          # hele golven in de lus: geen tik bij het herhalen
def band(f, m, b): return np.exp(-(np.log(f / m) / b) ** 2)
def bewaar(naam, x, top=0.8):
    x = np.tanh(x / np.max(np.abs(x)) * 1.15); x = x / np.max(np.abs(x)) * top
    with wave.open(os.path.join(UIT, naam + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
    print("%-12s %.1f s  rms %.2f" % (naam, len(x) / SR, np.sqrt(np.mean(x ** 2))))

# --- lussen ---
S = 4.0; T = t(S)
rol = ruis(S, lambda f: 1.0 * band(f, 75, .55) + .6 * band(f, 240, .35) + .35 * band(f, 620, .4) + .10 * band(f, 1600, .5))
bewaar("rollen", rol * (1 + .10 * np.sin(2 * np.pi * 2.5 * T) + .06 * np.sin(2 * np.pi * 7 * T)))
wnd = ruis(S, lambda f: band(f, 420, .9) + .35 * band(f, 2200, .7))
bewaar("wind", wnd * (1 + .22 * np.sin(2 * np.pi * .5 * T) + .12 * np.sin(2 * np.pi * 1.25 * T + 1)))
m = sum(a * np.sin(2 * np.pi * heel(110 * k, S) * T + k) for k, a in [(1, .5), (2, 1), (3, .35), (4, .55), (6, .28), (8, .16), (12, .08)])
m += .16 * np.sin(2 * np.pi * heel(1320, S) * T) * (1 + .5 * np.sin(2 * np.pi * heel(110, S) * T)) + .07 * np.sin(2 * np.pi * heel(1540, S) * T)
bewaar("motor", m, .7)
b = sum(a * np.sin(2 * np.pi * f * T) for f, a in [(50, .5), (100, 1), (200, .35), (300, .15)])
bewaar("cabine", .5 * norm(b) + ruis(S, lambda f: band(f, 170, .8) + .2 * band(f, 900, .8)), .6)
pi = sum(a * np.sin(2 * np.pi * heel(f, S) * T + 3 * np.sin(2 * np.pi * heel(v, S) * T)) for f, a, v in [(1870, 1, 5), (2460, .55, 6.5), (3120, .3, 4)])
bewaar("remmen", pi * (.6 + .4 * np.sin(2 * np.pi * 1.5 * T)) + 1.1 * ruis(S, lambda f: band(f, 1500, .7)), .6)
# vogels in de ochtend: losse fluitjes, sommige herhaald
S2 = 12.0; vog = np.zeros(int(S2 * SR))
for _ in range(26):
    f0 = r.uniform(2300, 5200); n = r.integers(2, 6); st = r.uniform(0, S2 - 1.6); kr = r.uniform(-900, 900); a = r.uniform(.15, 1)
    for k in range(n):
        d = r.uniform(.05, .13); q = t(d); fl = np.sin(2 * np.pi * (f0 * q + kr * q ** 2 / (2 * d)) + 2.2 * np.sin(2 * np.pi * 28 * q)) * np.sin(np.pi * q / d) ** 2
        i = int((st + k * d * 1.7) * SR); vog[i:i + len(fl)] += a * fl
bewaar("vogels", vog + .012 * ruis(S2, lambda f: band(f, 700, 1.0)), .6)

# --- losse geluiden ---
q = t(1.5); sis = ruis(1.5, lambda f: band(f, 4200, .7) + .3 * band(f, 1200, .6))
bewaar("lucht", sis * np.minimum(q / .02, 1) * np.exp(-q * 3.6) * np.minimum((1.5 - q) / .1, 1), .7)
q = t(2.6); x = np.zeros(len(q))
for k in range(7):  # waarschuwing: deuren gaan dicht
    s = (q >= k * .24) & (q < k * .24 + .13); p = q[s] - k * .24
    x[s] += (np.sin(2 * np.pi * 1760 * p) + .3 * np.sin(2 * np.pi * 3520 * p)) * np.minimum(np.minimum(p, .13 - p) / .006, 1) * .55
sch = ruis(2.6, lambda f: band(f, 900, .8)); x += sch * .16 * np.exp(-((q - 1.75) / .28) ** 2)
def bons(x, q, t0, f, a): p = np.maximum(q - t0, 0); x += (q >= t0) * a * np.exp(-p * 26) * (np.sin(2 * np.pi * f * p) + .5 * np.sin(2 * np.pi * f * 2.7 * p))
bons(x, q, 2.12, 92, 1.3); bewaar("deur_dicht", x)
q = t(1.8); x = ruis(1.8, lambda f: band(f, 3000, .8)) * .25 * np.exp(-q * 5) * np.minimum(q / .01, 1); bons(x, q, .22, 110, 1.0)
x += ruis(1.8, lambda f: band(f, 800, .8)) * .14 * np.exp(-((q - .8) / .3) ** 2); bons(x, q, 1.3, 80, .7); bewaar("deur_open", x)
q = t(1.7); h = sum(a * np.sin(2 * np.pi * f * k * q + .4 * np.sin(2 * np.pi * 5.2 * q)) / k ** .8 for f, a in [(311, 1), (370, .9), (466, .6)] for k in range(1, 9))
bewaar("hoorn", h * np.minimum(q / .05, 1) * np.minimum((1.7 - q) / .22, 1), .8)
q = t(.30); x = np.zeros(len(q))
for t0, a in ((0, 1), (.0, .4)): bons(x, q, t0, 68, a); bons(x, q, t0, 340, a * .35)
bewaar("wissel", x + ruis(.3, lambda f: band(f, 500, .8)) * .12 * np.exp(-q * 30))
q = t(.06); bewaar("tik", (np.sin(2 * np.pi * 1400 * q) + ruis(.06, lambda f: band(f, 2500, .6)) * .5) * np.exp(-q * 130), .5)
# voetstappen: steen (perron, plein) en gras
q = t(.16); bewaar("stap_steen", (np.sin(2 * np.pi * 120 * q) * np.exp(-q * 70) + ruis(.16, lambda f: band(f, 1700, .8)) * .35 * np.exp(-q * 75) + ruis(.16, lambda f: band(f, 3200, .5)) * .12 * np.exp(-((q - .05) / .02) ** 2)) * np.minimum(q / .002, 1), .6)
q = t(.24); bewaar("stap_gras", ruis(.24, lambda f: band(f, 2600, .9)) * (np.exp(-((q - .04) / .03) ** 2) + .6 * np.exp(-((q - .12) / .04) ** 2)) * np.minimum((.24 - q) / .03, 1), .5)
# poortjes: goed (twee tonen omhoog), fout (laag) en de deurtjes
def toon(f, sec): q = t(sec); return (np.sin(2 * np.pi * f * q) + .25 * np.sin(4 * np.pi * f * q)) * np.minimum(np.minimum(q / .004, 1), (sec - q) / .02)
bewaar("poort_goed", np.concatenate([toon(1175, .08), toon(1760, .15)]), .5)
bewaar("poort_fout", np.concatenate([toon(330, .16), np.zeros(int(.06 * SR)), toon(262, .28)]), .55)
q = t(.5); bewaar("poort_deur", ruis(.5, lambda f: band(f, 900, .8)) * np.sin(np.pi * q / .5) ** 1.5 * .5 + np.sin(2 * np.pi * 95 * q) * np.exp(-((q - .43) / .02) ** 2), .5)
q = t(.9); bewaar("kaartje", ruis(.9, lambda f: band(f, 2400, .6)) * (np.sin(2 * np.pi * 14 * q) > 0) * np.exp(-((q - .4) / .3) ** 2) * .6 + np.concatenate([np.zeros(int(.72 * SR)), toon(1560, .18)])[:len(q)], .5)
# geroezemoes in de stationshal: veel onverstaanbare stemmen door elkaar (berekend, geen opnames), met galm; herhaalt naadloos
S3 = 14.0; N = int(S3 * SR); hal = np.zeros(N); T3 = np.arange(N) / SR; f_ = np.fft.rfftfreq(N, 1 / SR)
for v in range(16):
    f0 = heel(r.choice([r.uniform(95, 135), r.uniform(175, 235)]), S3); w_ = np.zeros(N); lettergreep = r.uniform(3.6, 5.2); s_ = r.uniform(0, 1)
    hoogte = f0 * T3 + .012 * f0 * np.sin(2 * np.pi * heel(.6 + .5 * r.random(), S3) * T3 + r.uniform(0, 6))
    for h in range(1, 14): w_ += np.sin(2 * np.pi * h * hoogte + r.uniform(0, 6)) / h ** .8
    uit_ = np.zeros(N); k = 0
    while s_ < S3 - .4:
        if r.random() < .22: s_ += r.uniform(.3, 1.4); continue         # adempauze
        d = r.uniform(.8, 1.2) / lettergreep; i0 = int(s_ * SR); n_ = min(int(d * SR), N - i0); om = np.sin(np.pi * np.arange(n_) / n_) ** .8
        F1, F2 = r.uniform(300, 750), r.uniform(900, 2100); X = np.fft.rfft(w_[i0:i0 + n_] * om); g = np.fft.rfftfreq(n_, 1 / SR)
        uit_[i0:i0 + n_] += np.fft.irfft(X * (band(np.maximum(g, 1), F1, .25) + .5 * band(np.maximum(g, 1), F2, .15)), n_) * r.uniform(.5, 1); s_ += d * .9
    hal += norm(uit_) * r.uniform(.3, 1)
na = np.zeros(N); L_ = int(2.4 * SR); na[:L_] = r.standard_normal(L_) * np.exp(-np.arange(L_) / SR * 2.6); na[0] += 14       # galm, rond de lus heen
hal = np.fft.irfft(np.fft.rfft(hal) * np.fft.rfft(na) * (1 / (1 + (f_ / 2300) ** 2)), N)
bewaar("geroezemoes", norm(hal) + .25 * ruis(S3, lambda f: band(f, 260, .9)), .55)
# deuren van de trein: sluitsignaal (piepjes) en de knop; koppeling: lucht en een stevige klik aan het eind
bewaar("deur_piep", np.concatenate([np.concatenate([toon(1480, .11), np.zeros(int(.13 * SR))]) for _ in range(6)]), .4)
bewaar("deur_knop", toon(990, .09), .35)
q = t(4.0); bewaar("koppeling", ruis(4.0, lambda f: band(f, 1900, .9)) * (np.exp(-((q - .35) / .3) ** 2) + .55 * np.exp(-((q - 3.1) / .45) ** 2)) * .6 + np.sin(2 * np.pi * (70 + 14 * q) * q) * .22 * np.minimum(np.minimum(q / .3, 1), np.maximum(0, 3.6 - q)) * (q < 3.6) + (np.sin(2 * np.pi * 62 * q) + .5 * ruis(4.0, lambda f: band(f, 700, .8))) * np.exp(-np.maximum(0, q - 3.62) * 16) * (q > 3.62), .6)
