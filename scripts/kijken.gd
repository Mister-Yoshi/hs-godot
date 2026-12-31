extends Node3D
## HS Godot: kijken. C wisselt tussen de bok (cabine) en het perron; met de rechtermuisknop ingedrukt kijk je rond.
## Muiswiel = inzoomen. Esc = stoppen.

@export var bok: Camera3D
@export var perron: Camera3D
@export var info: Label
@export var plek := "Rutledge Centraal · spoor 8 · ochtend 07:42"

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
	c.make_current()
	_yaw = 0.0
	_pitch = 0.0
	c.basis = _basis[c]
	if info:
		var waar := "op de bok" if c == bok else "op het perron"
		info.text = "%s · je kijkt %s\nC = andere camera · rechtermuisknop = rondkijken · muiswiel = zoomen · H = hoorn · P = stroomafnemer · G = geluid · O = deuren · K = koppeling · E = opstaan · V = DMI in dashboard of los" % [plek, waar]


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
