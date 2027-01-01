extends Node3D
## HS Godot: de cabine van de Nimbus. De cabine zelf is die van de site (in modellen/nimbus.glb); hier komt er leven in:
## de echte DMI (webview) op het DMI-scherm, de tractiehendel, het treinscherm en het bevestigingslampje.

@export var rijden: Node
@export var bok: Camera3D

var _dmi: MeshInstance3D         # van de bezette cabine
var _maat := Vector2(0.36, 0.27)
var _cab := {}                   # 1 en 8: {dmi, hendel, lamp, tekst, gsmr}
var _zwart: StandardMaterial3D
var _scherm: StandardMaterial3D


func _ready() -> void:
	_zwart = StandardMaterial3D.new()
	_zwart.albedo_color = Color("0b1224")
	_zwart.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	opnieuw()


## De cabines van de trein die er nu staat (trein.gd, wissel()).
func opnieuw() -> void:
	_cab.clear()
	_deurcam.clear()
	for nr in [1, 8]:
		_cab[nr] = _maak(nr)
	_dmi = _cab[1]["dmi"]
	var a := _dmi.mesh.get_aabb().size
	_maat = Vector2(a.x, a.y)
	if _gsmr:
		gsmr_beeld(_gsmr)
	_meters.clear()
	_lichten.clear()
	var t := get_parent()
	var model: Node3D = t._model if t._model else t.get_node("Nimbus")      # bij het begin is trein.gd nog niet klaar
	for nr in [1, 8]:
		var w: int = t.wagen(nr)
		for k in ["kmh", "kV", "A", "bar", "rem"]:
			var mi: MeshInstance3D = model.find_child("Rijtuig_%d_Cab_Meter_%s" % [w, k], true, false)
			if mi:
				_meters.append([nr, k, _wijzer(mi), 0.0])
		for q in [["Frontsein", true], ["Details_Koplamp", true], ["Sluitsein", false]]:
			var mi: MeshInstance3D = model.find_child("Rijtuig_%d_%s" % [w, q[0]], true, false)
			if mi:
				_lichten.append([nr, mi, q[1]])


func _maak(nr: int) -> Dictionary:
	var t := get_parent()
	if not t.H.is_empty():
		return _maak_hs(t, nr)
	var pad := "Rijtuig_%d_Cabine_" % nr
	var dmi: MeshInstance3D = t.find_child(pad + "DMI_Beeld", true, false)
	var a := dmi.mesh.get_aabb().size
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.32, 0.24, 0.03)
	lamp.emission = Color(1.0, 0.7, 0.05)
	lamp.emission_energy_multiplier = 3.0
	t.find_child(pad + "Knop_3", true, false).material_override = lamp
	# treinscherm: het vaste plaatje van de site maakt plaats voor de echte stand
	var s: MeshInstance3D = t.find_child(pad + "Treinscherm_Beeld", true, false)
	s.material_override = _zwart
	var tekst := Label3D.new()
	tekst.font = load("res://fonts/Outfit-Bold.ttf")
	tekst.font_size = 40
	tekst.pixel_size = 0.00036
	tekst.outline_size = 0
	tekst.modulate = Color("eef3fc")
	tekst.shaded = false
	tekst.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tekst.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	tekst.position = Vector3(-a.x * 0.46, a.y * 0.45, 0.002)
	tekst.visibility_range_end = 6.0
	s.add_child(tekst)
	# zacht licht op de lessenaar en in de cabine (vast aan het rijtuig: x naar achteren, z omhoog)
	for q in [[Vector3(6.9, 0, 3.45), 0.55, 4.0], [Vector3(5.5, 0, 2.75), 0.16, 1.4]]:
		var l := OmniLight3D.new()
		l.position = q[0]
		l.light_color = Color(1.0, 0.95, 0.88)
		l.light_energy = q[1]
		l.light_specular = 0.15
		l.omni_range = q[2]
		l.distance_fade_enabled = true
		l.distance_fade_begin = 25.0
		t.find_child("Rijtuig_%d_Cabine" % nr, true, false).add_child(l)
	return {"dmi": dmi, "hendel": t.find_child(pad + "Hendel", true, false), "lamp": lamp, "tekst": tekst, "gsmr": t.find_child(pad + "GSMR_Beeld", true, false)}


