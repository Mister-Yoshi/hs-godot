extends Node3D
## HS Godot: kijken. C wisselt tussen de bok (cabine) en het perron; met de rechtermuisknop ingedrukt kijk je rond.
## Muiswiel = inzoomen. Esc = stoppen.

@export var bok: Camera3D
@export var perron: Camera3D
@export var info: Label
@export var plek := "Rutledge Centraal · spoor 8 · ochtend 07:42"

## Alleen bij een lange rit: de perroncamera gaat mee naar waar de trein is.
@export var route: Node3D
@export var rijden: Node

var _buiten := Vector3.ZERO  # plek van de perroncamera langs de route: x, y links, z hoog
var actief := true          # uit als je te voet bent (scripts/lopen.gd)
var _yaw := 0.0
var _pitch := 0.0
var _basis := {}


func _ready() -> void:
	for c in [bok, perron]:
		if c:
			_basis[c] = c.basis
	_zet(bok)


func _zet(c: Camera3D) -> void:
	if not c:
		return
	if c == perron and route and route.stroom:
		_plaats_buiten()
	c.make_current()
	_yaw = 0.0
	_pitch = 0.0
	c.basis = _basis[c]
	if info:
		var waar := "op de bok" if c == bok else "op het perron"
		info.text = "%s · je kijkt %s\nC = andere camera · rechtermuisknop = rondkijken · muiswiel = zoomen\nH = hoorn · P = stroomafnemer · G = geluid · O = deuren · K = koppeling · U = tweede stel · Z = dagdeel · E = opstaan · V = DMI in dashboard of los%s" % [plek, waar, " · J = spring naar de volgende halte" if route and route.stroom else ""]


## Bij een station op het perron naast de kop van de trein, onderweg naast de baan een stuk verderop.
func _plaats_buiten() -> void:
	var x: float = rijden.pos
	for h in rijden.haltes:
		if absf(x - h["x"]) < 400.0:
			var y: float = rijden.spoor_y(h["x"])
			_buiten = Vector3(h["x"] + 32.0, y + (3.0 if h["id"] == "tc" else (4.15 if int(h["sp"]) % 2 == 0 else -4.15)), 2.35)
			return
	var vooruit: float = x + clampf(rijden.v * 1.4, 60.0, 500.0)
	_buiten = Vector3(vooruit, rijden.spoor_y(vooruit) + 9.0, 2.6)


func _process(_dt: float) -> void:
	if not route or not route.stroom or get_viewport().get_camera_3d() != perron:
		return
	var t: Transform3D = route.punt(_buiten.x, _buiten.y, _buiten.z)
	perron.global_transform = Transform3D(t.basis * _basis[perron] * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), t.origin)


func _unhandled_input(e: InputEvent) -> void:
	if not actief:
		return
	var c := get_viewport().get_camera_3d()
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_C:
			_zet(perron if c == bok else bok)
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
