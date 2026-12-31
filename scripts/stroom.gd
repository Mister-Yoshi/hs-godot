@tool
extends Node3D
## HS Godot: de open wereld om de trein heen. Het hele gewest ligt op één kaart (scripts/wereldkaart.gd); wat in de buurt van de trein ligt,
## wordt in stukken van 500 m gebouwd, ook de zijtakken, en wat ver weg is weer opgeruimd. Stations worden in één keer gebouwd. Het bouwen
## gebeurt op een andere rekenkern, zodat het beeld niet hapert. Bij een nieuwe rit blijft alles staan waar het staat.
## De trein, de borden en wie rondloopt rekenen langs de rit (x); waar dat in de wereld ligt, zegt `baan`. De oorsprong van de wereld
## schuift mee met de trein, anders rekent Godot na tientallen kilometers te grof.

const Baan := preload("res://scripts/baan.gd")
const Bouwer := preload("res://scripts/bouwer.gd")
const Land := preload("res://scripts/land_stuk.gd")
const Stations := preload("res://scripts/stations.gd")
const Wereld := preload("res://scripts/wereld.gd")
const Gewest := preload("res://scripts/gewest.gd")
const STUK := 500.0
const VOORUIT := 3700.0
const ACHTER := 1200.0
const OPZIJ := 2600.0          # zover zie je de andere lijnen
const RAND := 1400.0           # zover reikt een station langs de route
const HORIZON := 6600.0

var R := {}
var kaart                      # wereldkaart.gd
var baan
var wereld := Samen.new()
var drukte := 1.0
var O: PackedFloat64Array      # oorsprong van de wereld, in de maten van baan.gd
var stukken := {}              # "strook/nummer" -> {n, w, strook, i}
var stations := {}             # id -> {n, w, vrij}; "tc" = het Technicentre
var horizon := {}              # {n, o}
var _x := 0.0                  # waar de trein is
var _taak := -1
var _sleutel := []
var _klaar := {}
var tijden := []               # [soort, ms bouwen] voor de test
var _van_ := NAN


## De wereld van een lange rit bestaat uit stukken, elk met zijn eigen maten; dit zoekt het goede stuk (zie wereld.gd).
class Samen extends RefCounted:
	var stukken := []          # de stukken onder jouw rit
	var stations := []
	var vloot = null           # geparkeerde treinen in het Technicentre (vloot.gd)
	var verkeer = null         # andere treinen houden je tegen (verkeer.gd)
	var land:
		get: return self
	var speler := Vector2(1e6, 0):
		set(v):
			speler = v
			for s in stations:
				s.speler = s.lok(v.x, v.y)
	var poortjes: Array:
		get: return _alle("poortjes")
	var mensen: Array:
		get: return _alle("mensen")

	func _alle(k: String) -> Array:
		var uit := []
		for s in stations:
			uit.append_array(s.get(k))
		return uit

	func _bij(x: float) -> Array:
		var uit := []
		for s in stations:
			if x >= s.van and x <= s.tot:
				uit.append(s)
		for s in stukken:
			if x >= s.van and x < s.tot:
				uit.append(s)
		return uit

	## Zonder z: alleen het terrein (zoals landschap.gd).
	func hoogte(x: float, y: float, z := NAN) -> float:
		for w in _bij(x):         # een station gaat voor: dat kent de vloeren én het land eromheen
			var p: Vector2 = w.lok(x, y)
			return w.land.hoogte(p.x, p.y) if is_nan(z) else w.hoogte(p.x, p.y, z)
		return -0.36

	func vast(x: float, y: float, z: float, r := 0.32) -> bool:
		if verkeer and verkeer.raak(x, y, z) or vloot and vloot.raak(x, y, z):
			return true
		for w in _bij(x):
			var p: Vector2 = w.lok(x, y)
			if w.vast(p.x, p.y, z, r):
				return true
		return false

	func automaat(p: Vector3) -> bool:
		return stations.any(func(s):
			var q: Vector2 = s.lok(p.x, p.y)
			return s.automaat(Vector3(q.x, q.y, p.z)))