var _meters: Array = []           # [cabine, soort, [as, ex, ey], stand]: ronde meters van de oudere treinen
var _lichten: Array = []          # [cabine, lamp, wit?]: frontseinen en sluitseinen
var _uit_mat: StandardMaterial3D
var _rood_mat: StandardMaterial3D

## De meter van de site heeft een getekende wijzer op nul; die gaat eraf en er komt een echte voor.
func _wijzer(mi: MeshInstance3D) -> Array:
	var oud: BaseMaterial3D = mi.mesh.surface_get_material(0)
	if oud.albedo_texture:
		var im := oud.albedo_texture.get_image()
		im.decompress()
		im.clear_mipmaps()
		for y in im.get_height():
			for x in im.get_width():
				var k := im.get_pixel(x, y)
				if k.r > k.b + 0.12 and k.r > 0.12:
					im.set_pixel(x, y, Color("0a0c10"))
		im.generate_mipmaps()
		var m: BaseMaterial3D = oud.duplicate()
		m.albedo_texture = ImageTexture.create_from_image(im)
		m.emission_enabled = true          # de schaal is verlicht, de achtergrond blijft zwart
		m.emission = Color.BLACK
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.45
		mi.material_override = m
	# waar ligt het plaatje op de schijf? Uit de hoekpunten: plek = c + u·ex + v·ey
	var a := mi.mesh.surface_get_arrays(0)
	var P: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var U: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var i0 := 0
	var best := [0, 1, 2]
	var groot := 0.0
	for i in range(1, P.size()):
		for j in range(i + 1, P.size(), 5):
			var o := absf((U[i] - U[i0]).cross(U[j] - U[i0]))
			if o > groot:
				groot = o
				best = [i0, i, j]
	var d1 := U[best[1]] - U[best[0]]
	var d2 := U[best[2]] - U[best[0]]
	var p1 := P[best[1]] - P[best[0]]
	var p2 := P[best[2]] - P[best[0]]
	var det := d1.cross(d2)
	var ex := (p1 * d2.y - p2 * d1.y) / det
	var ey := (p2 * d1.x - p1 * d2.x) / det
	var c := P[best[0]] + ex * (0.5 - U[best[0]].x) + ey * (0.5 - U[best[0]].y)
	var n := ex.cross(ey).normalized()
	var N: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	if n.dot(N[0]) < 0.0:
		n = -n
	var as_ := Node3D.new()
	as_.position = c + n * 0.003
	mi.add_child(as_)
	var rood := StandardMaterial3D.new()
	rood.albedo_color = Color("ff5a4a")
	rood.emission_enabled = true
	rood.emission = Color("ff5a4a")
	rood.emission_energy_multiplier = 0.25
	var l := ex.length()
	var b := BoxMesh.new()
	b.size = Vector3(l * 0.40, l * 0.022, 0.0012)
	b.material = rood
	var w := MeshInstance3D.new()
	w.mesh = b
	w.position = Vector3(l * 0.16, 0, 0)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	as_.add_child(w)
	var dop := CylinderMesh.new()
	dop.top_radius = l * 0.035
	dop.bottom_radius = l * 0.035
	dop.height = 0.003
	dop.radial_segments = 16
	dop.material = rood
	var q := MeshInstance3D.new()
	q.mesh = dop
	q.rotation.x = PI / 2
	as_.add_child(q)
	return [as_, ex.normalized(), ey.normalized(), n]


var _deurcam := {}                # cabine -> scherm dat langs de trein kijkt
var _dc_vp: SubViewport
var _dc_cam: Camera3D
var _dc_mat: StandardMaterial3D
var _dc_tel := 0.0

