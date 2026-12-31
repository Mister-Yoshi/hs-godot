@tool
extends "res://scripts/stations.gd"
## HS Godot: Technicentre Rutledge, naast de baan achter de wisselstraat van Rutledge Centraal. De sporen liggen in gewest.gd (TC_Y);
## hier staan de werkplaats, de wasstraat en het kantoor. Maten in de vaste ligging van het station, x van de stad af.

const G := preload("res://scripts/gewest.gd")
const Mens := preload("res://scripts/mens.gd")
const H0 := 1560.0             # werkplaats van … tot
const H1 := 1802.0
const HOOG := 9.5
const YL := -35.4              # muur aan de kant van de hoofdbaan
const YR := -65.2
const WAS0 := 1474.0
const WAS1 := 1538.0


func technicentre(s: Dictionary) -> void:
	vrij.append([1080.0, 1880.0, -96.0, -8.0])
	_hal(s)
	_was()
	_kantoor()
	_buiten()
	_mensen()


func plaat_() -> Material: return mat("tc_plaat", Color(0.71, 0.74, 0.77), 0.55, 0.35)
func beton() -> Material: return mat("tc_beton", Color(0.50, 0.50, 0.49), 0.9)
func geel() -> Material: return mat("tc_geel", Color(1.0, 0.74, 0.04), 0.5)
func rood_() -> Material: return mat("tc_rood", Color(0.78, 0.10, 0.07), 0.5)
func blauw_() -> Material: return mat("tc_blauw", Color(0.10, 0.22, 0.62), 0.5)


