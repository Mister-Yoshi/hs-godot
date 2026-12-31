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

var R: Dictionary = {}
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


func veel(naam: String, mesh: Mesh, ts: Array, m: Material, schaduw := true) -> void:
	if ts.is_empty():
		return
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
	var kubus := BoxMesh.new()
	var bol := SphereMesh.new()
	bol.radius = 0.5
	bol.height = 1.0

	# 1. sporen: twee rails (0,7175 m uit het midden), dwarsligger om de 0,6 m, ballastbed
	var rails := []
	var liggers := []
	var ballast := []
	for s in R["sporen"]:
		for st in stukken(s["pts"], 4.0):
			var c := cos(st[2])
			var sn := sin(st[2])
			for o in [-0.7175, 0.7175]:
				rails.append(blok_t(st[0] - sn * o, st[1] + c * o, 0.08, st[2], st[3] + 0.02, 0.16, 0.07))
			ballast.append(blok_t(st[0], st[1], -0.28, st[2], st[3] + 0.05, 0.3, 4.4))
		for st in stukken(s["pts"], 0.6):
			liggers.append(blok_t(st[0], st[1], -0.06, st[2], 0.26, 0.16, 2.6))
	veel("Rails", kubus, rails, mat("rail", Color(0.62, 0.63, 0.66), 0.3, 0.9))
	veel("Dwarsliggers", kubus, liggers, mat("ligger", Color(0.36, 0.34, 0.31)), false)
	veel("Ballast", kubus, ballast, mat("ballast", Color(0.43, 0.41, 0.38), 1.0), false)

	# 2. perrons (eilanden), witte rand en gele lijn, lantaarns en naamborden
	var palen := []
	var koppen := []
	for pr in R["perrons"]:
		var lang: float = pr["x1"] - pr["x0"]
		var breed: float = pr["y1"] - pr["y0"]
		var cx: float = (pr["x0"] + pr["x1"]) * 0.5
		var cy: float = (pr["y0"] + pr["y1"]) * 0.5
		los("Perron", kubus, blok_t(cx, cy, 0.1, 0.0, lang, 1.1, breed), mat("perron", Color(0.58, 0.57, 0.55), 0.95))
		for ye in [pr["y0"] + 0.2, pr["y1"] - 0.2]:
			los("Perronrand", kubus, blok_t(cx, ye, 0.66, 0.0, lang, 0.02, 0.4), mat("rand", Color(0.92, 0.92, 0.9)))
		for ye in [pr["y0"] + 0.75, pr["y1"] - 0.75]:
			los("Gele lijn", kubus, blok_t(cx, ye, 0.665, 0.0, lang, 0.02, 0.12), mat("geel", Color(1.0, 0.79, 0.09), 0.6))
		var x: float = pr["x0"] + 15.0
		var nr := 0
		while x < pr["x1"] - 10.0:
			palen.append(blok_t(x, cy, 2.85, 0.0, 0.14, 4.4, 0.14))
			koppen.append(blok_t(x, cy, 5.1, 0.0, 1.1, 0.16, 0.4))
			if nr % 3 == 1:
				los("Naambord", kubus, blok_t(x, cy, 3.7, 0.0, 4.6, 0.9, 0.1), mat("bord", Color(0.05, 0.16, 0.42), 0.5))
				for dz in [-0.06, 0.06]:  # voor- en achterkant van het bord, elk met de tekst naar buiten
					var naam := tekst(String(pr["station"]), p(x, cy, 3.7), 1.0)
					naam.position.z += dz
					if dz < 0.0:
						naam.rotation.y = PI
			x += 20.0
			nr += 1
	veel("Lantaarnpalen", kubus, palen, mat("paal", Color(0.24, 0.28, 0.35), 0.5, 0.6))
	veel("Lantaarns", kubus, koppen, mat("lamp", Color(1.0, 0.9, 0.7), 0.4, 0.0, 0.6))

	# 3. bovenleiding: portalen (twee masten en een balk) en rijdraden boven elk spoor
	var masten := []
	var balken := []
	var draden := []
	for po in R["portalen"]:
		masten.append(blok_t(po["x"], po["ylinks"], 4.1, 0.0, 0.4, 8.3, 0.4))
		masten.append(blok_t(po["x"], po["yrechts"], 4.1, 0.0, 0.4, 8.3, 0.4))
		var zwaar: bool = po["e"] == "3"
		balken.append(blok_t(po["x"], (po["ylinks"] + po["yrechts"]) * 0.5, 8.0, 0.0, 0.45 if zwaar else 0.35, 0.7 if zwaar else 0.5, po["ylinks"] - po["yrechts"]))
	var H: float = R.get("rijdraadHoogte", 5.65)
	for s in R["sporen"]:
		for st in stukken(s["pts"], 20.0):
			for dz in [0.0, 1.25]:
				draden.append(blok_t(st[0], st[1], H + dz, st[2], st[3], 0.03, 0.03))
	var mast := mat("mast", Color(0.44, 0.47, 0.51), 0.5, 0.6)
	veel("Masten", kubus, masten, mast)
	veel("Portaalbalken", kubus, balken, mast)
	veel("Rijdraden", kubus, draden, mat("draad", Color(0.25, 0.2, 0.16), 0.4, 0.8), false)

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
			var c := tekst(String(s["cijfer"]), p(s["x"] - 0.12, s["y"], 6.45), 0.6, Color(1.0, 0.8, 0.1))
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

	# 6. land: grond, bomen langs de baan, de stad Rutledge en heuvels in de verte (vaste "toeval", elke keer gelijk)
	var L: float = R["lengte"]
	los("Grond", kubus, blok_t(L * 0.5, 0.0, -0.45, 0.0, L + 6000.0, 0.2, 6000.0), mat("gras", Color(0.27, 0.34, 0.2), 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 151
	var stammen := []
	var kronen := []
	var bx := 500.0
	while bx < L - 500.0:
		for kant in [-1.0, 1.0]:
			var y: float = kant * rng.randf_range(35.0, 140.0)
			var hoogte := rng.randf_range(7.0, 15.0)
			stammen.append(blok_t(bx + rng.randf_range(-8, 8), y, hoogte * 0.2, 0.0, 0.4, hoogte * 0.4, 0.4))
			kronen.append(Transform3D(Basis.from_scale(Vector3(hoogte * 0.45, hoogte * 0.6, hoogte * 0.45)), p(bx, y, hoogte * 0.65)))
		bx += rng.randf_range(12.0, 30.0)
	veel("Stammen", kubus, stammen, mat("stam", Color(0.3, 0.22, 0.15)))
	veel("Kronen", bol, kronen, mat("blad", Color(0.2, 0.32, 0.16), 0.95))
	var gebouwen := []
	for i in 60:
		var h := rng.randf_range(12.0, 70.0)
		var y := rng.randf_range(110.0, 420.0) * (1.0 if i % 2 == 0 else -1.0)
		gebouwen.append(blok_t(rng.randf_range(-900.0, 300.0), y, h * 0.5, rng.randf_range(-0.2, 0.2), rng.randf_range(18.0, 36.0), h, rng.randf_range(18.0, 30.0)))
	veel("Stad", kubus, gebouwen, mat("stad", Color(0.55, 0.57, 0.62), 0.9))
	var heuvels := []
	for i in 14:
		var r := rng.randf_range(300.0, 700.0)
		heuvels.append(Transform3D(Basis.from_scale(Vector3(r * 2.0, rng.randf_range(80.0, 180.0), r * 2.0)), p(-1500.0 + i * 1300.0, (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(900.0, 1500.0), -20.0)))
	veel("Heuvels", bol, heuvels, mat("heuvel", Color(0.3, 0.37, 0.27), 1.0), false)