func begin(rit: Dictionary, x: float, hoeveel_mensen: float, k) -> void:
	kaart = k
	drukte = hoeveel_mensen
	name = "Gebouwd"
	Bouwer.seinvormen()
	Land.boommodellen()          # één keer op de hoofdkern, daarna alleen nog gebruiken
	nieuwe_rit(rit, x)
	O = baan.plek(x)


## Een andere rit door dezelfde wereld: alles blijft staan, alleen de maten langs de rit veranderen.
var pad: Array = []            # over welke stroken de rit loopt (wereldkaart.gd, onder())
func nieuwe_rit(rit: Dictionary, x: float) -> void:
	R = rit
	baan = kaart.rit(R)
	pad = kaart.onder(R)
	_x = x
	_blokken.clear()
	rood = {}
	groen = {}
	_wens_x = INF
	_koppel()
	for d in stukken.values():
		_sein(d)


## Welke stukken liggen onder deze rit, en hoe? Daar kun je lopen, en daar kom je dingen tegen.
func _koppel() -> void:
	wereld.stukken.clear()
	wereld.stations.clear()
	for d in stukken.values():
		_leg_onder(d)
	for id in stations:
		var w = stations[id]["w"]
		var s := {}
		for q in R["stations"]:
			if q["id"] == id or id == "tc" and q["id"] == kaart.g.tc_station():
				s = q
		if s.is_empty():
			continue
		w.dx = s["x"]
		w.om = s["om"]
		var c0 := -RAND if id != "tc" else Gewest.TC_MIDDEN - 480.0
		var c1 := RAND if id != "tc" else Gewest.TC_MIDDEN + 480.0
		w.van = s["x"] + c0 if not w.om else s["x"] - 202.0 - c1
		w.tot = s["x"] + c1 if not w.om else s["x"] - 202.0 - c0
		for p in pad:              # voorbij een aftakking lig je naast het station
			if p["schuin"]:
				var af: float = float(kaart.g.D["vakken"][0]["af"][0])
				if p["a"] < s["x"] + af and p["b"] > s["x"] + af:
					w.tot = minf(w.tot, s["x"] + af)
				if p["b"] > s["x"] - 202.0 - af and p["a"] < s["x"] - 202.0 - af:
					w.van = maxf(w.van, s["x"] - 202.0 - af)
		if id == "tc":             # het Technicentre gaat voor
			wereld.stations.push_front(w)
		else:
			wereld.stations.append(w)


func _leg_onder(d: Dictionary) -> void:
	var w = d["w"]
	for p in pad:
		if p["strook"] != d["strook"]:
			continue
		var a: float = p["dx"] + d["van"] if not p["om"] else p["dx"] - 202.0 - d["tot"]
		var b: float = p["dx"] + d["tot"] if not p["om"] else p["dx"] - 202.0 - d["van"]
		a = maxf(a, p["a"])
		b = minf(b, p["b"])
		if b - a < 0.01:
			continue
		var nul: float = d["i"] * STUK
		w.van = a
		w.tot = b
		w.om = p["om"]
		w.dx = p["dx"] - nul if w.om else p["dx"] + nul
		w.via = [baan, kaart.stroken[d["strook"]]["baan"].plek(nul)] if p["schuin"] else []
		wereld.stukken.append(w)
		return


## Transform van het spoorstelsel op (x, y, z) in de wereld.
func punt(x: float, y: float, z: float) -> Transform3D:
	return baan.transform(x, y, z, O)


## Waar een stuk of station ligt.
func _plek(d: Dictionary) -> Transform3D:
	var p: PackedFloat64Array = d["plek"]
	return Transform3D(Basis(Vector3.UP, p[2]), Vector3(p[0] - O[0], 0.0, O[1] - p[1]))


## Jouw trein staat met zijn neus op x: het sein achter de neus blijft rood tot de staart voorbij het volgende sein is.
var _blokken: Array = []
func bezet(x: float, lang: float) -> void:
	if _blokken.is_empty():
		for q in R["seinen"]:
			if q["soort"] in ["blok", "in"]:
				_blokken.append([q["x"], q["id"]])
		_blokken.sort_custom(func(p, q): return p[0] < q[0])
	var nieuw := {}
	for i in _blokken.size():
		if _blokken[i][0] >= x:
			break
		if i + 1 >= _blokken.size() or _blokken[i + 1][0] > x - lang:
			nieuw[_blokken[i][1]] = true
	if nieuw != rood:
		rood = nieuw
		for d in stukken.values():
			_sein(d)


