@tool
extends Node3D
## HS Godot: een lange rit. De wereld wordt in stukken van 500 m gebouwd vóór de trein uit en erachter weer opgeruimd;
## stations worden in één keer gebouwd als ze in de buurt komen. Het bouwen gebeurt op een andere rekenkern, zodat het beeld niet hapert.
## Alles rekent langs het spoor (x); waar dat in de wereld ligt, komt van scripts/baan.gd. De oorsprong van de wereld schuift mee met de
## trein, anders rekent Godot na tientallen kilometers te grof.

const Baan := preload("res://scripts/baan.gd")
const Bouwer := preload("res://scripts/bouwer.gd")
const Land := preload("res://scripts/land_stuk.gd")
const Stations := preload("res://scripts/stations.gd")
const Wereld := preload("res://scripts/wereld.gd")
const STUK := 500.0
const VOORUIT := 3700.0
const ACHTER := 1200.0
const RAND := 1400.0           # zover reikt een station langs de route
const HORIZON := 6600.0

var R := {}
var baan: Baan
var wereld := Samen.new()
var drukte := 1.0
var O: PackedFloat64Array      # oorsprong van de wereld, in de maten van baan.gd
var stukken := {}              # nummer -> {n, w}
var stations := {}             # nummer -> {n, w, vrij}
var horizon := {}              # {n, x}
var _x := 0.0                  # waar de trein is
var _taak := -1
var _sleutel := []
var _klaar := {}
var tijden := []               # [soort, ms bouwen] voor de test
var _van_ := NAN


## De wereld van een lange rit bestaat uit stukken, elk met zijn eigen maten; dit zoekt het goede stuk (zie wereld.gd).
class Samen extends RefCounted:
	var stukken := {}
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
		var i := floori(x / STUK)
		if stukken.has(i):
			uit.append(stukken[i])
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


func begin(rit: Dictionary, x: float, hoeveel_mensen: float) -> void:
	R = rit
	drukte = hoeveel_mensen
	baan = Baan.new(R["bogen"], R["lengte"])
	for i in R["portalen"].size():
		R["portalen"][i]["nr"] = i
	O = baan.plek(x)
	_x = x
	name = "Gebouwd"
	if R.has("legs"):
		Bouwer.seinvormen()
	Land.boommodellen()          # één keer op de hoofdkern, daarna alleen nog gebruiken


## Transform van het spoorstelsel op (x, y, z) in de wereld.
func punt(x: float, y: float, z: float) -> Transform3D:
	return baan.transform(x, y, z, O)


## Waar een stuk of station ligt; een station kan een halve slag gedraaid zijn.
func _plek(d: Dictionary) -> Transform3D:
	if d["w"].om:
		return baan.transform(d["x"] - 202.0, -4.5, 0.0, O) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	return baan.transform(d["x"], 0.0, 0.0, O)


## Jouw trein staat met zijn neus op x: het sein achter de neus blijft rood tot de staart voorbij het volgende sein is.
var _blokken: Array = []
func bezet(x: float, lang: float) -> void:
	if _blokken.is_empty():
		for q in R["seinen"]:
			if q["soort"] in ["blok", "in"]:
				_blokken.append(q["x"])
		_blokken.sort()
	var nieuw := {}
	var i := _blokken.bsearch(x - 6000.0)
	while i < _blokken.size() and _blokken[i] < x:
		if i + 1 >= _blokken.size() or _blokken[i + 1] > x - lang:
			nieuw[_blokken[i]] = true
		i += 1
	if nieuw != rood:
		rood = nieuw
		for d in stukken.values():
			_sein(d)


## Vertreksein bij halte i op groen of rood.
var groen := {}               # halte (jouw vertreksein) of [halte, spoor, tegenrichting] -> vrij
var rood := {}                # plek langs de route van een blok- of inrijsein waar net een trein voorbij is
func sein(i, aan: bool) -> void:
	groen[i] = aan
	for d in stukken.values():
		_sein(d)


func _sein(d: Dictionary) -> void:
	for q in d.get("seinen", []):
		var vrij: bool
		match q["soort"]:
			"dep": vrij = groen.get(q["halte"], false)
			"spoor": vrij = groen.get([q["halte"], q["spoor"], q["om"]], false)
			_: vrij = not rood.has(q["x"])
		if vrij != q.get("nu"):
			q["nu"] = vrij
			q["zet"].call(vrij)


## De trein is nu bij x: oorsprong zo nodig verleggen.
func volg(x: float) -> void:
	_x = x
	var p := baan.plek(x)
	if Vector2(p[0] - O[0], p[1] - O[1]).length() > 3000.0:
		O = p
		for s in stukken.values() + stations.values():
			s["n"].transform = _plek(s)
		if horizon:
			horizon["n"].position = Vector3(horizon["o"].x - O[0], 0, -(horizon["o"].y - O[1]))


