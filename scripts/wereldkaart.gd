@tool
extends RefCounted
## HS Godot: de open wereld. Het hele gewest ligt op één kaart (tools/kaart.py zet elk station en elke bocht vast); dit script zegt welk
## stuk land waar hoort. De wereld bestaat uit stroken: elk baanvak één, en bij een station waar aan één kant niets meer komt een staart.
## Een strook telt vanaf station a van zijn baanvak (x_h). Welke rit je ook rijdt, een strook ligt altijd op dezelfde plek en ziet er gelijk uit.
##
## Bij een station gaat één lijn rechtdoor; die strook bouwt ook de wisselstraat en de aftakkingen. De andere lijnen beginnen waar hun
## sporen los liggen van het rechte stuk (aftak()).

const Baan := preload("res://scripts/baan.gd")
const BaanOm := preload("res://scripts/baan_om.gd")
const BaanRit := preload("res://scripts/baan_rit.gd")
const STUK := 500.0
const TREIN := 202.0
const STAART := 2100.0         # zover ligt er land achter een station waar niets meer komt
const CEL := 1000.0

var g                          # gewest.gd
var stroken := {}              # sleutel -> {sleutel, a, b, L, baan, terug, van, tot, zaad, lijn, (R, T: pas als er gebouwd wordt)}
var stukken := []              # [sleutel, nummer, midden in de wereld]
var _baan := {}                # "a>b" -> baan
var _tak := {}
var _slot := Mutex.new()


func _init(gewest) -> void:
	g = gewest
	for v in g.D["vakken"]:
		var a: String = v["a"]
		var b: String = v["b"]
		_baan[a + ">" + b] = Baan.new(v["bogen"], v["len"], _neus(a, int(g.st[a]["kant"][b])))
		_baan[b + ">" + a] = BaanOm.new(_baan[a + ">" + b], v["len"])
	var nr := 0
	for v in g.D["vakken"]:
		var a: String = v["a"]
		var b: String = v["b"]
		var L: float = v["len"]
		_strook(a + ">" + b, a, b, L, _begin(a, b), L - TREIN - _begin(b, a), nr)
		nr += 1
	for id in g.st:
		if id == "tc":
			continue
		for k in [1, -1]:
			if g.rechtdoor(id, k) == "":
				var b: String = g.rechtdoor(id, -k)
				_strook("kop:" + id, id, b, g.vak(id, b)["len"], -STAART, _begin(id, b), nr)
				nr += 1
	for q in stroken.values():
		for i in range(floori(q["van"] / STUK), ceili(q["tot"] / STUK)):
			var p: PackedFloat64Array = q["baan"].plek(clampf((i + 0.5) * STUK, q["van"], q["tot"]))
			stukken.append([q["sleutel"], i, Vector2(p[0], p[1])])


## De neus van een trein die station id aan kant k gaat verlaten: [x, y, richting].
func _neus(id: String, k: int) -> PackedFloat64Array:
	var p: Array = g.st[id]["plek"]
	var h: float = p[2] + (0.0 if k > 0 else PI)
	return PackedFloat64Array([p[0] + cos(h) * TREIN * 0.5, p[1] + sin(h) * TREIN * 0.5, h])


## De baan van a naar b, met s = 0 op de stopplaats in a.
func baan(a: String, b: String):
	return _baan[a + ">" + b]


## De baan voor een hele rit (gewest.gd, rit()).
func rit(R: Dictionary):
	var d := []
	for i in range(1, R["pad"].size()):
		d.append([R["stations"][i - 1]["x"], baan(R["pad"][i - 1], R["pad"][i])])
	return BaanRit.new(d, R["lengte"])


## Waar begint de strook van a naar b, gerekend vanaf de stopplaats in a? Het stuk tussen de twee stopplaatsen hoort bij de voorkant.
func _begin(a: String, b: String) -> float:
	if g.tak(a, b) != 0:
		return aftak(a, b)["s"]
	return -TREIN if int(g.st[a]["kant"][b]) > 0 else 0.0


func _strook(k: String, a: String, b: String, L: float, van: float, tot: float, nr: int) -> void:
	var q := {"sleutel": k, "a": a, "b": b, "L": L, "van": van, "tot": tot, "zaad": nr, "baan": baan(a, b), "terug": baan(b, a)}
	var l := PackedVector2Array()
	var n := maxi(1, roundi((tot - van) / 50.0))
	for i in n + 1:
		var p: PackedFloat64Array = q["baan"].plek(lerpf(van, tot, float(i) / n))
		l.append(Vector2(p[0], p[1]))
	q["lijn"] = l
	stroken[k] = q


