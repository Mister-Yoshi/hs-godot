@tool
extends RefCounted
## HS Godot: een heel gewest (data/gewest-….json uit tools/gewest.mjs). Maakt van een route een rit om te bouwen (stroom.gd) en te rijden (rijden.gd).
## Stations, lengtes, sporen, lijnen en routes komen uit HS Net; hier wordt alleen neergelegd waar de rails op een emplacement liggen
## (zelfde regels als hs-rit3d.js op de site en tools/hsroute.mjs: eilandperrons 1|2, 3|4 …, wisselstraat 9 m per meter opzij, 200 tot 600 m).
##
## Elk station heeft een vaste eigen ligging: x = 0 is de neus van een trein die naar `voor` vertrekt, de trein staat op −202 … 0.
## Rijd je de andere kant op (om), dan is het station een halve slag gedraaid. Zo staat alles er in beide richtingen hetzelfde bij.

const TREIN := 202.0
const MAIN := [0.0, -4.5]
const VOOR := 130.0          # tot hier zijn de perronsporen recht (vaste ligging) …
const ACHTER := -332.0       # … en vanaf hier
const PERRON := [-316.0, 114.0]      # 430 m: lang genoeg voor twee gekoppelde stellen (404 m), met het midden bij een enkel stel
const STOOT := -311.6        # stootjukken van een kopstation
const SEIN := 122.0          # vertreksein: net voorbij het perron
const BOOG := 18.0           # halve lengte van een wisselboog
const DOOR := 1900.0         # zoveel spoor voorbij het laatste station

var D := {}
var st := {}                 # id -> station
var _vak := {}               # "a>b" -> [baanvak, heen?]


static func lees(j: Dictionary):
	var g = load("res://scripts/gewest.gd").new()
	g.D = j
	for s in j["stations"]:
		g.st[s["id"]] = s
	for v in j["vakken"]:
		g._vak[v["a"] + ">" + v["b"]] = [v, true]
		g._vak[v["b"] + ">" + v["a"]] = [v, false]
	if j.get("technicentre"):
		g.st["tc"] = {"id": "tc", "naam": j["technicentre"]["naam"], "naamFr": j["technicentre"]["naam"], "n": TC_Y.size(), "kop": true, "kant": {}, "schema": [176, 224] if g.st[j["technicentre"]["station"]]["schema"] else null, "kaart": g.st[j["technicentre"]["station"]]["kaart"]}
	return g


# ---------- Technicentre: naast de baan achter de wisselstraat van Rutledge Centraal ----------
# Vaste ligging van dat station: x omhoog = de stad uit. Zeven sporen van 430 m; via het rechter hoofdspoor en de kruiswissel
# kom je op elk perron. Spoor 1 en 2 = opstellen, 3 = wasstraat, 4 tot en met 7 = werkplaats.
const TC_Y := [-18.0, -23.5, -31.0, -39.0, -46.0, -53.0, -60.0]
const TC_WISSEL := 1000.0      # hier takt het uitrijspoor af
const TC_N := 7.0              # helling 1 : 7
const TC_EIND := 1860.0        # stootjukken, op een portaal
const TC_UIT := 1430.0         # uitrijsein van elk spoor: hierachter sta je vrij van de wissels
const TC_ROOD := 1850.0        # rood sein bij het stootjuk: tot hier mag je
const TC_MIDDEN := 1645.0      # het midden van een geparkeerde trein
const TC_LANG := 1746.0        # van stopplaats aan het perron tot stopplaats in het Technicentre


func tc_station() -> String:
	return D["technicentre"]["station"] if D.get("technicentre") else ""


## Zijwaartse plek van Technicentre-spoor y op plek c (vaste ligging).
static func tc_y(y: float, c: float) -> float:
	var m: float = MAIN[1]
	return m - (_r(c - TC_WISSEL - BOOG) - _r(c - TC_WISSEL - BOOG - TC_N * (m - y))) / TC_N


## Rails, draden en portalen van het Technicentre toevoegen aan een rit langs station s.
func _technicentre(uit: Dictionary, s: Dictionary) -> void:
	var om: bool = s["om"]
	var plek := func(c: float, y: float) -> Array:
		return [s["x"] - c - TREIN, MAIN[1] - y] if om else [s["x"] + c, y]
	var lijst := func(y: float, c0: float, c1: float) -> Array:
		var p := []
		var recht := TC_WISSEL + 2.0 * BOOG + TC_N * (MAIN[1] - y)      # vanaf hier ligt het spoor recht
		var c := c0
		while c < minf(c1, recht):
			p.append(plek.call(c, tc_y(y, c)))
			c += 3.0
		p.append(plek.call(recht, y))
		if c1 > recht:
			p.append(plek.call(c1, y))
		if om:
			p.reverse()
		return p
	for i in TC_Y.size():
		var y: float = TC_Y[i]
		var af := TC_WISSEL if i == TC_Y.size() - 1 else TC_WISSEL + TC_N * (MAIN[1] - y)      # hier verlaat hij het moederspoor
		uit["sporen"].append({"id": "tc-%d" % (i + 1), "soort": "wissel", "kaal": true, "pts": lijst.call(y, af, TC_EIND)})
		uit["sporen"].append({"id": "draad", "soort": "draad", "pts": lijst.call(y, floorf((af - 4.0) / 60.0) * 60.0, TC_EIND)})
		uit["seinen"].append(_sein("T%d" % (i + 1), "spoor", plek.call(TC_UIT, 0.0)[0], plek.call(0.0, y + 2.2)[1], {"beeld": "r", "cijfer": ""}, {"id": "tc/%d" % (i + 1), "halte": 100, "spoor": i + 1, "om": not om, "groen": D["cab"]["40"], "vrij": "zicht", "smal": true}))
		uit["seinen"].append(_sein("S%d" % (i + 1), "spoor", plek.call(TC_ROOD, 0.0)[0], plek.call(0.0, y - 2.2)[1], {"beeld": "r", "cijfer": ""}, {"id": "tc/%d/stop" % (i + 1), "halte": 101, "spoor": i + 1, "om": om, "groen": D["cab"]["40"], "vrij": "stop", "smal": true}))
	uit["extra"] = [{"tc": true, "id": "tc", "naam": st["tc"]["naam"], "x": s["x"], "om": om, "mid": plek.call(TC_MIDDEN - 101.0, 0.0)[0]}]