## Het deurcamerascherm: aan het perron zie je echt langs je eigen trein naar achteren, twee beelden per seconde. Onderweg is het scherm donker.
func _deurcamera(dt: float) -> void:
	var t := get_parent()
	if _deurcam.is_empty() or not t.route or not t.route.wereld or DisplayServer.get_name() == "headless":
		return
	if not _dc_vp:
		_dc_vp = SubViewport.new()
		_dc_vp.size = Vector2i(480, 360)
		_dc_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_dc_vp.positional_shadow_atlas_size = 0
		add_child(_dc_vp)
		_dc_cam = Camera3D.new()
		_dc_cam.fov = 38.0
		_dc_cam.near = 0.2
		_dc_cam.far = 320.0
		_dc_vp.add_child(_dc_cam)
		_dc_mat = _beeldmat(_dc_vp.get_texture())
	var kant := 0.0
	for d in t.deuren:
		if d["vrij"]:
			kant = signf(t.trein_maat(d["r"], d["c"], d["e"]).y)
			break
	var aan: bool = kant != 0.0 and rijden.v < 12.0 and get_viewport().get_camera_3d() == bok
	for nr in _deurcam:
		_deurcam[nr].material_override = _dc_mat if aan and nr == t.bezet else _zwart
	_dc_tel -= dt
	if not aan or _dc_tel > 0.0:
		return
	_dc_tel = 0.5
	var L: float = t.STEL
	var a: Vector3 = t.wereldplek(3.0 if t.bezet == 1 else L - 3.0, kant * 2.15, 0.0)
	var b: Vector3 = t.wereldplek(40.0 if t.bezet == 1 else L - 40.0, kant * 1.9, 0.0)
	_dc_cam.look_at_from_position(t.route.punt(a.x, a.y, 2.75).origin, t.route.punt(b.x, b.y, 1.5).origin)
	_dc_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Stand van een meter, 0…1. De snelheid en de spanning komen uit de DMI, de rest hoort bij de hendel.
func _stand(k: String) -> float:
	match k:
		"kmh":
			return rijden.v / 160.0
		"kV":
			return (rijden.kv if rijden.pp > 0.95 and not (rijden.wissel_kv and int(rijden.wissel_kv["ph"]) == 1) else 0.0) / 4.0
		"A":
			return absf(rijden.hendel) / 100.0 * 0.85 if rijden.v > 0.5 or rijden.hendel > 0 else 0.0
		"bar":
			return 0.82 + 0.03 * sin(Time.get_ticks_msec() / 9000.0)
	return (0.8 if rijden.v < 0.5 and rijden.hendel <= 0 else clampf(-rijden.hendel / 100.0, 0.0, 1.0) * 0.9) if not rijden.noodrem else 1.0


func _meters_en_lichten(dt: float) -> void:
	var t := get_parent()
	for m in _meters:
		m[3] = lerpf(m[3], clampf(_stand(m[1]), 0.0, 1.0) if m[0] == t.bezet else 0.0, minf(1.0, dt * 5.0))
		var a: float = 2.36 + 4.71 * m[3]                 # zoals de schaal getekend is: met de klok mee vanaf linksonder
		var q: Array = m[2]
		var r: Vector3 = q[1] * cos(a) - q[2] * sin(a)
		q[0].basis = Basis(r, q[3].cross(r), q[3])
	if not _uit_mat:
		_uit_mat = StandardMaterial3D.new()
		_uit_mat.albedo_color = Color(0.16, 0.17, 0.19)
		_uit_mat.roughness = 0.12
		_rood_mat = StandardMaterial3D.new()
		_rood_mat.albedo_color = Color(0.5, 0.02, 0.04)
		_rood_mat.emission_enabled = true
		_rood_mat.emission = Color(1.0, 0.05, 0.05)
		_rood_mat.emission_energy_multiplier = 3.0
	for l in _lichten:                # wit aan de kant waar je heen rijdt, rood aan de achterkant; met twee stellen gekoppeld is het midden donker
		var voor: bool = l[0] == t.bezet
		var los: bool = voor or not rijden.dubbel
		l[1].material_override = (null if voor else _uit_mat) if l[2] else (_rood_mat if not voor and los else _uit_mat)