## Vertreksein bij halte i op groen of rood.
var groen := {}               # halte (jouw vertreksein) of [halte, spoor, tegenrichting] -> vrij
var rood := {}                # blok- of inrijsein (id) waar net een trein voorbij is
func sein(i, aan: bool) -> void:
	groen[i] = aan
	for d in stukken.values():
		_sein(d)


## Het sein in de wereld (gewest.gd, sein_id) dat bij halte i, of bij [halte, spoor, tegenrichting] hoort.
func _id(k) -> String:
	if k is int or k is float:
		return Gewest.sein_id(R["stations"][k], int(R["stations"][k]["sp"]), 1)
	if k[0] == 100:
		return "tc/%d" % k[1]
	return Gewest.sein_id(R["stations"][k[0]], k[1], -1 if k[2] else 1)


func _sein(d: Dictionary) -> void:
	var open := {}
	for k in groen:
		if groen[k]:
			open[_id(k)] = true
	for q in d.get("seinen", []):
		var vrij: bool = open.has(q["id"]) if q["soort"] in ["dep", "spoor"] else not rood.has(q["id"])
		if vrij != q.get("nu"):
			q["nu"] = vrij
			q["zet"].call(vrij)


## De trein is nu bij x: oorsprong zo nodig verleggen.
func volg(x: float) -> void:
	_x = x
	var p: PackedFloat64Array = baan.plek(x)
	if Vector2(p[0] - O[0], p[1] - O[1]).length() > 3000.0:
		O = p
		for s in stukken.values() + stations.values():
			s["n"].transform = _plek(s)
		if horizon:
			horizon["n"].position = Vector3(horizon["o"].x - O[0], 0, -(horizon["o"].y - O[1]))


## Wat hoort er te staan? [sleutel, strook, nummer], het belangrijkste eerst: onder de rit, daarna de lijnen ernaast.
var _wens: Array = []
var _wens_x := INF
func wens() -> Array:
	if absf(_x - _wens_x) < 60.0:
		return _wens
	_wens_x = _x
	var lijst := []
	var al := {}
	for p in pad:
		if p["b"] < _x - ACHTER or p["a"] > _x + VOORUIT:
			continue
		var s: Dictionary = kaart.stroken[p["strook"]]
		var a := maxf(p["a"], _x - ACHTER)
		var b := minf(p["b"], _x + VOORUIT)
		var h0: float = a - p["dx"] if not p["om"] else p["dx"] - 202.0 - b
		var h1: float = b - p["dx"] if not p["om"] else p["dx"] - 202.0 - a
		h0 = maxf(h0, s["van"])
		h1 = minf(h1, s["tot"])
		for i in range(floori(h0 / STUK), ceili(h1 / STUK)):
			var m := clampf((i + 0.5) * STUK, s["van"], s["tot"])
			m = (p["dx"] + m if not p["om"] else p["dx"] - 202.0 - m) - _x
			var k := "%s/%d" % [p["strook"], i]
			if not al.has(k):
				al[k] = true
				lijst.append([m if m > 0.0 else -m * 1.6, k, p["strook"], i, m])
	var q: PackedFloat64Array = baan.plek(_x + 600.0)
	var hier := Vector2(q[0], q[1])
	for t in kaart.stukken:
		var af: float = hier.distance_to(t[2])
		if af < OPZIJ:
			var k := "%s/%d" % [t[0], t[1]]
			if not al.has(k):
				lijst.append([1500.0 + af, k, t[0], t[1], INF])
	lijst.sort_custom(func(p, r): return p[0] < r[0])
	_wens = lijst
	return lijst


