@tool
extends Node3D
## HS Godot: de reizigers op één station. Lichaam: mens.gd, beweging van armen en benen: shaders/mens.gdshader.
## Stil (staan, op een bank, bij het vertrekbord, bij een automaat) en lopers (plein ↔ hal ↔ poortje ↔ perron, of heen en weer over een perron).
## Wie waar loopt is verzonnen; het zijn geen gegevens uit HS Net. Maten: x langs de route, y naar links, z omhoog.

const Mens := preload("res://scripts/mens.gd")
const PAS := 1.42                 # meter per twee stappen bij schaal 1
const INGANG := [0, 2, 3, 4, 6, 9]      # poortjes de perrons op; de rest is voor eruit, zo lopen ze elkaar niet vast
const UITGANG := [1, 5, 7, 8, 10, 11]
const BEREIK := 420.0             # verder weg staat alles stil

var wereld
var dx := 0.0                     # plek van x = 0 langs de route (lange ritten)
var perrons: Array = []
var hal := {}                     # xv, xa, m, yb en poort (alleen een kopstation met hal)
var lopers: Array = []
var stil: Array = []
var r := RandomNumberGenerator.new()
var _mm := []                     # per model: MultiMesh van de lopers
var _koffers: MultiMesh
var _vak := {}                    # stilstaande mensen per vak van 2 m
var _rij := {}                    # wachtrij per poortje
var _in := {}                     # wie er in het poortje loopt
var _mat: ShaderMaterial
var _x := Vector2.ZERO            # begin en eind van het station langs de route