func _hal(s: Dictionary) -> void:
	var W: Array = G.TC_Y.slice(3)
	var mu := nieuw()
	muur(mu, H0, H1, YL, YL + 0.35, -0.4, 5.4)
	muur(mu, H0, H1, YR - 0.35, YR, -0.4, 5.4)
	doos(mu, H0, H1, YL, YL + 0.35, 7.3, HOOG)
	doos(mu, H0, H1, YR - 0.35, YR, 7.3, HOOG)
	var pijlers := [YL + 0.2]
	for i in W.size() - 1:
		pijlers.append((W[i] + W[i + 1]) * 0.5)
	pijlers.append(YR - 0.2)
	for x in [H0, H1]:                                  # kopgevels met een poort per spoor
		doos(mu, x - 0.2, x + 0.2, YR, YL, 7.6, HOOG + 0.9)
		for y in pijlers:
			muur(mu, x - 0.25, x + 0.25, y - 0.45, y + 0.45, -0.4, 7.7)
	zet("Werkplaats", mu, plaat_())
	var gl := nieuw()
	doos(gl, H0, H1, YL + 0.12, YL + 0.22, 5.4, 7.3)
	doos(gl, H0, H1, YR - 0.22, YR - 0.12, 5.4, 7.3)
	zet("Lichtstrook", gl, glas(), Vector3.ZERO, false)
	# zaagtanddak: schuin zink, glas naar het noorden
	var dak := nieuw()
	var dg := nieuw()
	var n := 11
	for i in n:
		var a := lerpf(H0, H1, float(i) / n)
		var b := lerpf(H0, H1, float(i + 1) / n)
		vlak(dak, p(a, YL + 0.6, HOOG + 3.0), p(b, YL + 0.6, HOOG), p(b, YR - 0.6, HOOG), p(a, YR - 0.6, HOOG + 3.0))
		vlak(dg, p(a, YL, HOOG), p(a, YL, HOOG + 2.9), p(a, YR, HOOG + 2.9), p(a, YR, HOOG))
		for y in [YL + 0.4, YR - 0.4]:
			for v in [[p(a, y, HOOG), p(a, y, HOOG + 3.0), p(b, y, HOOG)]]:
				vlak(dak, v[0], v[1], v[2], v[2])
	zet("Zaagtanddak", dak, mat("zink", Color(0.46, 0.50, 0.54), 0.5, 0.5))
	zet("Dakglas", dg, glas(), Vector3.ZERO, false)
	# streep in de HS-kleuren en de naam
	for k in 3:
		var st := nieuw()
		doos(st, H0, H1, YL + 0.35, YL + 0.40, 4.72 - k * 0.24, 4.94 - k * 0.24)
		zet("Streep", st, [rood_(), blauw_(), mat("tc_grijs", Color(0.62, 0.64, 0.66), 0.5)][k], Vector3.ZERO, false)
	var naam := {"id": "tc", "naam": s["naam"], "naamFr": s["naam"], "gewest": "", "geen_s": true}
	gevelletters(naam, p(1660.0, YL + 0.75, 8.45), 1.7, 180.0)
	gevelletters(naam, p(H0 - 0.6, (YL + YR) * 0.5, 9.1), 1.0, -90.0)
	# vloer, werkkuilen met licht, gele lijnen
	var vl := nieuw()
	vloer(vl, H0, H1, YR, YL, 0.10)
	zet("Werkvloer", vl, mat("tc_vloer", Color(0.40, 0.43, 0.45), 0.35))
	var kuil := nieuw()
	var tl := nieuw()
	var lijn := nieuw()
	for y in W:
		doos(kuil, H0 + 14.0, H1 - 8.0, y - 0.62, y + 0.62, 0.09, 0.108)
		for d in [-0.56, 0.56]:
			doos(tl, H0 + 14.0, H1 - 8.0, y + d - 0.02, y + d + 0.02, 0.105, 0.112)
		for d in [-1.95, 1.95]:
			doos(lijn, H0 + 1.0, H1 - 1.0, y + d - 0.05, y + d + 0.05, 0.10, 0.106)
	zet("Werkkuilen", kuil, mat("tc_kuil", Color(0.03, 0.035, 0.04), 0.95), Vector3.ZERO, false)
	zet("Kuillicht", tl, mat("tc_kuillicht", Color(0.95, 0.97, 1.0), 0.4, 0.0, 1.4), Vector3.ZERO, false)
	zet("Lijnen", lijn, geel(), Vector3.ZERO, false)
	# poortnummers, lampen
	for i in W.size():
		for q in [[H0 - 0.24, -90.0], [H1 + 0.24, 90.0]]:
			_getal(str(i + 4), p(q[0], W[i], 7.05), q[1])
	var la := nieuw()
	for y in pijlers.slice(1, -1) + [YL - 1.6, YR + 1.6]:
		var x := H0 + 10.0
		while x < H1 - 6.0:
			doos(la, x, x + 5.0, y - 0.11, y + 0.11, HOOG - 0.45, HOOG - 0.35)
			x += 13.0
	zet("Hallampen", la, mat("tc_lamp", Color(0.96, 0.98, 1.0), 0.4, 0.0, 2.4), Vector3.ZERO, false)
	for i in 6:
		for y in [-42.5, -57.0]:
			var l := OmniLight3D.new()
			l.position = p(H0 + 20.0 + i * 40.0, y, 8.2)
			l.light_color = Color(0.95, 0.98, 1.0)
			l.light_energy = 4.0
			l.light_specular = 0.2
			l.omni_range = 30.0
			l.omni_attenuation = 1.1
			l.distance_fade_enabled = true
			l.distance_fade_begin = 420.0
			ouder.add_child(l)
	# hefbokken bij spoor 7, werkbanken en kasten langs de muur, bordessen tussen spoor 5 en 6
	var hb := nieuw()
	for i in 8:
		for d in [-2.35, 2.35]:
			var x := H0 + 40.0 + i * 20.0
			doos(hb, x - 0.35, x + 0.35, -60.0 + d - 0.3, -60.0 + d + 0.3, 0.1, 2.7)
			doos(hb, x - 0.75, x + 0.75, -60.0 + d - 0.42, -60.0 + d + 0.42, 0.1, 0.3)
			wereld.blok(x - 0.7, x + 0.7, -60.0 + d - 0.4, -60.0 + d + 0.4, 0.0, 2.7)
	zet("Hefbokken", hb, geel())
	var ka := nieuw()
	var wb := nieuw()
	for i in 14:
		var x := H0 + 9.0 + i * 16.5
		doos(ka, x, x + 2.2, YR + 0.05, YR + 0.65, 0.1, 2.0)
		doos(wb, x + 3.2, x + 7.0, YR + 0.05, YR + 0.85, 0.88, 0.96)
		doos(wb, x + 3.3, x + 3.45, YR + 0.1, YR + 0.8, 0.1, 0.9)
		doos(wb, x + 6.75, x + 6.9, YR + 0.1, YR + 0.8, 0.1, 0.9)
		wereld.blok(x, x + 7.0, YR, YR + 0.85, 0.0, 2.0)
	zet("Kasten", ka, rood_())
	zet("Werkbanken", wb, mat("tc_hout", Color(0.42, 0.33, 0.24), 0.8))


