extends Node3D
## HS Godot: de andere treinen. Welke trein waar en wanneer rijdt, op welk spoor en met welk materieel komt uit HS Net (data/verkeer-….json,
## tools/gewest.mjs); de modellen komen van de site (modellen/verkeer/, tools/treinen-export.mjs).
##
## Je ziet het verkeer langs jouw rit: alle treinen op de stations, en onderweg de tegenliggers. Treinen die dezelfde kant op gaan, rijden
## bij een station weg en verdwijnen in de verte (UIT): zo rijd je nooit in op een trein voor je. Naar een andere lijn rijden ze over hun eigen
## aftakking (TAK_UIT). Waar twee lijnen elkaar kruisen, wacht de een op de ander.
## Een trein volgt de dienstregeling, maar wacht als zijn weg niet vrij is (jij, of een andere trein). Dan heeft hij vertraging.

const Gewest := preload("res://scripts/gewest.gd")
const Bouwer := preload("res://scripts/bouwer.gd")
const UIT := 1700.0            # zover van een station rijden treinen nog die jouw baanvak niet delen
const TAK_UIT := 3400.0        # en zover op een andere lijn
const ZICHT := 4300.0
const OPTREK := 0.55           # m/s²
const HALF := 101.0            # het midden van een trein staat 101 m achter de stopplaats (midden van het perron)

var route
var rijden
var R := {}
var stroom
var plan: Array = []           # ritten langs dit pad: {mt, n, l, stukken: [...], van, tot}
var treinen: Array = []        # wat er nu rijdt: {rit, uitstel, tempo, bak: [...], x, v, …}
var klok := 0.0                # seconden na middernacht
var _maten := {}
var _scene := {}
var _tel := 0.0
var _beeld := 0
static var _glas: StandardMaterial3D


var _laat := {}                # vertragingen van voor deze rit: treinnummer in het bestand -> seconden
func begin(r, rit: Dictionary, verkeer: Dictionary, tijd: float, laat := {}) -> void:
	_laat = laat
	rijden = r
	route = r.trein.route
	stroom = route.stroom
	R = rit
	klok = tijd
	_maten = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/verkeer/maten.json"))
	_plan(verkeer)
	_kies(true)
	for t in treinen:
		_zet(t)


# ---------- van dienstregeling naar plekken langs jouw rit ----------

func _plan(V: Dictionary) -> void:
	var plek := {}             # stationnummer in het bestand -> halte langs jouw pad
	for i in R["stations"].size():
		plek[V["stations"].find(R["stations"][i]["id"])] = i
	var vi := -1
	for t in V["treinen"]:
		vi += 1
		if not _maten.has(t["mt"]) or vi == rijden.rijweg.dienst.vi:      # die dienst rijd jij zelf
			continue
		var K: Array = t["k"]
		if not K.any(func(k): return k != null and plek.has(int(k[0]))):
			continue
		# de Nimbus die nu van jouw spoor hoort te vertrekken: dat ben jij zelf
		if rijden.rijweg.dienst.vi < 0 and t["mt"] == "nimbus" and K.any(func(k): return k != null and plek.get(int(k[0]), -1) == 0 and int(k[3]) == int(R["stations"][0]["sp"]) and k[1] * 60.0 < klok + 2400.0 and k[2] * 60.0 > klok - 600.0):
			continue
		var stukken := _stukken(K, plek, V)
		if stukken.is_empty():
			continue
		var n := int(t["n"])
		var l: float = _maten[t["mt"]]["lengte"]
		while n > 1 and l * n > 420.0:      # past niet aan het perron
			n -= 1
		stukken.sort_custom(func(a, b): return a["t0"] < b["t0"])
		plan.append({"vi": vi, "mt": t["mt"], "n": n, "l": t["l"], "id": plan.size(), "lang": l * n, "stukken": stukken, "van": stukken[0]["t0"], "tot": stukken[-1]["t1"]})
	plan.sort_custom(func(a, b): return a["van"] < b["van"])


## Kant van station s (langs jouw rit: +1 = verder, −1 = terug) waar een buurstation ligt. Buiten het gewest: tegenover de andere kant.
func _kant(s: Dictionary, V: Dictionary, k, ander) -> int:
	var om := -1 if s["om"] else 1
	if k != null:
		var id: String = V["stations"][int(k[0])]
		return int(s["kant"].get(id, 1)) * om
	if ander != null:
		return -_kant(s, V, ander, null)
	return 0


