extends Node3D
## HS Godot: de treinen die in het Technicentre staan (rijweg.gd, vloot): lichte modellen van de site, en de borstels van de wasstraat.

const Gewest := preload("res://scripts/gewest.gd")
const Verkeer := preload("res://scripts/verkeer.gd")

var baas                       # rijweg.gd
var plek := {}                 # R["extra"]: {x, om, mid}
var staan: Array = []          # [spoor, soort, nummer, bakken, lengte, knoop]
var _O
var _maten := {}
var _tel := 0.0


func begin(r, extra: Dictionary) -> void:
	baas = r
	plek = extra
	_maten = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/verkeer/maten.json"))
	_process(0.0)


## Vaste ligging (x van de stad af, y) naar plek langs de rit.
func langs(c: float, y: float) -> Vector2:
	return Vector2(plek["x"] - c - 202.0, -4.5 - y) if plek["om"] else Vector2(plek["x"] + c, y)


func _process(dt: float) -> void:
	var af := absf(baas.rijden.pos - plek["mid"])
	if staan.is_empty() and af < 3200.0:
		_maak()
	elif not staan.is_empty() and af > 3900.0:
		for s in staan:
			s[5].queue_free()
		staan.clear()
	if staan and not is_same(_O, baas.route.stroom.O):
		_O = baas.route.stroom.O
		for s in staan:
			_zet(s)
	# borstels draaien als er een trein in de wasstraat staat
	var y: float = Gewest.TC_Y[2]
	var a := langs(1474.0, y)
	var b := langs(1538.0, y)
	var in_was: bool = baas.route.R.has("rang") and absf(baas.rijden.spoor_y(a.x) - a.y) < 0.5 and baas.rijden.pos > minf(a.x, b.x) and baas.rijden.pos - baas.rijden.lang() < maxf(a.x, b.x)
	if in_was:
		for n in get_tree().get_nodes_in_group("borstel"):
			n.rotate_y(dt * 7.0 * n.get_meta("kant"))


func _maak() -> void:
	for sp in baas.vloot:
		var mt: String = baas.vloot[sp][0]
		var bak := []
		var g: Node3D
		var m: Dictionary
		if _maten.has(mt):
			m = _maten[mt]
			g = load("res://modellen/verkeer/%s.glb" % m.get("bestand", mt)).instantiate()
			Verkeer._lichter(g)
			add_child(g)
			for i in m["bakken"].size():
				bak.append([g.find_child("Bak_%d" % (i + 1), true, false), m["bakken"][i][0], m["bakken"][i][1], Transform3D.IDENTITY])
		else:                                  # van deze soort is er geen licht model: het volle, zonder wat je van buiten niet ziet
			m = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/treinen/%s.json" % mt))
			g = load("res://modellen/treinen/%s.glb" % mt).instantiate()
			for n in ["Stoelen", "Rijtuig_*_Interieur", "Rijtuig_*_Cabine"]:
				for q in g.find_children(n, "", true, false):
					q.free()
			Verkeer._lichter(g)
			add_child(g)
			for r in m["rijtuigen"]:
				var n: Node3D = g.find_child("Rijtuig_%d" % int(r["nr"]), true, false)
				bak.append([n, r["x"], r["lengte"], Transform3D(Basis.IDENTITY, Vector3(-r["x"], 0, 0)) * n.transform])
		staan.append([sp, mt, baas.vloot[sp][1], bak, float(m["lengte"]), g])
		if mt == "nimbus":                     # nummer op de neus
			g.name = "Nimbus_%02d" % baas.vloot[sp][1]
	_O = null


func _zet(s: Array) -> void:
	var y: float = Gewest.TC_Y[s[0] - 1]
	for b in s[3]:
		var a := langs(Gewest.TC_MIDDEN - s[4] * 0.5 + b[1], y)       # neus naar de stad
		var c := langs(Gewest.TC_MIDDEN - s[4] * 0.5 + b[1] + b[2], y)
		var p: Vector3 = baas.route.stroom.punt(a.x, a.y, 0.16).origin
		var q: Vector3 = baas.route.stroom.punt(c.x, c.y, 0.16).origin
		var r := (q - p).normalized()
		b[0].transform = Transform3D(Basis(r, Vector3.UP, r.cross(Vector3.UP).normalized()), p) * b[3]


## Bij welke geparkeerde trein sta je (binnen 2,5 m naast de trein)? 0 = geen.
func trein_bij(x: float, y: float) -> int:
	for s in staan:
		var m := langs(Gewest.TC_MIDDEN, Gewest.TC_Y[s[0] - 1])
		if absf(y - m.y) < 4.0 and absf(x - m.x) < s[4] * 0.5 + 2.0:
			return s[0]
	return 0


func raak(x: float, y: float, z: float) -> bool:
	if z > 3.6:
		return false
	for s in staan:
		var m := langs(Gewest.TC_MIDDEN, Gewest.TC_Y[s[0] - 1])
		if absf(x - m.x) < s[4] * 0.5 + 0.3 and absf(y - m.y) < 1.8:
			return true
	return false
