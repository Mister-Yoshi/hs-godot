@tool
extends RefCounted
## HS Godot: bovenleiding. Waar portalen, sporen en rijdraadhoogte staan komt uit het routebestand;
## hier krijgt het alleen vorm: masten, balk, hangsteunen met isolatoren, draagkabel met zeeg, hangers en rijdraad.
## Ontwerp A = vakwerk (klassiek 3 kV), B = slanke stalen balk met H-masten.

const Land := preload("res://scripts/landschap.gd")
const ONDER := 7.55          # onderkant van de balk
const MAX_OVERSPANNING := 46.0

var ouder: Node3D
var R := {}
var ontwerp := "A"
var H := 5.65                # hoogte rijdraad
var staal: StandardMaterial3D
var beton: StandardMaterial3D
var glas: StandardMaterial3D
var koper: StandardMaterial3D


func bouw(naar: Node3D, route: Dictionary, stijl: String) -> void:
	ouder = naar
	R = route
	ontwerp = stijl
	H = R.get("rijdraadHoogte", 5.65)
	staal = _mat(Color(0.33, 0.37, 0.36) if ontwerp == "A" else Color(0.55, 0.58, 0.60), 0.6, 0.55)
	beton = _mat(Color(0.55, 0.54, 0.51), 0.95, 0.0)
	glas = _mat(Color(0.30, 0.13, 0.08), 0.25, 0.0)
	koper = _mat(Color(0.22, 0.16, 0.12), 0.45, 0.7)

	var sporen := []
	for s in R["sporen"]:
		var a := PackedVector2Array()
		for q in s["pts"]:
			a.append(Vector2(q[0], q[1]))
		sporen.append(a)

	var vakmaat := 1.2 if ontwerp == "A" else 3.0
	var masten := []
	var voeten := []
	var balken := []
	var armen := []
	for po in R["portalen"]:
		var x: float = po["x"]
		var ys := []          # sporen onder dit portaal, dubbele weg
		for a in sporen:
			var y = spoor_y(a, x)
			if y != null:
				ys.append(y)
		ys.sort()
		var uniek := []
		for y in ys:
			if uniek.is_empty() or y - uniek[-1] > 1.2:
				uniek.append(y)
		var mast_y := steunen(float(po["yrechts"]), float(po["ylinks"]), uniek)
		for y in mast_y:
			masten.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, -y)))
			voeten.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, -y)))
		var a0: float = mast_y[0] - 0.35
		var a1: float = mast_y[-1] + 0.35
		var n := maxi(1, roundi((a1 - a0) / vakmaat))
		var stap := (a1 - a0) / n
		for i in n:
			var b := Basis.from_scale(Vector3(1, 1, stap / vakmaat))
			balken.append(Transform3D(b, Vector3(x, ONDER, -(a0 + (i + 0.5) * stap))))
		for i in uniek.size():
			# steun aan de kant met de meeste ruimte
			var links: float = (uniek[i + 1] - uniek[i]) if i + 1 < uniek.size() else 99.0
			var rechts: float = (uniek[i] - uniek[i - 1]) if i > 0 else 99.0
			var kant := 1.0 if links >= rechts else -1.0
			if maxf(links, rechts) < 3.4:
				continue
			armen.append(Transform3D(Basis(Vector3.UP, 0.0 if kant > 0.0 else PI), Vector3(x, 0, -uniek[i])))

	zet("Masten", mast_mesh(), masten, 0.0, 0.0)
	zet("Mastvoeten", voet_mesh(), voeten, 0.0, 500.0)
	zet("Portaalbalken", balk_mesh(vakmaat), balken, 0.0, 0.0)
	zet("Hangsteunen", arm_mesh(), armen, 0.0, 900.0)
	draden(sporen)


