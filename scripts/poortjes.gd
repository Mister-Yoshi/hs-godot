@tool
extends Node3D
## HS Godot: toegangspoortjes in een stationshal (ontwerp B: schuine donkerblauwe zuilen met HS-streep, hoge glazen deurtjes).
## `scan()` beslist of een poortje opengaat; scripts/lopen.gd roept dat aan als je je kaart voorhoudt.
## Maten zoals in het routebestand: x langs de route, y naar links, z omhoog. De hal ligt aan de kant −x, de perrons aan +x.

const Land := preload("res://scripts/landschap.gd")
const BANEN := 12
const SCHUIN := -0.3          # de zuil helt naar de hal
const HOOG := 1.8
const OPEN_SEC := 5.0

var dx := 0.0                     # plek van x = 0 langs de route (lange ritten)
var x := 0.0
var vloer := 0.65
var banen: Array = []         # {y, br, kant: 0 beide | 1 alleen in | -1 alleen uit, deuren, blok, led, open, tijd, richting}
var wereld
var _goed: Material
var _fout: Material
var _geluid := {}


static func p(a: float, b: float, c: float) -> Vector3:
	return Vector3(a, c, -b)


## Tussen y0 en y1 (de doorgang) op x; m = midden. S = stations.gd, voor het tekenen.
func bouw(S, x_: float, y0: float, y1: float, m: float, z: float) -> void:
	x = x_
	vloer = z
	wereld = S.wereld
	name = "Poortjes"
	_goed = plaatje("poort-goed", 1.3)
	_fout = plaatje("poort-fout", 1.6)
	var navy: Material = S.mat("poort", Color(0.012, 0.05, 0.17), 0.35, 0.3)
	var glas: Material = S.mat("poortglas", Color(0.62, 0.82, 0.95, 0.20), 0.05, 0.1)
	var rand: Material = S.mat("poortrand", Color(0.35, 0.55, 1.0), 0.4, 0.0, 1.0)
	var zwart: Material = S.mat("poortzwart", Color(0.02, 0.025, 0.04), 0.4)
	var lezer := plaatje("poort-lezer", 0.55)
	var zuil := nieuw()
	var streep := [nieuw(), nieuw(), nieuw()]
	var kast := nieuw()
	var totaal := 1.5 + (BANEN - 1) * 1.2
	var y := m + totaal * 0.5
	for i in BANEN + 1:
		scheef(zuil, p(x, y, z + 0.52), Vector3(1.25, 1.04, 0.22))
		wereld.blok(x - 0.75, x + 0.62, y - 0.10, y + 0.10, z - 0.6, z + 1.1)
		for k in 3:   # streep bovenop
			Land.blok(streep[k], p(x - 0.156 + (k - 1) * 0.417, y, z + 1.05), Vector3(0.417, 0.03, 0.225))
		if i < BANEN:   # lezer aan de perronkant, rechts voor wie eruit loopt
			lezer_(kast, lezer, y, -1.0)
		if i > 0:
			lezer_(kast, lezer, y, 1.0)
		if i == BANEN:
			break
		var br := 1.5 if i == 0 else 1.2
		var b := {"y": y - br * 0.5, "br": br, "kant": {2: 1, 9: 1, 5: -1}.get(i, 0), "open": 0.0, "tijd": 0.0, "richting": 1.0, "fout": 0.0}
		b["blok"] = wereld.blok(x - 0.05, x + 0.05, y - br, y, z - 0.6, z + HOOG)
		b["deuren"] = []
		for s in [1.0, -1.0]:   # scharnier tegen de zuil, deurtje naar het midden
			var h := Node3D.new()
			h.position = p(x, b["y"] + s * (br * 0.5 - 0.12), z)
			add_child(h)
			var l := br * 0.5 - 0.15
			var st := nieuw()
			Land.blok(st, Vector3(0, 0.98, s * l * 0.5), Vector3(0.025, 1.6, l))
			blad(h, st, glas)
			st = nieuw()
			Land.blok(st, Vector3(0, 0.98, s * l), Vector3(0.03, 1.6, 0.014))
			Land.blok(st, Vector3(0, 1.785, s * l * 0.5), Vector3(0.03, 0.014, l))
			blad(h, st, rand)
			b["deuren"].append(h)
		b["led"] = {1: led(y - br, 1.0), -1: led(y, -1.0)}
		banen.append(b)
		y -= br
	# glazen hekken tot de muren
	var ruit := nieuw()
	for w in [[m + totaal * 0.5 + 0.11, y1], [y0, m - totaal * 0.5 - 0.11]]:
		if w[1] - w[0] < 0.2:
			continue
		var n := maxi(1, roundi((w[1] - w[0]) / 1.7))
		var stap: float = (w[1] - w[0]) / n
		wereld.blok(x - 0.05, x + 0.05, w[0], w[1], z - 0.6, z + HOOG)
		for i in n:
			var c: float = w[0] + (i + 0.5) * stap
			Land.blok(ruit, p(x, c, z + 0.93), Vector3(0.025, HOOG - 0.12, stap - 0.07))
			Land.blok(zuil, p(x, c, z + HOOG), Vector3(0.05, 0.05, stap))
			Land.blok(zuil, p(x, w[0] + i * stap, z + HOOG * 0.5), Vector3(0.06, HOOG, 0.06))
	blad(self, zuil, navy)
	blad(self, kast, zwart)
	blad(self, ruit, glas)
	for k in 3:
		blad(self, streep[k], S.mat("streep%d" % k, [Color("ff4136"), Color("4d7cff"), Color("a5a8ab")][k], 0.45, 0.0, 0.25))
	for i in 3:
		var l := OmniLight3D.new()
		l.position = p(x - 1.4, m + (i - 1) * 6.0, z + 4.3)
		l.light_color = Color(1.0, 0.96, 0.9)
		l.light_energy = 2.4
		l.light_specular = 0.3
		l.omni_range = 10.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 90.0
		add_child(l)
	if not Engine.is_editor_hint():
		for n in ["poort_goed", "poort_fout", "poort_deur"]:
			var a := AudioStreamPlayer3D.new()
			a.stream = load("res://geluid/%s.wav" % n)
			a.unit_size = 4.0
			a.max_distance = 40.0
			a.volume_db = -8.0
			add_child(a)
			_geluid[n] = a