func _midden(strook: String, i: int) -> Vector2:
	var s: Dictionary = kaart.stroken[strook]
	var p: PackedFloat64Array = s["baan"].plek(clampf((i + 0.5) * STUK, s["van"], s["tot"]))
	return Vector2(p[0], p[1])


## Stations (en het Technicentre) waar dit punt bij in de buurt ligt.
func _stations_bij(p: Vector2, ver := RAND + STUK) -> Array:
	var uit := []
	for id in kaart.g.st:
		if p.distance_to(_station_plek(id)) < (ver if id != "tc" else ver - 900.0):
			uit.append(id)
	return uit


func _station_plek(id: String) -> Vector2:
	var q: Array = kaart.g.st[id if id != "tc" else kaart.g.tc_station()]["plek"]
	var c := 0.0 if id != "tc" else Gewest.TC_MIDDEN + 101.0
	return Vector2(q[0] + cos(q[2]) * c, q[1] + sin(q[2]) * c)


## Wat moet er nu als eerste gebouwd worden? [] = alles staat er.
func _volgende(vlakbij := false) -> Array:
	var best := []
	for q in wens():
		if vlakbij and q[0] > 1900.0:
			break
		if not stukken.has(q[1]):
			best = q
			break
	if best:
		for id in _stations_bij(_midden(best[2], best[3])):
			if not stations.has(id):
				return ["station", id]
	if (not horizon or _horizon_af() > 2300.0) and (not best or best[0] > 1500.0 or not horizon):
		return ["horizon", _x]
	return ["stuk", best[1], best[2], best[3]] if best else []


func _horizon_af() -> float:
	var p: PackedFloat64Array = baan.plek(_x + 800.0)
	return Vector2(p[0], p[1]).distance_to(horizon["o"])


## Klaar om te rijden: alles in de buurt van de trein staat er. (Wat verder weg ligt, komt onderweg.)
func klaar() -> bool:
	for q in wens():
		if q[4] > -750.0 and q[4] < 1750.0 and not stukken.has(q[1]):
			return false
	var p: PackedFloat64Array = baan.plek(_x)
	for id in _stations_bij(Vector2(p[0], p[1]), RAND):
		if not stations.has(id):
			return false
	return not horizon.is_empty()


func _maak(sleutel: Array) -> Dictionary:
	var t := Time.get_ticks_usec()
	var uit: Dictionary
	match sleutel[0]:
		"stuk": uit = _maak_stuk(sleutel[2], sleutel[3])
		"station": uit = _maak_station(sleutel[1])
		"horizon": uit = _maak_horizon(sleutel[1])
	uit["ms"] = (Time.get_ticks_usec() - t) / 1000.0
	return uit


func _zet(sleutel: Array, d: Dictionary) -> void:
	var t := Time.get_ticks_usec()
	var n: Node3D = d["n"]
	match sleutel[0]:
		"horizon":
			if horizon:
				horizon["n"].queue_free()
			horizon = d
			n.position = Vector3(d["o"].x - O[0], 0, -(d["o"].y - O[1]))
		"stuk":
			stukken[sleutel[1]] = d
			_leg_onder(d)
			_sein(d)
			n.transform = _plek(d)
		"station":
			stations[sleutel[1]] = d
			_koppel()
			n.transform = _plek(d)
	add_child(n)
	tijden.append([sleutel[0], d["ms"], (Time.get_ticks_usec() - t) / 1000.0])


func _ruim() -> void:
	var q: PackedFloat64Array = baan.plek(_x)
	var hier := Vector2(q[0], q[1])
	var voor := Vector2.from_angle(q[2])
	var hoort := {}
	for w in wens():
		hoort[w[1]] = true
	var weg := false
	for k in stukken.keys():
		var d: Vector2 = _midden(stukken[k]["strook"], stukken[k]["i"]) - hier
		if not hoort.has(k) and d.length() > (4800.0 if d.dot(voor) > 0.0 else 2900.0):
			stukken[k]["n"].queue_free()
			stukken.erase(k)
			weg = true
	for id in stations.keys():
		var d := _station_plek(id) - hier
		if d.length() > (6900.0 if d.dot(voor) > 0.0 else 4900.0):
			stations[id]["n"].queue_free()
			stations.erase(id)
			weg = true
	if weg:
		_koppel()


