extends Node3D
## HS Godot: de cabine van de Nimbus. Maten in meters vanaf de neus (x naar achteren negatief, z naar rechts),
## opgemeten aan modellen/nimbus.glb: de voorruit ligt in het schuine vlak van de neus en de cabine is alleen zichtbaar vanaf de bok.
## De schermen tonen alleen wat de DMI en het routebestand geven; de DMI zelf is de echte (webview) op scherm 1.

const Land := preload("res://scripts/landschap.gd")
const KIJK := -8.0            # graden omlaag; de schermen staan evenwijdig aan je blik
const DMI := Vector2(0.50, 0.375)

@export var rijden: Node
@export var bok: Camera3D

var _dmi: Node3D
var _hendel: Node3D
var _ack: StandardMaterial3D
var _links: Label3D
var _rechts: Label3D
var _t0 := 0.0
var _m := {}


func _ready() -> void:
	_schil()
	_lessenaar()
	var l := OmniLight3D.new()     # zwak licht in de cabine, alleen op de cabine zelf (laag 2)
	l.position = Vector3(-6.1, 2.85, 0)
	l.light_color = Color(1.0, 0.93, 0.84)
	l.light_energy = 0.9
	l.omni_range = 2.6
	l.light_cull_mask = 2
	add_child(l)


## Hoogte van de neus boven x (schuin vlak), iets naar binnen.
static func neus_y(x: float) -> float:
	return 1.23 + 0.335 * absf(x) - 0.05


func _mat(naam: String, k: Color, ruw := 0.8, metaal := 0.0, gloed := 0.0) -> StandardMaterial3D:
	if _m.has(naam):
		return _m[naam]
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	m.metallic = metaal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if gloed > 0.0:
		m.emission_enabled = true
		m.emission = k
		m.emission_energy_multiplier = gloed
	_m[naam] = m
	return m