func _stukken(K: Array, plek: Dictionary, V: Dictionary) -> Array:
	var uit := []
	for j in K.size():
		var k = K[j]
		if k == null or not plek.has(int(k[0])):
			continue
		var i: int = plek[int(k[0])]
		var s: Dictionary = R["stations"][i]
		var vorig = K[j - 1] if j > 0 else null
		var volg = K[j + 1] if j + 1 < K.size() else null
		var a: int = _kant(s, V, vorig, volg) if j > 0 else 0          # van deze kant komt hij
		var b: int = _kant(s, V, volg, vorig) if j + 1 < K.size() else 0
		var ta: float = k[1] * 60.0
		var tv: float = k[2] * 60.0
		var stopt: bool = int(k[3]) > 0
		var X: float = s["x"] - HALF
		var y: float
		if stopt:
			y = s["ys"][_spoor(s, int(k[3])) - 1]
		# deelt hij het baanvak met jou, tegen jouw richting in? Dan rijdt hij het hele stuk
		var heel_in: bool = a == 1 and vorig != null and plek.get(int(vorig[0]), -9) == i + 1
		var heel_uit: bool = b == -1 and volg != null and plek.get(int(volg[0]), -9) == i - 1
		if stopt:
			if a != 0 and not heel_in:
				uit.append(_rit(ta, X, y, i, a, true, _naar(i, a, V, vorig)))
			if b != 0 and not heel_uit:
				uit.append(_rit(tv, X, y, i, b, false, _naar(i, b, V, volg)))
			if tv > ta:
				uit.append({"soort": "staat", "t0": ta, "t1": tv, "x": X, "y": y, "i": i, "sp": _spoor(s, int(k[3])), "kant": b, "lijn": j})
		if heel_uit and volg != null:
			var q: Dictionary = R["stations"][i - 1]
			var naar_stop: bool = int(volg[3]) > 0
			uit.append({"soort": "vak", "d": -1, "i": i, "j": i - 1, "t0": tv, "t1": volg[1] * 60.0, "x0": X, "x1": q["x"] - HALF, "stop0": stopt, "stop1": naar_stop,
				"y0": y if stopt else _door(s, -1), "y1": float(q["ys"][_spoor(q, int(volg[3])) - 1]) if naar_stop else _door(q, -1)})
		if not stopt and not (heel_in or heel_uit):                          # rijdt hier door
			var d := -a if a != 0 else b
			var v := 38.0
			var ba := _naar(i, -d, V, vorig)
			var bb := _naar(i, d, V, volg)
			var ua: float = TAK_UIT if ba[0] else UIT
			var ub: float = TAK_UIT if bb[0] else UIT
			uit.append({"soort": "door", "d": d, "i": i, "t0": ta - ua / v, "t1": ta + ub / v, "x0": X - d * ua, "x1": X + d * ub, "y0": _door(s, d), "y1": _door(s, d), "baan": {-d: ba, d: bb}})
	return uit


## Waar gaat een trein heen aan kant k van station i? [baan van die lijn (null = dezelfde als jij), aftakking]
func _naar(i: int, k: int, V: Dictionary, buur) -> Array:
	var g = route.gewest
	var id: String = R["stations"][i]["id"]
	var kant: int = k * (-1 if R["stations"][i]["om"] else 1)
	var naar: String = V["stations"][int(buur[0])] if buur != null else g.rechtdoor(id, kant)
	var j := i + k
	if naar == "" or not naar in g.buren(id) or g.kant(id, naar) != kant or j >= 0 and j < R["stations"].size() and R["stations"][j]["id"] == naar:
		return [null, _tak_jij(i, k)]
	return [stroom.kaart.baan(id, naar), g.tak(id, naar)]


## Met welke aftakking gaat jouw rit van station i af, aan kant k?
func _tak_jij(i: int, k: int) -> int:
	var j := i + k
	return route.gewest.tak(R["stations"][i]["id"], R["stations"][j]["id"]) if j >= 0 and j < R["stations"].size() else 0


## Plek in de wereld van een trein op x langs jouw rit; op een andere lijn volgt hij die.
func _punt(s: Dictionary, x: float, z: float) -> Transform3D:
	var y := _y(s, x)
	if s.has("baan"):
		var rx: float = x - R["stations"][s["i"]]["x"]
		var k := 1 if rx > -HALF else -1
		var b = s["baan"].get(k, [null])[0]
		if b:
			if k > 0:
				return b.transform(rx, y, z, stroom.O)
			var q: Transform3D = b.transform(-202.0 - rx, -4.5 - y, z, stroom.O)
			return Transform3D(q.basis * Basis(Vector3.UP, PI), q.origin)
	return stroom.punt(x, y, z)


## Is dat jouw spoor, dan krijgt hij een spoorwijziging: het andere spoor van hetzelfde perron.
static func _spoor(s: Dictionary, sp: int) -> int:
	sp = clampi(sp, 1, s["ys"].size())
	if sp != int(s["sp"]):
		return sp
	return sp + 1 if sp % 2 == 1 and sp < s["ys"].size() else maxi(1, sp - 1)


## Een trein die niet stopt, rijdt over het spoor dat het dichtst bij de doorgaande lijn ligt.
static func _door(s: Dictionary, d: int) -> float:
	var m: float = Gewest.MAIN[0 if d > 0 else 1]
	if s["door"]:
		return m
	var best := INF
	for k in s["ys"].size():
		if k + 1 != int(s["sp"]) and absf(s["ys"][k] - m) < absf(best - m):
			best = s["ys"][k]
	return best


## Aankomst uit de verte (naar = true) of vertrek de verte in, aan kant k van station i.
func _rit(t: float, X: float, y: float, i: int, k: int, naar: bool, baan: Array) -> Dictionary:
	var ver: float = TAK_UIT if baan[0] else UIT
	var v := 36.0
	var duur := ver / v + v / (2.0 * OPTREK)
	return {"soort": "aan" if naar else "weg", "d": -k if naar else k, "i": i, "kant": k, "t0": t - duur if naar else t, "t1": t if naar else t + duur, "x0": X + k * ver if naar else X, "x1": X if naar else X + k * ver, "y0": y, "y1": y, "v": v, "baan": {k: baan}}


