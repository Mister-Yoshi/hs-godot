extends Node3D
## HS Godot: uitstappen en rondlopen. E bij stilstand = uitstappen naast de cabine, E bij de cabine = weer instappen.
## E bij een poortje = kaart voorhouden, E bij een automaat = kaartje halen, K = HS-Kaart pakken of wegstoppen.
## Muis = kijken, WASD of pijlen = lopen, Shift = rennen, spatie = springen, Esc = muis los (klik = weer vast).

const LOOP := 1.7             # m/s, wandelen
const REN := 5.2
const OOG := 1.68
const DEUR := -7.6            # cabinedeur, meter achter de neus

@export var rijden: Node
@export var route: Node3D
@export var kijken: Node3D
@export var bok: Camera3D
@export var info: Label

var te_voet := false
var plek := Vector3.ZERO       # x, y (links), z van je voeten
var _snel := Vector2.ZERO
var _val := 0.0
var _op_grond := true
var _yaw := 0.0
var _pitch := 0.0
var _stap := 0.0
var _voet := 0
var _cam: Camera3D
var _geluid := {}
var _tip: Label
var _oude_tekst := ""
var hs_kaart := true          # personeel: HS-Kaart op zak. Uit = reiziger, dan heb je een kaartje nodig
var kaartje := false
var _hand: MeshInstance3D
var _hand_m := {}
var _hand_op := 0.0
var _scan_t := 0.0
var _melding := ""
var _melding_t := 0.0


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 72.0
	_cam.near = 0.06
	_cam.far = 9000.0
	add_child(_cam)
	var q := QuadMesh.new()
	q.size = Vector2(0.0856, 0.054)
	_hand = MeshInstance3D.new()
	_hand.mesh = q
	_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand.visible = false
	_cam.add_child(_hand)
	for n in ["stap_steen", "stap_gras", "kaartje"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://geluid/%s.wav" % n)
		p.volume_db = -17.0
		p.max_polyphony = 3
		add_child(p)
		_geluid[n] = p
	_tip = Label.new()
	_tip.add_theme_font_size_override("font_size", 22)
	_tip.add_theme_constant_override("outline_size", 8)
	_tip.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.09, 0.9))
	_tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.position.y -= 70.0
	if info:
		info.get_parent().add_child.call_deferred(_tip)


## Plek naast de cabinedeur, `kant` +1 = links van de trein, −1 = rechts; in routematen.
func deur(kant: float, ver := 2.35) -> Vector3:
	var g: Vector3 = rijden.trein.to_global(Vector3(DEUR, 0.0, -kant * ver))
	return Vector3(g.x, -g.z, g.y)


func kan_uit() -> bool:
	return not te_voet and rijden.v < 0.5 and rijden.fase != rijden.Fase.DEUREN and rijden.fase != rijden.Fase.LADEN or _zonder_dmi()


## Zonder de DMI (add-on ontbreekt) staat de trein altijd stil: dan kun je ook gewoon rondlopen.
func _zonder_dmi() -> bool:
	return not te_voet and rijden.webview == null and rijden.v < 0.5


func uitstappen() -> bool:
	if not kan_uit():
		return false
	var w = route.wereld
	# liefst aan de kant van het perron, anders links van de trein
	var kant := 1.0
	for k in [1.0, -1.0]:
		var d := deur(k)
		if w.hoogte(d.x, d.y, 1.0) > 0.5:
			kant = k
			break
	plek = deur(kant)
	plek.z = w.hoogte(plek.x, plek.y, 1.0)
	if rijden.fase == rijden.Fase.RIJDEN and rijden.hendel > -100:   # onderweg: eerst de rem erop
		rijden.hendel = -100
		rijden.stuur({"hs3d": "lv", "lv": -1.0})
	te_voet = true
	rijden.te_voet = true
	kijken.actief = false
	_snel = Vector2.ZERO
	_val = 0.0
	# van de trein af kijken, een beetje naar voren
	_yaw = -PI / 2 + kant * 0.9
	_pitch = 0.0
	_zet_camera()
	_cam.make_current()
	if rijden.webview and rijden.webview.has_method("focus_parent"):
		rijden.webview.call("focus_parent")   # toetsen naar Godot, niet naar de DMI
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if info:
		_oude_tekst = info.text
		info.text = "Te voet · muis = kijken · WASD = lopen · Shift = rennen · spatie = springen\nE = instappen, kaart scannen of kaartje halen · K = HS-Kaart · Esc = muis los"
	return true