## De cabine van een andere trein: zelfde schermen, met de namen van de site. Oudere treinen hebben meters in plaats van een treinscherm.
func _maak_hs(t, nr: int) -> Dictionary:
	var pad := "Rijtuig_%d_" % t.wagen(nr)
	var dmi: MeshInstance3D = t._model.find_child(pad + "Scherm_DMI", true, false)
	var a := dmi.mesh.get_aabb().size
	var lamp := StandardMaterial3D.new()
	var s: MeshInstance3D = t._model.find_child(pad + "Scherm_Trein", true, false)
	var tekst := Label3D.new()
	tekst.font = load("res://fonts/Outfit-Bold.ttf")
	tekst.font_size = 40
	tekst.pixel_size = 0.00036
	tekst.outline_size = 0
	tekst.modulate = Color("eef3fc")
	tekst.shaded = false
	tekst.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tekst.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	tekst.position = Vector3(-a.x * 0.46, a.y * 0.45, 0.002)
	tekst.visibility_range_end = 6.0
	(s if s else dmi).add_child(tekst)
	if s:
		s.material_override = _zwart
	else:
		tekst.pixel_size = 0.0
	var o: Array = t.H["rijtuigen"][0]["oog"]
	for q in [[Vector3(o[0] + 0.8, 0, o[2] + 0.35), 0.5, 4.0], [Vector3(o[0] - 0.4, 0, o[2] - 0.2), 0.16, 1.4]]:
		var l := OmniLight3D.new()
		l.position = q[0]
		l.light_color = Color(1.0, 0.95, 0.88)
		l.light_energy = q[1]
		l.light_specular = 0.15
		l.omni_range = q[2]
		l.distance_fade_enabled = true
		l.distance_fade_begin = 25.0
		t._model.find_child(pad + "Cabine", true, false).add_child(l)
	var g = t._model.find_child(pad + "Scherm_Radio", true, false)
	if g:
		var dc: MeshInstance3D = t._model.find_child(pad + "Scherm_Deurcamera", true, false)
		if dc:
			_deurcam[nr] = dc
	if not g:
		g = t._model.find_child(pad + "Scherm_Deurcamera", true, false)
	return {"dmi": dmi, "hendel": t._model.find_child(pad + "Tractie_rem", true, false), "lamp": lamp, "tekst": tekst, "gsmr": g}


## Het GSM-R-scherm (gsmr.gd) op de lessenaars laten zien.
var _gsmr: Texture2D
func gsmr_beeld(tex: Texture2D) -> void:
	_gsmr = tex
	var m := _beeldmat(tex)
	for nr in _cab:
		if _cab[nr]["gsmr"]:
			_cab[nr]["gsmr"].material_override = m


static func _beeldmat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.uv1_scale = Vector3(1, -1, 1)          # het model telt de hoogte van een plaatje andersom
	m.uv1_offset = Vector3(0, 1, 0)
	return m