# ---------- waar is een trein op tijd t? ----------

## [midden x, snelheid (m/s, met teken)]
func _waar(s: Dictionary, t: float) -> Vector2:
	match s["soort"]:
		"staat":
			return Vector2(s["x"], 0.0)
		"door":
			var v: float = (s["x1"] - s["x0"]) / (s["t1"] - s["t0"])
			return Vector2(s["x0"] + v * (t - s["t0"]), v)
		"weg", "aan":
			var u: float = (t - s["t0"]) if s["soort"] == "weg" else (s["t1"] - t)
			var q := _optrek(maxf(0.0, u), s["v"])
			var x0: float = s["x0"] if s["soort"] == "weg" else s["x1"]
			return Vector2(x0 + (s["d"] if s["soort"] == "weg" else -s["d"]) * q.x, s["d"] * q.y)
	# heel baanvak: optrekken, doorrijden, remmen, precies op tijd
	var D: float = absf(s["x1"] - s["x0"])
	var T: float = maxf(30.0, s["t1"] - s["t0"])
	var u := clampf(t - s["t0"], 0.0, T)
	var n := int(s["stop0"]) + int(s["stop1"])
	if n == 0:
		return Vector2(lerpf(s["x0"], s["x1"], u / T), s["d"] * D / T)
	if not s.has("vmax"):
		# v uit D = v·T − n·v²/2a; is de tijd krap, dan trekt hij wat harder op
		var a := maxf(OPTREK, 2.05 * n * D / (T * T))
		s["a"] = a
		s["vmax"] = a * T / n - sqrt(maxf(0.0, pow(a * T / n, 2) - 2.0 * a * D / n))
	var v: float = s["vmax"]
	var ta: float = v / s["a"]
	var x := 0.0
	var nu := v
	if s["stop0"] and u < ta:
		x = 0.5 * s["a"] * u * u
		nu = s["a"] * u
	elif s["stop1"] and u > T - ta:
		x = D - 0.5 * s["a"] * (T - u) * (T - u)
		nu = s["a"] * (T - u)
	else:
		x = (v * u - 0.5 * v * ta) if s["stop0"] else v * u
	return Vector2(s["x0"] + s["d"] * x, s["d"] * nu)


static func _optrek(u: float, v: float) -> Vector2:
	var ta := v / OPTREK
	return Vector2(0.5 * OPTREK * u * u, OPTREK * u) if u < ta else Vector2(0.5 * v * ta + v * (u - ta), v)


## Zijwaartse plek van het spoor waar deze rit over gaat.
func _y(s: Dictionary, x: float) -> float:
	if s["soort"] == "staat":
		return s["y"]
	var m: float = Gewest.MAIN[0 if s["d"] > 0 else 1]
	for e in [[s["i"], s["y0"]]] + ([[s["j"], s["y1"]]] if s["soort"] == "vak" else []):
		var h: Dictionary = R["stations"][e[0]]
		var rx: float = x - h["x"]
		if rx > h["voor"] - h["l"] and rx < h["na"] + h["l"]:
			return Gewest.plek_y(h, e[1], m, rx)
	return m


# ---------- wie rijdt er nu? ----------

func _kies(begin_ := false) -> void:
	var px: float = rijden.pos
	for p in plan:
		var klok: float = klok - (_laat.get(p["vi"], 0.0) if begin_ else 0.0)      # had hij al vertraging, dan houdt hij die
		if p["van"] > klok:
			if begin_:
				continue
			break
		if p["tot"] < klok or p.get("weg", false) or p.has("trein"):
			continue
		var s := _stuk(p, klok)
		if s.is_empty():
			continue
		var x := _waar(s, klok).x
		if absf(x - px) > ZICHT:
			continue
		# niet zomaar opduiken waar je bij staat (behalve als de wereld net gebouwd is)
		if not begin_:
			var net: bool = s["soort"] in ["aan", "door"] and klok - s["t0"] < 3.0
			if not net and (absf(x - px) < 1300.0 or s["soort"] in ["weg", "aan", "door"] or s["soort"] == "vak" and absf(x - px) < 3000.0):
				continue
			if s["soort"] == "vak" and treinen.any(func(q): return absf(q["x"] - x) < 900.0):
				continue
		if s["soort"] in ["aan", "door"] and s["d"] > 0 and _speler_rijdt() and px < x + 400.0 and px > x - 4000.0:
			continue                  # hij zou vlak voor je op jouw spoor komen
		if s["soort"] == "staat" and _op_spoor(s["i"], s["y"], null):
			continue                  # daar staat al iets
		_maak(p, s["soort"] in ["aan", "door"] and klok - s["t0"] < 3.0, _laat.get(p["vi"], 0.0) if begin_ else 0.0)
	if begin_:                        # wat al in een wisselstraat rijdt, heeft die al
		for t in treinen:
			if t["s"]["soort"] == "weg" and _zones(t["s"]).any(func(z): return _slot.any(func(q): return q[0] == z[0] and q[1] == z[1] and _kruist(z[2], z[3], q[2], q[3], z[1]))):
				t["uitstel"] = klok - t["s"]["t0"] + 1.0      # twee tegelijk weg: deze staat nog even
				t["s"] = _stuk(t["rit"], klok - t["uitstel"])
				if t["s"].is_empty():
					t["s"] = t["rit"]["stukken"][0]
				t["x"] = _waar(t["s"], klok - t["uitstel"]).x
			for z in _zones(t["s"]):
				if t["s"]["soort"] == "weg" and absf(t["x"] - t["s"]["x0"]) < 700.0 or _in_straat(z[0], z[1], t["x"] - t["rit"]["lang"] * 0.5, t["x"] + t["rit"]["lang"] * 0.5):
					_slot.append([z[0], z[1], z[2], z[3], t, _in_straat(z[0], z[1], t["x"] - t["rit"]["lang"] * 0.5, t["x"] + t["rit"]["lang"] * 0.5)])


