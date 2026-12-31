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
const VOOR := 70.0           # tot hier zijn de perronsporen recht (vaste ligging) …
const ACHTER := -280.0       # … en vanaf hier
const PERRON := [-250.0, 70.0]
const STOOT := -245.6        # stootjukken van een kopstation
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
	return g


func buren(id: String) -> Array:
	return st[id]["kant"].keys()


func vak(a: String, b: String) -> Dictionary:
	return _vak[a + ">" + b][0]


func lijn(a: String, b: String) -> Dictionary:
	var q: Array = _vak[a + ">" + b]
	return q[0]["heen" if q[1] else "terug"]


func afstand(pad: Array) -> float:
	var l := 0.0
	for i in range(1, pad.size()):
		l += vak(pad[i - 1], pad[i])["len"]
	return l


## De route van HS Net, geknipt waar je moet kopmaken: elk deel rijd je vanuit één cabine.
func delen(van: String, naar: String) -> Array:
	var pad: Array = D["routes"].get(van + ">" + naar, [])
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


## Welke kant (vaste ligging: +1 = voor) ga je op als je hier naar `naar` vertrekt?
func kant(van: String, naar: String) -> int:
	return int(st[van]["kant"][naar])


static func emplacement(n: int) -> Array:
	var y := [0.0]
	for i in range(1, n):
		y.append(y[i - 1] - (12.6 if i % 2 else 4.6))
	var c: float = (y[0] + y[-1]) * 0.5
	return y.map(func(v): return v - c - 2.25)


static func straat(dy: float) -> float:
	return clampf(absf(dy) * 9.0, 200.0, 600.0)


