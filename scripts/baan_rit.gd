@tool
extends "res://scripts/baan.gd"
## De baan van een hele rit: de baanvakken van de kaart achter elkaar. s loopt door van het eerste tot het laatste station.

var delen: Array = []         # [vanaf s, baan]


func _init(d := [], l := 0.0) -> void:
	super()
	delen = d
	lengte = l


func _deel(s: float) -> int:
	var i := delen.size() - 1
	while i > 0 and s < delen[i][0]:
		i -= 1
	return i


func richting(s: float) -> float:
	var d: Array = delen[_deel(s)]
	return d[1].richting(s - d[0])


func kromming(s: float) -> float:
	var d: Array = delen[_deel(s)]
	return d[1].kromming(s - d[0])


func recht(a: float, b: float) -> bool:
	for i in range(_deel(a), _deel(b) + 1):
		var b1: float = delen[i + 1][0] if i + 1 < delen.size() else INF
		if not delen[i][1].recht(maxf(a, delen[i][0]) - delen[i][0], minf(b, b1) - delen[i][0]):
			return false
	return true


func plek(s: float, y := 0.0) -> PackedFloat64Array:
	var d: Array = delen[_deel(s)]
	return d[1].plek(s - d[0], y)