func _stuk(p: Dictionary, t: float) -> Dictionary:
	for s in p["stukken"]:
		if t >= s["t0"] and t < s["t1"]:
			return s
	return {}


func _speler_rijdt() -> bool:
	return rijden.v > 1.0 or rijden.fase in [rijden.Fase.RIJDEN, rijden.Fase.DEUREN]


func _maak(p: Dictionary, nieuw: bool, laat := 0.0) -> void:
	var mt: String = p["mt"]
	var m: Dictionary = _maten[mt]
	if not _scene.has(mt):
		_scene[mt] = load("res://modellen/verkeer/%s.glb" % m.get("bestand", mt))
	var t := {"rit": p, "uitstel": laat, "tempo": 1.0, "bak": [], "x": 0.0, "v": 0.0, "stil": INF, "kop": 1, "wacht": nieuw}
	t["s"] = _stuk(p, klok - laat)
	t["x"] = _waar(t["s"], klok - laat).x
	var h := Node3D.new()
	h.name = "%s %s" % [_lijn(p, t["s"]), mt]
	h.visible = not nieuw
	add_child(h)
	t["n"] = h
	for k in int(p["n"]):
		var g: Node3D = _scene[mt].instantiate()
		_lichter(g)
		h.add_child(g)
		for i in m["bakken"].size():
			var b: Node3D = g.find_child("Bak_%d" % (i + 1), true, false)
			t["bak"].append([b, k * (m["lengte"] + 0.6) + m["bakken"][i][0], m["bakken"][i][1]])
	t["geluid"] = AudioStreamPlayer3D.new()
	t["geluid"].stream = _rol()
	t["geluid"].unit_size = 14.0
	t["geluid"].max_distance = 420.0
	t["geluid"].volume_db = -80.0
	h.add_child(t["geluid"])
	p["trein"] = true
	treinen.append(t)


static var _rolgeluid: AudioStreamWAV
static func _rol() -> AudioStreamWAV:
	if not _rolgeluid:
		_rolgeluid = load("res://geluid/rollen.wav").duplicate()
		_rolgeluid.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_rolgeluid.loop_end = roundi(_rolgeluid.get_length() * _rolgeluid.mix_rate)
	return _rolgeluid


## Getinte ramen in plaats van een lege trein erachter, en niet verder tekenen dan nodig.
static func _lichter(g: Node3D) -> void:
	if not _glas:
		_glas = StandardMaterial3D.new()
		_glas.albedo_color = Color(0.045, 0.055, 0.07)
		_glas.roughness = 0.08
		_glas.metallic = 0.35
		_glas.emission_enabled = true
		_glas.emission = Color(1.0, 0.82, 0.6)
		_glas.emission_energy_multiplier = 0.05
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 4200.0
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and not m.albedo_texture:
				mi.set_surface_override_material(i, _glas)


## Welke lijn rijdt hij nu? (een stel rijdt na het keren vaak een andere trein)
func _lijn(p: Dictionary, s: Dictionary) -> String:
	var uit: String = p["l"][0][1]
	for q in p["l"]:
		if s.get("knoop", s.get("lijn", 0)) >= int(q[0]):
			uit = q[1]
	return uit


## 's Nachts branden de ramen en de koplampen (dag.gd).
var _donker := 0.0
func licht(d: float) -> void:
	_donker = d
	if _glas:
		_glas.emission_energy_multiplier = lerpf(0.05, 0.75, d)


## Koplampen: alleen in het donker, en niet verder dan je ze ziet.
func _koplamp(t: Dictionary, neus: float, kop: int) -> void:
	var aan: bool = _donker > 0.12 and absf(t["x"] - rijden.pos) < 1500.0 and t["n"].visible
	if not t.has("lamp"):
		if not aan:
			return
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.86)
		l.spot_range = 130.0
		l.spot_angle = 14.0
		l.light_volumetric_fog_energy = 0.3
		t["n"].add_child(l)
		t["lamp"] = l
		var bol := SphereMesh.new()
		bol.radius = 0.13
		bol.height = 0.26
		bol.material = Bouwer._vast(Color.BLACK, 1.0, 0.0)
		bol.material.emission_enabled = true
		bol.material.emission = Color(1.0, 0.95, 0.85)
		bol.material.emission_energy_multiplier = 9.0
		for y in [-0.75, 0.75]:
			var b := MeshInstance3D.new()
			b.mesh = bol
			b.position = Vector3(y, 0, 0.35)
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			l.add_child(b)
	var l: SpotLight3D = t["lamp"]
	l.visible = aan
	if aan:
		var q: Transform3D = _punt(t["s"], neus + kop * 0.5, 1.3)
		l.transform = Transform3D(q.basis * Basis(Vector3.UP, -PI / 2 * kop), q.origin)
		l.light_energy = 6.0 * _donker


