extends Node3D
## HS Godot: kijken. Op de bok kijk je rond met de rechtermuisknop ingedrukt, en zoom je met het muiswiel. Esc = stoppen.
## C = vrije camera: die vlieg je zelf, waar je maar wilt. Te voet zit hij in dezelfde toets (lopen.gd): eigen ogen, jezelf, vrij.
## Muis = kijken, WASD = vliegen, Q en E = omlaag en omhoog, Shift = sneller, muiswiel = snelheid, L = meerijden met de trein of los.
## De pijltjes en de andere toetsen blijven voor de trein: je kunt gewoon doorrijden terwijl je kijkt.

@export var bok: Camera3D
@export var perron: Camera3D     # beginplek van de vrije camera in een vaste scène
@export var info: Label
@export var plek := "Rutledge Centraal · spoor 8 · ochtend 07:42"
@export var route: Node3D
@export var rijden: Node

const VER := 2600.0          # verder van de trein staat er geen wereld
var actief := true           # uit als je te voet bent (scripts/lopen.gd)
var vrij := false            # de vrije camera is aan
var mee := true              # hij rijdt mee met de trein
var vaart := 14.0            # m/s, met het muiswiel
var _cam: Camera3D
var _terug: Camera3D         # welke camera er voor de vrije camera was
var _yaw := 0.0
var _pitch := 0.0
var _basis := {}
var _lok := Vector3.ZERO     # mee: plek gezien vanaf de trein
var _w := [0.0, 0.0, 0.0]    # los: plek op de kaart (dubbele precisie), en de hoogte
var _h0 := 0.0               # richting van de trein, om mee te draaien in een bocht
var _snel := Vector3.ZERO


func _ready() -> void:
	if not rijden:
		rijden = get_parent().get_node_or_null("Rijden")
	if not route:
		route = get_parent().get_node_or_null("Route")
	for c in [bok, perron]:
		if c:
			_basis[c] = c.basis
	_cam = Camera3D.new()
	_cam.name = "Vrije camera"
	_cam.fov = 65.0
	_cam.near = 0.08
	_cam.far = 9000.0
	add_child(_cam)
	_zet(bok)


func _zet(c: Camera3D) -> void:
	if not c:
		return
	c.make_current()
	_yaw = 0.0
	_pitch = 0.0
	c.basis = _basis[c]
	if info:
		info.text = "%s · je zit op de bok\nC = vrije camera · rechtermuisknop = rondkijken · muiswiel = zoomen\nH = hoorn · P = stroomafnemer · G = geluid · O = deuren · K = koppeling · U = tweede stel · Z = dagdeel · E = opstaan · V = DMI in dashboard of los%s" % [plek, " · J = spring naar de volgende halte" if route and route.stroom else ""]


func hint() -> String:
	return "WASD = vliegen · QE = omlaag en omhoog · Wiel = %d km/h · L = %s · C = terug" % [roundi(vaart * 3.6), "loslaten" if mee else "meerijden"]


## De trein als vast punt: het midden van de trein, in zijn eigen richting.
func _trein() -> Transform3D:
	var x: float = rijden.pos - rijden.bouw_van - rijden.lang() * 0.5
	return route.punt(x, rijden.spoor_y(x + rijden.bouw_van), 0.0)


func _oorsprong() -> Vector2:
	return Vector2(route.stroom.O[0], route.stroom.O[1]) if route.stroom else Vector2.ZERO


func vlieg(aan: bool) -> void:
	if aan == vrij:
		return
	vrij = aan
	rijden.vrije_camera = aan
	if not aan:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if actief else Input.MOUSE_MODE_CAPTURED
		if is_instance_valid(_terug):
			_terug.make_current()
		return
	_terug = get_viewport().get_camera_3d()
	var t := _trein()
	_h0 = t.basis.get_euler().y
	# begin schuin voor de kop, met de trein in beeld; te voet waar je zelf kijkt
	var p: Vector3
	if actief or not _terug:
		p = t * Vector3(rijden.lang() * 0.5 + 34.0, 6.5, -13.0)
		_kijk_naar(p, t * Vector3(rijden.lang() * 0.5 - 22.0, 2.4, 0.0))
	else:
		p = _terug.global_position + _terug.global_basis * Vector3(0, 0.6, 1.5)
		var e := _terug.global_basis.get_euler()
		_yaw = e.y
		_pitch = e.x
	mee = actief
	_onthoud(p, t)
	_snel = Vector3.ZERO
	_cam.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_zet_vrij(p)


func _kijk_naar(van: Vector3, naar: Vector3) -> void:
	var r := (naar - van).normalized()
	_yaw = atan2(-r.x, -r.z)
	_pitch = asin(r.y)


func _onthoud(p: Vector3, t: Transform3D) -> void:
	_lok = t.affine_inverse() * p
	var o := [0.0, 0.0] if not route.stroom else [route.stroom.O[0], route.stroom.O[1]]
	_w = [o[0] + p.x, o[1] - p.z, p.y]


func _zet_vrij(p: Vector3) -> void:
	_cam.global_transform = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), p)


func _process(dt: float) -> void:
	if not vrij:
		return
	var t := _trein()
	var h := t.basis.get_euler().y
	var p: Vector3
	if mee:
		p = t * _lok
		_yaw = wrapf(_yaw + wrapf(h - _h0, -PI, PI), -PI, PI)      # in een bocht draai je mee
	else:
		var o := [0.0, 0.0] if not route.stroom else [route.stroom.O[0], route.stroom.O[1]]
		p = Vector3(_w[0] - o[0], _w[2], o[1] - _w[1])
	_h0 = h
	var wil := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		wil = Vector3(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), 0, float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		wil = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * wil + Vector3.UP * (float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q)))
	vlieg_stap(p, t, wil.limit_length(1.0) * vaart * (4.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0), dt)


func vlieg_stap(p: Vector3, t: Transform3D, wil: Vector3, dt: float) -> void:
	_snel = _snel.lerp(wil, 1.0 - exp(-dt * 7.0))
	p += _snel * dt
	var af := p - t.origin
	var plat := Vector2(af.x, af.z)
	if plat.length() > VER:
		plat = plat.normalized() * VER
	p = t.origin + Vector3(plat.x, clampf(af.y, 0.25, 900.0), plat.y)
	_onthoud(p, t)
	_zet_vrij(p)


func _input(e: InputEvent) -> void:
	if not vrij:
		return
	var gebruikt := true
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = wrapf(_yaw - e.relative.x * 0.0022, -PI, PI)
		_pitch = clampf(_pitch - e.relative.y * 0.0022, -1.55, 1.55)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		vaart = minf(170.0, vaart * 1.25)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		vaart = maxf(0.6, vaart / 1.25)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.keycode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_L, KEY_C, KEY_ESCAPE]:
		if e.pressed and not e.echo:
			match e.keycode:
				KEY_L:
					mee = not mee
				KEY_C:
					vlieg(false)
				KEY_ESCAPE:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		gebruikt = false
	if gebruikt:
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if not actief or vrij:
		return
	var c := get_viewport().get_camera_3d()
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_C:
			vlieg(true)
		elif e.keycode == KEY_ESCAPE:
			get_tree().quit()
	elif e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and c:
		_yaw = clampf(_yaw - e.relative.x * 0.003, -2.0, 2.0)
		_pitch = clampf(_pitch - e.relative.y * 0.003, -0.8, 0.8)
		c.basis = _basis[c] * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	elif e is InputEventMouseButton and e.pressed and c:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			c.fov = maxf(20.0, c.fov - 3.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			c.fov = minf(90.0, c.fov + 3.0)