## Rangeren: van spoor `a` naar spoor `b`, het Technicentre in (erin = true) of naar een perron. De wereld is die van een gewone rit.
func rangeer(erin: bool, a: int, b: int) -> Dictionary:
	var id := tc_station()
	var buur: String = rechtdoor(id, 1)      # de lijn die rechtdoor gaat: daar ligt het Technicentre naast
	var sp: int = a if erin else b
	var R := rit([id, buur], sp) if erin else rit([buur, id], int(lijn(buur, id)["van"]), sp)
	var s: Dictionary = R["stations"][0 if erin else 1]
	var ty: float = TC_Y[(b if erin else a) - 1]
	var X: float = s["x"]
	var m: float = MAIN[1] if erin else MAIN[0]
	var pts := []
	var q: Vector2 = s["maat"]
	if erin:
		pts = [[X - 500.0, s["y"]], [X, s["y"]]] + _straat(s, s["y"], m, 0.0, q.y, 1)
		var c := TC_WISSEL
		while c < 1500.0:
			pts.append([X + c, tc_y(ty, c)])
			c += 3.0
		pts.append([X + TC_EIND, ty])
	else:
		pts = [[X - TREIN - TC_EIND, MAIN[1] - ty]]
		var c := 1500.0
		while c > TC_WISSEL:
			pts.append([X - TREIN - c, MAIN[1] - tc_y(ty, c)])
			c -= 3.0
		pts.append_array(_straat(s, s["y"], m, 0.0, q.y, -1) + [[X, s["y"]], [X + 500.0, s["y"]]])
	R["spoor"] = pts
	var tc: Dictionary = st["tc"].duplicate()
	tc.merge({"x": X + TC_LANG if erin else X - TC_LANG, "om": s["om"], "sp": b if erin else a, "y": ty if erin else MAIN[1] - ty, "perrons": []}, true)
	if erin:                       # hier geen stopbord: je rijdt op zicht tot het rode sein
		tc["stop"] = X + TC_ROOD
		tc["vrij"] = X + TC_UIT + 2.0
	R["haltes"] = [s, tc] if erin else [tc, s]
	R["legs"] = [{"rang": true, "len": TC_LANG, "z": 0.0, "hsl": false, "lim": [], "min": null}]
	R["rang"] = {"i": 0 if erin else 1, "k": 1 if erin else -1, "m": m, "erin": erin}
	return R


func buren(id: String) -> Array:
	return st[id]["kant"].keys()


## Het station dat aan deze kant rechtdoor ligt; de andere lijnen aan die kant takken er later van af. "" = aan deze kant ligt niets.
func rechtdoor(id: String, k: int) -> String:
	for b in buren(id):
		if int(st[id]["kant"][b]) == k and tak(id, b) == 0:
			return b
	return ""


## Aftakking bij station a naar b: 1 = links, 0 = rechtdoor, −1 = rechts (tools/kaart.py).
func tak(a: String, b: String) -> int:
	var q: Array = _vak[a + ">" + b]
	return int(q[0]["tak"][0 if q[1] else 1])


func vak(a: String, b: String) -> Dictionary:
	return _vak[a + ">" + b][0]


## Vaste regel (hslZones in de DMI): een station ligt in HTC-gebied onder 3 kV, de HSL is HCTS onder 25 kV. Zoveel meter van elk station
## ligt de grens; 0 = geen HSL.
func grens(v: Dictionary) -> float:
	return minf(float(D["hslz"]), v["len"] / 3.0) if v["hsl"] else 0.0


func lijn(a: String, b: String) -> Dictionary:
	var q: Array = _vak[a + ">" + b]
	return q[0]["heen" if q[1] else "terug"]


func afstand(pad: Array) -> float:
	if "tc" in pad:
		return TC_LANG
	var l := 0.0
	for i in range(1, pad.size()):
		l += vak(pad[i - 1], pad[i])["len"]
	return l