func _weg(t: Dictionary) -> void:
	_slot = _slot.filter(func(q): return not is_same(q[4], t))
	t["rit"].erase("trein")
	t["n"].queue_free()
	for i in treinen.size():
		if is_same(treinen[i], t):
			treinen.remove_at(i)
			break


# ---------- rijden ----------

var _slot: Array = []          # wisselstraten in gebruik: [halte, kant, y van de doorgaande lijn, y van het spoor, trein, is er al in geweest]


func _process(dt: float) -> void:
	stap(minf(dt, 0.25))


func stap(dt: float) -> void:
	klok += dt
	_beeld += 1
	_tel -= dt
	if _tel <= 0.0:
		_tel = 1.0
		_kies()
	_ruim_slot()
	for t in treinen.duplicate():
		var p: Dictionary = t["rit"]
		var tt: float = klok - t["uitstel"]
		var s := _stuk(p, tt)
		if s.is_empty():
			if tt >= p["tot"] and t["s"]["soort"] == "staat" and absf(t["x"] - rijden.pos) < 700.0:
				continue              # eindpunt, en jij bent in de buurt: hij blijft staan
			p["weg"] = tt >= p["tot"]
			_weg(t)
			continue
		# weg vrij? Zo niet, dan gaat de tijd voor deze trein langzamer tot hij stilstaat
		var mag := _vrij(t, s, tt)
		if t["wacht"]:                # hij wacht nog buiten beeld
			t["uitstel"] += dt if not mag else 0.0
			if not mag:
				continue
			t["wacht"] = false
			t["n"].visible = true
		t["tempo"] = move_toward(t["tempo"], 1.0 if mag else 0.0, dt / (0.05 if s["soort"] == "staat" else 8.0))
		t["uitstel"] += dt * (1.0 - t["tempo"])
		if s["soort"] == "staat" and t["uitstel"] > 0.0 and s["t1"] - tt > 25.0 and tt - s["t0"] > 25.0:
			t["uitstel"] = maxf(0.0, t["uitstel"] - minf(s["t1"] - tt - 24.0, dt * 30.0))     # korter halteren als hij te laat is
		tt = klok - t["uitstel"]
		s = _stuk(p, tt)
		if s.is_empty():
			continue
		var q := _waar(s, tt)
		t["v"] = q.y * t["tempo"]
		t["x"] = q.x
		t["s"] = s
		if absf(q.x - rijden.pos) > ZICHT + 600.0:
			_weg(t)
			continue
		# ver weg minder vaak neerzetten; wat stilstaat maar één keer
		if t["stil"] == q.x and t.get("oorsprong") == stroom.O:
			continue
		if t.get("oorsprong") == stroom.O and absf(q.x - rijden.pos) > 1800.0 and (_beeld + t["bak"].size()) % 3 != 0:
			continue
		_zet(t)
		_hoor(t)
	_seinen()


## De aftakking buiten de wisselstraat van station i aan kant k, waar de lijnen elkaar kruisen: [halte, 2 × kant, de stad uit?, aftakking].
func _kruising(s: Dictionary, i: int, k: int) -> Array:
	var id: String = R["stations"][i]["id"]
	var recht: String = route.gewest.rechtdoor(id, k * (-1 if R["stations"][i]["om"] else 1))
	if recht == "" or stroom.kaart.takken(id, recht).is_empty():
		return []
	return [[i, 2 * k, 1.0 if s["d"] == k else 0.0, float(s["baan"][k][1] if s.has("baan") and s["baan"].has(k) else _tak_jij(i, k))]]


func _zones(s: Dictionary) -> Array:
	if s["soort"] == "staat":
		return []
	var uit := _straten(s)
	for z in uit.duplicate():
		uit.append_array(_kruising(s, z[0], z[1]))
	return uit


## De wisselstraten die bij een stuk horen: [halte, kant, y doorgaand, y spoor].
func _straten(s: Dictionary) -> Array:
	if s["soort"] == "staat":
		return []
	var m: float = Gewest.MAIN[0 if s["d"] > 0 else 1]
	match s["soort"]:
		"weg", "aan":
			return [[s["i"], s["kant"], m, s["y0"]]]
		"door":
			return [[s["i"], -1, m, s["y0"]], [s["i"], 1, m, s["y0"]]]
	return [[s["i"], -1, m, s["y0"]], [s["j"], 1, m, s["y1"]]]


func _ruim_slot() -> void:
	var uit := []
	for q in _slot:
		var t: Dictionary = q[4]
		var er := _in_straat(q[0], q[1], t["x"] - t["rit"]["lang"] * 0.5, t["x"] + t["rit"]["lang"] * 0.5)
		if er:
			q[5] = true
		if er or not q[5]:
			uit.append(q)
	_slot = uit


## Een wisselstraat vragen. false = bezet door een trein die kruist, of door jou.
func _neem(t: Dictionary, zones: Array) -> bool:
	var nieuw := []
	for z in zones:
		if _slot.any(func(q): return is_same(q[4], t) and q[0] == z[0] and q[1] == z[1]):
			continue
		for q in _slot:
			if q[0] == z[0] and q[1] == z[1] and _kruist(z[2], z[3], q[2], q[3], z[1]):
				return false
		for q in _jij():
			if q[0] == z[0] and q[1] == z[1] and _kruist(z[2], z[3], q[2], q[3], z[1]):
				return false
		nieuw.append([z[0], z[1], z[2], z[3], t, false])
	_slot.append_array(nieuw)
	return true