## Met de muis op het DMI-scherm tikken, net als op een aanraakscherm: de plek gaat naar de echte DMI.
func tik(muis: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam != bok or not _dmi or not rijden.op_scherm():
		return false
	var t := _dmi.global_transform.affine_inverse()
	var a := t * cam.project_ray_origin(muis)
	var r := t.basis * cam.project_ray_normal(muis)
	if absf(r.z) < 0.0001 or -a.z / r.z < 0.0:
		return false
	var q := a + r * (-a.z / r.z)
	if absf(q.x) > _maat.x * 0.5 or absf(q.y) > _maat.y * 0.5:
		return false
	rijden.tik_op.emit(bok.global_transform.affine_inverse() * (_dmi.global_transform * q))
	rijden.stuur({"hs3d": "tik", "x": q.x / _maat.x + 0.5, "y": 0.5 - q.y / _maat.y})
	return true


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		tik(e.position)


## Waar het DMI-scherm in beeld staat (pixels), of een leeg vak als je er niet recht op kijkt.
func dmi_vak() -> Rect2:
	var cam := get_viewport().get_camera_3d()
	if cam != bok or not _dmi:
		return Rect2()
	var a := _dmi.to_global(Vector3(-_maat.x, _maat.y, 0) * 0.5)
	var b := _dmi.to_global(Vector3(_maat.x, -_maat.y, 0) * 0.5)
	if cam.is_position_behind(a) or cam.is_position_behind(b):
		return Rect2()
	var p := cam.unproject_position(a)
	var q := cam.unproject_position(b)
	# scheef in beeld (rondkijken): een plat venster past er dan niet meer op
	var c := cam.unproject_position(_dmi.to_global(Vector3(_maat.x, _maat.y, 0) * 0.5))
	if absf(c.y - p.y) > 14.0 or q.x <= p.x or q.y <= p.y:
		return Rect2()
	# 4:3, net als de DMI; het scherm staat iets schuin, dus in beeld is het een fractie hoger
	var m := (p + q) * 0.5
	var s := Vector2(q.x - p.x, (q.x - p.x) * 0.75)
	return Rect2(m - s * 0.5, s)


func _process(dt: float) -> void:
	if not rijden:
		return
	_meters_en_lichten(dt)
	_deurcamera(dt)
	var trein := get_parent()
	var hier: Dictionary = _cab[trein.bezet]
	_dmi = hier["dmi"]
	for nr in _cab:
		_cab[nr]["tekst"].visible = nr == get_parent().bezet
	var _hendel: Node3D = hier["hendel"]
	var _lamp: StandardMaterial3D = hier["lamp"]
	var _tekst: Label3D = hier["tekst"]
	# naar voren = gas, naar je toe = remmen
	_hendel.rotation = Vector3(0, lerp_angle(_hendel.rotation.y, -rijden.hendel * 0.0045, minf(1.0, dt * 12.0)), 0)
	# de echte DMI: zijn beeld staat op het scherm; komt er geen beeld, dan ligt de webview eroverheen
	if rijden.beeld_dmi:
		if not _scherm:
			_scherm = _beeldmat(rijden.beeld_dmi)
		_scherm.albedo_texture = rijden.beeld_dmi
	if rijden.webview or _scherm:
		for nr in _cab:
			_cab[nr]["dmi"].material_override = _scherm if _scherm and rijden.op_scherm() and nr == trein.bezet else _zwart
	var aan: bool = rijden.ack and fmod(Time.get_ticks_msec() / 500.0, 2.0) < 1.0
	_lamp.emission_enabled = aan
	var kracht := "nul"
	if rijden.hendel > 0:
		kracht = "tractie %d%%" % rijden.hendel
	elif rijden.hendel < 0:
		kracht = "rem %d%%" % -rijden.hendel
	var F = rijden.Fase
	_tekst.text = "%s%s\n%s – %s\n\nDeuren  %s\nStroomafnemer  %s\nSpanning  %s\nHendel  %s\n\nNog %s km%s" % [rijden.lijn, "   " + rijden.rijweg.tijd() if rijden.rijweg else "", rijden.van, rijden.naar,
		"sluiten" if rijden.fase == F.DEUREN else ("%d open" % trein.deuren_open() if trein.deuren_open() else ("vrijgegeven" if trein.deuren.any(func(d): return d["vrij"]) else "dicht")),
		"op" if rijden.pp > 0.95 else ("neer" if rijden.pp < 0.05 else "beweegt"),
		("%d kV" % rijden.kv) if not (rijden.wissel_kv and int(rijden.wissel_kv["ph"]) == 1) else "0 kV", kracht,
		_km(maxf(0.0, rijden.stopbord - rijden.pos)), "\nNOODREM" if rijden.noodrem else ("\nKOPPELING UIT" if trein.koppeling_uit() else "")]


static func _km(m: float) -> String:
	return ("%.1f" % (m / 1000.0)).replace(".", ",")
