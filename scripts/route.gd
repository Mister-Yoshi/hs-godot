@tool
extends Node3D
## HS Godot: bouwt spoor, perrons, bovenleiding, seinen en borden uit het routebestand.
## Het routebestand komt uit tools/hsroute.mjs, dat de ECHTE hs-net.js van de site gebruikt.
## Hier wordt niets van HS Net nagerekend: alleen getekend wat in het bestand staat.
##
## Assen van het bestand (meter): x langs de route, y naar links, z omhoog.
## In Godot: X = x, Y = z, Z = −y  (zie p()).

@export_file("*.json") var route_bestand := "res://data/route-rutledge-centraal-rutledge-airport.json"
## Opnieuw bouwen in de editor (aanvinken).
@export var opnieuw := false:
	set(_v):
		opnieuw = false
		if is_inside_tree():
			bouw()

## Alleen een stuk van de route bouwen, in meters langs de route (tot = 0: alles). Voor lange HSL-ritten.
## `bouw_van` wordt x = 0 in Godot; er wordt ook 1,5 km ervoor gebouwd, zodat je achterom kunt kijken.
@export var bouw_van := 0.0
@export var bouw_tot := 0.0
## Hoeveel reizigers op de stations: 1 = gewone ochtend, 0 = niemand (scheelt rekenwerk).
@export_range(0.0, 2.0, 0.1) var drukte := 1.0

const Landschap := preload("res://scripts/landschap.gd")
const Wereld := preload("res://scripts/wereld.gd")
const Stations := preload("res://scripts/stations.gd")
const Bovenleiding := preload("res://scripts/bovenleiding.gd")

var R: Dictionary = {}
var wereld: Wereld           # vloeren en obstakels, voor wie uitstapt (scripts/lopen.gd)
var _m := {}


func _ready() -> void:
	bouw()


static func p(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3(x, z, -y)


func mat(naam: String, kleur: Color, ruw := 0.85, metaal := 0.0, gloed := 0.0) -> StandardMaterial3D:
	if _m.has(naam):
		return _m[naam]
	var m := StandardMaterial3D.new()
	m.albedo_color = kleur
	m.roughness = ruw
	m.metallic = metaal
	if gloed > 0.0:
		m.emission_enabled = true
		m.emission = kleur
		m.emission_energy_multiplier = gloed
	_m[naam] = m
	return m


## Een lijn van punten opknippen in stukken van ongeveer `stap` meter: [midden x, y, richting, lengte].
static func stukken(pts: Array, stap: float) -> Array:
	var uit := []
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		var d := Vector2(b[0] - a[0], b[1] - a[1])
		var n := maxi(1, ceili(d.length() / stap))
		for k in n:
			var s := Vector2(a[0], a[1]) + d * (float(k) / n)
			var e := Vector2(a[0], a[1]) + d * (float(k + 1) / n)
			var m := (s + e) * 0.5
			uit.append([m.x, m.y, atan2(e.y - s.y, e.x - s.x), (e - s).length()])
	return uit


## Transform voor een blok van 1×1×1: midden (x, y, z), richting h (rad, linksom), maten lang × hoog × breed.
static func blok_t(x: float, y: float, z: float, h: float, lang: float, hoog: float, breed: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, h) * Basis.from_scale(Vector3(lang, hoog, breed)), p(x, y, z))


func veel(naam: String, mesh: Mesh, ts: Array, m: Material, schaduw := true, tot := 0.0) -> void:
	if ts.is_empty():
		return
	if ts.size() > 2000:  # lange dingen in vakken van 300 m: wat achter je of ver weg ligt, tekent Godot dan niet
		var per := {}
		for t: Transform3D in ts:
			var k := floori(t.origin.x / 300.0)
			if not per.has(k):
				per[k] = []
			per[k].append(t)
		for k in per:
			vak(naam, mesh, per[k], m, schaduw, tot)
		return
	vak(naam, mesh, ts, m, schaduw, tot)