## De wisselstraten die jij nodig hebt: ook als je er zo aankomt, of net gaat vertrekken.
func _jij() -> Array:
	var uit := []
	if not _speler_rijdt():
		return _claim if klok < _claim_tot else uit
	if R.has("rang"):                 # rangeren naar of van het Technicentre: tot je helemaal op het uitrijspoor staat
		var g: Dictionary = R["rang"]
		if not g["erin"] or rijden.pos - rijden.lang() < R["stations"][g["i"]]["x"] + Gewest.TC_WISSEL + 60.0:
			uit.append([g["i"], g["k"], g["m"], R["stations"][g["i"]]["y"]])
		return uit
	var ruim: float = maxf(300.0, rijden.v / 3.6 * 50.0)
	for i in R["stations"].size():
		for k in [-1, 1]:
			if _in_straat(i, k, rijden.pos - rijden.lang(), rijden.pos + ruim):
				uit.append([i, k, Gewest.MAIN[0], R["stations"][i]["y"]])
			if _in_straat(i, 2 * k, rijden.pos - rijden.lang(), rijden.pos + ruim):
				uit.append([i, 2 * k, 1.0 if k > 0 else 0.0, float(_tak_jij(i, k))])
	return uit


## Houdt een andere trein jouw vertrek tegen? Dan zijn lijn, anders "". Wie het vraagt, staat daarna in de rij: nieuwe treinen gaan niet meer voor.
var _claim: Array = []
var _claim_tot := 0.0
func blokkeert(i: int) -> String:
	var kant := 1
	var m: float = Gewest.MAIN[0]
	if R.has("rang"):
		i = R["rang"]["i"]
		kant = R["rang"]["k"]
		m = R["rang"]["m"]
	var nodig := [[i, kant, m, float(R["stations"][i]["y"])]]
	if not R.has("rang"):
		nodig.append([i, 2 * kant, 1.0, float(_tak_jij(i, 1))])
	for q in _slot:
		for z in nodig:
			if q[0] == z[0] and q[1] == z[1] and _kruist(z[2], z[3], q[2], q[3], z[1]):
				_claim = nodig
				_claim_tot = klok + 120.0
				return _lijn(q[4]["rit"], q[4]["s"])
	return ""


func _in_straat(i: int, k: int, a: float, b: float) -> bool:
	var h: Dictionary = R["stations"][i]
	if absi(k) == 2:
		var ver: float = 2250.0 if h["id"] == route.gewest.tc_station() else 1400.0
		return b > h["x"] + 1010.0 and a < h["x"] + ver if k > 0 else a < h["x"] - 1212.0 and b > h["x"] - 202.0 - ver
	var x0: float = h["x"] + (h["na"] - 10.0 if k > 0 else h["voor"] - h["langst"] - 30.0)
	var x1: float = h["x"] + (h["na"] + h["langst"] + 30.0 if k > 0 else h["voor"] + 10.0)
	return b > x0 and a < x1


## Twee treinen tegelijk in een wisselstraat kan alleen als ze elk aan hun eigen kant blijven (zie gewest.gd, maat()).
static func _kruist(m1: float, y1: float, m2: float, y2: float, kant := 1) -> bool:
	if absi(kant) == 2:           # bij een aftakking: m = de stad uit?, y = links (1), rechtdoor (0) of rechts (−1)
		if m1 == m2:
			return m1 == 0.0 and y1 != y2
		return y1 < y2 if m1 > m2 else y2 < y1
	if m1 == m2:
		return true
	var mid := (Gewest.MAIN[0] + Gewest.MAIN[1]) * 0.5
	return not ((y1 > mid) == (m1 > mid) and (y2 > mid) == (m2 > mid)) or absf(y1 - y2) < 3.0


## Staat of komt er al een trein op dit spoor?
func _op_spoor(i: int, y: float, behalve) -> bool:
	for q in treinen:
		if (behalve != null and is_same(q, behalve)) or q["wacht"]:
			continue
		var s: Dictionary = q["s"]
		if s["soort"] == "staat":
			if s["i"] == i and absf(s["y"] - y) < 1.0:
				return true
		elif absf(q["x"] - R["stations"][i]["x"] + HALF) < 160.0 + q["rit"]["lang"] * 0.5 and absf(_y(s, R["stations"][i]["x"] - HALF) - y) < 1.0:
			return true
		elif _slot.any(func(z): return is_same(z[4], q) and z[0] == i and absf(z[3] - y) < 1.0 and s["soort"] in ["aan", "vak", "door"] and not (s["soort"] == "vak" and s["i"] == i)):
			return true
	return false