## De route van HS Net, geknipt waar je moet kopmaken: elk deel rijd je vanuit één cabine.
## hsl = false: je trein mag de HSL niet op (geen HCTS), dan de kortste weg over het gewone net, als die er is.
var hsl := true
var meld := "HST 151"
var wens := {}        # dienst uit de dienstregeling (dienst.gd): station -> spoor waar je stopt, 0 = je rijdt er door. Leeg = zelf rijden
func delen(van: String, naar: String) -> Array:
	if van == "tc" or naar == "tc":
		return [[van, naar]] if tc_station() in [van, naar] else []
	var pad: Array = D["routes"].get(van + ">" + naar, [])
	if not hsl:
		for i in range(1, pad.size()):
			if vak(pad[i - 1], pad[i])["hsl"]:
				pad = _gewoon(van, naar)
				break
	return knip(pad)


## Een pad geknipt waar je moet kopmaken.
func knip(pad: Array) -> Array:
	if pad.size() < 2:
		return []
	var uit := []
	var nu := [pad[0]]
	for i in range(1, pad.size()):
		nu.append(pad[i])
		if i + 1 < pad.size() and int(st[pad[i]]["kant"][pad[i + 1]]) != -int(st[pad[i]]["kant"][pad[i - 1]]):
			uit.append(nu)
			nu = [pad[i]]
	uit.append(nu)
	return uit


func _gewoon(van: String, naar: String) -> Array:
	var ver := {van: 0.0}
	var uit := {}
	var open_ := [van]
	while open_:
		open_.sort_custom(func(a, b): return ver[a] < ver[b])
		var a: String = open_.pop_front()
		if a == naar:
			var p := [naar]
			while p[0] != van:
				p.push_front(uit[p[0]])
			return p
		for v in D["vakken"]:
			if v["hsl"] or not a in [v["a"], v["b"]]:
				continue
			var b: String = v["b"] if v["a"] == a else v["a"]
			if ver[a] + v["len"] < ver.get(b, INF):
				ver[b] = ver[a] + v["len"]
				uit[b] = a
				if not b in open_:
					open_.append(b)
	return []


## Het spoor dat het dichtst bij de doorgaande lijn ligt: daar rijdt een trein die niet stopt.
static func _rechtst(n: int, o: int) -> int:
	var ys := emplacement(n)
	var best := 0
	for k in n:
		var y: float = ys[k] if o > 0 else MAIN[1] - ys[k]
		if absf(y - MAIN[0]) < absf((ys[best] if o > 0 else MAIN[1] - ys[best]) - MAIN[0]):
			best = k
	return best + 1


## Welke kant (vaste ligging: +1 = voor) ga je op als je hier naar `naar` vertrekt?
func kant(van: String, naar: String) -> int:
	if naar == "tc" or van == "tc":
		return 1 if naar == "tc" else -1
	return int(st[van]["kant"][naar])


static func emplacement(n: int) -> Array:
	var y := [0.0]
	for i in range(1, n):
		y.append(y[i - 1] - (12.6 if i % 2 else 4.6))
	var c: float = (y[0] + y[-1]) * 0.5
	return y.map(func(v): return v - c - 2.25)


## Station met doorrijsporen (zoals Noorderkempen): de twee hoofdsporen lopen recht door het midden, voor treinen die niet stoppen. De twee
## perronsporen liggen ernaast, elk met een eigen perron aan de buitenkant.
const ZIJSPOOR := [5.5, -10.0]
func doorrij(id: String) -> bool:
	return id in D.get("doorrij", [])


## De wisselstraat, zoals in het echt: aan elke kant één schuin moederspoor, waar de perronsporen een voor een vanaf takken.
## Het linker moederspoor begint op het rechter hoofdspoor en andersom: samen vormen ze een kruiswissel, dus elk spoor is vanaf beide
## hoofdsporen te bereiken. w = meters vanaf het begin van de straat, naar het perron toe.
## maat(): [helling 1:n, lengte van de hele straat]
static func maat(ys: Array) -> Vector2:
	var ver: float = maxf(ys.max() - MAIN[1], MAIN[0] - ys.min())
	var n := clampf(800.0 / ver, 8.0, 12.0)
	return Vector2(n, ver * n + 2.0 * BOOG)


static func _r(t: float) -> float:
	return 0.0 if t <= -BOOG else (t if t >= BOOG else (t + BOOG) * (t + BOOG) / (4.0 * BOOG))


## Zijwaartse plek op w meter vanaf het begin van de straat, van hoofdspoor m naar perronspoor y.
static func straat_y(y: float, m: float, q: Vector2, w: float) -> float:
	if absf(y - m) < 0.01:
		return m
	var t := signf(y - m)
	var basis_: float = MAIN[1] if t > 0.0 else MAIN[0]
	var w0 := BOOG + absf(m - basis_) * q.x
	var w1 := BOOG + absf(y - basis_) * q.x
	return m + t * (_r(w - w0) - _r(w - w1)) / q.x


## Zelfde, op rx meter vanaf de stopplaats van station s (dat al langs een rit ligt).
static func plek_y(s: Dictionary, y: float, m: float, rx: float) -> float:
	var q: Vector2 = s["maat"]
	if rx < s["voor"]:
		return straat_y(y, m, q, rx - s["voor"] + q.y)
	if rx > s["na"]:
		return straat_y(y, m, q, s["na"] + q.y - rx)
	return y


