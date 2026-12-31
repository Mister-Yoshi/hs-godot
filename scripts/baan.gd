@tool
extends RefCounted
## HS Godot: de ligging van de baan. Alles in de game rekent LANGS het spoor (x = meters langs de route, y = links),
## precies zoals HS Net en de DMI; dit script zegt waar dat in de wereld ligt als de baan bochten heeft.
## De bochten staan in het ritbestand (tools/hsroute.mjs --haltes): [a, b, k = 1/straal (+ = linksom), o = lengte van de overgangsboog].
## Er wordt in dubbele precisie gerekend: na 130 km klopt het spoor nog op de millimeter.

const STAP := 10.0
const VOOR := 4000.0          # zoveel baan voor het begin en na het eind

var bogen: Array = []
var _x := PackedFloat64Array()
var _y := PackedFloat64Array()
var _h := PackedFloat64Array()
var _k := PackedFloat64Array()
var lengte := 0.0


func _init(b := [], l := 0.0, begin := PackedFloat64Array([0.0, 0.0, 0.0])) -> void:
	bogen = b
	if l <= 0.0:                  # baan_om.gd en baan_rit.gd rekenen met de baan van een ander
		return
	lengte = l
	var n := int((l + 2.0 * VOOR) / STAP) + 2
	for a in [_x, _y, _h, _k]:
		a.resize(n)
	for i in n:
		_k[i] = 0.0
	for q in bogen:
		for i in range(maxi(0, int((q["a"] + VOOR) / STAP)), mini(n - 1, int((q["b"] + VOOR) / STAP) + 2)):
			var s: float = i * STAP - VOOR
			_k[i] += q["k"] * clampf(minf(s - q["a"], q["b"] - s) / q["o"], 0.0, 1.0)
	var o := int(VOOR / STAP)      # begin van de rit = oorsprong, recht vooruit
	_x[o] = begin[0]
	_y[o] = begin[1]
	_h[o] = begin[2]
	for i in range(o + 1, n):
		_h[i] = _h[i - 1] + (_k[i - 1] + _k[i]) * 0.5 * STAP
		var m := _h[i - 1] + (_k[i - 1] * 3.0 + _k[i]) * 0.125 * STAP
		_x[i] = _x[i - 1] + cos(m) * STAP
		_y[i] = _y[i - 1] + sin(m) * STAP
	for i in range(o - 1, -1, -1):
		_h[i] = _h[i + 1] - (_k[i + 1] + _k[i]) * 0.5 * STAP
		var m := _h[i + 1] - (_k[i + 1] * 3.0 + _k[i]) * 0.125 * STAP
		_x[i] = _x[i + 1] - cos(m) * STAP
		_y[i] = _y[i + 1] - sin(m) * STAP


func _i(s: float) -> int:
	return clampi(int((s + VOOR) / STAP), 0, _x.size() - 2)


## Richting van de baan (rad, linksom) op s.
func richting(s: float) -> float:
	var i := _i(s)
	var d := s - (i * STAP - VOOR)
	return _h[i] + _k[i] * d + (_k[i + 1] - _k[i]) * d * d / (2.0 * STAP)


func kromming(s: float) -> float:
	var i := _i(s)
	return lerpf(_k[i], _k[i + 1], clampf((s - (i * STAP - VOOR)) / STAP, 0.0, 1.0))


## Is de baan hier helemaal recht?
func recht(a: float, b: float) -> bool:
	for q in bogen:
		if q["b"] > a and q["a"] < b:
			return false
	return true


## Plek in de wereld (dubbele precisie): [x, y links, richting].
func plek(s: float, y := 0.0) -> PackedFloat64Array:
	var i := _i(s)
	var d := s - (i * STAP - VOOR)
	var h := richting(s)
	var m := _h[i] + _k[i] * d * 0.5
	return PackedFloat64Array([_x[i] + cos(m) * d - sin(h) * y, _y[i] + sin(m) * d + cos(h) * y, h])


## Transform van het spoorstelsel op (s, y, z), gezien vanuit een ander punt `van` (uit plek()); draai = ook de richting ervan aftrekken.
func transform(s: float, y: float, z: float, van: PackedFloat64Array, draai := false) -> Transform3D:
	var q := plek(s, y)
	var dx := q[0] - van[0]
	var dy := q[1] - van[1]
	if not draai:
		return Transform3D(Basis(Vector3.UP, q[2]), Vector3(dx, z, -dy))
	var c := cos(van[2])
	var n := sin(van[2])
	return Transform3D(Basis(Vector3.UP, q[2] - van[2]), Vector3(dx * c + dy * n, z, -(dy * c - dx * n)))


## Buigt dingen die langs een rechte lijn gemaakt zijn (lokale x = s − begin) mee met de baan.
class Bocht extends RefCounted:
	var baan
	var begin := 0.0
	var van: PackedFloat64Array
	var recht := false
	var om := false             # station een halve slag gedraaid (gewest.gd)

	func _init(b, s: float, a: float, e: float) -> void:
		baan = b
		begin = s
		van = b.plek(s)
		recht = b.recht(a, e)

	func t(q: Transform3D) -> Transform3D:
		if recht:
			return q
		return baan.transform(begin + q.origin.x, 0.0, 0.0, van, true) * Transform3D(q.basis, Vector3(0, q.origin.y, q.origin.z))

	func p(q: Vector3) -> Vector3:
		if recht:
			return q
		return baan.transform(begin + q.x, 0.0, 0.0, van, true) * Vector3(0, q.y, q.z)

	## Plek in de wereld, voor heuvels en bossen die los van de baan liggen.
	func wereld(x: float, y: float) -> Vector2:
		var w: PackedFloat64Array = baan.plek(begin - 202.0 - x, -4.5 - y) if om else baan.plek(begin + x, y)
		return Vector2(w[0], w[1])