func _zet(st: SurfaceTool, m: Material, bij: Node3D = self, plek := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = plek
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bij.add_child(mi)
	return mi


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _vlak(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(d - a).normalized()
	for v in [a, c, b, a, d, c]:
		st.set_normal(n)
		st.add_vertex(v)


static func _balk(st: SurfaceTool, a: Vector3, b: Vector3, breed: float, dik: float) -> void:
	var d := b - a
	var z := d.normalized()
	var u := Vector3.UP.cross(z).normalized()
	Land.blok(st, (a + b) * 0.5, Vector3(breed, dik, d.length()), Basis(u, z.cross(u), z))


## Stijlen, plafond, zijwanden en achterwand. Open: de voorruit en de zijramen.
func _schil() -> void:
	var licht := _mat("wand", Color(0.66, 0.67, 0.68), 0.85)
	var donker := _mat("donker", Color(0.17, 0.18, 0.20), 0.8)
	var ro := Vector3(-2.5, neus_y(-2.5), 0.74)      # ruit onder
	var rb := Vector3(-5.35, neus_y(-5.35), 1.06)    # ruit boven
	var ab := Vector3(-6.75, neus_y(-6.75), 1.12)
	var stijl := _st()
	var wand := _st()
	for s in [-1.0, 1.0]:
		var k := Vector3(1, 1, s)
		_balk(stijl, ro * k, rb * k, 0.065, 0.06)
		var raam_v := Vector3(-3.6, 1.96, 0.98) * k     # onderkant zijraam
		var raam_a := Vector3(-6.05, 1.96, 1.27) * k
		_balk(stijl, ro * k, raam_v, 0.07, 0.07)
		_balk(stijl, raam_v, raam_a, 0.07, 0.07)
		_balk(stijl, rb * k, Vector3(-6.05, 3.02, 1.12) * k, 0.09, 0.08)
		_vlak(wand, Vector3(-6.0, 3.05, 1.13) * k, Vector3(-6.75, 3.1, 1.13) * k, Vector3(-6.75, 1.2, 1.27) * k, Vector3(-6.0, 1.2, 1.27) * k)
		_vlak(wand, raam_v, raam_a, Vector3(-6.05, 1.2, 1.26) * k, Vector3(-3.6, 1.2, 1.0) * k)
		_vlak(wand, ro * k, raam_v, Vector3(-3.6, 1.2, 1.0) * k, Vector3(-2.5, 1.2, 0.74) * k)
	# bovenrand van de ruit en plafond
	_balk(stijl, rb * Vector3(1, 1, -1), rb, 0.12, 0.08)
	_vlak(wand, rb * Vector3(1, 1, -1), rb, ab, ab * Vector3(1, 1, -1))
	# achterwand met deur
	_vlak(wand, Vector3(-6.75, 3.45, -1.2), Vector3(-6.75, 3.45, 1.2), Vector3(-6.75, 1.2, 1.28), Vector3(-6.75, 1.2, -1.28))
	_vlak(stijl, Vector3(-6.74, 3.05, -0.36), Vector3(-6.74, 3.05, 0.36), Vector3(-6.74, 1.2, 0.36), Vector3(-6.74, 1.2, -0.36))
	_vlak(stijl, Vector3(-2.5, 1.25, -0.74), Vector3(-2.5, 1.25, 0.74), Vector3(-6.75, 1.25, 1.27), Vector3(-6.75, 1.25, -1.27))
	# ruitenwisser, in rust langs de onderrand
	var w := _st()
	_balk(w, Vector3(-2.52, neus_y(-2.52) + 0.05, 0.30), Vector3(-2.62, neus_y(-2.62) + 0.05, -0.58), 0.02, 0.02)
	_zet(w, _mat("wisser", Color(0.02, 0.02, 0.02), 0.6))
	_zet(stijl, donker)
	_zet(wand, licht)


func _lessenaar() -> void:
	var donker := _mat("donker", Color(0.17, 0.18, 0.20), 0.8)
	var blad := _mat("blad", Color(0.27, 0.29, 0.32), 0.6)
	# dek van de lessenaar tot aan de ruit
	var st := _st()
	_vlak(st, Vector3(-2.5, 1.96, -0.74), Vector3(-2.5, 1.96, 0.74), Vector3(-4.6, 2.16, 1.10), Vector3(-4.6, 2.16, -1.10))
	_zet(st, donker)

	# schermpaneel: hangt evenwijdig aan je blik, dus loodrecht op de kijkrichting
	var paneel := Node3D.new()
	paneel.position = Vector3(-4.83, 2.13, 0)
	paneel.rotation_degrees = Vector3(KIJK, -90, 0)   # lokaal: x = rechts, y = omhoog, +z = naar jou toe
	add_child(paneel)
	st = _st()
	Land.blok(st, Vector3(0, -0.02, -0.03), Vector3(2.12, 0.46, 0.05))
	_zet(st, blad, paneel)
	st = _st()
	Land.blok(st, Vector3(0, 0.205, 0.0), Vector3(2.12, 0.02, 0.10))   # kapje tegen de zon
	Land.blok(st, Vector3(0, 0, 0), Vector3(DMI.x + 0.035, DMI.y + 0.035, 0.02))
	for s in [-1.0, 1.0]:
		Land.blok(st, Vector3(0.49 * s, 0.04, 0), Vector3(0.36, 0.25, 0.02))
	_zet(st, donker, paneel)
	_dmi = Node3D.new()
	_dmi.position.z = 0.012
	paneel.add_child(_dmi)
	st = _st()
	Land.blok(st, Vector3.ZERO, Vector3(DMI.x, DMI.y, 0.002))
	for s in [-1.0, 1.0]:
		Land.blok(st, Vector3(0.49 * s, 0.04, 0), Vector3(0.33, 0.22, 0.002))
	_zet(st, _mat("scherm", Color(0.006, 0.02, 0.05), 0.35, 0.0, 0.25), _dmi)
	_links = _label(Vector3(-0.49 - 0.155, 0.135, 0.004))
	_rechts = _label(Vector3(0.49 - 0.155, 0.135, 0.004))

	# knoppen: ACK (brandt als de DMI erom vraagt), hoorn, noodrem
	_ack = _mat("ack", Color(0.32, 0.24, 0.03), 0.4)
	for d in [[Vector3(0.35, -0.17, 0.0), _ack, 0.030, "ACK"], [Vector3(0.47, -0.17, 0.0), _mat("hoorn", Color(0.10, 0.22, 0.45), 0.4), 0.026, "HOORN"], [Vector3(0.61, -0.17, 0.0), _mat("nood", Color(0.62, 0.05, 0.04), 0.4), 0.038, "NOOD"]]:
		st = _st()
		Land.buis(st, Vector3.ZERO, Vector3(0, 0, 0.014), d[2], d[2] * 0.92, 20)
		Land.buis(st, Vector3(0, 0, 0.014), Vector3(0, 0, 0.015), d[2] * 0.92, 0.0, 20)
		_zet(st, d[1], paneel, d[0])
		var t := _label(Vector3.ZERO, 0.00045)
		t.reparent(paneel, false)
		t.text = d[3]
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.position = d[0] + Vector3(0, 0.052, 0.003)

	# het HS-logo: drie schuine blokken in rood, blauw en grijs
	for i in 3:
		st = _st()
		Land.blok(st, Vector3(0.80 + i * 0.043, 0.06, 0.0), Vector3(0.030, 0.075, 0.006), Basis(Vector3.RIGHT, Vector3(0.32, 1, 0), Vector3.BACK))
		_zet(st, _mat("logo%d" % i, [Color("ff4136"), Color("4d7cff"), Color("a5a8ab")][i], 0.5, 0.0, 0.25), paneel)

	# tafelblad en rijremhendel links
	st = _st()
	_vlak(st, Vector3(-4.80, 1.93, -1.10), Vector3(-4.80, 1.93, 1.10), Vector3(-5.12, 1.88, 1.16), Vector3(-5.12, 1.88, -1.16))
	_vlak(st, Vector3(-5.12, 1.88, -1.16), Vector3(-5.12, 1.88, 1.16), Vector3(-5.05, 1.25, 1.16), Vector3(-5.05, 1.25, -1.16))
	_zet(st, blad)
	st = _st()
	Land.blok(st, Vector3(-4.95, 1.92, -0.72), Vector3(0.26, 0.05, 0.10))
	_zet(st, donker)
	_hendel = Node3D.new()
	_hendel.position = Vector3(-4.95, 1.93, -0.72)
	add_child(_hendel)
	st = _st()
	Land.buis(st, Vector3.ZERO, Vector3(0, 0.15, 0), 0.010, 0.010, 10)
	_zet(st, _mat("staal", Color(0.75, 0.76, 0.78), 0.3, 0.9), _hendel)
	st = _st()
	Land.buis(st, Vector3(0, 0.155, -0.045), Vector3(0, 0.155, 0.045), 0.020, 0.020, 14)
	Land.buis(st, Vector3(0, 0.155, 0.045), Vector3(0, 0.155, 0.046), 0.020, 0.0, 14)
	Land.buis(st, Vector3(0, 0.155, -0.046), Vector3(0, 0.155, -0.045), 0.0, 0.020, 14)
	_zet(st, _mat("greep", Color(0.80, 0.10, 0.07), 0.5), _hendel)


func _label(plek: Vector3, maat := 0.00062) -> Label3D:
	var l := Label3D.new()
	l.pixel_size = maat
	l.font_size = 32
	l.outline_size = 0
	l.modulate = Color(0.80, 0.87, 0.97)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP if maat > 0.0005 else VERTICAL_ALIGNMENT_CENTER
	l.position = plek
	l.shaded = false
	l.layers = 2
	(_dmi if _dmi else self).add_child(l)
	return l


## Waar het DMI-scherm in beeld staat (pixels), of een leeg vak als je er niet recht op kijkt.
func dmi_vak() -> Rect2:
	var cam := get_viewport().get_camera_3d()
	if cam != bok or not _dmi:
		return Rect2()
	var a := _dmi.to_global(Vector3(-DMI.x, DMI.y, 0) * 0.5)
	var b := _dmi.to_global(Vector3(DMI.x, -DMI.y, 0) * 0.5)
	if cam.is_position_behind(a) or cam.is_position_behind(b):
		return Rect2()
	var p := cam.unproject_position(a)
	var q := cam.unproject_position(b)
	# scheef in beeld (rondkijken): een plat venster past er dan niet meer op
	var c := cam.unproject_position(_dmi.to_global(Vector3(DMI.x, DMI.y, 0) * 0.5))
	if absf(c.y - p.y) > 14.0 or q.x <= p.x or q.y <= p.y:
		return Rect2()
	return Rect2(p, q - p)


func _process(dt: float) -> void:
	visible = get_viewport().get_camera_3d() == bok   # van buiten zie je alleen de trein
	if not visible:
		return
	if not rijden:
		return
	# naar voren = gas, naar je toe = remmen
	_hendel.rotation.z = lerp_angle(_hendel.rotation.z, deg_to_rad(-rijden.hendel * 0.34), minf(1.0, dt * 12.0))
	var aan: bool = rijden.ack and fmod(Time.get_ticks_msec() / 500.0, 2.0) < 1.0
	_ack.albedo_color = Color(1.0, 0.75, 0.05) if aan else Color(0.32, 0.24, 0.03)
	_ack.emission_enabled = aan
	_ack.emission = Color(1.0, 0.7, 0.05)
	_links.text = "%s\nvan  %s\nnaar %s\n\nnog  %s km\nkm   %s" % [rijden.lijn, rijden.van, rijden.naar, _km(maxf(0.0, rijden.stopbord - rijden.pos)), _km(rijden.pos)]
	var kracht := "nul"
	if rijden.hendel > 0:
		kracht = "tractie %d%%" % rijden.hendel
	elif rijden.hendel < 0:
		kracht = "rem %d%%" % -rijden.hendel
	_rechts.text = "TREIN   %s   %s\nhendel  %s\nstroomafnemer  %s\ndeuren  %s\n%s" % [rijden.niveau, ("%d kV" % rijden.kv) if not (rijden.wissel_kv and int(rijden.wissel_kv["ph"]) == 1) else "0 kV", kracht, "op" if rijden.pp > 0.95 else ("neer" if rijden.pp < 0.05 else "beweegt"), "dicht" if rijden.fase == rijden.Fase.RIJDEN else ("sluiten" if rijden.fase == rijden.Fase.DEUREN else "open"), "NOODREM" if rijden.noodrem else ""]


static func _km(m: float) -> String:
	return ("%.1f" % (m / 1000.0)).replace(".", ",")