## Alles wat nu nodig is meteen bouwen (begin van de rit, en in de tests).
func meteen(vlakbij := false) -> void:
	while true:
		_haal(true)
		var s := _volgende(vlakbij)
		if s.is_empty():
			return
		_zet(s, _maak(s))


func _haal(wacht: bool) -> void:
	if _taak < 0 or not wacht and not WorkerThreadPool.is_task_completed(_taak):
		return
	WorkerThreadPool.wait_for_task_completion(_taak)
	_taak = -1
	_zet(_sleutel, _klaar["d"])
	_klaar = {}


func _process(_dt: float) -> void:
	if R.is_empty() or Engine.is_editor_hint():
		return
	_haal(false)                   # hoogstens één ding per beeld neerzetten
	if _taak >= 0:
		return
	_ruim()
	var s := _volgende()
	if s:
		_sleutel = s
		var hier := {}
		_klaar = hier
		_taak = WorkerThreadPool.add_task(func(): hier["d"] = _maak(s), false, "HS wereld")


func _exit_tree() -> void:
	if _taak >= 0:
		WorkerThreadPool.wait_for_task_completion(_taak)
		_taak = -1
		if _klaar.has("d"):
			_klaar["d"]["n"].free()


# ---------- bouwen (op een andere rekenkern: hier niets aan de boom hangen) ----------

## Sporen tussen a en b, met x = 0 op `nul`.
static func _sporen(R_: Dictionary, a: float, b: float, nul: float) -> Array:
	var uit := []
	for s in R_["sporen"]:
		var pts: Array = s["pts"]
		if pts[-1][0] <= a or pts[0][0] >= b:
			continue
		var nw := []
		for i in pts.size():
			var q: Array = pts[i]
			if i > 0:
				var v: Array = pts[i - 1]
				for g in [a, b]:
					if v[0] < g and q[0] > g:
						nw.append([g - nul, lerpf(v[1], q[1], (g - v[0]) / (q[0] - v[0]))])
			if q[0] >= a and q[0] <= b:
				nw.append([q[0] - nul, q[1]])
		if nw.size() > 1:
			uit.append({"id": s["id"], "soort": s["soort"], "kaal": s.get("kaal", false), "pts": nw})
	return uit


static func _schuif(lijst: Array, a: float, b: float, nul: float) -> Array:
	var uit := []
	for q in lijst:
		if q["x"] >= a and q["x"] < b:
			var n: Dictionary = q.duplicate()
			n["x"] = q["x"] - nul
			uit.append(n)
	return uit


static func _randen(R_: Dictionary, a: float, b: float, nul: float) -> Array:
	return _schuif(R_["portalen"], a, b, nul).map(func(p): return [float(p["x"]), float(p["ylinks"]), float(p["yrechts"])])


static func _segmenten(R_: Dictionary, nul: float) -> Array:
	return R_["spoorstukken"].map(func(g): return {"a": g["a"] - nul, "b": g["b"] - nul, "hsl": g["hsl"]})