static func _mat(k: Color, ruw: float, metaal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	m.metallic = metaal
	return m


static func spoor_y(a: PackedVector2Array, x: float):
	if x < a[0].x or x > a[-1].x:
		return null
	for i in range(1, a.size()):
		if x <= a[i].x:
			return lerpf(a[i - 1].y, a[i].y, (x - a[i - 1].x) / maxf(0.001, a[i].x - a[i - 1].x))
	return a[-1].y


## Een brede overspanning krijgt tussenmasten: alleen waar tussen twee sporen genoeg ruimte is.
static func steunen(van: float, tot: float, ys: Array) -> Array:
	var uit := [van]
	var plekken := []
	for i in range(1, ys.size()):
		if ys[i] - ys[i - 1] >= 5.8:
			plekken.append((ys[i] + ys[i - 1]) * 0.5)
	while tot - uit[-1] > MAX_OVERSPANNING:
		var keus = null
		for q in plekken:
			if q > uit[-1] + 6.0 and q - uit[-1] <= MAX_OVERSPANNING and tot - q > 6.0:
				keus = q
		if keus == null:
			break
		uit.append(keus)
	uit.append(tot)
	return uit


## Staaf tussen twee punten (vierkant).
static func staaf(st: SurfaceTool, a: Vector3, b: Vector3, dik: float) -> void:
	var d := b - a
	var z := d.normalized()
	var u := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	Land.blok(st, (a + b) * 0.5, Vector3(dik, dik, d.length()), Basis(u, z.cross(u), z))


static func nieuw() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func mast_mesh() -> ArrayMesh:
	var st := nieuw()
	if ontwerp == "A":
		# vakwerkmast: vier hoekprofielen die naar boven iets smaller worden, met diagonalen
		var top := ONDER + 0.95
		var br := func(h: float) -> Vector2: return Vector2(lerpf(0.36, 0.24, h / top), lerpf(0.30, 0.24, h / top))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var o: Vector2 = br.call(0.0)
				var t: Vector2 = br.call(top)
				staaf(st, Vector3(o.x * sx, 0.1, o.y * sz), Vector3(t.x * sx, top, t.y * sz), 0.085)
		var n := 11
		for i in n:
			var h0 := 0.35 + (top - 0.45) * i / n
			var h1 := 0.35 + (top - 0.45) * (i + 1) / n
			var o: Vector2 = br.call(h0)
			var t: Vector2 = br.call(h1)
			var w := 1.0 if i % 2 == 0 else -1.0
			for s in [-1.0, 1.0]:
				staaf(st, Vector3(-o.x * w, h0, o.y * s), Vector3(t.x * w, h1, t.y * s), 0.045)
				staaf(st, Vector3(o.x * s, h0, -o.y * w), Vector3(t.x * s, h1, t.y * w), 0.045)
	else:
		# H-profiel
		Land.blok(st, Vector3(0, 4.05, 0), Vector3(0.24, 8.1, 0.02))
		for s in [-1.0, 1.0]:
			Land.blok(st, Vector3(0.13 * s, 4.05, 0), Vector3(0.022, 8.1, 0.28))
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.5, 0.04, 0.5))
	var m := st.commit()
	m.surface_set_material(0, staal)
	return m


func voet_mesh() -> ArrayMesh:
	var st := nieuw()
	Land.blok(st, Vector3(0, -0.15, 0), Vector3(1.0, 0.7, 0.9))
	var m := st.commit()
	m.surface_set_material(0, beton)
	return m


## Eén vak van de portaalbalk, langs z, onderkant op 0.
func balk_mesh(l: float) -> ArrayMesh:
	var st := nieuw()
	var e := l * 0.5
	if ontwerp == "A":
		var h := 0.85
		var b := 0.27
		for sx in [-1.0, 1.0]:
			staaf(st, Vector3(b * sx, 0.05, -e), Vector3(b * sx, 0.05, e), 0.09)
			staaf(st, Vector3(b * sx, h, -e), Vector3(b * sx, h, e), 0.09)
			staaf(st, Vector3(b * sx, 0.05, -e), Vector3(b * sx, h, 0), 0.05)
			staaf(st, Vector3(b * sx, h, 0), Vector3(b * sx, 0.05, e), 0.05)
		for y in [0.05, h]:
			staaf(st, Vector3(-b, y, -e), Vector3(b, y, 0), 0.04)
			staaf(st, Vector3(b, y, 0), Vector3(-b, y, e), 0.04)
	else:
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.018, 0.40, l))
		for y in [0.012, 0.428]:
			Land.blok(st, Vector3(0, y, 0), Vector3(0.24, 0.024, l))
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.2, 0.40, 0.015))
	var m := st.commit()
	m.surface_set_material(0, staal)
	return m


