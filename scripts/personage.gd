extends Node3D
## HS Godot: jijzelf. Een lichaam in HS-uniform (zelfde bouw als de reizigers, scripts/mens.gd) en twee armen met echte vingers.
## Door je eigen ogen zie je je armen en je lichaam; van buiten zie je jezelf helemaal. In het Technicentre draag je een hesje en een helm.
## In de cabine ligt je rechterhand op de tractiehendel, en je handen gaan naar de knop die je gebruikt.

const Mens := preload("res://scripts/mens.gd")
const HAAR := {1: "kort", 2: "pet", 3: "helm"}
const NAMEN := {1: "machinist", 2: "conducteur"}
## Knoppen in de cabine, gezien vanaf je ogen op de bok (x naar rechts, y omhoog, z naar achteren): [hand, plek]
const KNOP := {"ack": [-1, Vector3(-0.40, -0.585, -0.70)], "pan": [-1, Vector3(-0.25, -0.575, -0.74)], "deur": [-1, Vector3(-0.55, -0.595, -0.66)], "vertrek": [-1, Vector3(-0.47, -0.585, -0.68)],
	"koppel": [-1, Vector3(-0.17, -0.575, -0.75)], "gsmr": [1, Vector3(0.44, -0.42, -0.80)], "hoorn": [1, Vector3(0.38, -0.585, -0.70)]}

var lopen
var rijden
var pak := 1
var _lijf: MultiMesh
var _lijf_n: MultiMeshInstance3D
var _mat: ShaderMaterial
var _modellen := {}
var _pak_nu := 0
var _fase := 0.0
var _loop := 0.0
var _arm := {}                 # −1 links, 1 rechts: {houding: MeshInstance3D}
var _hand := {-1: Vector3(-0.23, -0.51, -0.66), 1: Vector3(0.80, -0.55, -0.39)}
var _doe := {}                 # hand -> [plek, resterende tijd, houding]
var _reik := 0.0


func begin(l) -> void:
	lopen = l
	rijden = l.rijden
	top_level = true
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/mens.gdshader")
	_lijf = MultiMesh.new()
	_lijf.transform_format = MultiMesh.TRANSFORM_3D
	_lijf.use_colors = true
	_lijf.use_custom_data = true
	_lijf_n = MultiMeshInstance3D.new()
	_lijf_n.name = "Lijf"
	_lijf_n.material_override = _mat
	_lijf_n.custom_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 2.6, 2))
	add_child(_lijf_n)
	for k in [-1, 1]:
		_arm[k] = {}
		for h in ["greep", "wijs", "rust", "kaart"]:
			var mi := MeshInstance3D.new()
			mi.name = "Arm_%s_%s" % ["L" if k < 0 else "R", h]
			mi.mesh = arm(float(k), h)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			_arm[k][h] = mi
	rijden.hand.connect(druk)
	rijden.tik_op.connect(wijs)
	_kleed()


# ---------- armen ----------