func _grens() -> Vector2i:
	if is_nan(_van_):
		_van_ = INF
		for s in R["sporen"]:
			_van_ = minf(_van_, s["pts"][0][0])
		_van_ -= 1300.0           # achter het begin nog land (en bij een kopstation de stad)
	return Vector2i(floori(maxf(_x - ACHTER, _van_) / STUK), floori(minf(_x + VOORUIT, R["lengte"] + 1900.0) / STUK))


## Stations hebben nummer 0, 1, …; wat er verder nog als één geheel staat (het Technicentre) 1000, 1001, …
func _alle_st() -> Array:
	return range(R["stations"].size()) + range(1000, 1000 + R.get("extra", []).size())


func _st(k: int) -> Dictionary:
	return R["stations"][k] if k < 1000 else R["extra"][k - 1000]


func _mid(k: int) -> float:
	return _st(k).get("mid", _st(k)["x"])


func _reik(k: int) -> float:
	return RAND if k < 1000 else 500.0


## Wat moet er nu als eerste gebouwd worden? [] = alles staat er.
func _volgende(vlakbij := false) -> Array:
	var g := _grens()
	var best := []
	var af := INF
	for i in range(g.x, g.y + 1):
		if stukken.has(i):
			continue
		var m := (i + 0.5) * STUK - _x
		var d := m if m > 0.0 else -m * 1.6
		if d < af:
			af = d
			best = ["stuk", i]
	if vlakbij and af > 1900.0:
		best = []
	if best:
		var m: float = (best[1] + 0.5) * STUK
		for k in _alle_st():
			if absf(_mid(k) - m) < _reik(k) + STUK and not stations.has(k):
				return ["station", k]
	if (not horizon or absf(horizon["x"] - _x) > 2300.0) and (not best or af > 1500.0 or not horizon):
		return ["horizon", _x]
	return best


## Klaar om te rijden: alles in de buurt van de trein staat er. (Wat verder weg ligt, komt onderweg.)
func klaar() -> bool:
	var g := _grens()
	for i in range(maxi(g.x, floori((_x - 500.0) / STUK)), mini(g.y, floori((_x + 1500.0) / STUK)) + 1):
		if not stukken.has(i):
			return false
	for k in _alle_st():
		if absf(_mid(k) - _x) < _reik(k) and not stations.has(k):
			return false
	return not horizon.is_empty()


func _maak(sleutel: Array) -> Dictionary:
	var t := Time.get_ticks_usec()
	var uit: Dictionary
	match sleutel[0]:
		"stuk": uit = _maak_stuk(sleutel[1])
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
			wereld.stukken[sleutel[1]] = d["w"]
			_sein(d)
			n.transform = _plek(d)
		"station":
			stations[sleutel[1]] = d
			if sleutel[1] >= 1000:     # het Technicentre gaat voor
				wereld.stations.push_front(d["w"])
			else:
				wereld.stations.append(d["w"])
			n.transform = _plek(d)
	add_child(n)
	tijden.append([sleutel[0], d["ms"], (Time.get_ticks_usec() - t) / 1000.0])


func _ruim() -> void:
	var g := _grens()
	for i in stukken.keys():
		if i < g.x - 1 or i > g.y + 1:
			wereld.stukken.erase(i)
			stukken[i]["n"].queue_free()
			stukken.erase(i)
	for k in stations.keys():
		var x: float = _mid(k)
		if x < _x - ACHTER - RAND - 600.0 or x > _x + VOORUIT + RAND + 1200.0:
			wereld.stations.erase(stations[k]["w"])
			stations[k]["n"].queue_free()
			stations.erase(k)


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
func _sporen(a: float, b: float, nul: float) -> Array:
	var uit := []
	for s in R["sporen"]:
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


func _schuif(lijst: Array, a: float, b: float, nul: float) -> Array:
	var uit := []
	for q in lijst:
		if q["x"] >= a and q["x"] < b:
			var n: Dictionary = q.duplicate()
			n["x"] = q["x"] - nul
			uit.append(n)
	return uit


func _randen(a: float, b: float, nul: float) -> Array:
	return _schuif(R["portalen"], a, b, nul).map(func(p): return [float(p["x"]), float(p["ylinks"]), float(p["yrechts"])])


func _segmenten(nul: float) -> Array:
	return R["spoorstukken"].map(func(g): return {"a": g["a"] - nul, "b": g["b"] - nul, "hsl": g["hsl"]})


