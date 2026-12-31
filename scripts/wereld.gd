@tool
extends RefCounted
## HS Godot: waar je kunt lopen. De bouwers (stations, landschap, bovenleiding) melden hier vloeren en obstakels;
## scripts/lopen.gd vraagt eraan. Maten zoals in het routebestand: x langs de route, y naar links, z omhoog.

const VAK := 16.0
const STAP := 0.45            # zo hoog stap je zonder te springen
const LANG := 1.75

var dx := 0.0                 # plek van x = 0 langs de route (stukken van een lange rit, stroom.gd)
var van := -INF               # van waar tot waar langs de route dit stuk of station geldt
var tot := INF
var om := false               # station een halve slag gedraaid (scripts/gewest.gd)
var via: Array = []           # zie lok()
var land                      # landschap.gd: hoogte van het terrein
var poortjes: Array = []      # poortjes.gd, met scan()
var zitplekken: Array = []    # [Vector2 (x, y), hoogte, draaiing]
var speler := Vector2(1e6, 0)  # waar de speler te voet is, voor de reizigers
var mensen: Array = []        # reizigers.gd per station
var automaten: Array = []     # Vector3 (x, y, z): waar je een kaartje kunt halen
var vloeren: Array = []       # [x0, x1, y0, y1, z bij x0, z bij x1]
var _blok: Array = []         # [x0, x1, y0, y1, z0, z1]
var _raster := {}


func vloer(x0: float, x1: float, y0: float, y1: float, z: float, z1 := NAN) -> void:
	vloeren.append([minf(x0, x1), maxf(x0, x1), minf(y0, y1), maxf(y0, y1), z, z if is_nan(z1) else z1])


func blok(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> Array:
	var b := [minf(x0, x1), maxf(x0, x1), minf(y0, y1), maxf(y0, y1), z0, z1]
	var i := _blok.size()
	_blok.append(b)
	for gx in range(floori((b[0] - 0.5) / VAK), floori((b[1] + 0.5) / VAK) + 1):
		for gy in range(floori((b[2] - 0.5) / VAK), floori((b[3] + 0.5) / VAK) + 1):
			var k := Vector2i(gx, gy)
			if not _raster.has(k):
				_raster[k] = []
			_raster[k].append(i)
	return b                  # b[4] (onderkant) mag later veranderen: zo gaat een poortje open


## Bank met twee zitplekken; t = plek van het bankmodel (rugleuning aan −z).
func bank(t: Transform3D) -> void:
	for d in [-0.48, 0.48]:
		var q := t * Vector3(d, 0, -0.02)
		zitplekken.append([Vector2(q.x, -q.z), q.y, t.basis.get_euler().y + PI])


func paal(x: float, y: float, r: float, z0 := -0.5, z1 := 6.0) -> void:
	blok(x - r, x + r, y - r, y + r, z0, z1)


## De vloer onder je: de hoogste die je vanaf hoogte z kunt betreden.
func hoogte(x: float, y: float, z: float) -> float:
	var h: float = land.hoogte(x, y) if land else -0.36
	if land and absf(y) < land.rand_bij(x, signf(y)) + 1.0:
		h = maxf(h, -0.16)    # ballast en grind tussen de sporen
	var gelegd := false
	for v in vloeren:
		if x >= v[0] and x <= v[1] and y >= v[2] and y <= v[3]:
			var q := lerpf(v[4], v[5], (x - v[0]) / maxf(0.001, v[1] - v[0]))
			if q <= z + STAP and (q > h or not gelegd):   # een gelegde vloer gaat voor grind en gras
				h = q
				gelegd = true
	return h


## Een vloer die te hoog is om op te stappen, werkt als een muur (perronrand vanaf het spoor).
func _rand(x: float, y: float, z: float) -> bool:
	for v in vloeren:
		if v[4] < 2.0 and v[5] < 2.0 and x >= v[0] and x <= v[1] and y >= v[2] and y <= v[3] and lerpf(v[4], v[5], (x - v[0]) / maxf(0.001, v[1] - v[0])) > z + STAP:
			return true
	return false


func vast(x: float, y: float, z: float, r := 0.32) -> bool:
	if _rand(x, y, z):
		return true
	for i in _raster.get(Vector2i(floori(x / VAK), floori(y / VAK)), []):
		var b: Array = _blok[i]
		if x > b[0] - r and x < b[1] + r and y > b[2] - r and y < b[3] + r and z + LANG > b[4] and z + 0.35 < b[5]:
			return true
	return false


func automaat(p: Vector3) -> bool:
	return automaten.any(func(a): return Vector2(a.x - p.x, a.y - p.y).length() < 1.6 and absf(a.z - p.z) < 1.0)


## Plek langs de route -> eigen maten van dit stuk of station.
func lok(x: float, y: float) -> Vector2:
	if via:                       # [baan van jouw rit, begin van dit stuk]: jouw spoor buigt hier af van het rechte stuk
		var q: PackedFloat64Array = via[0].plek(x, y)
		var o: PackedFloat64Array = via[1]
		var a: float = q[0] - o[0]
		var b: float = q[1] - o[1]
		return Vector2(a * cos(o[2]) + b * sin(o[2]), b * cos(o[2]) - a * sin(o[2]))
	return Vector2(dx - 202.0 - x, -4.5 - y) if om else Vector2(x - dx, y)
