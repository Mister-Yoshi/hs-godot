@tool
extends "res://scripts/baan.gd"
## Dezelfde baan, de andere kant op gereden. s = 0 is de neus van een trein die uit het laatste station terug vertrekt: 202 m voor het eind.

var _b
var _l := 0.0


func _init(b = null, l := 0.0) -> void:
	super()
	_b = b
	_l = l - 202.0
	lengte = l


func richting(s: float) -> float:
	return _b.richting(_l - s) + PI


func kromming(s: float) -> float:
	return -_b.kromming(_l - s)


func recht(a: float, b: float) -> bool:
	return _b.recht(_l - b, _l - a)


func plek(s: float, y := 0.0) -> PackedFloat64Array:
	var q: PackedFloat64Array = _b.plek(_l - s, -4.5 - y)
	q[2] += PI
	return q