static func _ss(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## Vloeiend van (x0, y0) naar (x1, y1), punten om de 5 m.
static func _wissel(x0: float, y0: float, x1: float, y1: float) -> Array:
	var n := maxi(2, roundi((x1 - x0) / 5.0))
	var uit := []
	for i in n + 1:
		uit.append([lerpf(x0, x1, float(i) / n), lerpf(y0, y1, _ss(float(i) / n))])
	return uit


static func _sein(naam: String, soort: String, x: float, y: float, c: Dictionary, meer := {}) -> Dictionary:
	return {"naam": naam, "soort": soort, "x": x, "xr": x, "y": y, "beeld": c["beeld"], "cijfer": c["cijfer"]}.merged(meer)


## Seinen en snelheidsborden van één baanvak: vertreksein, blokseinen om de ± 1,6 km (bij HCTS ETCS-stopborden) en een inrijsein;
## borden waar de snelheid wisselt: aankondiging (a), halverwege herhaald (BIS), oorsprong (b) en referte of einde zone (c, bc); bakens voor een sein.
func _seinen(uit: Dictionary, i: int, A: Dictionary, B: Dictionary, v: Dictionary, x0: float, x1: float) -> void:
	var l := x1 - x0
	var htc: bool = v["p"] == "htc"
	var va: int = (160 if v["hsl"] else int(A["wv"])) if absf(A["y"]) > 0.3 else int(v["v"])
	var vb: int = (160 if v["hsl"] else int(B["wv"])) if absf(B["y"]) > 0.3 else int(v["v"])
	var na: float = A["na"] + A["l"] + TREIN + 3.0        # tot hier geldt de snelheid van het emplacement
	var voor: float = l + B["voor"] - B["l"] - 5.0
	var baan_: Dictionary = D["cab"][str(int(v["v"]))]
	var vrij_: Dictionary = D["cab"][str(va)]
	uit["seinen"].append(_sein("%s%d" % [String(A["naam"]).left(1), int(A["sp"])], "dep", x0 + 40.0, A["y"] + 2.3, {"beeld": "r", "cijfer": ""}, {"halte": i, "groen": vrij_, "smal": true}))
	var xs := []
	var n := maxi(0, floori((l - 800.0) / 1600.0))
	for k in range(1, n + 1):
		var sx := roundf(50.0 + k * (l - 400.0) / (n + 1))
		if sx < na + 60.0 or sx > voor - 300.0:
			continue
		if htc:
			xs.append(sx)
			uit["seinen"].append(_sein("A%04d" % roundi((x0 + sx) / 100.0), "blok", x0 + sx, 3.0, baan_))
		else:
			uit["seinen"].append(_sein("H %d" % k, "etcs", x0 + sx, 3.0, baan_))
	xs.append(voor - 35.0)
	uit["seinen"].append(_sein("%s%d" % [String(B["naam"]).left(1).to_upper(), 100 + i], "in", x0 + voor - 35.0, 3.0, D["cab"][str(vb)]) if htc else _sein("H %d" % (n + 1), "etcs", x0 + voor - 35.0, 3.0, baan_))
	if not htc:
		return
	var bezet: Array = xs.duplicate()
	var vrij := func(x: float, st: float) -> float:
		while bezet.any(func(q): return absf(q - x) < 25.0):
			x += st
		bezet.append(x)
		return roundf(x)
	var bord := func(soort: String, x: float, t: int, st := -35.0, bis := false):
		var vorm := "Bord_%s_%d%s" % [soort, roundi(t / 10.0), "_BIS" if bis else ""]
		uit["borden"].append({"soort": "snelheid", "vorm": vorm, "x": x0 + vrij.call(x, st), "y": 2.6})
	if va < int(v["v"]):
		bord.call("c", na, int(v["v"]), 35.0)
	if vb < int(v["v"]):
		var af := maxf(300.0, roundf((pow(v["v"] / 3.6, 2) - pow(vb / 3.6, 2)) / 100.0) * 100.0)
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


## Vertrekseinen bij alle andere sporen, voor beide richtingen: ze staan op rood tot er een trein vertrekt (scripts/verkeer.gd).
func _spoorseinen(uit: Dictionary, hs: Array) -> void:
	for i in hs.size():
		var s: Dictionary = hs[i]
		var c: Dictionary = D["cab"][str(int(s["wv"]))]
		for k in s["ys"].size():
			for d in [1, -1]:
				if d > 0 and (k + 1 == s["sp"] and i < hs.size() - 1 or not is_nan(s["eind_na"])) or d < 0 and not is_nan(s["eind_voor"]):
					continue
				uit["seinen"].append(_sein("%s%d" % [String(s["naam"]).left(1), k + 1], "spoor", s["x"] + (40.0 if d > 0 else -TREIN - 40.0), s["ys"][k] + 2.3 * d, {"beeld": "r", "cijfer": ""}, {"halte": i, "spoor": k + 1, "om": d < 0, "groen": c, "smal": true}))


## Kilometer- en hectometerpaaltjes, niet in een station en niet tegen een ander bord aan.
func _paaltjes(uit: Dictionary, L: float) -> void:
	var weg := {}
	for q in uit["seinen"] + uit["borden"]:
		weg[roundi(q["x"] / 6.0)] = true
	for h in range(1, int(L / 100.0) + 1):
		var x := h * 100.0
		var r := roundi(x / 6.0)
		if weg.has(r) or weg.has(r - 1) or weg.has(r + 1) or uit["stations"].any(func(s): return x > s["x"] + s["voor"] - 200.0 and x < s["x"] + s["na"] + 200.0):
			continue
		uit["borden"].append({"soort": "km", "tekst": str(h / 10), "x": x, "y": 2.2} if h % 10 == 0 else {"soort": "hm", "tekst": str(h % 10), "x": x, "y": 2.2})


## Alles voor een rit langs `pad` (zonder kopmaken), te beginnen op spoor sp0. `y`-as en x zoals in het routebestand.
func rit(pad: Array, sp0: int) -> Dictionary:
	var uit := {"versie": 3, "sporen": [], "perrons": [], "portalen": [], "seinen": [], "borden": [], "balises": [], "grenzen": [], "spoorstukken": [], "stations": [], "bogen": [], "spoor": [], "legs": [],
		"rijdraadHoogte": 5.65, "trein": {"lengte": TREIN}, "pad": pad}
	var N := pad.size()
	var x := 0.0
	var hs := []
	for i in N:
		var s: Dictionary = st[pad[i]].duplicate()
		var o: int = kant(pad[0], pad[1]) if i == 0 else -kant(pad[i], pad[i - 1])
		if i > 0:
			x += vak(pad[i - 1], pad[i])["len"]
		s["x"] = x
		s["om"] = o < 0
		s["sp"] = sp0 if i == 0 else int(lijn(pad[i - 1], pad[i])["naar"])
		s["n"] = maxi(int(s["n"]), int(s["sp"]))
		var ys := emplacement(s["n"])
		s["ys"] = ys if o > 0 else ys.map(func(v): return MAIN[1] - v)
		# in de rijrichting: hier begint en eindigt het rechte perronspoor
		s["na"] = VOOR if o > 0 else -ACHTER - TREIN
		s["voor"] = ACHTER if o > 0 else -VOOR - TREIN
		s["eind_voor"] = STOOT if s["kop"] and o > 0 else NAN      # stootjuk achter de trein
		s["eind_na"] = -STOOT - TREIN if s["kop"] and o < 0 else NAN      # stootjuk voor de trein
		s["y"] = s["ys"][s["sp"] - 1]
		s["e"] = "25" if buren(s["id"]).all(func(b): return vak(s["id"], b)["e"] == "25") else "3"
		var ps := []
		for k in range(0, ys.size(), 2):
			var twee: bool = k + 1 < ys.size()
			ps.append({"station": s["naam"], "sporen": [k + 1, k + 2] if twee else [k + 1], "x0": PERRON[0], "x1": PERRON[1], "y0": ys[k + 1] + 1.8 if twee else ys[k] - 9.0, "y1": ys[k] - 1.8, "hoogte": 0.76})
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
		var langst := 200.0
		for k in s["ys"].size():
			var y: float = s["ys"][k]
			var trein: bool = k + 1 == s["sp"]
			var naam := "%s-%s-%d" % ["trein" if trein else "spoor", s["id"], k + 1]
			var a: float = s["voor"] if is_nan(s["eind_voor"]) else s["eind_voor"]
			var b: float = s["na"] if is_nan(s["eind_na"]) else s["eind_na"]
			uit["sporen"].append({"id": naam, "soort": "perron", "pts": [[X + a, y], [X + b, y]]})
			var m: float = MAIN[0] if trein or absf(y - MAIN[0]) <= absf(y - MAIN[1]) else MAIN[1]
			var l := straat(y - m)
			langst = maxf(langst, l)
			if is_nan(s["eind_voor"]):
				uit["sporen"].append({"id": naam + "-in", "soort": "wissel", "pts": _wissel(X + a - l, m, X + a, y)})
			if is_nan(s["eind_na"]):
				uit["sporen"].append({"id": naam + "-uit", "soort": "wissel", "pts": _wissel(X + b, y, X + b + l, m)})
			if trein:
				s["l"] = l
				if is_nan(s["eind_voor"]):
					uit["spoor"].append_array(_wissel(X + a - l, m, X + a, y))
				uit["spoor"].append([X, y])
				if is_nan(s["eind_na"]):
					uit["spoor"].append_array(_wissel(X + b, y, X + b + l, m))
		s["langst"] = langst
	for i in range(-1, N):       # doorgaand dubbelspoor: voor het eerste station, tussen de stations en na het laatste
		var a: float = hs[i]["x"] + hs[i]["na"] + 200.0 if i >= 0 else hs[0]["x"] + hs[0]["voor"] - DOOR
		var b: float = hs[i + 1]["x"] + hs[i + 1]["voor"] - 200.0 if i + 1 < N else hs[i]["x"] + hs[i]["na"] + DOOR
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
		if v["hsl"]:             # het emplacement zelf ligt op gewoon spoor
			uit["spoorstukken"].append({"a": x0, "b": x0 + A["na"] + 700.0, "hsl": false})
			uit["spoorstukken"].append({"a": x0 + A["na"] + 700.0, "b": x1 + B["voor"] - 700.0, "hsl": true})
			uit["spoorstukken"].append({"a": x1 + B["voor"] - 700.0, "b": x1, "hsl": false})
		else:
			uit["spoorstukken"].append({"a": x0, "b": x1, "hsl": false})
		for b in v["bogen"]:
			uit["bogen"].append({"a": x0 + b["a"], "b": x0 + b["b"], "k": b["k"], "o": b["o"]} if heen else {"a": x1 - b["b"], "b": x1 - b["a"], "k": -b["k"], "o": b["o"]})
		var lim := []
		if absf(A["y"]) > 0.3:
			lim.append({"a": -400.0, "b": A["na"] + A["l"] + TREIN + 3.0, "v": 160 if v["hsl"] else int(A["wv"])})
		if absf(B["y"]) > 0.3:
			lim.append({"a": x1 - x0 + B["voor"] - B["l"] - 5.0, "b": x1 - x0 + 400.0, "v": 160 if v["hsl"] else int(B["wv"])})
		uit["legs"].append({"line": li["line"], "dir": int(li["dir"]), "label": li["label"], "from": A["id"], "to": B["id"], "lim": lim, "hsl": v["hsl"], "p": v["p"], "e": v["e"]})
		_seinen(uit, i, A, B, v, x0, x1)
		uit["borden"].append({"soort": "stopbord", "x": x1 + 1.0, "y": B["y"] + 2.3})
		# ander systeem dan waar je vandaan komt: CAB- of HTC-bord met Eurobalises
		var vorig: String = uit["legs"][i - 1]["p"] if i > 0 else ("htc" if A["e"] == "3" else v["p"])
		if vorig != v["p"]:
			var gx: float = x0 + A["na"] + A["l"] + 150.0
			uit["borden"].append({"soort": "systeemgrens", "x": gx, "y": 3.0, "boven": "CAB" if v["p"] == "hcts" else "HTC", "onder": "CAB" if vorig == "hcts" else "HTC", "onderDoorgestreept": true})
			for d in [0.0, 3.0]:
				uit["balises"].append({"groep": "BG 2", "rol": "wissel", "x": gx + d, "y": 0.0})
	for s in [hs[0]]:
		uit["borden"].append({"soort": "stopbord", "x": s["x"] + 1.0, "y": s["y"] + 2.3})
	_spoorseinen(uit, hs)
	_paaltjes(uit, L)

	# portalen: bij een station op vaste plekken, daartussen gelijk verdeeld om de 60 m
	var po := []
	var vorige := NAN
	for i in N:
		var s: Dictionary = hs[i]
		var lo: float = minf(s["ys"].min(), MAIN[1])
		var hi: float = maxf(s["ys"].max(), MAIN[0])
		var eerst := []
		for k in range(-32, 33):
			var rx: float = k * 60.0 if not s["om"] else -k * 60.0 - TREIN
			var ruim := 1000.0
			if rx < (-DOOR if i == 0 else -ruim) or rx > (DOOR if i == N - 1 else ruim):
				continue
			if not is_nan(s["eind_voor"]) and rx < s["eind_voor"] + 20.0 or not is_nan(s["eind_na"]) and rx > s["eind_na"] - 20.0:
				continue
			eerst.append(rx)
		eerst.sort()
		if not is_nan(vorige):     # het open stuk
			var naar: float = s["x"] + eerst[0]
			var n := maxi(1, ceili((naar - vorige) / 60.0))
			for k in range(1, n):
				po.append([lerpf(vorige, naar, float(k) / n), vak(hs[i - 1]["id"], s["id"])["e"], MAIN[0], MAIN[1]])
		for rx in eerst:
			var in_ : bool = rx > s["voor"] - s["langst"] - 20.0 and rx < s["na"] + s["langst"] + 20.0
			var e: String = s["e"]
			if rx > s["na"] and i + 1 < N:
				e = vak(s["id"], hs[i + 1]["id"])["e"]
			elif rx < s["voor"] and i > 0:
				e = vak(s["id"], hs[i - 1]["id"])["e"]
			po.append([s["x"] + rx, e, hi if in_ else MAIN[0], lo if in_ else MAIN[1]])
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
	uit["lijn"] = {"label": "HST 151"}
	uit["dmi"] = {"lang": "nl"}
	return uit