## Punten van de straat tussen w0 en w1, om de 3 m. kant: −1 = voor het station, +1 = erna.
static func _straat(s: Dictionary, y: float, m: float, w0: float, w1: float, kant: int) -> Array:
	var q: Vector2 = s["maat"]
	var n := maxi(1, ceili((w1 - w0) / 3.0))
	var uit := []
	for i in n + 1:
		var w := lerpf(w0, w1, float(i) / n)
		var x: float = s["x"] + (s["voor"] - q.y + w if kant < 0 else s["na"] + q.y - w)
		uit.append([x, straat_y(y, m, q, w)])
	if kant > 0:
		uit.reverse()
	return uit


static func _sein(naam: String, soort: String, x: float, y: float, c: Dictionary, meer := {}) -> Dictionary:
	return {"naam": naam, "soort": soort, "x": x, "xr": x, "y": y, "beeld": c["beeld"], "cijfer": c["cijfer"]}.merged(meer)


## Seinen en snelheidsborden van één baanvak: vertreksein, blokseinen om de ± 1,6 km (bij HCTS ETCS-stopborden) en een inrijsein;
## borden waar de snelheid wisselt: aankondiging (a), halverwege herhaald (BIS), oorsprong (b) en referte of einde zone (c, bc); bakens voor een sein.
func _seinen(uit: Dictionary, i: int, A: Dictionary, B: Dictionary, v: Dictionary, x0: float, x1: float) -> void:
	var l := x1 - x0
	var z := grens(v)            # HSL: van z tot l − z HCTS, daarbuiten HTC
	var vl: int = int(D["htcv"]) if z > 0.0 else int(v["v"])
	var va: int = int(A["wv"]) if absf(A["y"]) > 0.3 and not A["door"] else vl
	var vb: int = int(B["wv"]) if absf(B["y"]) > 0.3 and not B["door"] else vl
	var na: float = A["na"] + A["l"] + TREIN + 3.0        # tot hier geldt de snelheid van het emplacement
	var voor: float = l + B["voor"] - B["l"] - 5.0
	var baan_: Dictionary = D["cab"][str(vl)]
	var vrij_: Dictionary = D["cab"][str(va)]
	var id := "%s>%s:" % [A["id"], B["id"]]
	if not uit.has("wereld"):
		uit["seinen"].append(_sein("%s%d" % [String(A["naam"]).left(1), int(A["sp"])], "dep", x0 + SEIN, A["y"] + 2.3, {"beeld": "r", "cijfer": ""}, {"id": sein_id(A, int(A["sp"]), 1), "halte": i, "groen": vrij_, "smal": true}))
	var xs := []
	var n := maxi(0, floori((l - 800.0) / 1600.0))
	for k in range(1, n + 1):
		var sx := roundf(50.0 + k * (l - 400.0) / (n + 1))
		if sx < na + 60.0 or sx > voor - 300.0:
			continue
		if z <= 0.0 or sx < z - 120.0 or sx > l - z + 60.0:
			xs.append(sx)
			uit["seinen"].append(_sein("A%04d" % roundi((x0 + sx) / 100.0), "blok", x0 + sx, 3.0, baan_, {"id": id + str(k)}))
		elif sx > z + 60.0:
			uit["seinen"].append(_sein("H %d" % k, "etcs", x0 + sx, 3.0, baan_))
	xs.append(voor - 35.0)
	uit["seinen"].append(_sein("%s%d" % [String(B["naam"]).left(1).to_upper(), 100 + i], "in", x0 + voor - 35.0, 3.0, D["cab"][str(vb)], {"id": "%s>%s:in" % [rechtdoor(B["id"], kant(B["id"], A["id"])), B["id"]]}))      # staat vlak voor de wisselstraat: één sein voor alle lijnen aan deze kant
	if z > 0.0:
		# laatste lichtsein voor de HSL: BD, einde van het HTC-gebied; en meteen na de HSL weer een lichtsein
		var bd := _sein("A%04d" % roundi((x0 + z - 300.0) / 100.0), "blok", x0 + z - 300.0, 3.0, baan_, {"bd": true, "id": id + "bd"})
		uit["seinen"] = uit["seinen"].filter(func(e): return e["soort"] != "blok" or absf(e["x"] - bd["x"]) > 450.0)
		xs = xs.filter(func(e): return absf(e - z + 300.0) > 450.0)
		uit["seinen"].append(bd)
		xs.append(z - 300.0)
		_overgang(uit, x0 + z, true)
		_overgang(uit, x1 - z, false)
	var bezet: Array = xs.duplicate()
	var vrij := func(x: float, st: float) -> float:
		while bezet.any(func(q): return absf(q - x) < 25.0):
			x += st
		bezet.append(x)
		return roundf(x)
	var bord := func(soort: String, x: float, t: int, st := -35.0, bis := false):
		var vorm := "Bord_%s_%d%s" % [soort, roundi(t / 10.0), "_BIS" if bis else ""]
		uit["borden"].append({"soort": "snelheid", "vorm": vorm, "x": x0 + vrij.call(x, st), "y": 2.6})
	if va < vl:
		bord.call("c", na, vl, 35.0)
	if vb < vl:
		var af := maxf(300.0, roundf((pow(vl / 3.6, 2) - pow(vb / 3.6, 2)) / 100.0) * 100.0)
		bord.call("b", voor, vb)
		if voor - af > na + 40.0:
			bord.call("a", voor - af, vb)
			if af >= 700.0:
				bord.call("a", voor - af * 0.5, vb, -35.0, true)
		else:
			bord.call("a", na + 40.0, vb, 35.0)
	for sx in xs:
		for k in [5, 3, 1]:
			var bx: float = sx - k * 50.0
			if bx > na + 30.0 and not bezet.any(func(q): return absf(q - bx) < 12.0):
				uit["borden"].append({"soort": "baken", "n": k, "x": x0 + bx, "y": 2.6})