## De aftakking van station id naar buur, in de maten van het rechte stuk (r vanaf de stopplaats de stad uit, y links):
## j = hier gaat hij eraf, r = het portaal waar de sporen los liggen, s = dezelfde plek langs de tak, pts = de twee sporen.
func aftak(id: String, buur: String) -> Dictionary:
	var k := id + ">" + buur
	if _tak.has(k):
		return _tak[k]
	var v: Array = g._vak[k]
	var j: float = v[0]["af"][0 if v[1] else 1]
	var b = baan(id, buur)
	var o := _neus(id, int(g.st[id]["kant"][buur]))
	var plek := func(s: float, y: float) -> Vector2:
		var p: PackedFloat64Array = b.plek(s, y)
		var dx := p[0] - o[0]
		var dy := p[1] - o[1]
		return Vector2(dx * cos(o[2]) + dy * sin(o[2]), dy * cos(o[2]) - dx * sin(o[2]))
	# portalen staan om de 60 m in de vaste ligging van het station
	var af := 0.0 if int(g.st[id]["kant"][buur]) > 0 else -TREIN
	var r := ceilf((j + float(g.D["kaart"]["zone"]) - 20.0 - af) / 60.0) * 60.0 + af
	var s := r
	for i in 6:
		s += r - plek.call(s, -2.25).x
	var uit := {"j": j, "r": r, "s": s, "pts": [], "eerst": floorf((j - 4.0 - af) / 60.0) * 60.0 + af}
	for y in [0.0, -4.5]:
		var p := []
		var n := ceili((s - j) / 3.0)
		for i in n + 1:
			var w: Vector2 = plek.call(lerpf(j, s, float(i) / n), y)
			p.append([w.x, w.y])
		uit["pts"].append(p)
	_tak[k] = uit
	return uit


## Alle aftakkingen aan de kant van station id waar `buur` ligt.
func takken(id: String, buur: String) -> Array:
	var kant: int = g.st[id]["kant"][buur]
	return g.buren(id).filter(func(b): return int(g.st[id]["kant"][b]) == kant and g.tak(id, b) != 0).map(func(b): return aftak(id, b))


static func _y_op(p: Array, x: float) -> float:
	for i in range(1, p.size()):
		if p[i][0] >= x:
			return lerpf(p[i - 1][1], p[i][1], clampf((x - p[i - 1][0]) / maxf(0.001, p[i][0] - p[i - 1][0]), 0.0, 1.0))
	return p[-1][1]


## Wat er op een strook staat: R = sporen, draden, portalen, en alles wat bij de heenrichting hoort; T = seinen en borden voor de terugrichting.
func inhoud(k: String) -> Dictionary:
	_slot.lock()
	var q: Dictionary = stroken[k]
	if not q.has("R"):
		_vul(q)
	_slot.unlock()
	return q


func _vul(q: Dictionary) -> void:
	var a: String = q["a"]
	var b: String = q["b"]
	var L: float = q["L"]
	var R: Dictionary = g.rit([a, b], int(g.lijn(a, b)["van"]), 0, "heen")
	var T: Dictionary = g.rit([b, a], int(g.lijn(b, a)["van"]), 0, "terug")
	T["seinen"] = T["seinen"].filter(func(s): return s["soort"] != "spoor")       # die staan al in R, voor beide richtingen
	# per einde: [vanaf r, tot r] waar de sporen uit elkaar gaan: daar staat geen sein of bord midden tussen
	var zones := {}
	for e in [[a, b], [b, a]]:
		var eigen: int = g.tak(e[0], e[1])
		var z := []
		if eigen != 0:
			z.append([-1.0e6, aftak(e[0], e[1])["s"]])
		else:
			for t in takken(e[0], e[1]):
				z.append([t["j"] - 6.0, t["r"]])
		zones[e[0]] = z
		if eigen == 0:
			_aftakkingen(R, takken(e[0], e[1]), e[0] == b, L)
	_ruimte(R, zones[a], zones[b], L)
	_ruimte(T, zones[b], zones[a], L)
	# portalen van een zijtak beginnen bij het laatste portaal van het rechte stuk; dat staat er al
	for e in [[a, b], [b, a]]:
		if g.tak(e[0], e[1]) != 0:
			var x: float = aftak(e[0], e[1])["s"]
			var eind: bool = e[0] == b
			if eind:
				x = L - TREIN - x
			R["portalen"] = R["portalen"].filter(func(p): return p["x"] < x - 12.0 if eind else p["x"] > x + 12.0)
			var grens := {"x": x, "e": "3", "ylinks": 3.6, "yrechts": -8.2, "buiten": true}
			if eind:
				R["portalen"].append(grens)
			else:
				R["portalen"].push_front(grens)
	for i in R["portalen"].size():
		R["portalen"][i]["nr"] = i
	q["T"] = T
	q["R"] = R