func _vrij(t: Dictionary, s: Dictionary, tt: float) -> bool:
	var lang: float = t["rit"]["lang"]
	if s["soort"] == "staat":
		if s["t1"] - tt > 0.5 or s["kant"] == 0:
			return true
		var h: Dictionary = R["stations"][s["i"]]
		if s["kant"] > 0 and _speler_rijdt() and rijden.pos > h["x"] - 3500.0 and rijden.pos < h["x"] + 2600.0:
			return false                         # jij gaat voor, op hetzelfde spoor
		var m: float = Gewest.MAIN[0 if s["kant"] > 0 else 1]
		for q in treinen:                        # is de vorige al ver genoeg weg?
			if not is_same(q, t) and not q["wacht"] and q["s"]["soort"] != "staat" and q["s"]["d"] == s["kant"]:
				var g: float = (q["x"] - t["x"]) * s["kant"] - (q["rit"]["lang"] + lang) * 0.5
				if g > 0.0 and g < 450.0 and q["s"]["i"] == s["i"]:
					return false
		var weg: Array = t["rit"]["stukken"].filter(func(q): return q["t0"] >= s["t1"] - 0.01 and q["soort"] in ["weg", "vak"]).slice(0, 1)
		return _neem(t, _zones(weg[0]).filter(func(z): return z[0] == s["i"]) if weg else [[s["i"], s["kant"], m, s["y"]]])
	if t["wacht"]:                               # pas in beeld komen als de lijn daar leeg is
		for q in treinen:
			if not is_same(q, t) and not q["wacht"] and q["s"]["soort"] != "staat" and q["s"]["d"] == s["d"] and absf(q["x"] - s["x0"]) < 500.0 + (q["rit"]["lang"] + lang) * 0.5:
				return false
		if s["d"] > 0 and _speler_rijdt() and rijden.pos < s["x0"] + 700.0 and rijden.pos > s["x0"] - 4000.0:
			return false
	if not _afstand(t, s):
		return false
	# de eerstvolgende wisselstraat vragen, op tijd om nog te kunnen stoppen
	for z in _straten(s):
		var h: Dictionary = R["stations"][z[0]]
		if s["soort"] == "weg" or s["soort"] == "vak" and z[0] == s["i"]:
			if s["soort"] == "vak" and not s["stop0"]:
				continue                         # die had hij al bij het binnenrijden
			continue
		var komt: int = -s["d"]                  # van deze kant rijdt hij het station in
		if z[1] != komt:
			continue
		var rand: float = h["x"] + (h["na"] + h["langst"] + 30.0 if komt > 0 else h["voor"] - h["langst"] - 30.0)
		var kruis := _kruising(s, z[0], komt)
		if kruis:                                # de aftakking en de wisselstraat in één keer: anders staan twee treinen op elkaar te wachten
			var ver: float = 2250.0 if h["id"] == route.gewest.tc_station() else 1400.0
			rand = h["x"] + (ver if komt > 0 else -202.0 - ver)
		var tot: float = (rand - (t["x"] + s["d"] * lang * 0.5)) * s["d"]          # meters tot de wisselstraat
		if tot < 80.0 + absf(_waar(s, tt).y) * 6.0:
			var alle := [z] + kruis
			if not (s["soort"] == "aan" or s["soort"] == "vak" and s["stop1"]):   # rijdt door: ook de uitgang
				alle.append([z[0], -komt, z[2], z[3]])
				alle.append_array(_kruising(s, z[0], -komt))
			if _slot.any(func(q): return is_same(q[4], t) and q[0] == z[0] and q[1] == z[1]):
				return true
			if tot < -60.0:                       # hij is er al in
				return true
			if _op_spoor(z[0], z[3], t):
				return s["soort"] != "door" and _spoorwijziging(t, s, z, kruis)
			return _neem(t, alle)
	return true


## Zijn perron is bezet: dan wijst de verkeersleiding een ander, vrij spoor aan. Lukt dat niet, dan wacht hij.
func _spoorwijziging(t: Dictionary, s: Dictionary, z: Array, kruis: Array) -> bool:
	var ys: Array = R["stations"][z[0]]["ys"]
	var keus := range(ys.size()).filter(func(k): return k + 1 != int(R["stations"][z[0]]["sp"]) and not _op_spoor(z[0], ys[k], t))
	keus.sort_custom(func(a, b): return absf(ys[a] - z[3]) < absf(ys[b] - z[3]))
	for k in keus:
		if not _neem(t, [[z[0], z[1], z[2], ys[k]]] + kruis):
			continue
		s["y1" if s["soort"] == "vak" else "y0"] = ys[k]
		var tot: float = s["t1"]
		for q in t["rit"]["stukken"]:      # hier staan, en hier weer weg
			if q["i"] != z[0] or absf(q["t0"] - tot) > 0.02:
				continue
			if q["soort"] == "staat":
				q["y"] = ys[k]
				q["sp"] = k + 1
				tot = q["t1"]
			elif q["soort"] in ["weg", "vak"]:
				q["y0"] = ys[k]
		return true
	return false


## Genoeg afstand tot de trein ervoor op dezelfde lijn?
func _afstand(t: Dictionary, s: Dictionary) -> bool:
	for q in treinen:
		if is_same(q, t) or q["wacht"] or q["s"]["soort"] == "staat" or q["s"]["d"] != s["d"]:
			continue
		var g: float = (q["x"] - t["x"]) * s["d"] - (q["rit"]["lang"] + t["rit"]["lang"]) * 0.5
		if g > -50.0 and g < 130.0 + absf(t["v"]) * 7.0 and absf(_y(q["s"], q["x"]) - _y(s, q["x"])) < 3.0:
			return false
	return true