func bij_deur() -> bool:
	for k in [1.0, -1.0]:
		var d := deur(k)
		if Vector2(d.x - plek.x, d.y - plek.y).length() < 2.6 and absf(plek.z) < 2.5:
			return true
	return false


func instappen() -> bool:
	if not te_voet or not bij_deur():
		return false
	te_voet = false
	rijden.te_voet = false
	kijken.actief = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	kijken._zet(bok)
	return true


func _zet_camera() -> void:
	_cam.global_position = Vector3(plek.x, plek.z + OOG, -plek.y)
	_cam.global_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)


## Staat hier de trein? In het stelsel van de trein zelf, dus ook goed in de wissels.
func _trein(x: float, y: float, z: float) -> bool:
	var q: Vector3 = rijden.trein.to_local(Vector3(x, z, -y))
	return q.x < 0.4 and q.x > -rijden.trein_lengte - 0.4 and absf(q.z) < 1.78 and z < 3.6


## Eén stap van de simulatie. `wil` = gewenste richting (vooruit, rechts), lengte hoogstens 1.
func loop(dt: float, wil: Vector2, rennen: bool, spring: bool) -> void:
	var w = route.wereld
	var v := wil.limit_length(1.0) * (REN if rennen else LOOP)
	# kijkrichting: yaw 0 = −z in Godot = links van het spoor
	var vooruit := Vector2(-sin(_yaw), cos(_yaw))
	var rechts := Vector2(cos(_yaw), sin(_yaw))
	var doel := vooruit * v.x + rechts * v.y
	doel.y = doel.y
	_snel = _snel.lerp(doel, minf(1.0, dt * (11.0 if _op_grond else 2.0)))
	if spring and _op_grond:
		_val = 4.6
		_op_grond = false
	for as_ in 2:     # per richting apart: dan glijd je langs een muur
		var n := plek
		n[as_] += _snel[as_] * dt
		if w.vast(n.x, n.y, n.z) or _trein(n.x, n.y, n.z) or w.mensen.any(func(q): return q.raak(Vector2(plek.x, plek.y), Vector2(n.x, n.y), plek.z)):
			# zit je al ergens in, dan mag je er wel uit
			if not (w.vast(plek.x, plek.y, plek.z) or _trein(plek.x, plek.y, plek.z)):
				_snel[as_] = 0.0
				continue
		plek = n
	var h: float = w.hoogte(plek.x, plek.y, plek.z)
	if not _op_grond or plek.z > h + 0.5:
		_val -= 12.0 * dt
		plek.z += _val * dt
		_op_grond = false
		if plek.z <= h:
			plek.z = h
			_val = 0.0
			_op_grond = true
			_voetstap(1.0)
	else:
		plek.z = lerpf(plek.z, h, minf(1.0, dt * 14.0))   # traptreden vloeiend
	if _op_grond and _snel.length() > 0.3:
		_stap += _snel.length() * dt
		if _stap > (1.25 if rennen else 0.78):
			_stap = 0.0
			_voetstap(0.0)


func _voetstap(extra: float) -> void:
	var w = route.wereld
	var hard: bool = plek.z > w.land.hoogte(plek.x, plek.y) + 0.08 if w.land else true
	var p: AudioStreamPlayer = _geluid["stap_steen" if hard else "stap_gras"]
	p.volume_db = -17.0 + extra * 5.0
	_voet += 1
	p.pitch_scale = randf_range(0.93, 1.05) * (1.0 if _voet % 2 == 0 else 0.95)
	p.play()


## De poortjes in de buurt, of null.
func poortje():
	for q in route.wereld.poortjes:
		if q.dichtbij(plek):
			return q
	return null


func bij_automaat() -> bool:
	return route.wereld.automaten.any(func(a): return Vector2(a.x - plek.x, a.y - plek.y).length() < 1.6 and absf(a.z - plek.z) < 1.0)


func zeg(t: String, sec := 3.0) -> void:
	_melding = t
	_melding_t = sec