## Seinen en borden die in een aftakking zouden staan, schuiven naar buiten; bakens en paaltjes vervallen daar.
func _ruimte(R: Dictionary, za: Array, zb: Array, L: float) -> void:
	for k in ["seinen", "borden", "balises"]:
		var uit := []
		for o in R[k]:
			var mag := true
			var z0: float = o["x"]
			if o.get("soort", "") in ["", "spoor", "stopbord"]:
				uit.append(o)
				continue
			for z in za:
				if o["x"] > z[0] and o["x"] < z[1] + 6.0:
					mag = z[0] > 0.0 or o["x"] > 900.0
					o["x"] = z[1] + 10.0 + (o["x"] - z[0] if z[0] > 0.0 else o["x"] - 900.0) * 0.12
			for z in zb:
				var r: float = L - TREIN - o["x"]
				if r > z[0] and r < z[1] + 6.0:
					mag = z[0] > 0.0 or r > 900.0
					o["x"] = L - TREIN - (z[1] + 10.0 + (r - z[0] if z[0] > 0.0 else r - 900.0) * 0.12)
			if not mag or o["x"] != z0 and o["soort"] in ["baken", "km", "hm"]:
				continue
			uit.append(o)
		R[k] = uit


## De zijtakken in de sporen, draden en portalen van het rechte stuk zetten.
func _aftakkingen(R: Dictionary, lijst: Array, eind: bool, L: float) -> void:
	if lijst.is_empty():
		return
	var om := func(p: Array) -> Array:
		if not eind:
			return p
		var u := p.map(func(w): return [L - TREIN - w[0], -4.5 - w[1]])
		u.reverse()
		return u
	var knip := []
	for t in lijst:
		knip.append([t["j"] - 6.0, t["r"] + 6.0] if not eind else [L - TREIN - t["r"] - 6.0, L - TREIN - t["j"] + 6.0])
		for i in 2:
			var y: float = [0.0, -4.5][i]
			R["sporen"].append({"id": "wissel", "soort": "wissel", "kaal": true, "pts": om.call([[t["j"] - 6.0, y]] + t["pts"][i])})
			R["sporen"].append({"id": "draad", "soort": "draad", "pts": om.call([[t["eerst"], y]] + t["pts"][i])})
	# het rechte spoor ligt daar ook als wissel: zo komen er lange dwarsliggers, een puntstuk en een wisselmotor
	knip.sort_custom(func(p, q): return p[0] < q[0])
	var uit := []
	for s in R["sporen"]:
		if s["soort"] != "doorgaand" or s.get("kaal", false):
			uit.append(s)
			continue
		var x: float = s["pts"][0][0]
		var y: float = s["pts"][0][1]
		var x1: float = s["pts"][-1][0]
		var raak := false
		for z in knip:
			if z[0] > x and z[1] < x1:
				raak = true
				uit.append({"id": s["id"], "soort": "doorgaand", "kaal": true, "pts": [[x, y], [z[0], y]]})
				uit.append({"id": "wissel", "soort": "wissel", "kaal": true, "pts": [[z[0], y], [z[1], y]]})
				x = z[1]
		if not raak:
			uit.append(s)
			continue
		uit.append({"id": s["id"], "soort": "doorgaand", "kaal": true, "pts": [[x, y], [x1, y]]})
		uit.append({"id": "draad", "soort": "draad", "pts": s["pts"]})
	R["sporen"] = uit
	for p in R["portalen"]:
		var r: float = p["x"] if not eind else L - TREIN - p["x"]
		for t in lijst:
			if r > t["j"] and r < t["r"] + 1.0:
				var y0: float = _y_op(t["pts"][0], r)
				var y1: float = _y_op(t["pts"][1], r)
				p["ylinks"] = maxf(p["ylinks"], (y0 if not eind else -4.5 - y1) + 3.6)
				p["yrechts"] = minf(p["yrechts"], (y1 if not eind else -4.5 - y0) - 3.7)