## De HSL op (op = true) of af: bord CAB of HTC met Eurobalises, en de spanningssluis: aankondiging, stroomafnemer neer, en na het
## spanningsloze stuk weer op. Afstanden zoals tools/hsroute.mjs; de lengte van het spanningsloze stuk komt uit de DMI.
func _overgang(uit: Dictionary, x: float, op: bool) -> void:
	uit["borden"].append({"soort": "systeemgrens", "x": x, "y": 3.0, "boven": "CAB" if op else "HTC", "onder": "HTC" if op else "CAB", "onderDoorgestreept": true})
	for b in [[x - 500.0, "BG 1", "aankondiging"], [x, "BG 2", "wissel"]]:
		for d in [0.0, 3.0]:
			uit["balises"].append({"groep": b[1], "rol": b[2], "x": b[0] + d, "y": 0.0})
	var kv := "25 kV" if op else "3 kV"
	for b in [["aankondiging", x - 540.0, kv], ["neer", x - 200.0, ""], ["op", x + float(D["spanningsloos"]), kv]]:
		uit["borden"].append({"soort": "spanning", "teken": b[0], "tekst": b[2], "x": b[1], "y": 3.0})
	uit["borden"].append({"soort": "radio", "x": x - 1000.0, "y": 3.0, "tekst": "HSL" if op else String(D["gewest"])})


## Vertrekseinen bij alle andere sporen, voor beide richtingen: ze staan op rood tot er een trein vertrekt (scripts/verkeer.gd).
static func sein_id(s: Dictionary, sp: int, d: int) -> String:
	return "%s/%d/%d" % [s["id"], sp, -d if s["om"] else d]


func _spoorseinen(uit: Dictionary, hs: Array) -> void:
	for i in hs.size():
		var s: Dictionary = hs[i]
		if s["door"]:
			for d in [1, -1]:
				uit["seinen"].append(_sein("%sD" % String(s["naam"]).left(1), "spoor", s["x"] + (SEIN if d > 0 else -TREIN - SEIN), MAIN[0 if d > 0 else 1] + 2.3 * d, {"beeld": "r", "cijfer": ""}, {"id": sein_id(s, 0, d), "halte": i, "spoor": 0, "om": d < 0, "groen": D["cab"]["160"], "smal": true}))
		var c: Dictionary = D["cab"][str(int(s["wv"]))]
		for k in s["ys"].size():
			for d in [1, -1]:
				if d > 0 and (k + 1 == s["sp"] and i < hs.size() - 1 and not uit.has("wereld") or not is_nan(s["eind_na"])) or d < 0 and not is_nan(s["eind_voor"]):
					continue
				uit["seinen"].append(_sein("%s%d" % [String(s["naam"]).left(1), k + 1], "spoor", s["x"] + (SEIN if d > 0 else -TREIN - SEIN), s["ys"][k] + 2.3 * d, {"beeld": "r", "cijfer": ""}, {"id": sein_id(s, k + 1, d), "halte": i, "spoor": k + 1, "om": d < 0, "groen": c, "smal": true}))


## Kilometer- en hectometerpaaltjes, niet in een station en niet tegen een ander bord aan.
func _paaltjes(uit: Dictionary, L: float) -> void:
	var weg := {}
	for q in uit["seinen"] + uit["borden"]:
		weg[roundi(q["x"] / 6.0)] = true
	for h in range(1, int(L / 100.0) + 1):
		var x := h * 100.0
		if uit.get("wereld", "") == "terug":
			x = L - TREIN - x
		var r := roundi(x / 6.0)
		if weg.has(r) or weg.has(r - 1) or weg.has(r + 1) or uit["stations"].any(func(s): return x > s["x"] + s["voor"] - s["langst"] and x < s["x"] + s["na"] + s["langst"]):
			continue
		uit["borden"].append({"soort": "km", "tekst": str(h / 10), "x": x, "y": 2.2} if h % 10 == 0 else {"soort": "hm", "tekst": str(h % 10), "x": x, "y": 2.2})


