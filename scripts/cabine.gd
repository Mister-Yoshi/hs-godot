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
	for nr in [1, 8]:
		_cab[nr] = _maak(nr)
	_dmi = _cab[1]["dmi"]
	var a := _dmi.mesh.get_aabb().size
	_maat = Vector2(a.x, a.y)
	if _gsmr:
		gsmr_beeld(_gsmr)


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