## drukte 1 = een gewone ochtend.
func bouw(S, s: Dictionary, ps: Array, hal_: Dictionary, zitplekken: Array, drukte: float) -> void:
	name = "Reizigers"
	wereld = S.wereld
	perrons = ps
	hal = hal_
	r.seed = hash(s["id"])
	_x = Vector2(ps.map(func(o): return o["x0"]).min() - 110.0, ps.map(func(o): return o["x1"]).max() + 20.0)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/mens.gdshader")
	# zitten
	var vrij := zitplekken.duplicate()
	for i in range(vrij.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = vrij[i]
		vrij[i] = vrij[j]
		vrij[j] = t
	for q in vrij.slice(0, int(vrij.size() * 0.30 * drukte)):
		var a := nieuw(q[0], q[1], q[2])
		a["zit"] = 1.0
		a["houding"] = 1 if r.randf() < 0.45 else 0
		zet_stil(a)
	# staan op de perrons, vaak bij een perronbord
	var n := int(ps.size() * ((18 if not hal.is_empty() else 12) if ps.size() > 4 else 7) * drukte)
	for i in n:
		var pr: Dictionary = ps[r.randi() % ps.size()]
		var lang: float = pr["x1"] - pr["x0"]
		var x: float = pr["x0"] + lang * (r.randf_range(0.06, 0.94) if r.randf() < 0.6 else clampf(0.5 - 28.0 / lang + r.randfn(0.0, 0.035), 0.05, 0.95))
		var kant := 1.0 if r.randf() < 0.5 else -1.0
		var q := Vector2(x, (pr["y0"] + pr["y1"]) * 0.5 + kant * r.randf_range(1.5, 3.1))
		if not kan(q, 0.65, 0.5):
			continue
		var a := nieuw(q, 0.65, (0.0 if kant > 0.0 else PI) + r.randfn(0.0, 0.5))
		a["houding"] = 1 if r.randf() < 0.42 else 0
		zet_stil(a)
		if r.randf() < 0.28:       # samen: de ander staat ertegenover
			var h: float = a["yaw"] + r.randf_range(-0.4, 0.4)
			var q2 := q + Vector2(-sin(h), cos(h)) * 0.85
			if absf(q2.y - (pr["y0"] + pr["y1"]) * 0.5) < 3.2 and kan(q2, 0.65, 0.5):
				var b := nieuw(q2, 0.65, h + PI)
				a["houding"] = 0
				zet_stil(b)
	if not hal.is_empty():
		for i in int(11 * drukte):   # kijkend naar het grote vertrekbord
			var q := Vector2(hal["xa"] - r.randf_range(12.5, 20.0), hal["m"] + (1.0 if i % 2 else -1.0) * r.randf_range(3.0, 6.3))
			if kan(q, 0.65, 0.5):
				var a := nieuw(q, 0.65, -PI / 2 + (hal["m"] - q.y) * -0.03)
				a["houding"] = 3 if r.randf() < 0.7 else 1
				zet_stil(a)
		for i in [1, 3]:             # bij een automaat
			var v: Vector3 = wereld.automaten[i]
			zet_stil(nieuw(Vector2(v.x, v.y - 0.62), 0.65, 0.0))
	# lopers
	for i in int((60 if not hal.is_empty() else ps.size() * 1.6) * drukte):
		var a := nieuw(Vector2.ZERO, 0.65, 0.0)
		a["v"] = r.randf_range(1.05, 1.65)
		a["houding"] = 2 if r.randf() < 0.28 else 0
		if hal.is_empty() or r.randf() < 0.18:
			a["soort"] = "perron"
		else:
			a["soort"] = "in" if r.randf() < 0.55 else "uit"
		route(a)
		# ergens onderweg beginnen, maar niet in een poortje
		var k := r.randi_range(0, a["pad"].size() - 2)
		while k > 0 and a["pad"][k].get("soort", "") != "":
			k -= 1
		var t := r.randf() if a["pad"][k + 1].get("soort", "") == "" else 0.0
		a["p"] = a["pad"][k]["p"].lerp(a["pad"][k + 1]["p"], t)
		a["k"] = k + 1
		_hoogte(a)
		lopers.append(a)
	_meshes()
	if not Engine.is_editor_hint() and not hal.is_empty():
		var a := AudioStreamPlayer3D.new()
		var w: AudioStreamWAV = load("res://geluid/geroezemoes.wav").duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = roundi(w.get_length() * w.mix_rate)
		a.stream = w
		a.position = Vector3((hal["xv"] + hal["xa"]) * 0.5 + 6.0, 5.0, -hal["m"])
		a.unit_size = 16.0
		a.max_distance = 170.0
		a.volume_db = -17.0
		a.autoplay = true
		add_child(a)


func nieuw(p: Vector2, z: float, yaw: float) -> Dictionary:
	var m := r.randi() % Mens.MODELLEN.size()
	var grijs := r.randf() < 0.17
	return {"m": m, "p": p, "z": z, "yaw": yaw, "zit": 0.0, "houding": 0, "fase": r.randf() * TAU, "loop": 0.0, "wacht": 0.0, "v": 1.3,
		"maat": Vector3(r.randf_range(0.93, 1.10), r.randf_range(0.93, 1.07), r.randf_range(0.94, 1.10)),
		"kleur": Color((r.randi() % 8) / 32.0, (5 if grijs else [0, 1, 1, 2, 2, 3, 4, 6, 7][r.randi() % 9]) / 32.0, (r.randi() % 14) / 32.0, (r.randi() % 7) / 32.0)}


func kan(q: Vector2, z: float, ruim: float) -> bool:
	if wereld.vast(q.x, q.y, z, 0.42):
		return false
	for b in _buren(q):
		if b["p"].distance_to(q) < ruim + 0.25:
			return false
	return true


func _buren(q: Vector2) -> Array:
	var uit := []
	var c := Vector2i(floori(q.x / 2.0), floori(q.y / 2.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			uit.append_array(_vak.get(c + Vector2i(i, j), []))
	return uit


func zet_stil(a: Dictionary) -> void:
	stil.append(a)
	var c := Vector2i(floori(a["p"].x / 2.0), floori(a["p"].y / 2.0))
	if not _vak.has(c):
		_vak[c] = []
	_vak[c].append(a)


static func wp(x: float, y: float, soort := "") -> Dictionary:
	return {"p": Vector2(x, y), "soort": soort}


## Een nieuw pad voor een loper.
func route(a: Dictionary) -> void:
	var pr: Dictionary = perrons[r.randi() % perrons.size()]
	var c: float = (pr["y0"] + pr["y1"]) * 0.5
	var baan := (1.0 if r.randf() < 0.5 else -1.0) * r.randf_range(1.9, 2.9)
	a["k"] = 1
	if a["soort"] == "perron":
		var van: float = r.randf_range(pr["x0"] + 12.0, pr["x1"] - 60.0)
		a["pad"] = [wp(van, c + baan), wp(van + r.randf_range(25.0, 55.0), c + baan, "wacht"), wp(van, c + baan * r.randf_range(0.85, 1.0), "wacht")]
		return
	var po = hal["poort"]
	var m: float = hal["m"]
	var naar_in: bool = a["soort"] == "in"
	var kies: Array = INGANG if naar_in else UITGANG
	var g: int = kies[r.randi() % kies.size()]
	for i in 2:    # het rustigste poortje van drie
		var h: int = kies[r.randi() % kies.size()]
		if _rij.get(h, []).size() < _rij.get(g, []).size():
			g = h
	var gy: float = po.banen[g]["y"]
	var deur := r.randi_range(-1, 1)
	var dy := m + deur * 14.0 + r.randf_range(-1.6, 1.6)
	var gang := m + (r.randf_range(-2.0, 2.0) if deur == 0 else deur * r.randf_range(10.5, 17.0))
	var plein := Vector2(hal["xv"] - r.randf_range(38.0, 52.0), m + r.randf_range(-45.0, 45.0))
	var kruis: float = pr["x0"] - r.randf_range(4.5, 9.5)
	var rr := 1.0 if naar_in else -1.0
	var pad := [
		wp(plein.x, plein.y), wp(hal["xv"] - 4.0, dy), wp(hal["xv"] + 1.8, dy), wp(hal["xv"] + 5.0, gang), wp(hal["xa"] - 9.0, gang),
		wp(po.x - 1.45, gy), wp(po.x + 1.45, gy), wp(kruis, lerpf(gy, c + baan, 0.15)), wp(kruis, c + baan), wp(pr["x0"] + 2.5, c + baan),
		wp(pr["x0"] + 12.0 + pow(r.randf(), 1.4) * 170.0, c + baan)]
	if not naar_in:
		pad.reverse()
	var i := 5
	if not naar_in:
		i = 4
	pad[i]["soort"] = "poort"
	pad[i]["baan"] = g
	pad[i]["r"] = rr
	pad[i + 1]["soort"] = "door"
	pad[-1]["soort"] = "eind"
	a["pad"] = pad


func _hoogte(a: Dictionary) -> void:
	a["z"] = 0.65 if hal.is_empty() or a["p"].x > hal["xv"] else wereld.hoogte(a["p"].x, a["p"].y, a["z"])


func _meshes() -> void:
	# stilstaanden per model en per 80 m, zodat wat achter je of ver weg is niet getekend wordt
	var modellen := Mens.MODELLEN.map(func(m): return Mens.model(m))
	var groep := {}
	for a in stil:
		var k := [a["m"], floori(a["p"].x / 80.0)]
		if not groep.has(k):
			groep[k] = []
		groep[k].append(a)
	for k in groep:
		var mm := _multimesh(modellen[k[0]], groep[k].size())
		for i in groep[k].size():
			_schrijf(mm, i, groep[k][i])
		_knoop("Reizigers stil", mm)
	for m in modellen.size():
		var wie := lopers.filter(func(a): return a["m"] == m)
		if wie.is_empty():
			_mm.append(null)
			continue
		var mm := _multimesh(modellen[m], wie.size())
		mm.custom_aabb = AABB(Vector3(_x.x, -2, -110), Vector3(_x.y - _x.x, 8, 220))
		for i in wie.size():
			wie[i]["i"] = i
			_schrijf(mm, i, wie[i])
		_mm.append(mm)
		_knoop("Lopers", mm)
	var kw := lopers.filter(func(a): return a["houding"] == 2)
	if not kw.is_empty():
		_koffers = _multimesh(Mens.koffer(), kw.size())
		_koffers.custom_aabb = AABB(Vector3(_x.x, -2, -110), Vector3(_x.y - _x.x, 8, 220))
		for i in kw.size():
			kw[i]["kf"] = i
			_schrijf_koffer(kw[i])
		_knoop("Koffers", _koffers)


func _multimesh(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	return mm


func _knoop(naam: String, mm: MultiMesh) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.name = naam
	mi.multimesh = mm
	mi.material_override = _mat
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visibility_range_end = 380.0
	add_child(mi)


func _schrijf(mm: MultiMesh, i: int, a: Dictionary) -> void:
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a["yaw"]).scaled_local(a["maat"]), Vector3(a["p"].x, a["z"], -a["p"].y)))
	mm.set_instance_color(i, a["kleur"])
	mm.set_instance_custom_data(i, Color(a["fase"], a["loop"], a["zit"], a["houding"]))


func _schrijf_koffer(a: Dictionary) -> void:
	var b := Basis(Vector3.UP, a["yaw"])
	var hel: float = -0.42 * a["loop"]
	_koffers.set_instance_transform(a["kf"], Transform3D(b * Basis(Vector3.RIGHT, hel), Vector3(a["p"].x, a["z"], -a["p"].y) + b * Vector3(-0.27, 0, lerpf(0.25, 0.78, a["loop"]))))
	_koffers.set_instance_color(a["kf"], a["kleur"])
	_koffers.set_instance_custom_data(a["kf"], Color(0, 0, 0, 0))


## Staat er iemand in de weg voor de speler? Weglopen mag altijd, zo zit je nooit vast.
func raak(nu: Vector2, straks: Vector2, z: float) -> bool:
	if straks.x < _x.x or straks.x > _x.y or z > 2.0:
		return false
	for a in _buren(straks) + lopers:
		var d: float = a["p"].distance_to(straks)
		if d < 0.45 and d < a["p"].distance_to(nu):
			return true
	return false


func _process(dt: float) -> void:
	if Engine.is_editor_hint() or lopers.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cx := to_local(cam.global_position).x
		if cx < _x.x - BEREIK or cx > _x.y + BEREIK:
			return
	stap(minf(dt, 0.05), wereld.speler)


## speler = (x, y) van de speler te voet, of ver weg.
func stap(dt: float, speler: Vector2) -> void:
	var vak := {}
	for a in lopers:
		var c := Vector2i(floori(a["p"].x / 2.0), floori(a["p"].y / 2.0))
		if not vak.has(c):
			vak[c] = []
		vak[c].append(a)
	for a in lopers:
		if a["wacht"] > 0.0:
			a["wacht"] -= dt
			a["loop"] = move_toward(a["loop"], 0.0, dt * 4.0)
		else:
			_loop(a, dt, vak, speler)
		if _mm[a["m"]]:
			_schrijf(_mm[a["m"]], a["i"], a)
		if a.has("kf"):
			_schrijf_koffer(a)


func _loop(a: Dictionary, dt: float, vak: Dictionary, speler: Vector2) -> void:
	var w: Dictionary = a["pad"][a["k"]]
	var p: Vector2 = a["p"]
	var doel: Vector2 = w["p"]
	var soort: String = w.get("soort", "")
	var snel: float = a["v"]
	if soort == "poort":
		var rij: Array = _rij.get_or_add(w["baan"], [])
		if p.distance_to(doel) < 7.0 and not rij.has(a):
			rij.append(a)
		var nr := rij.find(a)
		if nr > 0:
			doel.x -= w["r"] * 0.95 * nr
		if nr == 0 and p.distance_to(doel) < 0.25:
			var po = hal["poort"]
			var vrij: bool = not _in.has(w["baan"]) and absf(speler.y - doel.y) + absf(speler.x - po.x) > 1.3
			if vrij and po.laat_door(w["baan"], w["r"]):
				rij.remove_at(0)
				_in[w["baan"]] = a
				po.banen[w["baan"]]["bezet"] = true
				a["door"] = w["baan"]
				a["k"] += 1
				return
	var naar := doel - p
	var d := naar.length()
	if d < (0.12 if soort in ["poort", "door"] else 0.45):
		match soort:
			"poort":
				a["loop"] = move_toward(a["loop"], 0.0, dt * 5.0)
				a["yaw"] = lerp_angle(a["yaw"], -PI / 2 * w["r"], minf(1.0, dt * 6.0))
				return
			"door":
				_in.erase(a["door"])
				hal["poort"].banen[a["door"]]["bezet"] = false
			"wacht":
				a["wacht"] = r.randf_range(4.0, 25.0)
				if a["k"] == a["pad"].size() - 1:
					a["k"] = 0
			"eind":
				_klaar(a)
				return
		a["k"] += 1
		return
	var ri := naar / d
	var duw := Vector2.ZERO
	var rem := 1.0
	if soort != "door":
		var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
		var rechts := Vector2(ri.y, -ri.x)
		for i in range(-1, 2):
			for j in range(-1, 2):
				for lijst in [vak.get(c + Vector2i(i, j), []), _vak.get(c + Vector2i(i, j), [])]:
					for b in lijst:
						if not is_same(a, b) and b["zit"] < 0.5:
							var q: Vector2 = b["p"] - p
							var e := q.length()
							if e < 1.25 and e > 0.001:
								var voor := q.dot(ri) / e
								if voor > 0.0:     # ervoor: uitwijken, bij gelijke kans naar rechts
									duw += rechts * (-1.0 if q.dot(rechts) > 0.06 else 1.0) * (1.25 - e) * 1.3
									if e < 0.6 and voor > 0.8:
										rem = minf(rem, 0.35)
								if e < 0.5:
									duw -= q / e * (0.5 - e) * 2.0
		var qs := speler - p
		if qs.length() < 1.3 and qs.dot(ri) > 0.0:
			duw += rechts * (-1.0 if qs.dot(rechts) > 0.0 else 1.0) * 1.0
			if qs.length() < 0.7:
				rem = 0.0
	snel *= rem * clampf(d / 0.5 + 0.35, 0.35, 1.0)
	var stapje := ri * minf(snel * dt, d)
	var n := p + stapje + duw.limit_length(0.9) * dt
	if duw != Vector2.ZERO and wereld.vast(n.x, n.y, a["z"], 0.2):
		n = p + stapje
	var echt := p.distance_to(n)
	a["p"] = n
	a["loop"] = move_toward(a["loop"], clampf(echt / dt / 0.9, 0.0, 1.0), dt * 4.0)
	a["fase"] = fmod(a["fase"] + echt / (PAS * a["maat"].y) * TAU, TAU)
	if echt > 0.002:
		var h := (ri * 1.5 + duw * 0.5)
		a["yaw"] = lerp_angle(a["yaw"], atan2(-h.x, h.y), minf(1.0, dt * 7.0))
	_hoogte(a)


## Aan het eind: op het perron even wachten en later terug, of het plein af en als iemand anders terugkomen.
func _klaar(a: Dictionary) -> void:
	if a["soort"] == "in":
		var plek: Vector2 = a["p"]
		a["wacht"] = r.randf_range(15.0, 80.0)
		a["soort"] = "uit"
		route(a)
		# terug over het eigen perron: het pad begint waar je staat
		var pr: Dictionary = perrons.reduce(func(b, o): return o if absf((o["y0"] + o["y1"]) * 0.5 - plek.y) < absf((b["y0"] + b["y1"]) * 0.5 - plek.y) else b)
		for q in a["pad"].slice(0, 3):
			q["p"].y = plek.y
		a["pad"][1]["p"].x = pr["x0"] + 2.5
	else:
		a["soort"] = "in"
		var nw := nieuw(a["p"], a["z"], a["yaw"])
		a["kleur"] = nw["kleur"]
		a["maat"] = nw["maat"]
		a["wacht"] = r.randf_range(0.0, 6.0)
		route(a)
		a["p"] = a["pad"][0]["p"]
	a["k"] = 1