## Rails en draden van één wisselstraat. Elk stuk spoor staat er één keer in ("kaal": zonder draden); de draden ("draad") beginnen
## bij het portaal vóór de wissel, want daar hangen ze aan.
func _wisselstraat(uit: Dictionary, s: Dictionary, kant: int) -> void:
	var q: Vector2 = s["maat"]
	var ys: Array = s["ys"]
	var hoogst: float = ys.max()
	var laagst: float = ys.min()
	var rijen := []              # [y, hoofdspoor, waar hij van het moederspoor af gaat]
	for y in ys:
		if y >= hoogst - 0.01 and y > MAIN[1]:
			rijen.append([y, MAIN[1], 0.0])
		elif y > (MAIN[0] + MAIN[1]) * 0.5 + 0.01:
			rijen.append([y, MAIN[1], (y - MAIN[1]) * q.x])
		if y <= laagst + 0.01:
			rijen.append([y, MAIN[0], 0.0])
		elif y < (MAIN[0] + MAIN[1]) * 0.5 - 0.01:
			rijen.append([y, MAIN[0], (MAIN[0] - y) * q.x])
		# een perronspoor dat (bijna) in het verlengde van een hoofdspoor ligt: gewoon rechtdoor
		for m in MAIN:
			if absf(y - m) < 4.0 and ys.size() > 1:
				rijen.append([y, m, 4.5 * q.x])
	if s["door"]:
		for m in MAIN:
			rijen.append([m, m, 4.5 * q.x])
	for r in rijen:
		uit["sporen"].append({"id": "wissel", "soort": "wissel", "kaal": true, "pts": _straat(s, r[0], r[1], r[2], q.y, kant)})
		uit["sporen"].append({"id": "draad", "soort": "draad", "pts": _straat(s, r[0], r[1], _portaal_voor(s, kant, r[2]) if r[2] > 0.0 else 0.0, q.y, kant)})
	# de hoofdsporen lopen door tot ze op het moederspoor aan hun eigen kant uitkomen
	for m in [[hoogst, MAIN[0]], [laagst, MAIN[1]]]:
		if absf(m[0] - m[1]) > 0.01 and (m[0] - m[1]) * (1.0 if m[1] == MAIN[0] else -1.0) > 0.0:
			var tot := minf(q.y, 2.0 * BOOG + 4.5 * q.x)
			uit["sporen"].append({"id": "wissel", "soort": "wissel", "kaal": true, "pts": _straat(s, m[0], m[1], 0.0, tot, kant)})
			uit["sporen"].append({"id": "draad", "soort": "draad", "pts": _straat(s, m[0], m[1], 0.0, minf(q.y, _portaal_na(s, kant, tot)), kant)})


## Portalen staan bij een station om de 60 m vanaf de stopplaats: het laatste vóór w (en minstens 4 m ervoor), en het eerste erna.
static func _portaal(s: Dictionary, kant: int, w: float, op: bool) -> float:
	var q: Vector2 = s["maat"]
	var rx: float = s["voor"] - q.y + w if kant < 0 else s["na"] + q.y - w
	var c: float = rx if not s["om"] else -rx - TREIN
	var stap := (1.0 if op else -1.0) * (1.0 if (kant < 0) != bool(s["om"]) else -1.0)      # richting in de vaste ligging
	var k := floorf(c / 60.0) if stap < 0.0 else ceilf(c / 60.0)
	c = k * 60.0
	rx = c if not s["om"] else -c - TREIN
	return rx - s["voor"] + q.y if kant < 0 else s["na"] + q.y - rx


static func _portaal_voor(s: Dictionary, kant: int, w: float) -> float:
	return maxf(0.0, _portaal(s, kant, w - 4.0, false))


static func _portaal_na(s: Dictionary, kant: int, w: float) -> float:
	return _portaal(s, kant, w + 4.0, true)


## Een station in zijn eigen vaste ligging, met perrons: om te bouwen (stroom.gd).
func los_station(id: String) -> Dictionary:
	var b: String = buren(id)[0]
	return rit([id, b], 1)["stations"][0] if kant(id, b) > 0 else rit([b, id], 1)["stations"][1]


## Rijd je ergens door, dan zijn de twee baanvakken voor de DMI één stuk. `haltes` = alleen de stations waar je stopt.
func _zonder_stop(uit: Dictionary, hs: Array) -> void:
	if not hs.any(func(s): return s["rijdt_door"]):
		return
	uit["haltes"] = hs.filter(func(s): return not s["rijdt_door"])
	var nieuw := []
	for g in uit["legs"]:
		if nieuw and hs[nieuw[-1]["i"]]["rijdt_door"]:
			var a: Dictionary = nieuw[-1]
			for l in g["lim"]:
				a["lim"].append({"a": l["a"] + a["len"], "b": l["b"] + a["len"], "v": l["v"]})
			a["pad"].append(g["to"])
			a["to"] = g["to"]
			a["line"] = null
			a["label"] = "Rechtstreeks"
			a["min"] = a["min"] + g["min"] if a["min"] != null and g["min"] != null else null
			a["len"] += g["len"]
			a["hsl"] = a["hsl"] or g["hsl"]
			a["i"] += 1
		else:
			nieuw.append(g.merged({"pad": [g["from"], g["to"]], "i": (nieuw[-1]["i"] if nieuw else 0) + 1}))
	uit["legs"] = nieuw