func _getal(t: String, plek: Vector3, kijk: float) -> void:
	var st := nieuw()
	var as_ := Basis(Vector3.UP, deg_to_rad(kijk))
	Land.blok(st, plek, Vector3(1.0, 1.0, 0.05), as_)
	zet("Nummerbord", st, geel(), Vector3.ZERO, false)
	var l := Label3D.new()
	l.text = t
	l.font = load("res://fonts/Outfit-Bold.ttf")
	l.font_size = 96
	l.pixel_size = 0.0085
	l.outline_size = 0
	l.modulate = Color(0.04, 0.07, 0.15)
	l.double_sided = false
	l.transform = Transform3D(as_, plek + as_ * Vector3(0, 0, 0.035))
	l.visibility_range_end = 260.0
	ouder.add_child(l)


## Wasstraat op spoor 3: open tunnel met borstels die gaan draaien als er een trein in staat (vloot.gd).
func _was() -> void:
	var y: float = G.TC_Y[2]
	var mu := nieuw()
	var gl := nieuw()
	for k in [-1.0, 1.0]:
		muur(mu, WAS0, WAS1, y + k * 3.05 - 0.12, y + k * 3.05 + 0.12, -0.4, 1.1)
		doos(gl, WAS0, WAS1, y + k * 3.05 - 0.03, y + k * 3.05 + 0.03, 1.1, 4.7)
		wereld.blok(WAS0, WAS1, y + k * 3.05 - 0.1, y + k * 3.05 + 0.1, 1.0, 4.7)
		var x := WAS0
		while x <= WAS1 + 0.1:
			doos(mu, x - 0.09, x + 0.09, y + k * 3.05 - 0.12, y + k * 3.05 + 0.12, 1.1, 5.0)
			x += 8.0
		doos(mu, WAS0, WAS1, y + k * 3.05 - 0.12, y + k * 3.05 + 0.12, 4.7, 5.0)
	zet("Wasstraat", mu, blauw_())
	zet("Wasstraat glas", gl, glas(), Vector3.ZERO, false)
	var v := nieuw()
	doos(v, WAS0, WAS1, y - 2.9, y + 2.9, -0.4, 0.02)
	zet("Wasvloer", v, mat("tc_nat", Color(0.22, 0.25, 0.28), 0.12))
	var b := CylinderMesh.new()
	b.top_radius = 0.42
	b.bottom_radius = 0.42
	b.height = 3.6
	b.radial_segments = 14
	for i in 6:
		for k in [-1.0, 1.0]:
			var n := Node3D.new()
			n.name = "Borstel"
			n.position = p(WAS0 + 9.0 + i * 9.0, y + k * 2.05, 2.35)
			n.set_meta("kant", k)
			n.add_to_group("borstel")
			ouder.add_child(n)
			var mi := MeshInstance3D.new()
			mi.mesh = b
			mi.material_override = rood_() if i % 2 == 0 else mat("tc_borstel", Color(0.16, 0.32, 0.80), 0.95)
			n.add_child(mi)
			for d in 4:                       # haren: vier latjes, dan zie je hem draaien
				var h := MeshInstance3D.new()
				var bx := BoxMesh.new()
				bx.size = Vector3(1.02, 3.5, 0.05)
				h.mesh = bx
				h.rotation.y = PI * d / 4.0
				h.material_override = wit() if d % 2 else mi.material_override
				n.add_child(h)
	_getal("3", p(WAS0 - 0.2, y + 3.05, 4.1), -90.0)