## Hangsteun voor één spoor: hangbuis vanaf de balk naast het spoor, uitligger, isolatoren en beide zijhouders.
## Lokaal: spoor in het midden, buis aan de linkerkant (−z).
func arm_mesh() -> ArrayMesh:
	var z := -1.75
	var kabel := H + 1.3
	var st := nieuw()
	staaf(st, Vector3(0, ONDER + 0.1, z), Vector3(0, H - 0.15, z), 0.10)
	staaf(st, Vector3(0, kabel - 0.02, z + 0.50), Vector3(0, kabel - 0.02, 0.18), 0.055)      # bovenbuis
	staaf(st, Vector3(0, H + 0.38, z + 0.50), Vector3(0, kabel - 0.05, -0.25), 0.05)       # schoor
	staaf(st, Vector3(0, H + 0.38, z + 0.50), Vector3(0, H + 0.38, 0.10), 0.04)            # zijhouderbuis
	staaf(st, Vector3(0, H + 0.36, 0.05), Vector3(0, H + 0.03, -0.72), 0.022)
	staaf(st, Vector3(0, H + 0.03, -0.72), Vector3(0, H + 0.03, 0.02), 0.022)
	var m := st.commit()
	st = nieuw()
	for y in [kabel - 0.02, H + 0.38]:   # isolatoren met schotels
		staaf(st, Vector3(0, y, z), Vector3(0, y, z + 0.52), 0.045)
		for i in 5:
			Land.buis(st, Vector3(0, y, z + 0.12 + i * 0.075), Vector3(0, y, z + 0.15 + i * 0.075), 0.085, 0.055, 8)
	st.commit(m)
	m.surface_set_material(0, staal)
	m.surface_set_material(1, glas)
	return m


## Rijdraad (3 kV: twee naast elkaar, zigzag), draagkabel met zeeg en verticale hangers tussen de portalen.
func draden(sporen: Array) -> void:
	var xs := []
	for po in R["portalen"]:
		xs.append(float(po["x"]))
	var lijst := []
	var hangers := []
	for a: PackedVector2Array in sporen:
		var stops := [a[0].x]
		for x in xs:
			if x > a[0].x + 1.0 and x < a[-1].x - 1.0:
				stops.append(x)
		stops.append(a[-1].x)
		for i in range(1, stops.size()):
			var x0: float = stops[i - 1]
			var x1: float = stops[i]
			var l := x1 - x0
			var zz := 0.2 if roundi((x0 + 262.0) / 60.0) % 2 == 0 else -0.2
			var y0: float = spoor_y(a, x0) + zz
			var y1: float = spoor_y(a, x1) - zz
			for d in ([-0.03, 0.03] if R["portalen"][0]["e"] == "3" else [0.0]):
				lijst.append(draad(Vector3(x0, H, -y0 + d), Vector3(x1, H, -y1 + d), 0.016))
			var zeeg := 0.95 * pow(l / 60.0, 2.0)
			var n := maxi(1, ceili(l / 7.5))
			var vorig := Vector3(x0, H + 1.3, -y0)
			for k in range(1, n + 1):
				var t := float(k) / n
				var q := Vector3(lerpf(x0, x1, t), H + 1.3 - zeeg * 4.0 * t * (1.0 - t), -lerpf(y0, y1, t))
				lijst.append(draad(vorig, q, 0.018))
				if k < n:
					hangers.append(draad(Vector3(q.x, H, q.z), q, 0.009))
				vorig = q
	var st := nieuw()
	Land.blok(st, Vector3.ZERO, Vector3.ONE)
	var m := st.commit()
	m.surface_set_material(0, koper)
	zet("Draden", m, lijst, 0.0, 0.0, false)
	zet("Hangers", m, hangers, 0.0, 220.0, false)


static func draad(a: Vector3, b: Vector3, dik: float) -> Transform3D:
	var d := b - a
	var z := d.normalized()
	var u := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	return Transform3D(Basis(u * dik, z.cross(u) * dik, d), (a + b) * 0.5)


## Per 240 m één MultiMesh, zodat wat achter je ligt niet meegetekend wordt.
func zet(naam: String, mesh: Mesh, ts: Array, van: float, tot: float, schaduw := true) -> void:
	var per := {}
	for t: Transform3D in ts:
		var k := floori(t.origin.x / 240.0)
		if not per.has(k):
			per[k] = []
		per[k].append(t)
	for k in per:
		var m := Vector3((k + 0.5) * 240.0, 0, 0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = per[k].size()
		for i in per[k].size():
			mm.set_instance_transform(i, Transform3D(per[k][i].basis, per[k][i].origin - m))
		var mi := MultiMeshInstance3D.new()
		mi.name = naam
		mi.multimesh = mm
		mi.position = m
		mi.visibility_range_begin = van
		mi.visibility_range_end = tot + 120.0 if tot > 0.0 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		ouder.add_child(mi)