func vak(naam: String, mesh: Mesh, ts: Array, m: Material, schaduw: bool, tot: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = naam
	mi.multimesh = mm
	mi.material_override = m
	mi.visibility_range_end = tot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Gebouwd.add_child(mi)


func los(naam: String, mesh: Mesh, t: Transform3D, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = naam
	mi.mesh = mesh
	mi.transform = t
	mi.material_override = m
	$Gebouwd.add_child(mi)
	return mi


func tekst(t: String, pos: Vector3, grootte := 1.0, kleur := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.position = pos
	l.pixel_size = 0.01 * grootte
	l.font_size = 64
	l.outline_size = 0
	l.modulate = kleur
	l.double_sided = false  # eenzijdig: anders zie je de tekst ook gespiegeld door het bord heen
	$Gebouwd.add_child(l)
	return l


func is_hsl(x: float) -> bool:
	for g in R["spoorstukken"]:
		if x >= g["a"] and x < g["b"]:
			return g["hsl"]
	var rand: Dictionary = R["spoorstukken"][0 if x < 0.0 else -1]
	return rand["hsl"]


## Alleen het eerste stuk van de route bouwen (bouw_tot): alles wat verder ligt gaat uit de lijsten.
func knip() -> void:
	if bouw_van > 0.0:
		_verschuif()
		return
	if bouw_tot <= 0.0 or bouw_tot >= R["lengte"]:
		return
	var uit := []
	for s in R["sporen"]:
		var pts: Array = s["pts"].filter(func(q): return q[0] <= bouw_tot)
		if pts.is_empty():
			continue
		if pts.size() < s["pts"].size():
			var q: Array = s["pts"][pts.size()]
			var v: Array = pts[-1]
			pts.append([bouw_tot, lerpf(v[1], q[1], (bouw_tot - v[0]) / (q[0] - v[0]))])
		if pts.size() > 1:
			uit.append({"id": s["id"], "soort": s["soort"], "pts": pts})
	R["sporen"] = uit
	for k in ["portalen", "seinen", "borden", "balises"]:
		R[k] = R[k].filter(func(o): return o["x"] <= bouw_tot)
	R["perrons"] = R["perrons"].filter(func(o): return o["x1"] <= bouw_tot)
	R["lengte"] = bouw_tot


## Kopstation: sporen en bovenleiding houden op bij de stootjukken, met een eindportaal waar de draden aan vastzitten.
func kopeinde() -> void:
	var s: Dictionary = R["van"]
	var ps: Array = R["perrons"].filter(func(o): return o["station"] == s["naam"])
	if not s["kop"] or s["n"] < 8 or ps.is_empty() or R["portalen"].is_empty():
		return
	var x: float = ps[0]["x0"] + Stations.STOOTJUK - 1.4
	var uit := []
	for q in R["sporen"]:
		var pts: Array = q["pts"]
		if pts[0][0] < x:
			var y = Bovenleiding.spoor_y(PackedVector2Array(pts.map(func(o): return Vector2(o[0], o[1]))), x)
			if y == null:
				continue
			pts = [[x, y]] + pts.filter(func(o): return o[0] > x)
		uit.append({"id": q["id"], "soort": q["soort"], "pts": pts})
	R["sporen"] = uit
	var eind: Dictionary = R["portalen"][0].duplicate()
	eind["x"] = x
	eind["eind"] = true
	R["portalen"] = [eind] + R["portalen"].filter(func(o): return o["x"] > x + 20.0)


## Een stuk midden op de vrije baan: alles tussen bouw_van − 1500 en bouw_tot, en daarna opgeschoven zodat bouw_van op 0 ligt
## (dicht bij 0 rekent Godot het nauwkeurigst).
func _verschuif() -> void:
	var a := bouw_van - 1500.0
	var b: float = bouw_tot if bouw_tot > bouw_van else float(R["lengte"])
	var uit := []
	for s in R["sporen"]:
		var pts: Array = s["pts"]
		if pts[-1][0] <= a or pts[0][0] >= b:
			continue
		if s["soort"] == "doorgaand":  # recht: alleen begin en eind afknippen
			pts = [[maxf(pts[0][0], a), pts[0][1]], [minf(pts[-1][0], b), pts[-1][1]]]
		uit.append({"id": s["id"], "soort": s["soort"], "pts": pts.map(func(q): return [q[0] - bouw_van, q[1]])})
	R["sporen"] = uit
	for k in ["portalen", "seinen", "borden", "balises"]:
		R[k] = R[k].filter(func(o): return o["x"] >= a and o["x"] <= b)
		for o in R[k]:
			o["x"] -= bouw_van
	R["perrons"] = R["perrons"].filter(func(o): return o["x0"] >= a and o["x1"] <= b)
	for o in R["perrons"]:
		o["x0"] -= bouw_van
		o["x1"] -= bouw_van
	for g in R["spoorstukken"]:
		g["a"] -= bouw_van
		g["b"] -= bouw_van
	R["lengte"] = b - bouw_van


## HSL-dwarsligger: twee betonblokken met een stalen staaf ertussen, en de railbevestiging.
static func tweeblok() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		Landschap.blok(st, Vector3(0, 0, 0.78 * s), Vector3(0.29, 0.17, 0.84))
	var m := st.commit()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Landschap.blok(st, Vector3(0, 0.0, 0), Vector3(0.05, 0.05, 0.8))
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			Landschap.blok(st, Vector3(0, 0.1, 0.7175 * s + 0.1 * t), Vector3(0.12, 0.05, 0.09))
	st.commit(m)
	m.surface_set_material(0, _vast(Color(0.66, 0.64, 0.60), 0.95, 0.0))
	m.surface_set_material(1, _vast(Color(0.20, 0.13, 0.10), 0.8, 0.3))
	return m


static func _vast(k: Color, ruw: float, metaal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	m.metallic = metaal
	return m


## Vlak bordje dwars op het spoor, naar de trein toe (kijkend in de rijrichting): midden, maten, draai in het vlak (rad).
func plaat(naam: String, x: float, y: float, z: float, b: float, h: float, m: Material, draai := 0.0, dik := 0.02) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(dik, h, b)
	los(naam, mesh, Transform3D(Basis(Vector3.RIGHT, draai), p(x, y, z)), m)


## CAB of HTC: zwart vierkant met witte binnenrand; het systeem dat ophoudt is wit doorgestreept (ontwerp B, zoals op de site).
func systeembord(x: float, y: float, z: float, t: String, streep: bool) -> void:
	var zw := mat("bordzwart", Color(0.015, 0.015, 0.015), 0.6)
	var w := mat("bordwit", Color(0.95, 0.95, 0.95), 0.5, 0.0, 0.35)
	plaat("Bord %s" % t, x, y, z, 1.2, 1.2, zw)
	for s in [-1.0, 1.0]:
		plaat("rand", x - 0.012, y, z + 0.52 * s, 1.09, 0.05, w)
		plaat("rand", x - 0.012, y + 0.52 * s, z, 0.05, 1.09, w)
	var l := tekst(t, p(x - 0.026, y, z), 0.62)
	l.rotation.y = -PI / 2
	if streep:  # van linksonder naar rechtsboven
		plaat("streep zwart", x - 0.032, y, z, 1.10, 0.19, zw, PI / 4)
		plaat("streep", x - 0.044, y, z, 1.14, 0.12, w, PI / 4)


## Bovenleidingsbord: blauwe ruit met witte rand. Aankondiging = twee liggende strepen, neer = één liggende, op = één staande.
func spanningsbord(x: float, y: float, teken: String, t: String) -> void:
	var blauw := mat("bordblauw", Color(0.02, 0.10, 0.42), 0.5, 0.0, 0.25)
	var w := mat("bordwit", Color(0.95, 0.95, 0.95), 0.5, 0.0, 0.35)
	var mast_ := mat("mast", Color(0.44, 0.47, 0.51), 0.5, 0.6)
	los("Spanningsbord paal", BoxMesh.new(), blok_t(x + 0.1, y, 2.0, 0.0, 0.12, 4.0, 0.12), mast_)
	plaat("Spanningsbord %s" % teken, x, y, 3.7, 1.0, 1.0, w, PI / 4)
	plaat("ruit", x - 0.012, y, 3.7, 0.9, 0.9, blauw, PI / 4)
	if teken == "op":
		plaat("teken", x - 0.026, y, 3.7, 0.14, 0.66, w)
	elif teken == "neer":
		plaat("teken", x - 0.026, y, 3.7, 0.66, 0.14, w)
	else:
		plaat("teken", x - 0.026, y + 0.17, 3.82, 0.36, 0.13, w)
		plaat("teken", x - 0.026, y - 0.17, 3.58, 0.36, 0.13, w)
	if t != "":
		plaat("onderbord", x, y, 2.62, 1.0, 0.42, w)
		var l := tekst(t, p(x - 0.02, y, 2.62), 0.48, Color.BLACK)
		l.rotation.y = -PI / 2


## Ballastbed van 1 m lang en 1 hoog, met schuine kanten (halve breedte boven en onder).
static func ballastbed(boven := 1.75, onder := 2.7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := [Vector3(0, -0.5, -onder), Vector3(0, 0.5, -boven), Vector3(0, 0.5, boven), Vector3(0, -0.5, onder)]
	for i in 3:
		var n := Vector3(0, 1, [-0.32, 0.0, 0.32][i]).normalized()
		var a: Vector3 = q[i] - Vector3(0.5, 0, 0)
		var b: Vector3 = q[i + 1] - Vector3(0.5, 0, 0)
		for v in [a, a + Vector3.RIGHT, b, b, a + Vector3.RIGHT, b + Vector3.RIGHT]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


func bouw() -> void:
	var oud := get_node_or_null("Gebouwd")
	if oud:
		remove_child(oud)
		oud.free()
	var g := Node3D.new()
	g.name = "Gebouwd"
	add_child(g)  # bewust zonder owner: wordt niet in de scène opgeslagen, elke keer opnieuw gebouwd

	var txt := FileAccess.get_file_as_string(route_bestand)
	var j = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		push_error("HS: routebestand niet gelezen: %s" % route_bestand)
		return
	R = j
	knip()
	kopeinde()
	wereld = Wereld.new()
	var kubus := BoxMesh.new()
	var bol := SphereMesh.new()
	bol.radius = 0.5
	bol.height = 1.0

	# 1. sporen: twee rails (0,7175 m uit het midden), dwarsligger om de 0,6 m, ballastbed
	var rails := []
	var liggers := []
	var ballast := []
	var liggers_h := []
	var ballast_h := []
	var bed_h := []
	for s in R["sporen"]:
		for st in stukken(s["pts"], 4.0):
			var h := is_hsl(st[0])
			var c := cos(st[2])
			var sn := sin(st[2])
			for o in [-0.7175, 0.7175]:
				rails.append(blok_t(st[0] - sn * o, st[1] + c * o, 0.08, st[2], st[3] + 0.02, 0.16, 0.07))
			if h and s["soort"] == "doorgaand":
				# HSL: één breed ballastbed onder allebei de sporen
				if s["id"] == "doorgaand-heen":
					bed_h.append(blok_t(st[0], st[1] - 2.25, -0.28, st[2], st[3] + 0.05, 0.3, 1.0))
				continue
			(ballast_h if h else ballast).append(blok_t(st[0], st[1], -0.28, st[2], st[3] + 0.05, 0.3, 1.0))
		for st in stukken(s["pts"], 0.6):
			if is_hsl(st[0]):
				liggers_h.append(Transform3D(Basis(Vector3.UP, st[2]), p(st[0], st[1], -0.075)))
				continue
			liggers.append(blok_t(st[0], st[1], -0.06, st[2], 0.26, 0.16, 2.6))
	veel("Rails", kubus, rails, Landschap.shader("rail"))
	veel("Dwarsliggers", kubus, liggers, mat("ligger", Color(0.36, 0.34, 0.31)), false, 1400.0)
	veel("Ballast", ballastbed(), ballast, Landschap.shader("stenen", {"kleur": Color(0.60, 0.56, 0.51), "roest": 0.6}), false)
	var grijs := Landschap.shader("stenen", {"kleur": Color(0.60, 0.60, 0.61), "maat": 0.06})
	veel("Ballast", ballastbed(), ballast_h, grijs, false)
	veel("Ballastbed HSL", ballastbed(4.1, 5.15), bed_h, grijs, false)
	veel("Tweeblokdwarsliggers", tweeblok(), liggers_h, null, false, 1400.0)

	# 2. perrons (eilanden), witte rand en gele lijn, lantaarns en naamborden
	for pr in R["perrons"]:
		var lang: float = pr["x1"] - pr["x0"]
		var breed: float = pr["y1"] - pr["y0"]
		var cx: float = (pr["x0"] + pr["x1"]) * 0.5
		var cy: float = (pr["y0"] + pr["y1"]) * 0.5
		wereld.vloer(pr["x0"], pr["x1"], pr["y0"], pr["y1"], 0.65)
		los("Perron", kubus, blok_t(cx, cy, 0.1, 0.0, lang, 1.1, breed), Landschap.shader("perron"))
		for ye in [pr["y0"] + 0.2, pr["y1"] - 0.2]:
			los("Perronrand", kubus, blok_t(cx, ye, 0.66, 0.0, lang, 0.02, 0.4), mat("rand", Color(0.92, 0.92, 0.9)))
		for ye in [pr["y0"] + 0.75, pr["y1"] - 0.75]:
			los("Gele lijn", kubus, blok_t(cx, ye, 0.665, 0.0, lang, 0.02, 0.12), mat("geel", Color(1.0, 0.79, 0.09), 0.6))
	# gebouwen, kappen, lantaarns, meubels en borden: scripts/stations.gd (onderaan, bij het land)

	# 3. bovenleiding: portalen, steunen en draden (scripts/bovenleiding.gd): 3 kV vakwerk, 25 kV losse masten
	var mast := mat("mast", Color(0.44, 0.47, 0.51), 0.5, 0.6)
	var bl := Bovenleiding.new()
	bl.wereld = wereld
	bl.bouw($Gebouwd, R)

	# 4. seinen: mast, zwart paneel, drie lampen (groen boven, geel, rood); het beeld uit het bestand
	var zwart := mat("zwart", Color(0.04, 0.04, 0.05), 0.6)
	var lampkleur := {"g": Color(0.1, 1.0, 0.45), "y": Color(1.0, 0.8, 0.1), "r": Color(1.0, 0.12, 0.1)}
	for s in R["seinen"]:
		los("Sein %s mast" % s["naam"], kubus, blok_t(s["x"], s["y"], 2.8, 0.0, 0.2, 5.6, 0.2), mast)
		los("Sein %s paneel" % s["naam"], kubus, blok_t(s["x"], s["y"], 5.2, 0.0, 0.22, 1.75, 0.86), zwart)
		los("Sein %s bovenpaneel" % s["naam"], kubus, blok_t(s["x"], s["y"], 6.45, 0.0, 0.2, 0.58, 0.78), zwart)
		var i := 0
		for k in ["g", "y", "r"]:
			var aan: bool = s["beeld"] == k
			var m := mat("lamp_" + k, lampkleur[k], 0.3, 0.0, 4.0) if aan else mat("uit", Color(0.1, 0.1, 0.1), 0.4)
			los("Sein %s lamp %s" % [s["naam"], k], bol, blok_t(s["x"] - 0.14, s["y"], 5.75 - i * 0.55, 0.0, 0.32, 0.32, 0.32), m)
			i += 1
		if String(s.get("cijfer", "")) != "":
			# BD (blauw) = einde van het HTC-gebied
			var c := tekst(String(s["cijfer"]), p(s["x"] - 0.12, s["y"], 6.45), 0.6, Color(0.35, 0.6, 1.0) if s.get("bd", false) else Color(1.0, 0.8, 0.1))
			c.rotation.y = -PI / 2

	# 5. borden: stopbord en kilometerpaaltjes (dwars op het spoor, leesbaar vanuit de cabine)
	var wit := mat("wit", Color(0.95, 0.95, 0.95), 0.5)
	for b in R["borden"]:
		if b["soort"] == "stopbord":
			los("Stopbord", kubus, blok_t(b["x"], b["y"], 2.6, 0.0, 0.05, 0.8, 0.8), wit)
			los("Stopbord paal", kubus, blok_t(b["x"], b["y"], 1.1, 0.0, 0.1, 2.2, 0.1), mast)
			var st := tekst("STOP", p(b["x"] - 0.04, b["y"], 2.6), 0.5, Color.BLACK)
			st.rotation.y = -PI / 2
		elif b["soort"] == "km":
			los("Km %s" % b["tekst"], kubus, blok_t(b["x"], b["y"], 1.2, 0.0, 0.05, 0.7, 0.5), wit)
			var kt := tekst(String(b["tekst"]), p(b["x"] - 0.04, b["y"], 1.2), 0.6, Color.BLACK)
			kt.rotation.y = -PI / 2
		elif b["soort"] == "systeemgrens":
			los("Grens paal", kubus, blok_t(b["x"] + 0.1, b["y"], 2.3, 0.0, 0.14, 4.6, 0.14), mast)
			systeembord(b["x"], b["y"], 4.0, b["boven"], false)
			systeembord(b["x"], b["y"], 2.7, b["onder"], b.get("onderDoorgestreept", true))
		elif b["soort"] == "spanning":
			spanningsbord(b["x"], b["y"], b["teken"], b.get("tekst", ""))
	var geelm := mat("balise", Color(1.0, 0.79, 0.09), 0.6)
	for b in R["balises"]:
		los("Eurobalise %s" % b["groep"], kubus, blok_t(b["x"], b["y"], 0.1, 0.0, 0.5, 0.12, 0.36), geelm)

	# 6. land: bomen, gras, akkers, hekken en de stad (scripts/landschap.gd); vaste "toeval", elke keer gelijk
	var randen := []
	for po in R["portalen"]:
		randen.append([float(po["x"]), float(po["ylinks"]), float(po["yrechts"])])
	var land := Landschap.new()
	for sp in R["spoorstukken"]:
		if sp["hsl"]:
			land.hsl_van = minf(land.hsl_van, sp["a"])
			land.hsl_tot = maxf(land.hsl_tot, sp["b"])
	if is_hsl(1.0e9):
		land.hsl_tot = INF
	if is_hsl(-1.0e9):
		land.hsl_van = -INF
	land.s0 = -bouw_van
	land.wereld = wereld
	wereld.land = land
	var st_ := Stations.new()
	st_.wereld = wereld
	st_.drukte = drukte
	st_.bouw($Gebouwd, R, bouw_van)
	land.vrij = st_.vrij
	land.stad_grootte = clampf(float(R["van"]["n"]) / 16.0, 0.0, 1.0)
	land.bouw($Gebouwd, R["lengte"], randen)