## De bakken op het spoor zetten: elke bak met zijn twee einden op de baan.
func _zet(t: Dictionary) -> void:
	var p: Dictionary = t["rit"]
	var s: Dictionary = t["s"]
	var kop: int = s["d"] if s.has("d") else (s["kant"] if s["kant"] != 0 else t["kop"])
	t["kop"] = kop
	var neus: float = t["x"] + kop * p["lang"] * 0.5
	for b in t["bak"]:
		var xa: float = neus - kop * b[1]
		var xb: float = neus - kop * (b[1] + b[2])
		var a: Vector3 = _punt(s, xa, 0.16).origin
		var c: Vector3 = _punt(s, xb, 0.16).origin
		var r := (c - a).normalized()             # de bak loopt van zijn voorkant (0) naar +x achteruit
		b[0].transform = Transform3D(Basis(r, Vector3.UP, r.cross(Vector3.UP).normalized()), a)
	t["n"].position = Vector3.ZERO
	_koplamp(t, neus, kop)
	t["stil"] = t["x"] if t["v"] == 0.0 else INF
	t["oorsprong"] = stroom.O


func _hoor(t: Dictionary) -> void:
	var g: AudioStreamPlayer3D = t["geluid"]
	var v := absf(t["v"]) * 3.6
	var cam := get_viewport().get_camera_3d()
	if v < 2.0 or not cam:
		g.stop()
		return
	# geluid vanaf het dichtstbijzijnde stuk van de trein
	var a: Vector3 = t["bak"][0][0].global_position
	var b: Vector3 = t["bak"][-1][0].global_position
	var q := Geometry3D.get_closest_point_to_segment(cam.global_position, a, b)
	if q.distance_to(cam.global_position) > 420.0:
		g.stop()
		return
	g.global_position = q
	g.volume_db = linear_to_db(clampf(pow(v / 140.0, 0.8), 0.02, 1.2)) - 2.0
	g.pitch_scale = 0.6 + v / 330.0
	if not g.playing:
		g.play()


## Vertrekseinen bij de andere sporen: groen als een trein weg mag of net vertrekt.
func _seinen() -> void:
	var wil := {}
	for t in treinen:
		var s: Dictionary = t["s"]
		var i: int = s["i"]
		var sp := 0
		var d := 0
		if s["soort"] == "staat" and s["kant"] != 0 and s["t1"] - (klok - t["uitstel"]) < 12.0 and t["tempo"] > 0.5:
			sp = s["sp"]
			d = s["kant"]
		elif s["soort"] in ["weg", "vak"] and absf(t["x"] - (R["stations"][i]["x"] - HALF)) < 60.0:
			sp = R["stations"][i]["ys"].find(s["y0"]) + 1
			d = s["d"]
		if sp > 0:
			wil[[i, sp, d < 0]] = true
		for z in ([] if s["soort"] == "staat" else ([[s["i"], s["y0"]]] if s["soort"] != "vak" else [[s["i"], s["y0"]], [s["j"], s["y1"]]])):      # rijdt door over het middenspoor
			var h: Dictionary = R["stations"][z[0]]
			var tot: float = (h["x"] - HALF - t["x"]) * s["d"]
			if h["door"] and absf(z[1] - Gewest.MAIN[0 if s["d"] > 0 else 1]) < 0.1 and tot > -230.0 and tot < 2600.0 and t["tempo"] > 0.5:
				wil[[z[0], 0, s["d"] < 0]] = true
	for k in wil:
		if not stroom.groen.get(k, false):
			stroom.sein(k, true)
	for k in stroom.groen.keys():
		if k is Array and k[0] != 100 and stroom.groen[k] and not wil.has(k):
			stroom.sein(k, false)


## Staat hier een andere trein? (voor wie rondloopt)
func raak(x: float, y: float, z: float) -> bool:
	if z > 3.6:
		return false
	for t in treinen:
		if absf(x - t["x"]) < t["rit"]["lang"] * 0.5 + 0.3 and not t["wacht"] and absf(y - _y(t["s"], x)) < 1.8 and not _elders(t["s"], x):
			return true
	return false


## Welke soort trein staat hier stil, op een paar stappen afstand? "" = geen.
func soort_bij(x: float, y: float) -> String:
	var best := ""
	var af := 3.6
	for t in treinen:
		if absf(x - t["x"]) < t["rit"]["lang"] * 0.5 + 1.0 and not t["wacht"] and absf(y - _y(t["s"], x)) < af and not _elders(t["s"], x):
			af = absf(y - _y(t["s"], x))
			best = t["rit"]["mt"]
	return best


## De trein van de dienstregeling die hier stilstaat aan het perron, of {}.
func bij(x: float, y: float) -> Dictionary:
	var best := {}
	var af := 3.6
	for t in treinen:
		if t["s"]["soort"] == "staat" and not t["wacht"] and absf(t["v"]) < 0.1 and absf(x - t["x"]) < t["rit"]["lang"] * 0.5 + 1.0 and absf(y - float(t["s"]["y"])) < af:
			af = absf(y - float(t["s"]["y"]))
			best = t
	return best


## Rijdt hij hier op een andere lijn dan jij?
func _elders(s: Dictionary, x: float) -> bool:
	if not s.has("baan"):
		return false
	var rx: float = x - R["stations"][s["i"]]["x"]
	return s["baan"].get(1 if rx > -HALF else -1, [null])[0] != null and absf(rx + HALF) > 1250.0