## Andere sporen bij een plek in de wereld, behalve die van strook k: voor het land (land_stuk.gd) en de horizon.
func anders(p: Vector2, ver: float, k := "") -> Array:
	var uit := []
	for q in stroken.values():
		if q["sleutel"] == k:
			continue
		var l: PackedVector2Array = q["lijn"]
		var best := INF
		var i := 0
		while i < l.size():       # punten liggen 50 m uit elkaar: grote stappen als het ver weg is
			var d := p.distance_to(l[i])
			best = minf(best, d)
			i += maxi(1, int((d - ver) / 52.0))
		if best < ver:
			uit.append(l)
	return uit


## Hetzelfde, maar alleen de punten in de buurt, voor wie ze allemaal langs moet: [punten, echt begin?, echt eind?].
func lijnen(p: Vector2, ver: float, k := "", stap := 1) -> Array:
	var uit := []
	for l: PackedVector2Array in anders(p, ver, k):
		var begin := true
		var deel := PackedVector2Array()
		var i := 0
		while i < l.size():
			var d := p.distance_to(l[i])
			if d < ver:
				if deel.is_empty():
					begin = i == 0
				deel.append(l[i])
				i = i + 1 if i < 3 or i >= l.size() - stap - 1 else i + stap
			else:
				if deel.size() > 1:
					uit.append([deel, begin, false])
				deel = PackedVector2Array()
				i += maxi(1, int((d - ver) / 52.0))
		if deel.size() > 1:
			uit.append([deel, begin, true])
	return uit


## Over welke stroken loopt een rit? [{strook, r0, r1 (langs de rit), dx, om, tak: ligt jouw spoor er schuin op?}]
func onder(R: Dictionary) -> Array:
	var uit := []
	var hs: Array = R["stations"]
	var zet := func(id: String, buur: String, X: float, vooruit: bool, r0: float, r1: float, schuin: bool):
		# r = meters vanaf de stopplaats van id de stad uit, richting buur; langs de rit is dat X + r, of X − 202 − r als je aankomt
		var k := id + ">" + buur if stroken.has(id + ">" + buur) else buur + ">" + id
		var kop := buur == ""
		if kop:
			k = "kop:" + id
		var s: Dictionary = stroken[k]
		# x_h = plek langs de strook = r, of L − 202 − r vanaf de andere kant; bij een staart loopt x_h de stad in: −202 − r
		var om_h: bool = kop or s["a"] != id
		var c: float = -TREIN if kop else s["L"] - TREIN
		var om: bool = vooruit == om_h
		# langs de rit: x = X + r (vooruit) of X − 202 − r; dus x = dx + x_h of dx − 202 − x_h
		var dx: float
		if vooruit:
			dx = X + c + TREIN if om_h else X
		else:
			dx = X - TREIN - c if om_h else X
		var a := X + r0 if vooruit else X - TREIN - r1
		var b := X + r1 if vooruit else X - TREIN - r0
		uit.append({"strook": k, "a": a, "b": b, "dx": dx, "om": om, "schuin": schuin})
	for i in hs.size():
		var id: String = hs[i]["id"]
		var X: float = hs[i]["x"]
		var kv: int = -1 if hs[i]["om"] else 1          # deze kant ga je op
		for vooruit in [false, true]:
			var kant := kv if vooruit else -kv
			var r0 := -TREIN if kant > 0 else 0.0
			var recht: String = g.rechtdoor(id, kant)
			var buur: String = hs[i + 1 if vooruit else i - 1]["id"] if (i + 1 < hs.size() if vooruit else i > 0) else recht
			if buur == "" or recht == "":
				zet.call(id, "", X, vooruit, r0, STAART, false)
				continue
			var af := 2500.0
			if g.tak(id, buur) != 0:
				af = aftak(id, buur)["s"]
				zet.call(id, recht, X, vooruit, r0, af, true)
				r0 = af
			if vooruit and i + 1 < hs.size():
				var r1: float = g.vak(id, buur)["len"] - TREIN - _begin(buur, id)
				zet.call(id, buur, X, true, r0, r1, false)
			elif not vooruit and i == 0 or vooruit:
				zet.call(id, buur, X, vooruit, r0, 6000.0, false)
	return uit