## E te voet: wat er het dichtst bij je is.
func gebruik() -> String:
	if bij_deur() and instappen():
		return "instappen"
	var q = poortje()
	if q:
		var uit: String = q.scan(plek, hs_kaart or kaartje)
		_scan_t = 0.5 if hs_kaart or kaartje else 0.0
		if uit == "kaart":
			zeg("Geen geldig kaartje. Haal er een bij de automaat in de hal, of pak je HS-Kaart (K)")
		elif uit == "kant":
			zeg("Dit poortje is alleen voor de andere kant op")
		return uit
	if bij_automaat():
		if hs_kaart:
			zeg("Niet nodig: je hebt je HS-Kaart op zak")
			return ""
		if kaartje:
			zeg("Je hebt al een kaartje")
			return ""
		kaartje = true
		_geluid["kaartje"].play()
		zeg("Kaartje uit de automaat. Houd het voor een poortje")
		return "kaartje"
	return ""


func wissel_kaart() -> void:
	hs_kaart = not hs_kaart
	zeg("HS-Kaart gepakt: je loopt als personeel" if hs_kaart else "HS-Kaart weggestopt: je loopt als reiziger")


## Kaart of kaartje in je hand: komt omhoog bij een poortje en gaat naar voren als je scant.
func _toon_hand(dt: float) -> void:
	var heeft := hs_kaart or kaartje
	_scan_t = maxf(0.0, _scan_t - dt)
	_hand_op = move_toward(_hand_op, 1.0 if heeft and (poortje() != null or _scan_t > 0.0 or (_melding_t > 0.0 and _melding.contains("epakt"))) else 0.0, dt * 4.0)
	_hand.visible = _hand_op > 0.01
	if not _hand.visible:
		return
	var fr: bool = route.R.get("dmi", {}).get("lang", "nl") == "fr"
	var n := ("hs-kaart" if hs_kaart else "kaartje") + ("-fr" if fr else "")
	if not _hand_m.has(n):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://borden/%s.png" % n)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.roughness = 0.35
		m.no_depth_test = true             # steekt niet in de zuil van het poortje
		m.render_priority = 10
		m.emission_enabled = true          # ook in een donkere hal te lezen
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.35
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_hand_m[n] = m
	_hand.material_override = _hand_m[n]
	_hand.scale = Vector3.ONE if hs_kaart else Vector3(1.0, 0.74, 1.0)
	var o := smoothstep(0.0, 1.0, _hand_op)
	var s := sin(PI * clampf(_scan_t / 0.5, 0.0, 1.0))
	_hand.position = Vector3(0.10, lerpf(-0.22, -0.075, o) - s * 0.03, -0.20 - s * 0.09)
	_hand.rotation = Vector3(-0.35 - s * 0.5, -0.18, 0.06)


func _process(dt: float) -> void:
	route.wereld.speler = Vector2(plek.x, plek.y) if te_voet else Vector2(1e6, 0)
	for q in route.wereld.poortjes:
		q.stap(dt, plek if te_voet else Vector3(1e6, 0, 0))
	if not te_voet:
		_tip.text = "E = uitstappen" if kan_uit() and get_viewport().get_camera_3d() == bok else ""
		return
	var wil := Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		wil.x = float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
		wil.y = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	loop(minf(dt, 0.05), wil, Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_SPACE))
	_zet_camera()
	_toon_hand(dt)
	_melding_t -= dt
	if _melding_t > 0.0:
		_tip.text = _melding
	elif bij_deur():
		_tip.text = "E = instappen"
	elif poortje() != null:
		_tip.text = "E = HS-Kaart scannen" if hs_kaart else ("E = kaartje scannen" if kaartje else "Je hebt een kaartje nodig · K = HS-Kaart pakken")
	elif bij_automaat() and not hs_kaart and not kaartje:
		_tip.text = "E = kaartje halen"
	else:
		_tip.text = ""


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_E:
		if te_voet:
			gebruik()
		else:
			uitstappen()
		get_viewport().set_input_as_handled()
		return
	if not te_voet:
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_K:
		wissel_kaart()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = wrapf(_yaw - e.relative.x * 0.0024, -PI, PI)
		_pitch = clampf(_pitch - e.relative.y * 0.0024, -1.45, 1.45)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