func _maak_stuk(k: String, i: int) -> Dictionary:
	var q: Dictionary = kaart.inhoud(k)
	var Q: Dictionary = q["R"]
	var T: Dictionary = q["T"]
	var bn = q["baan"]
	var nul := i * STUK
	var a := maxf(nul, q["van"])
	var b := minf(nul + STUK, q["tot"])
	var n := Node3D.new()
	n.name = ("Stuk %s %d" % [k, i]).replace(":", " ").replace(">", " ")
	var w := Wereld.new()
	w.van = INF
	var bo := Bouwer.new()
	bo.doel = n
	bo.wereld = w
	bo.bocht = Baan.Bocht.new(bn, nul, a - 200.0, b + 200.0)
	var seg := _segmenten(Q, nul)
	bo.R = {"sporen": _sporen(Q, a, b, nul), "spoorstukken": seg}
	bo.sporen()
	# bovenleiding: masten in dit stuk, draden tot en met het eerste portaal van het volgende
	var po := _schuif(Q["portalen"], a, b, nul)
	if po:
		var na: Array = Q["portalen"].filter(func(p): return p["x"] >= b).slice(0, 1)
		var eind := 1.0e9
		if na:
			var v: Dictionary = na[0].duplicate()
			eind = v["x"]
			v["x"] -= nul
			v["buiten"] = true
			po.append(v)
		bo.R = {"sporen": _sporen(Q, nul + po[0]["x"], eind, nul), "portalen": po, "spoorstukken": seg, "rijdraadHoogte": Q["rijdraadHoogte"]}
		bo.bovenleiding()
	bo.R = {"spoorstukken": seg, "seinen": _schuif(Q["seinen"], a, b, nul), "borden": _schuif(Q["borden"], a, b, nul), "balises": _schuif(Q["balises"], a, b, nul), "van_site": true}
	bo.borden()
	var seinen: Array = bo.vertrekseinen
	# en wat er voor de andere richting staat
	var t0: float = q["L"] - 202.0 - b
	var t1: float = q["L"] - 202.0 - a
	var terug := Node3D.new()
	terug.name = "Terug"
	var van: PackedFloat64Array = bn.plek(nul)
	terug.transform = q["terug"].transform(t0, 0.0, 0.0, van, true)
	var bt := Bouwer.new()
	bt.doel = terug
	bt.bocht = Baan.Bocht.new(q["terug"], t0, t0 - 200.0, t1 + 200.0)
	bt.R = {"spoorstukken": _segmenten(T, t0), "seinen": _schuif(T["seinen"], t0, t1, t0), "borden": _schuif(T["borden"], t0, t1, t0), "balises": _schuif(T["balises"], t0, t1, t0), "van_site": true}
	bt.borden()
	seinen.append_array(bt.vertrekseinen)
	n.add_child(terug)
	var land := Land.new()
	land.bocht = bo.bocht
	land.begin = nul
	land.zaad = q["zaad"]
	land.van = a - nul
	land.tot = b - nul
	land.randen = _randen(Q, a - 200.0, b + 200.0, nul)
	land.wereld = w
	land.anders = kaart.lijnen(_midden(k, i), 1600.0, k, 2)
	for g in seg:
		if g["hsl"] and g["b"] > -400.0 and g["a"] < STUK + 400.0:
			land.hsl.append([g["a"], g["b"]])
	for e in [[q["a"], q["b"], 0.0], [q["b"], q["a"], q["L"]]]:
		if absf(e[2] - nul) > 3000.0:
			continue
		var s: Dictionary = kaart.g.st[e[0]]
		var voor: bool = int(s["kant"][e[1]]) > 0
		var om: bool = voor == (e[2] > 0.0)       # loopt de strook tegen de vaste ligging van het station in?
		land.stations.append([e[2] - nul, stad(s), om])
		for id in [e[0], "tc"]:
			if stations.has(id) and (id != "tc" or e[0] == kaart.g.tc_station()):
				for v in stations[id]["vrij"]:
					land.vrij.append([e[2] - nul + v[0], e[2] - nul + v[1], v[2], v[3]] if not om else [e[2] - nul - 202.0 - v[1], e[2] - nul - 202.0 - v[0], -4.5 - v[3], -4.5 - v[2]])
	w.land = land
	land.stuk(n)
	return {"n": n, "w": w, "strook": k, "i": i, "van": a, "tot": b, "plek": van, "seinen": seinen}


## Hoe groot is de plaats bij dit station? Een luchthaven heeft geen stad om zich heen.
static func stad(s: Dictionary) -> float:
	return 0.0 if String(s["naam"]).to_lower().contains("airport") else clampf(float(s["n"]) / 16.0, 0.0, 1.0)