func _kantoor() -> void:
	var x0 := 1600.0
	var x1 := 1668.0
	var y0 := -82.0
	var y1 := YR - 0.4
	var st := nieuw()
	muur(st, x0, x1, y0, y1, -0.4, 10.4)
	zet("Kantoor", st, mat("tc_steen", Color(0.47, 0.27, 0.20), 0.92))
	st = nieuw()
	doos(st, x0 - 0.3, x1 + 0.3, y0 - 0.3, y1, 10.4, 10.8)
	zet("Kantoordak", st, plint())
	var uit_ := nieuw()
	var aan := nieuw()
	for v in 3:
		for i in 16:
			var x := x0 + 2.2 + i * 4.15
			doos(aan if (i * 7 + v * 5) % 3 else uit_, x, x + 2.5, y0 - 0.06, y0 + 0.02, 1.0 + v * 3.3, 2.9 + v * 3.3)
	for i in 3:
		for v in 3:
			for x in [x0 - 0.06, x1 - 0.02]:
				doos(aan if (i + v) % 2 else uit_, x, x + 0.08, y0 + 2.0 + i * 5.0, y0 + 4.6 + i * 5.0, 1.0 + v * 3.3, 2.9 + v * 3.3)
	zet("Ramen", uit_, raam(), Vector3.ZERO, false)
	zet("Ramen verlicht", aan, raam_aan(), Vector3.ZERO, false)


## Stootjukken, lichtmasten en loopstroken tussen de sporen.
func _buiten() -> void:
	var bl := []
	for y in G.TC_Y:
		bl.append(p(G.TC_EIND - 2.0, y, 0.0))
		wereld.blok(G.TC_EIND - 2.8, G.TC_EIND - 1.2, y - 1.3, y + 1.3, -0.5, 1.5)
	var st := nieuw()
	Land.blok(st, Vector3(0.4, 0.45, 0), Vector3(0.9, 0.9, 2.3))
	for dz in [-0.8, 0.8]:
		Bov.staaf(st, Vector3(0.5, 0.1, dz), Vector3(-0.45, 1.05, dz), 0.14)
	rij("Stootjukken", st, plint(), bl, 500.0)
	st = nieuw()
	Land.blok(st, Vector3(-0.5, 1.05, 0), Vector3(0.14, 0.34, 2.5))
	rij("Stootbalken", st, mat("rood", Color(0.80, 0.09, 0.06), 0.5), bl, 500.0)
	var pad := nieuw()
	for y in [-14.6, -20.75, -27.0, -35.0]:
		var x1 := 1838.0
		if y == -35.0:
			vloer(pad, 1440.0, H0 - 0.3, y - 0.9, y + 0.9, 0.05)
			continue
		vloer(pad, 1440.0, x1, y - 0.75, y + 0.75, 0.05)
	zet("Loopstroken", pad, beton())
	var ma := nieuw()
	var ko := nieuw()
	var x := 1450.0
	while x < 1850.0:
		if x > 1545.0 or x < 1465.0:
			doos(ma, x - 0.09, x + 0.09, -14.7, -14.52, 0.0, 9.0)
			doos(ko, x - 0.9, x + 0.9, -15.0, -14.2, 8.95, 9.1)
			wereld.paal(x, -14.6, 0.12)
			var l := OmniLight3D.new()
			l.position = p(x, -16.5, 8.2)
			l.light_color = Color(1.0, 0.92, 0.80)
			l.light_energy = 1.8
			l.light_specular = 0.2
			l.omni_range = 26.0
			l.distance_fade_enabled = true
			l.distance_fade_begin = 300.0
			ouder.add_child(l)
		x += 42.0
	zet("Lichtmasten", ma, staal())
	zet("Lichtkoppen", ko, lamp(), Vector3.ZERO, false)


## Een paar mensen aan het werk, in hesje en met helm.
func _mensen() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/mens.gdshader")
	m.set_shader_parameter("pak", 3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = Mens.model({"haar": "helm", "lang": false, "extra": ""})
	var wie := [[1590.0, -42.4, 40.0], [1592.0, -43.2, 210.0], [1634.0, -49.6, 90.0], [1671.0, -56.3, 0.0], [1702.0, -63.0, 180.0], [1733.0, -42.6, 70.0], [1457.0, -35.0, 120.0], [1770.0, -56.6, 250.0]]
	mm.instance_count = wie.size()
	for i in wie.size():
		var q: Array = wie[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, deg_to_rad(q[2])), p(q[0], q[1], 0.10 if q[0] > H0 else 0.05)))
		mm.set_instance_color(i, Color((i * 3) % 8, i % 5, 0, 1) / 32.0)
		mm.set_instance_custom_data(i, Color(i * 1.7, 0, 0, [0, 0, 3, 1][i % 4]))
		wereld.paal(q[0], q[1], 0.25, 0.0, 1.8)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Monteurs"
	mi.multimesh = mm
	mi.material_override = m
	mi.visibility_range_end = 300.0
	ouder.add_child(mi)