func _maak_stuk(i: int) -> Dictionary:
	var a := i * STUK
	var b := a + STUK
	var n := Node3D.new()
	n.name = "Stuk %d" % i
	var w := Wereld.new()
	w.dx = a
	var bo := Bouwer.new()
	bo.doel = n
	bo.wereld = w
	bo.bocht = Baan.Bocht.new(baan, a, a - 200.0, b + 200.0)
	var seg := _segmenten(a)
	bo.R = {"sporen": _sporen(a, b, a), "spoorstukken": seg}
	bo.sporen()
	# bovenleiding: masten in dit stuk, draden tot en met het eerste portaal van het volgende
	var po := _schuif(R["portalen"], a, b, a)
	if po:
		var na: Array = R["portalen"].filter(func(p): return p["x"] >= b).slice(0, 1)
		var eind := 1.0e9
		if na:
			var q: Dictionary = na[0].duplicate()
			eind = q["x"]
			q["x"] -= a
			q["buiten"] = true
			po.append(q)
		bo.R = {"sporen": _sporen(a + po[0]["x"], eind, a), "portalen": po, "spoorstukken": seg, "rijdraadHoogte": R["rijdraadHoogte"]}
		bo.bovenleiding()
	bo.R = {"spoorstukken": seg, "seinen": _schuif(R["seinen"], a, b, a), "borden": _schuif(R["borden"], a, b, a), "balises": _schuif(R["balises"], a, b, a), "van_site": R.has("legs")}
	bo.borden()
	var land := Land.new()
	land.bocht = bo.bocht
	land.begin = a
	land.tot = STUK
	land.randen = _randen(a - 200.0, b + 200.0, a)
	land.wereld = w
	for g in seg:
		if g["hsl"] and g["b"] > -400.0 and g["a"] < STUK + 400.0:
			land.hsl.append([g["a"], g["b"]])
	for k in R["stations"].size():
		var s: Dictionary = R["stations"][k]
		if absf(s["x"] - a) < 3000.0:
			land.stations.append([s["x"] - a, stad(s), s.get("om", false)])
	for d in stations.values():
		if absf(d["x"] - a) < 3000.0:
			for v in d["vrij"]:
				land.vrij.append([v[0] - a, v[1] - a, v[2], v[3]])
	w.land = land
	land.stuk(n)
	return {"n": n, "w": w, "x": a, "seinen": bo.vertrekseinen}


## Hoe groot is de plaats bij dit station? Een luchthaven heeft geen stad om zich heen.
static func stad(s: Dictionary) -> float:
	return 0.0 if String(s["naam"]).to_lower().contains("airport") else clampf(float(s["n"]) / 16.0, 0.0, 1.0)


func _maak_station(k: int) -> Dictionary:
	var s: Dictionary = _st(k)
	var tc: bool = s.get("tc", false)
	var rand := RAND if not tc else 2300.0
	var x: float = s["x"]
	var n := Node3D.new()
	n.name = "Station %s" % s["naam"]
	var w := Wereld.new()
	w.dx = x
	w.om = s.get("om", false)
	w.van = x - RAND if not tc else _mid(k) - 480.0
	w.tot = x + RAND if not tc else _mid(k) + 480.0
	var ps: Array = s.get("perrons", [])
	if ps.is_empty() and not tc:
		for p in R["perrons"]:
			if p["station"] == s["naam"]:
				var q: Dictionary = p.duplicate()
				q["x0"] -= x
				q["x1"] -= x
				ps.append(q)
	var land := Land.new()
	land.bocht = Baan.Bocht.new(baan, x, x - rand, x + rand)
	land.bocht.om = w.om
	land.begin = x
	land.randen = _randen(x - rand, x + rand, x)
	if w.om:
		land.randen = land.randen.map(func(q): return [-q[0] - 202.0, -4.5 - q[2], -4.5 - q[1]])
	land.wereld = w
	land._zaai()
	w.land = land
	if tc:
		var t = preload("res://scripts/technicentre.gd").new()
		t.wereld = w
		t.ouder = n
		t.technicentre(s)
		return {"n": n, "w": w, "x": x, "vrij": t.vrij.map(func(v): return [x - 202.0 - v[1], x - 202.0 - v[0], -4.5 - v[3], -4.5 - v[2]] if w.om else [v[0] + x, v[1] + x, v[2], v[3]])}
	var bo := Bouwer.new()
	bo.doel = n
	bo.wereld = w
	bo.R = {"perrons": ps}
	bo.perrons()
	var st := Stations.new()
	st.wereld = w
	st.drukte = drukte
	st.ouder = n
	st.een(s, ps)
	land.vrij = st.vrij
	if stad(s) > 0.0:
		land.stadje(n, stad(s))
	return {"n": n, "w": w, "x": x, "vrij": st.vrij.map(func(v): return [x - 202.0 - v[1], x - 202.0 - v[0], -4.5 - v[3], -4.5 - v[2]] if w.om else [v[0] + x, v[1] + x, v[2], v[3]])}


## Heuvels en akkers in de verte: een grof vlak dat niet meebuigt, met de baan als dal erdoorheen. Sluit aan op land_stuk.gd.
func _maak_horizon(x: float) -> Dictionary:
	var m := baan.plek(x + 1200.0)
	var o := Vector2(m[0], m[1])
	var lijn := PackedVector2Array()
	var s := x - 9000.0
	while s < x + 11000.0:
		var q := baan.plek(s)
		lijn.append(Vector2(q[0] - o.x, q[1] - o.y))
		s += 150.0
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
	return {"n": g, "x": x, "o": o}
