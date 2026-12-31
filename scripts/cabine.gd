extends Node3D
## HS Godot: de cabine van de Nimbus. De cabine zelf is die van de site (in modellen/nimbus.glb); hier komt er leven in:
## de echte DMI (webview) op het DMI-scherm, de tractiehendel, het treinscherm en het bevestigingslampje.

@export var rijden: Node
@export var bok: Camera3D

var _dmi: MeshInstance3D
var _maat := Vector2(0.36, 0.27)
var _hendel: Node3D
var _lamp: StandardMaterial3D
var _tekst: Label3D
var _zwart: StandardMaterial3D


func _ready() -> void:
	var t := get_parent()
	_dmi = t.find_child("Rijtuig_1_Cabine_DMI_Beeld", true, false)
	_hendel = t.find_child("Rijtuig_1_Cabine_Hendel", true, false)
	var a := _dmi.mesh.get_aabb().size
	_maat = Vector2(a.x, a.y)
	var knop: MeshInstance3D = t.find_child("Rijtuig_1_Cabine_Knop_3", true, false)
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.32, 0.24, 0.03)
	_lamp.emission = Color(1.0, 0.7, 0.05)
	_lamp.emission_energy_multiplier = 3.0
	knop.material_override = _lamp
	# treinscherm: het vaste plaatje van de site maakt plaats voor de echte stand
	var s: MeshInstance3D = t.find_child("Rijtuig_1_Cabine_Treinscherm_Beeld", true, false)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("0b1224")
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.material_override = m
	_zwart = m
	_tekst = Label3D.new()
	_tekst.font = load("res://fonts/Outfit-Bold.ttf")
	_tekst.font_size = 40
	_tekst.pixel_size = 0.00036
	_tekst.outline_size = 0
	_tekst.modulate = Color("eef3fc")
	_tekst.shaded = false
	_tekst.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_tekst.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tekst.position = Vector3(-_maat.x * 0.46, _maat.y * 0.45, 0.002)
	_tekst.visibility_range_end = 6.0
	s.add_child(_tekst)
	# zacht licht op de lessenaar en in de cabine
	for q in [[Vector3(-6.9, 3.45, 0), 0.55, 4.0], [Vector3(-5.5, 2.75, 0), 0.16, 1.4]]:
		var l := OmniLight3D.new()
		l.position = q[0]
		l.light_color = Color(1.0, 0.95, 0.88)
		l.light_energy = q[1]
		l.light_specular = 0.15
		l.omni_range = q[2]
		l.distance_fade_enabled = true
		l.distance_fade_begin = 25.0
		add_child(l)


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
	# naar voren = gas, naar je toe = remmen
	_hendel.rotation = Vector3(0, lerp_angle(_hendel.rotation.y, -rijden.hendel * 0.0045, minf(1.0, dt * 12.0)), 0)
	if rijden.webview and not _dmi.material_override:
		_dmi.material_override = _zwart      # de echte DMI ligt eroverheen, het plaatje mag weg
	var aan: bool = rijden.ack and fmod(Time.get_ticks_msec() / 500.0, 2.0) < 1.0
	_lamp.emission_enabled = aan
	var trein := get_parent()
	var kracht := "nul"
	if rijden.hendel > 0:
		kracht = "tractie %d%%" % rijden.hendel
	elif rijden.hendel < 0:
		kracht = "rem %d%%" % -rijden.hendel
	var F = rijden.Fase
	_tekst.text = "%s\n%s – %s\n\nDeuren  %s\nStroomafnemer  %s\nSpanning  %s\nHendel  %s\n\nNog %s km%s" % [rijden.lijn, rijden.van, rijden.naar,
		"sluiten" if rijden.fase == F.DEUREN else ("%d open" % trein.deuren_open() if trein.deuren_open() else ("vrijgegeven" if trein.deuren.any(func(d): return d["vrij"]) else "dicht")),
		"op" if rijden.pp > 0.95 else ("neer" if rijden.pp < 0.05 else "beweegt"),
		("%d kV" % rijden.kv) if not (rijden.wissel_kv and int(rijden.wissel_kv["ph"]) == 1) else "0 kV", kracht,
		_km(maxf(0.0, rijden.stopbord - rijden.pos)), "\nNOODREM" if rijden.noodrem else ("\nKOPPELING UIT" if trein.koppeling_uit() else "")]


static func _km(m: float) -> String:
	return ("%.1f" % (m / 1000.0)).replace(".", ",")