## Alles voor een rit langs `pad` (zonder kopmaken), te beginnen op spoor sp0. `y`-as en x zoals in het routebestand.
## wereld = "heen" of "terug": niet om te rijden maar om te bouwen (wereldkaart.gd), met de borden en seinen van elk spoor.
func rit(pad: Array, sp0: int, sp1 := 0, wereld := "") -> Dictionary:
	var uit := {"versie": 3, "sporen": [], "perrons": [], "portalen": [], "seinen": [], "borden": [], "balises": [], "grenzen": [], "spoorstukken": [], "stations": [], "bogen": [], "spoor": [], "legs": [],
		"rijdraadHoogte": 5.65, "trein": {"lengte": TREIN}, "pad": pad}
	if wereld != "":
		uit["wereld"] = wereld
	var N := pad.size()
	var x := 0.0
	var hs := []
	for i in N:
		var s: Dictionary = st[pad[i]].duplicate()
		var mid: bool = doorrij(pad[i])
		var o: int = kant(pad[0], pad[1]) if i == 0 else -kant(pad[i], pad[i - 1])
		if i > 0:
			x += vak(pad[i - 1], pad[i])["len"]
		s["x"] = x
		s["om"] = o < 0
		s["sp"] = sp0 if i == 0 else int(lijn(pad[i - 1], pad[i])["naar"])
		if sp1 > 0 and i == N - 1:
			s["sp"] = sp1
		s["n"] = maxi(int(s["n"]), int(s["sp"]))
		s["i"] = i
		s["door"] = mid
		var w: int = wens.get(pad[i], 0 if mid else -1) if wereld == "" and i > 0 else -1
		if w > 0:
			s["sp"] = mini(w, 2 if mid else int(s["n"]))
		s["rijdt_door"] = w == 0 and i < N - 1
		if s["rijdt_door"]:
			s["sp"] = 0 if mid else _rechtst(s["n"], o)
		var ys: Array = ZIJSPOOR if mid else emplacement(s["n"])
		s["ys"] = ys if o > 0 else ys.map(func(v): return MAIN[1] - v)
		s["maat"] = maat(ys)
		# in de rijrichting: hier begint en eindigt het rechte perronspoor
		s["na"] = VOOR if o > 0 else -ACHTER - TREIN
		s["voor"] = ACHTER if o > 0 else -VOOR - TREIN
		s["eind_voor"] = STOOT if s["kop"] and o > 0 else NAN      # stootjuk achter de trein
		s["eind_na"] = -STOOT - TREIN if s["kop"] and o < 0 else NAN      # stootjuk voor de trein
		s["y"] = s["ys"][s["sp"] - 1] if s["sp"] > 0 else MAIN[0]
		s["e"] = "3"
		var ps := []
		for k in range(0, ys.size(), 2):
			var twee: bool = k + 1 < ys.size()
			ps.append({"station": s["naam"], "sporen": [k + 1, k + 2] if twee else [k + 1], "x0": PERRON[0], "x1": PERRON[1], "y0": ys[k + 1] + 1.8 if twee else ys[k] - 9.0, "y1": ys[k] - 1.8, "hoogte": 0.76})
		if mid:
			ps = []
			for k in 2:
				ps.append({"station": s["naam"], "sporen": [0, 1] if k == 0 else [2], "x0": PERRON[0], "x1": PERRON[1], "y0": ZIJSPOOR[0] + 1.8 if k == 0 else ZIJSPOOR[1] - 9.8, "y1": ZIJSPOOR[0] + 9.8 if k == 0 else ZIJSPOOR[1] - 1.8, "hoogte": 0.76})
		s["perrons"] = ps        # vaste ligging
		hs.append(s)
	var L := x
	uit["lengte"] = L
	uit["stations"] = hs
	uit["van"] = hs[0]
	uit["naar"] = hs[-1]

	# sporen
	for i in N:
		var s: Dictionary = hs[i]
		var X: float = s["x"]
		var q: Vector2 = s["maat"]
		s["l"] = q.y
		s["langst"] = q.y
		for k in s["ys"].size():
			var y: float = s["ys"][k]
			var trein: bool = k + 1 == s["sp"]
			uit["sporen"].append({"id": "%s-%s-%d" % ["trein" if trein else "spoor", s["id"], k + 1], "soort": "perron",
				"pts": [[X + (s["voor"] if is_nan(s["eind_voor"]) else s["eind_voor"]), y], [X + (s["na"] if is_nan(s["eind_na"]) else s["eind_na"]), y]]})
			if trein:
				if is_nan(s["eind_voor"]):
					uit["spoor"].append_array(_straat(s, y, MAIN[0], 0.0, q.y, -1))
				uit["spoor"].append([X, y])
				if is_nan(s["eind_na"]):
					uit["spoor"].append_array(_straat(s, y, MAIN[0], 0.0, q.y, 1))
		if s["door"]:
			for m in MAIN:
				uit["sporen"].append({"id": "door", "soort": "perron", "pts": [[X + s["voor"], m], [X + s["na"], m]]})
			if s["sp"] == 0:
				uit["spoor"].append([X, MAIN[0]])
		for kant in [-1, 1]:
			if is_nan(s["eind_voor"] if kant < 0 else s["eind_na"]):
				_wisselstraat(uit, s, kant)
	for i in range(-1, N):       # doorgaand dubbelspoor: voor het eerste station, tussen de stations en na het laatste
		var a: float = hs[i]["x"] + hs[i]["na"] + hs[i]["l"] if i >= 0 else hs[0]["x"] + hs[0]["voor"] - DOOR
		var b: float = hs[i + 1]["x"] + hs[i + 1]["voor"] - hs[i + 1]["l"] if i + 1 < N else hs[i]["x"] + hs[i]["na"] + DOOR
		if i < 0 and hs[0]["kop"] or i == N - 1 and hs[i]["kop"]:
			continue
		uit["sporen"].append({"id": "doorgaand-heen", "soort": "doorgaand", "pts": [[a, MAIN[0]], [b, MAIN[0]]]})
		uit["sporen"].append({"id": "doorgaand-terug", "soort": "doorgaand", "pts": [[a, MAIN[1]], [b, MAIN[1]]]})

	# baanvakken: snelheid, spanning, bochten, seinen, en wat de DMI nodig heeft
	uit["spoorstukken"].append({"a": -1.0e6, "b": 0.0, "hsl": false})
	for i in N - 1:
		var A: Dictionary = hs[i]
		var B: Dictionary = hs[i + 1]
		var v := vak(A["id"], B["id"])
		var heen: bool = _vak[A["id"] + ">" + B["id"]][1]
		var li := lijn(A["id"], B["id"])
		var x0: float = A["x"]
		var x1: float = B["x"]
		var z := grens(v)
		if z > 0.0:              # bij de stations ligt gewoon spoor
			uit["spoorstukken"].append({"a": x0, "b": x0 + z, "hsl": false})
			uit["spoorstukken"].append({"a": x0 + z, "b": x1 - z, "hsl": true})
			uit["spoorstukken"].append({"a": x1 - z, "b": x1, "hsl": false})
		else:
			uit["spoorstukken"].append({"a": x0, "b": x1, "hsl": false})
		for b in v["bogen"]:
			uit["bogen"].append({"a": x0 + b["a"], "b": x0 + b["b"], "k": b["k"], "o": b["o"]} if heen else {"a": x1 - TREIN - b["b"], "b": x1 - TREIN - b["a"], "k": -b["k"], "o": b["o"]})
		var lim := []
		if absf(A["y"]) > 0.3:
			lim.append({"a": -400.0, "b": A["na"] + A["l"] + TREIN + 3.0, "v": int(A["wv"])})
		if absf(B["y"]) > 0.3:
			lim.append({"a": x1 - x0 + B["voor"] - B["l"] - 5.0, "b": x1 - x0 + 400.0, "v": int(B["wv"])})
		uit["legs"].append({"line": li["line"], "dir": int(li["dir"]), "label": li["label"], "from": A["id"], "to": B["id"], "lim": lim, "hsl": v["hsl"], "z": z, "len": x1 - x0, "min": li.get("min")})
		_seinen(uit, i, A, B, v, x0, x1)
	_zonder_stop(uit, hs)
	_spoorseinen(uit, hs)
	_paaltjes(uit, L)
	var bij_tc := hs.filter(func(s): return s["id"] == tc_station())
	if bij_tc and (wereld == "" or tak(tc_station(), pad[1] if pad[0] == tc_station() else pad[0]) == 0):
		_technicentre(uit, bij_tc[0])

	# portalen: bij een station op vaste plekken, daartussen gelijk verdeeld om de 60 m
	var po := []
	var vorige := NAN
	for i in N:
		var s: Dictionary = hs[i]
		var lo: float = minf(s["ys"].min(), MAIN[1])
		var hi: float = maxf(s["ys"].max(), MAIN[0])
		var tc: bool = s["id"] == tc_station()
		var naast: bool = uit.has("extra")
		var eerst := []
		var ver: float = 2400.0 if tc else 1560.0      # zover van een station staan de portalen op vaste plekken: tot voorbij de aftakkingen
		for k in range(-42, 43):
			var rx: float = k * 60.0 if not s["om"] else -k * 60.0 - TREIN
			if rx < -(DOOR if i == 0 and not tc else ver) or rx > (DOOR if i == N - 1 and not tc else ver):
				continue
			if not is_nan(s["eind_voor"]) and rx < s["eind_voor"] + 20.0 or not is_nan(s["eind_na"]) and rx > s["eind_na"] - 20.0:
				continue
			eerst.append(rx)
		eerst.sort()
		if not is_nan(vorige):     # het open stuk
			var naar: float = s["x"] + eerst[0]
			var n := maxi(1, ceili((naar - vorige) / 60.0))
			for k in range(1, n):
				var px := lerpf(vorige, naar, float(k) / n)
				var z := grens(vak(hs[i - 1]["id"], s["id"]))
				po.append([px, "25" if z > 0.0 and px > hs[i - 1]["x"] + z and px < s["x"] - z else "3", MAIN[0], MAIN[1]])
		for rx in eerst:
			var in_ : bool = rx > s["voor"] - s["langst"] - 20.0 and rx < s["na"] + s["langst"] + 20.0
			var bl: float = lo if in_ else MAIN[1]
			var bh: float = hi if in_ else MAIN[0]
			var c: float = rx if not s["om"] else -rx - TREIN
			if tc and naast and c > TC_WISSEL and c <= TC_EIND + 1.0:      # over de sporen van het Technicentre heen
				var diep: float = tc_y(TC_Y[-1], c)
				if s["om"]:
					bh = maxf(bh, MAIN[1] - diep)
				else:
					bl = minf(bl, diep)
			po.append([s["x"] + rx, "3", bh, bl])
		for ei in [s["eind_voor"], s["eind_na"]]:
			if not is_nan(ei):
				po.append([s["x"] + ei, s["e"], hi, lo, true])
		vorige = s["x"] + eerst[-1]
	po.sort_custom(func(p, q): return p[0] < q[0])
	for q in po:
		var d := {"x": q[0], "e": q[1], "ylinks": q[2] + 3.6, "yrechts": q[3] - 3.7}
		if q.size() > 4:
			d["eind"] = true
		uit["portalen"].append(d)
	uit["spoor"].sort_custom(func(p, q): return p[0] < q[0])
	uit["lijn"] = {"label": meld}
	uit["dmi"] = {"lang": "nl"}
	return uit