## Een station in zijn eigen vaste ligging: x = 0 is de neus van een trein die naar voren vertrekt.
func _maak_station(id: String) -> Dictionary:
	var tc := id == "tc"
	var thuis: String = kaart.g.tc_station() if tc else id
	var s: Dictionary = kaart.g.los_station(thuis)
	var plek: PackedFloat64Array = kaart._neus(thuis, 1)
	var n := Node3D.new()
	n.name = "Station %s" % kaart.g.st[id]["naam"]
	var w := Wereld.new()
	w.van = INF
	var rand := RAND if not tc else 2300.0
	var land := Land.new()
	land.bocht = Baan.Bocht.new(Baan.new([], 4000.0, plek), 0.0, -rand, rand)
	land.zak = false
	land.anders = kaart.lijnen(_station_plek(id), 2400.0, "", 2)
	land.wereld = w
	land._zaai()
	# de randen van het spoor: van de stroken die hier rechtdoor gaan
	for k in [1, -1]:
		var buur: String = kaart.g.rechtdoor(thuis, k)
		if buur == "":
			continue
		var key: String = thuis + ">" + buur
		var vooraan: bool = kaart.stroken.has(key)
		var q: Dictionary = kaart.inhoud(key if vooraan else buur + ">" + thuis)
		for r in _randen(q["R"], -rand, rand, 0.0) if vooraan else _randen(q["R"], q["L"] - rand, q["L"] + rand, q["L"]):
			var c: float = r[0]                       # langs de strook, vanaf de stopplaats hier
			var om: bool = (k > 0) != vooraan
			var x := c if not om else -c - 202.0
			if (x > -101.0) == (k > 0) or kaart.g.rechtdoor(thuis, -k) == "":
				land.randen.append([x, r[1], r[2]] if not om else [x, -4.5 - r[2], -4.5 - r[1]])
	land.randen.sort_custom(func(p, q): return p[0] < q[0])
	w.land = land
	if tc:
		var t = preload("res://scripts/technicentre.gd").new()
		t.wereld = w
		t.ouder = n
		t.technicentre({"tc": true, "id": "tc", "naam": kaart.g.st["tc"]["naam"], "x": 0.0, "om": false, "mid": Gewest.TC_MIDDEN})
		return {"n": n, "w": w, "plek": plek, "vrij": t.vrij}
	var bo := Bouwer.new()
	bo.doel = n
	bo.wereld = w
	bo.R = {"perrons": s["perrons"]}
	bo.perrons()
	var st := Stations.new()
	st.wereld = w
	st.drukte = drukte
	st.ouder = n
	st.een(s, s["perrons"])
	land.vrij = st.vrij
	if stad(s) > 0.0:
		land.stadje(n, stad(s))
	return {"n": n, "w": w, "plek": plek, "vrij": st.vrij}


## Heuvels en akkers in de verte: een grof vlak dat niet meebuigt, met de baan als dal erdoorheen. Sluit aan op land_stuk.gd.
func _maak_horizon(x: float) -> Dictionary:
	var m: PackedFloat64Array = baan.plek(x + 1200.0)
	var o := Vector2(m[0], m[1])
	var lijn := PackedVector2Array()
	for l in kaart.lijnen(o, HORIZON * 1.42 + 1900.0, "", 3):
		for q in l[0]:
			lijn.append(q - o)
	var r := FastNoiseLite.new()
	r.seed = 151
	r.frequency = 0.0009
	r.fractal_octaves = 3
	var stap := 165.0
	var n := int(HORIZON / stap)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(1, 1, 0))
	for i in range(-n, n + 1):
		for k in range(-n, n + 1):
			var q := Vector2(i * stap, k * stap)
			var d2 := INF
			for l in lijn:
				d2 = minf(d2, q.distance_squared_to(l))
			var d := sqrt(d2)
			var w := o + q
			st.set_uv(Vector2(w.x, -w.y))
			st.add_vertex(Vector3(q.x, Land.heuvel(r, d, w) - lerpf(6.0, 1.2, smoothstep(450.0, 640.0, d)) * (1.0 - smoothstep(645.0, 800.0, d)), -q.y))
	var b := 2 * n + 1
	for i in b - 1:
		for k in b - 1:
			var a := i * b + k
			for v in [a, a + 1, a + b, a + b, a + 1, a + b + 1]:
				st.add_index(v)
	st.generate_normals()
	var g := MeshInstance3D.new()
	g.name = "Horizon"
	g.mesh = st.commit()
	g.material_override = Land.landmat()
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return {"n": g, "o": o}