static func nieuw() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func scheef(st: SurfaceTool, c: Vector3, maat: Vector3) -> void:
	Land.blok(st, c, maat, Basis(Vector3(1, 0, 0), Vector3(SCHUIN, 1, 0), Vector3(0, 0, 1)))


func blad(ouder: Node3D, st: SurfaceTool, m: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.visibility_range_end = 260.0
	ouder.add_child(mi)


static func plaatje(naam: String, gloed: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://borden/%s.png" % naam)
	m.roughness = 0.5
	m.emission_enabled = true
	m.emission_texture = m.albedo_texture
	m.emission_energy_multiplier = gloed
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func vlakje(m: Material, maat: float, t: Transform3D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(maat, maat)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.transform = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	add_child(mi)
	return mi


## kant +1 = voor wie uit de hal komt, −1 = voor wie van het perron komt.
func lezer_(kast: SurfaceTool, m: Material, y: float, kant: float) -> void:
	var c := p(x - 0.156 - kant * 0.47, y, vloer + 1.12)
	var b := Basis(Vector3.UP, -PI / 2 * kant) * Basis(Vector3.RIGHT, -0.95)
	Land.blok(kast, c, Vector3(0.23, 0.25, 0.09), b)
	vlakje(m, 0.21, Transform3D(b, c + b.z * 0.047))


func led(y: float, kant: float) -> MeshInstance3D:
	var h := 0.72
	var xv := x + SCHUIN * (h - 0.52) - kant * 0.632
	var hel := atan(absf(SCHUIN)) * kant            # plat op de schuine voorkant
	return vlakje(_goed, 0.17, Transform3D(Basis(Vector3.UP, -PI / 2 * kant) * Basis(Vector3.RIGHT, hel), p(xv, y, vloer + h)))


## De baan waar je voor staat, of −1.
func baan(plek: Vector3) -> int:
	if absf(plek.z - vloer) > 0.6 or absf(plek.x - x) > 2.4:
		return -1
	for i in banen.size():
		if absf(plek.y - banen[i]["y"]) <= banen[i]["br"] * 0.5:
			return i
	return -1


func dichtbij(plek: Vector3) -> bool:
	return baan(plek) >= 0


## Kaart voorhouden. Geeft "open", "kaart" (geen geldige kaart), "kant" (alleen de andere kant op) of "" (geen poortje).
func scan(plek: Vector3, geldig: bool) -> String:
	var i := baan(plek)
	if i < 0:
		return ""
	var b: Dictionary = banen[i]
	var r := 1.0 if plek.x < x else -1.0
	if b["kant"] != 0 and b["kant"] != int(r):
		_piep("poort_fout", b)
		return "kant"
	if not geldig:
		b["fout"] = 1.6
		_lamp(b)
		_piep("poort_fout", b)
		return "kaart"
	if b["tijd"] <= 0.0:
		b["richting"] = r
	b["tijd"] = OPEN_SEC
	b["fout"] = 0.0
	_lamp(b)
	_piep("poort_goed", b)
	_piep("poort_deur", b)
	return "open"


## Voor de reizigers: opendoen en zeggen of je erdoor kunt.
func laat_door(i: int, ri: float) -> bool:
	var b: Dictionary = banen[i]
	if b["open"] > 0.0 and b["richting"] != ri:
		return false
	if b["tijd"] <= 0.0:
		b["richting"] = ri
		_piep("poort_goed", b)
	b["tijd"] = maxf(b["tijd"], 1.0)
	return b["open"] > 0.75


func _piep(n: String, b: Dictionary) -> void:
	if _geluid.has(n):
		_geluid[n].position = p(x, b["y"], vloer + 1.1)
		_geluid[n].play()


func _lamp(b: Dictionary) -> void:
	for k in [1, -1]:
		b["led"][k].material_override = _fout if b["fout"] > 0.0 or (b["kant"] != 0 and b["kant"] != k) else _goed


func lampen() -> void:
	for b in banen:
		_lamp(b)


## plek = waar je loopt: zolang je in de baan staat, gaat hij niet dicht.
func stap(dt: float, plek: Vector3) -> void:
	for b in banen:
		if b["fout"] > 0.0:
			b["fout"] -= dt
			if b["fout"] <= 0.0:
				_lamp(b)
		if b["tijd"] <= 0.0 and b["open"] <= 0.0:
			continue
		var erin: bool = absf(plek.x - x) < 0.95 and absf(plek.y - b["y"]) < b["br"] * 0.5
		erin = erin or b.get("bezet", false)
		var was: float = b["tijd"]
		b["tijd"] = maxf(b["tijd"] - dt, 0.3 if erin and was > 0.0 else 0.0)
		# net doorgelopen: vlot weer dicht
		if b["tijd"] > 0.6 and (plek.x - x) * b["richting"] > 1.0 and absf(plek.y - b["y"]) < 1.5:
			b["tijd"] = 0.6
		if was > 0.0 and b["tijd"] <= 0.0:
			_piep("poort_deur", b)
		b["open"] = move_toward(b["open"], 1.0 if b["tijd"] > 0.0 else 0.0, dt / 0.45)
		var o: float = smoothstep(0.0, 1.0, b["open"])
		for k in 2:   # draait met je mee, plat langs de zuil
			b["deuren"][k].rotation.y = (1.0 if k == 0 else -1.0) * o * PI * 0.5 * b["richting"]
		# pas begaanbaar als hij bijna open is, en dicht zodra hij sluit
		b["blok"][4] = 1e6 if b["open"] > 0.6 and b["tijd"] > 0.0 else vloer - 0.6