static func _stof(k: Color, ruw: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	return m


static func _nieuw() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Kokertje langs punten met straal (x-achtig, y-achtig) per punt; ronde kop aan het eind.
static func _slang(st: SurfaceTool, ps: Array, rs: Array, n := 9) -> void:
	var ringen := []
	for i in ps.size():
		var r: Vector3 = (ps[mini(i + 1, ps.size() - 1)] - ps[maxi(i - 1, 0)]).normalized()
		var u := (Vector3.RIGHT - r * r.x).normalized()
		ringen.append([ps[i], u * rs[i].x, r.cross(u).normalized() * rs[i].y])
	var e: Vector3 = (ps[-1] - ps[-2]).normalized()
	var l: Array = ringen[-1]
	ringen.append([l[0] + e * rs[-1].y * 0.6, l[1] * 0.75, l[2] * 0.75])
	ringen.append([l[0] + e * rs[-1].y * 0.95, l[1] * 0.12, l[2] * 0.12])
	Mens.loft(st, ringen, 0, 0, n)


## Onderarm met hand. Pols op 0, vingers naar −z, handpalm naar beneden, elleboog naar +z. s = 1 rechts, −1 links.
static func arm(s: float, houding: String) -> ArrayMesh:
	var huid := _nieuw()
	var krom: Array = {"greep": [1.25, 1.25, 1.25, 1.25], "wijs": [0.10, 1.35, 1.4, 1.4], "rust": [0.30, 0.34, 0.38, 0.44], "kaart": [-0.03, -0.02, -0.01, 0.0]}[houding]
	# handrug
	_slang(huid, [Vector3(0, 0, 0.03), Vector3(0, 0, 0), Vector3(-0.002 * s, 0.002, -0.03), Vector3(0, 0.002, -0.065), Vector3(0, -0.001, -0.090)],
		[Vector2(0.026, 0.019), Vector2(0.027, 0.018), Vector2(0.036, 0.017), Vector2(0.042, 0.0155), Vector2(0.040, 0.012)], 12)
	for i in 4:
		var x: float = [-0.030, -0.0105, 0.009, 0.027][i] * s
		var l: float = [0.96, 1.05, 0.99, 0.80][i]
		var q := Vector3(x, 0.0, -0.086 + [0.004, 0.0, 0.002, 0.010][i])
		var h := 0.0
		var ps := [q + Vector3(0, 0, 0.012), q]
		var rs := [Vector2(0.0105, 0.0100), Vector2(0.0102, 0.0100)]
		for k in 3:
			h += krom[i] * [0.75, 1.0, 0.7][k]
			q += Vector3(0, -sin(h), -cos(h)) * [0.043, 0.027, 0.020][k] * l
			ps.append(q)
			rs.append(Vector2.ONE * [0.0094, 0.0084, 0.0074][k])
		_slang(huid, ps, rs, 8)
	# duim
	var d: Array = {"greep": [Vector3(-0.030, -0.016, -0.045), Vector3(-0.030, -0.038, -0.075), Vector3(-0.012, -0.050, -0.092)], "wijs": [Vector3(-0.036, -0.014, -0.045), Vector3(-0.026, -0.032, -0.074), Vector3(-0.008, -0.036, -0.092)],
		"rust": [Vector3(-0.042, -0.008, -0.040), Vector3(-0.054, -0.014, -0.070), Vector3(-0.056, -0.018, -0.095)], "kaart": [Vector3(-0.040, -0.020, -0.042), Vector3(-0.030, -0.030, -0.076), Vector3(-0.012, -0.0265, -0.100)]}[houding]
	_slang(huid, [Vector3(-0.022 * s, -0.004, -0.012)] + d.map(func(v): return Vector3(v.x * s, v.y, v.z)), [Vector2(0.015, 0.013), Vector2(0.0135, 0.0125), Vector2(0.011, 0.0105), Vector2(0.0092, 0.0085)], 8)
	huid.generate_normals()
	var m := huid.commit()
	m.surface_set_material(0, _stof(Color(0.78, 0.57, 0.44), 0.55))
	# manchet van het overhemd, mouw, drie strepen
	for q in [[Color(0.88, 0.89, 0.92), [0.022, 0.050], [0.031, 0.026], [0.032, 0.027]], [Color(0.13, 0.19, 0.37), [0.036, 0.30], [0.041, 0.036], [0.058, 0.054]],
			[Color(1.0, 0.255, 0.21), [0.078, 0.092], [0.0485, 0.0435], [0.0490, 0.044]], [Color(0.30, 0.49, 1.0), [0.092, 0.106], [0.0490, 0.0440], [0.0495, 0.0445]], [Color(0.65, 0.66, 0.67), [0.106, 0.120], [0.0495, 0.0445], [0.0500, 0.045]]]:
		var st := _nieuw()
		var a: Array = q[1]
		Mens.loft(st, [[Vector3(0, 0, a[0]), Vector3(q[2][0] * 0.8, 0, 0), Vector3(0, q[2][1] * 0.8, 0)], [Vector3(0, 0, a[0]), Vector3(q[2][0], 0, 0), Vector3(0, q[2][1], 0)], [Vector3(0, 0, a[1]), Vector3(q[3][0], 0, 0), Vector3(0, q[3][1], 0)]], 0, 0, 16)
		st.generate_normals()
		st.commit(m)
		m.surface_set_material(m.get_surface_count() - 1, _stof(q[0], 0.85))
	return m


## Arm neerzetten: hand op `hand`, elleboog richting `elleboog`; alles in de wereld.
func _zet_arm(k: int, houding: String, hand: Vector3, elleboog: Vector3, op: Vector3) -> void:
	for h in _arm[k]:
		_arm[k][h].visible = h == houding
	var z := (elleboog - hand).normalized()
	var x := op.cross(z).normalized()
	var pols := hand + z * (0.125 if houding == "wijs" else 0.085)
	_arm[k][houding].global_transform = Transform3D(Basis(x, z.cross(x), z), pols)


func _geen_arm(k: int) -> void:
	for h in _arm[k]:
		_arm[k][h].visible = false


## De kaart ligt op je vingers, met je duim erop: handpalm naar je toe, vingers schuin omhoog. `plek` = midden van de kaart (camera).
const OP_HAND := Vector3(0.002, -0.0168, -0.122)      # waar de kaart in de hand ligt
func _kaart(c: Transform3D, plek: Vector3) -> void:
	for h in _arm[1]:
		_arm[1][h].visible = h == "kaart"
	var weg := plek.normalized()                       # van je ogen af: de rug van je hand
	var z := (Vector3(0.62, -0.78, 0.10) - weg * Vector3(0.62, -0.78, 0.10).dot(weg)).normalized()
	var x := weg.cross(z).normalized()
	var b := Basis(x, weg, z)
	_arm[1]["kaart"].global_transform = c * Transform3D(b, plek - b * OP_HAND)
	var boven := (Vector3(-0.10, 1, 0) - weg * Vector3(-0.10, 1, 0).dot(weg)).normalized()
	var maat: Vector3 = lopen._hand.scale
	lopen._hand.transform = Transform3D(Basis(boven.cross(-weg), boven, -weg).scaled_local(maat), plek)


## Je hand gaat naar een knop in de cabine en weer terug.
func druk(wat: String) -> void:
	if KNOP.has(wat):
		_doe[KNOP[wat][0]] = [KNOP[wat][1], 0.55, "wijs"]


func wijs(plek: Vector3) -> void:
	_doe[1 if plek.x > -0.05 else -1] = [plek, 0.55, "wijs"]


## Te voet: even je hand uitsteken.
func reik() -> void:
	_reik = 0.45


# ---------- kleding ----------

func wissel_pak() -> String:
	pak = 2 if pak == 1 else 1
	return NAMEN[pak]


func _kleed() -> void:
	var p := 3 if _in_tc() else pak
	if p == _pak_nu:
		return
	_pak_nu = p
	_mat.set_shader_parameter("pak", p)
	if not _modellen.has(p):
		_modellen[p] = Mens.model({"haar": HAAR[p], "lang": false, "extra": ""})
	_lijf.instance_count = 0
	_lijf.mesh = _modellen[p]
	_lijf.instance_count = 1
	_lijf.set_instance_transform(0, Transform3D.IDENTITY)
	_lijf.set_instance_color(0, Color(1, 1, 1, 0) / 32.0)
	_lijf_n.multimesh = _lijf


func _in_tc() -> bool:
	if not rijden.rijweg or not rijden.rijweg.parkeer or not lopen.te_voet:
		return false
	var e: Dictionary = rijden.rijweg.parkeer.plek
	var p: Vector3 = lopen.plek
	return absf(p.x - e["mid"]) < 460.0 and (p.y < -12.0 if not e["om"] else p.y > 7.5) and not rijden.trein.binnen(lopen.in_trein())


# ---------- elk beeld ----------

func _process(dt: float) -> void:
	if not lopen or not rijden.trein.route:
		return
	_kleed()
	var cam := get_viewport().get_camera_3d()
	if lopen.te_voet:
		_te_voet(dt, cam)
	else:
		_op_de_bok(dt, cam)


func _op_de_bok(dt: float, cam: Camera3D) -> void:
	var bok: Camera3D = lopen.bok
	if not bok or not bok.get_parent() is Node3D:
		return
	var eigen: bool = cam == bok
	var b: Transform3D = bok.get_parent().global_transform * Transform3D(Basis(Vector3.UP, -PI / 2) * Basis(Vector3.RIGHT, deg_to_rad(-13.0)), bok.position)     # vast aan de cabine, ook als je rondkijkt
	var recht := Basis(Vector3.UP, atan2(b.basis.z.x, b.basis.z.z))
	# zittend: de ogen van het lichaam op de plek van de camera
	_lijf_n.global_transform = Transform3D(recht, b.origin - Vector3.UP * 1.29 + recht * Vector3(0, 0, 0.10))
	_lijf_n.visible = true
	_mat.set_shader_parameter("eigen", eigen)
	_lijf.set_instance_custom_data(0, Color(0.5, 0.0, 1.0, 0.0))
	if not eigen:
		_geen_arm(-1)
		_geen_arm(1)
		return
	var hendel: Node3D = rijden.trein.find_child("Rijtuig_%d_Cabine_Hendel_Greep" % rijden.trein.bezet, true, false)
	var rust := {-1: Vector3(-0.23, -0.51, -0.66), 1: Vector3(0.80, -0.55, -0.39)}
	if hendel and hendel is MeshInstance3D:
		rust[1] = b.affine_inverse() * (hendel.global_transform * hendel.get_aabb().get_center()) + Vector3(0, 0.022, 0.0)
	for k in [-1, 1]:
		var doel: Vector3 = rust[k]
		var h := "rust" if k < 0 else "greep"
		if _doe.has(k):
			_doe[k][1] -= dt
			if _doe[k][1] > 0.12:
				doel = _doe[k][0]
			if _doe[k][1] > 0.0:
				h = _doe[k][2]
			else:
				_doe.erase(k)
		_hand[k] = _hand[k].lerp(doel, 1.0 - exp(-dt * 16.0))
		_zet_arm(k, h, b * _hand[k], b * Vector3(0.36 * k + (0.30 if k > 0 and h == "greep" else 0.0), -0.60, 0.02), b.basis.y)


func _te_voet(dt: float, _cam: Camera3D) -> void:
	var t: Transform3D = lopen.lijf_plek()
	var eigen: bool = not lopen.van_buiten
	var v: float = lopen._snel.length() if lopen._zit.is_empty() else 0.0
	_loop = move_toward(_loop, clampf(v / 1.5, 0.0, 1.0), dt * 4.0)
	_fase = wrapf(_fase + v * dt * (3.9 if v < 2.5 else 2.7), 0.0, TAU)
	var zit := 0.0 if lopen._zit.is_empty() else 1.0
	_lijf_n.global_transform = t * Transform3D(Basis.IDENTITY, Vector3(0, 0.39 if zit else 0.0, 0.13 if eigen else 0.0))
	_lijf_n.visible = true
	_mat.set_shader_parameter("eigen", eigen)
	_lijf.set_instance_custom_data(0, Color(_fase, _loop, zit, 0.0))
	_geen_arm(-1)
	_reik = maxf(0.0, _reik - dt)
	var c: Transform3D = lopen._cam.global_transform
	if not eigen:
		_geen_arm(1)
	elif lopen._hand.visible:        # HS-Kaart of kaartje tussen duim en vingers
		_kaart(c, lopen.kaart_plek)
	elif _reik > 0.0:
		var o := sin(PI * _reik / 0.45)
		_zet_arm(1, "wijs", c * Vector3(0.10, lerpf(-0.34, -0.10, o), lerpf(-0.22, -0.46, o)), c * Vector3(0.30, -0.46, 0.05), c.basis.y)
	else:
		_geen_arm(1)
