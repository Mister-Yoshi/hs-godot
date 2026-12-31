extends Node3D
## HS Godot: jouw trein, als plek waar je in kunt. Deuren, treden, tussendeuren, stroomafnemers en waar je kunt lopen en zitten.
## Standaard is dat de Nimbus TGV; met wissel() wordt het een van de andere HS-treinen (modellen/treinen/, tools/treinen-rijklaar.mjs). Hun model
## komt ook van de site, met een vloerkaart erbij: waar je kunt lopen, ook over de trap van een dubbeldekker.
## Het model en de bewegingen (animaties) komen van de site (modellen/nimbus.glb), de maten uit modellen/nimbus.json.
## Treinmaten: m = meters achter de neus, d = dwars (+ is rechts), h = boven de spoorstaaf. Rijtuigmaten: c langs, e dwars.

var VLOER := 1.25
const RAIL := 0.16               # hoogte van de spoorstaaf in de wereld
var TREDEN := [[1.665, 1.0], [1.87, 0.745]]      # tot deze afstand uit het midden, hoogte
const WAND := 1.371              # binnenwand op knophoogte
const R := 0.2                   # ruimte om je heen, binnen
var STEL := 202.0              # treinlengte waarmee stations en DMI rekenen (de neus van rijtuig 8 steekt 10 cm verder uit)
const OPEN_SEC := 15.0           # na zoveel seconden gaat een deur vanzelf dicht
const DICHT_SEC := 2.2           # de DMI wacht 2,5 s op de deuren

@export var rijden: Node
@export var route: Node3D

var maten := {}
var deuren: Array = []           # reizigersdeuren
var kop := {}                    # koppeling per kopwagen (1 en 8): {open, wil, sporen}
var _aan: StandardMaterial3D     # ring van een deurknop: vrijgegeven of niet
var _uit: StandardMaterial3D
var pers: Array = []             # personeelsdeuren
var tussen: Array = []           # glazen tussendeuren en cabinedeuren
var zitplekken: Array = []       # [m, d, richting (+1 = naar de neus)], in de bistro ook [ooghoogte boven de vloer, kijkrichting]
var speler := Vector3(1e6, 0, 0) # m, d, h van de speler te voet
var _vakken := {}                # per rijtuig: Rect2 waar je mag lopen (al R kleiner)
var _blokken := {}
var _pan: Animation
var _pan_sporen: Array = []
var _pan_stand := -1.0
var _geluid := {}
var neus := 0.0                  # plek van de voorkant langs de route
var voor := 1                    # welk rijtuig voorop rijdt: 1, of 8 na kopmaken
var bezet := 1                   # in welke cabine de machinist zit
var _bokplek: Node3D             # hangt in de bezette cabine, de camera zit eraan vast
var _groep := {}                 # per rijtuig: knopen, treden en lampen die met dat rijtuig meedraaien
var _wagen := {}                 # per rijtuig: verschil met een kaarsrechte trein (Transform3D)
var _bak := {}                   # per rijtuig: [knoop, beginstand]
var _stel: Array = []            # draaistellen en balgen: [knoop, beginstand, scharnier 0..8]
var _nimbus := Transform3D.IDENTITY


## Alle soorten waar je mee kunt rijden: soort -> [naam, hoe hij zich meldt, mag hij de HSL op?]
const SOORTEN := {"nimbus": ["Nimbus", "HST 151", true], "tgvr": ["TGV Réseau", "HST 151", true], "tgvd": ["TGV Duplex", "HST 151", true], "icng": ["ICNG 5", "IC 151", true], "icng8": ["ICNG 8", "IC 151", true],
	"icmm": ["ICMm", "IC 151", false], "mr08": ["MR08", "S 151", true], "mr80": ["MR80", "S 151", false], "slt": ["SLT", "S 151", false], "sng": ["SNG", "S 151", false], "flirt": ["FLIRT 3", "S 151", false],
	"gtw26": ["GTW 2/6", "S 151", false], "gtw28": ["GTW 2/8", "S 151", false], "wink": ["WINK", "S 151", false]}
var soort := "nimbus"
var H := {}                      # maten van een andere trein dan de Nimbus (modellen/treinen/…json); leeg = Nimbus
var N := 8                       # aantal rijtuigen
var _model: Node3D
var _vloer := {}                 # rijtuig -> {nx, ny, lagen}: vloerkaart
var _steun: Array = []           # per rijtuig: waar het op zijn draaistellen rust (meters achter de neus)


func _ready() -> void:
	_model = get_node_or_null("Nimbus")
	_nimbus_bouw()
	for n in ["poort_deur", "poort_goed", "poort_fout", "deur_piep", "deur_knop", "koppeling"]:
		var a := AudioStreamPlayer3D.new()
		a.stream = load("res://geluid/%s.wav" % n)
		a.volume_db = -9.0
		a.max_distance = 60.0 if n == "koppeling" else 30.0
		add_child(a)
		_geluid[n] = a


## Een andere trein. Hij staat daarna met het midden op dezelfde plek.
func wissel(k: String) -> void:
	if k == soort or not SOORTEN.has(k):
		return
	tweede_stel(false)
	var bok: Camera3D = rijden.cabine.bok
	bok.reparent(self, false)
	for g in _groep.values():
		g.free()
	_model.free()
	for a in [deuren, pers, tussen, zitplekken, _stel, _pan_sporen, _steun]:
		a.clear()
	for d in [kop, _vakken, _blokken, _groep, _wagen, _bak, _vloer]:
		d.clear()
	_nimbus = Transform3D.IDENTITY
	_pan = null
	_pan_stand = -1.0
	_pan_hoogst = 1.0
	soort = k
	_model = load("res://modellen/nimbus.glb" if k == "nimbus" else "res://modellen/treinen/%s.glb" % k).instantiate()
	_model.name = "Nimbus" if k == "nimbus" else "Model"
	_model.rotation_degrees = Vector3(0, 180, 0)
	add_child(_model)
	if k == "nimbus":
		H = {}
		N = 8
		VLOER = 1.25
		TREDEN = [[1.665, 1.0], [1.87, 0.745]]
		STEL = 202.0
		_nimbus_bouw()
		bok.position = Vector3(-5.72, 2.93, 0)
	else:
		_hs_bouw()
		var o: Array = H["rijtuigen"][0]["oog"]
		bok.position = Vector3(-o[0], o[2], o[1])
	if _bokplek:
		bok.reparent(_bokplek, false)
	rijden.trein_lengte = STEL
	if route:
		route.lang = rijden.lang()
	rijden.cabine.opnieuw()


func _nimbus_bouw() -> void:
	maten = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/nimbus.json"))
	_rijtuigen()
	var ap: AnimationPlayer = find_children("*", "AnimationPlayer", true, false)[0]
	ap.active = false
	var basis_: Node = ap.get_node(ap.root_node)
	var an := ap.get_animation("Deuren_open")
	for r in maten["rijtuigen"]:
		var L: float = r["lengte"]
		var kop: bool = r["nr"] == 1 or r["nr"] == 8
		for q in ([[L - 1.55, 2]] if kop else [[1.55, 1], [L - 1.55, 2]]):
			for k in ["L", "R"]:
				var n := "Rijtuig_%d_Deur_%d%s" % [r["nr"], q[1], k]
				var d := {"r": r, "c": q[0], "e": 1.0 if k == "L" else -1.0, "open": 0.0, "wil": false, "vraag": 0.0, "vrij": false, "bladen": [], "half": 0.5}
				for i in an.get_track_count():
					var pad := String(an.track_get_path(i))
					if pad.contains(n + "_"):
						d["bladen"].append([basis_.get_node(NodePath(an.track_get_path(i).get_concatenated_names())), an, i])
				d["trede"] = _trede(d)
				_knoppen(d)
				deuren.append(d)
		if kop:
			var pa := ap.get_animation("Personeelsdeur_open")
			for k in ["L", "R"]:
				var d := {"r": r, "c": (maten["personeelsdeur"][0] + maten["personeelsdeur"][1]) * 0.5, "e": 1.0 if k == "L" else -1.0, "open": 0.0, "wil": false, "tijd": 0.0, "bladen": [], "half": 0.47}
				for i in pa.get_track_count():
					if String(pa.track_get_path(i)).contains("Rijtuig_%d_Personeelsdeur_%s" % [r["nr"], k]):
						d["bladen"].append([basis_.get_node(NodePath(pa.track_get_path(i).get_concatenated_names())), pa, i])
				d["trede"] = _trede(d)
				pers.append(d)
		for t in find_children("Rijtuig_%d_Tussendeur_*" % r["nr"], "Node3D", true, false):
			tussen.append({"r": r, "c": t.get_meta("x"), "e": t.get_meta("y"), "n": t, "p0": t.position, "open": 0.0, "draait": false})
		for t in find_children("Rijtuig_%d_Cabinedeur" % r["nr"], "Node3D", true, false):
			tussen.append({"r": r, "c": 8.3, "e": -0.6, "n": t, "p0": t.position, "open": 0.0, "draait": true})
		for s in find_children("Rijtuig_%d_Stoelen" % r["nr"], "MultiMeshInstance3D", true, false):
			var pl: Array = s.get_meta("plekken")
			for i in pl.size():      # opnieuw zetten: een import zonder beeldscherm bewaart ze niet in de MultiMesh
				s.multimesh.set_instance_transform(i, pl[i])
			for t in pl:
				var v := trein_maat(r, t.origin.x, t.origin.y)
				zitplekken.append([v.x, v.y, (-1.0 if t.basis.x.x > 0.0 else 1.0) * (-1.0 if r["gedraaid"] else 1.0)])
		_loopvakken(r)
		_licht(r)
	var ka := ap.get_animation("Koppeling_uit")
	for nr in [1, 8]:
		kop[nr] = {"open": 0.0, "wil": false, "anim": ka, "sporen": []}
		for i in ka.get_track_count():
			if String(ka.track_get_path(i)).contains("Rijtuig_%d_" % nr):
				kop[nr]["sporen"].append([basis_.get_node(NodePath(ka.track_get_path(i).get_concatenated_names())), i, ka.track_get_type(i)])
	_pan = ap.get_animation("Stroomafnemer_op")
	for i in _pan.get_track_count():
		_pan_sporen.append([basis_.get_node(NodePath(_pan.track_get_path(i).get_concatenated_names())), i, _pan.track_get_type(i)])
	_meet_pan()
	stroomafnemers(0.0)


# ---------- de andere treinen ----------

func _hs_bouw() -> void:
	H = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/treinen/%s.json" % soort))
	maten = {"lengte": H["lengte"], "gap": 0.02, "rijtuigen": H["rijtuigen"]}
	N = H["rijtuigen"].size()
	STEL = H["lengte"]
	VLOER = H["fl"]
	TREDEN = [[1.665, 0.2 + (VLOER - 0.49) * 0.5 + 0.245], [1.87, 0.72]] if VLOER > 1.0 else [[1.87, VLOER - 0.01]]
	for r in H["rijtuigen"]:
		r["nr"] = int(r["nr"])
		_steun.append([float(r["steun"][0]), float(r["steun"][1])])
		if r["vloer"]:
			_vloer[r["nr"]] = {"nx": int(r["vloer"]["nx"]), "ny": int(r["vloer"]["ny"]), "lagen": r["vloer"]["lagen"].map(func(l): return Marshalls.base64_to_raw(l))}
	_rijtuigen()
	for q in H["deuren"]:
		var r: Dictionary = H["rijtuigen"][int(q["nr"]) - 1]
		var d := {"r": r, "c": float(q["c"]), "e": float(q["e"]), "open": 0.0, "wil": false, "vraag": 0.0, "vrij": false, "half": float(q["half"]), "ringen": [], "bladen": [], "hs": []}
		for b in q["bladen"]:
			var n: Node3D = _model.find_child(b[0], true, false)
			if n:
				d["hs"].append([n, n.position, float(b[1]) * (float(q["hw"]) - 0.02)])
		d["trede"] = _trede(d)
		deuren.append(d)
	for q in H["glas"]:
		var n: Node3D = _model.find_child(q["naam"], true, false)
		if n:
			tussen.append({"r": H["rijtuigen"][int(q["nr"]) - 1], "c": float(q["c"]), "e": (float(q["y0"]) + float(q["y1"])) * 0.5, "h": float(q["z"]), "n": n, "p0": n.position, "open": 0.0, "draait": false, "breed": float(q["y1"]) - float(q["y0"]), "om": _gedraaid_in(n)})
	_hs_stoelen()
	for r in H["rijtuigen"]:
		if not r["mot"]:
			_licht(r)
		for n in ["Interieur", "Cabine", "Doorloop"]:
			for g in _model.find_children("Rijtuig_%d_%s" % [r["nr"], n], "Node3D", true, false):
				for mi: GeometryInstance3D in g.find_children("*", "GeometryInstance3D", true, false):
					mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					mi.visibility_range_end = 70.0 if n == "Cabine" else 260.0
	var ap: AnimationPlayer = null
	for a in _model.find_children("*", "AnimationPlayer", true, false):
		ap = a
		ap.active = false
	if ap:
		var basis_: Node = ap.get_node(ap.root_node)
		if ap.has_animation("Koppeling_uit"):
			var ka := ap.get_animation("Koppeling_uit")
			for nr in [1, 8]:
				kop[nr] = {"open": 0.0, "wil": false, "anim": ka, "sporen": []}
				for i in ka.get_track_count():
					if String(ka.track_get_path(i)).contains("Rijtuig_%d_" % wagen(nr)):
						kop[nr]["sporen"].append([basis_.get_node(NodePath(ka.track_get_path(i).get_concatenated_names())), i, ka.track_get_type(i)])
		if ap.has_animation("Stroomafnemer_op"):
			_pan = ap.get_animation("Stroomafnemer_op")
			for i in _pan.get_track_count():
				_pan_sporen.append([basis_.get_node(NodePath(_pan.track_get_path(i).get_concatenated_names())), i, _pan.track_get_type(i)])
			_meet_pan()
	stroomafnemers(0.0)


## Is dit onderdeel binnen zijn bak een halve slag gedraaid (rijtuig met de instap aan de andere kant)?
func _gedraaid_in(n: Node3D) -> bool:
	var b := Basis.IDENTITY
	var q: Node = n.get_parent()
	while q and not String(q.name).begins_with("Bak_"):
		if q is Node3D:
			b = q.transform.basis * b
		q = q.get_parent()
	return b.x.x < 0.0


## De stoelen: één vorm per soort, samen getekend. Op elke stoel kun je zitten.
func _hs_stoelen() -> void:
	var hok: Node3D = _model.find_child("Stoelen", true, false)
	var al := {}
	for g in H["stoelen"]:
		var z: Node = hok.find_child(g["vorm"], true, false) if hok and g.has("vorm") else null
		if not z:
			continue
		var nr := int(g["nr"])
		var r: Dictionary = H["rijtuigen"][nr - 1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = z.mesh
		mm.instance_count = g["plek"].size()
		for i in g["plek"].size():
			var e: Array = g["plek"][i]
			var t := Transform3D(Vector3(e[0], e[1], e[2]), Vector3(e[4], e[5], e[6]), Vector3(e[8], e[9], e[10]), Vector3(e[12], e[13], e[14]))
			mm.set_instance_transform(i, t)
			var hier := Vector4i(nr, roundi(e[12] * 20), roundi(e[13] * 20), roundi(e[14] * 5))      # een stoel bestaat uit een paar vormen
			if not al.has(hier):
				al[hier] = true
				var v := trein_maat(r, t.origin.x, t.origin.y)
				var richting := (-1.0 if t.basis.x.x > 0.0 else 1.0) * (-1.0 if r["gedraaid"] else 1.0)
				zitplekken.append([v.x, v.y, richting, t.origin.z - VLOER + 1.2, -PI / 2 if richting > 0.0 else PI / 2, t.origin.z])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visibility_range_end = 75.0
		_bak_knoop(nr).add_child(mi)
	if hok:
		hok.queue_free()


## Rijdt hij op stroom? Zonder stroomafnemer is het een diesel.
func elektrisch() -> bool:
	return _pan != null


func _bak_knoop(nr: int) -> Node3D:
	return _model.find_child("Bak_%d" % nr, true, false)


## Rijtuig van cabine 1 of 8 (8 = achteraan, ook als de trein korter is).
func wagen(nr: int) -> int:
	return 1 if nr == 1 else N


## Vloer op deze plek, het dichtst bij hoogte h (boven de rail), of NAN als je er niet kunt staan. `ruim` zoekt ook een stapje ernaast.
func vloer_bij(m: float, d: float, h: float, ruim := 0) -> float:
	var best := NAN
	for r in maten["rijtuigen"]:
		if m < r["x"] - 0.1 or m > r["x"] + r["lengte"] + 0.1 or not _vloer.has(r["nr"]):
			continue
		var c := rijtuig_maat(r, m, d)
		var k: Dictionary = _vloer[r["nr"]]
		var i0 := roundi((c.x + 0.3) / 0.1)
		var j0 := roundi((c.y + 1.5) / 0.05)
		for u in range(-ruim, ruim + 1):
			var i := i0 + u
			if i < 0 or i >= k["nx"] or j0 < 0 or j0 >= k["ny"]:
				continue
			for l: PackedByteArray in k["lagen"]:
				var z: int = l[i * k["ny"] + j0]
				if z and (is_nan(best) or absf(z * 0.02 - h) < absf(best - h)):
					best = z * 0.02
	return best


## De cabinedeur (deze treinen hebben er geen losse deur voor): van de cabine naar binnen of naar buiten, en terug. Waar kom je uit? (m, d, h)
func cabinedeur(q: Vector3) -> Variant:
	if H.is_empty():
		return null
	for nr in [1, 8]:
		var r: Dictionary = H["rijtuigen"][wagen(nr) - 1]
		var c: float = q.x if nr == 1 else maten["lengte"] - q.x
		var kant := 1.0 if nr == 1 else -1.0       # dwars telt in de laatste bak andersom, maar hier blijven we in treinmaten
		var xb: float = r["xb"]
		var m := func(v: float) -> float: return v if nr == 1 else maten["lengte"] - v
		if _hoog() and binnen(q):
			continue
		if binnen(q) and c < xb + 0.05 and c > xb - 1.0:
			if r["mot"]:                       # motorwagen: de deur gaat naar buiten, aan de perronkant
				for z in [1.0, -1.0]:
					var p := wereldplek(m.call(xb - 1.0), z * 2.4, 0.8)
					if route.wereld and absf(route.wereld.hoogte(p.x, p.y, 0.9) - 0.65) < 0.1:
						return Vector3(m.call(xb - 1.0), z * 2.4, 0.65 - RAIL)
				return Vector3(m.call(xb - 1.0), 2.6 * kant, 0.0)
			return _sta_bij(m.call(xb + 0.55), 0.0, VLOER, kant)
		if binnen(q) and not r["mot"] and c >= xb + 0.05 and c < xb + 1.0:
			return _sta_bij(m.call(xb - 0.35), 0.0, _cabvloer(), -kant) if not _hoog() else _sta_bij(m.call(xb + 0.55), 0.0, VLOER, kant)
		if absf(q.y) > 1.5 and absf(q.y) < 3.3 and c > xb - 2.2 and c < xb + 0.6 and q.z < 1.2:
			return _sta_bij(m.call(xb - 0.35), 0.0, _cabvloer(), -kant) if not _hoog() else _sta_bij(m.call(xb + 0.55), 0.0, VLOER, kant)
	return null


## Dichtstbijzijnde plek bij (m, d) waar je kunt staan.
func _sta_bij(m: float, d: float, h: float, naar := 1.0) -> Vector3:
	for i in 40:
		for j in 12:
			for z in [1.0, -1.0]:
				var a := m + naar * i * 0.05
				var b: float = d + z * j * 0.05
				var v := vloer_bij(a, b, h)
				if not is_nan(v) and absf(v - h) < 0.6:
					return Vector3(a, b, v)
	return Vector3(m, d, h)


## Sta je bij de machinistenstoel? 1 = vooraan, 8 = achteraan, 0 = nee.
func bij_bok(q: Vector3) -> int:
	var o: float = 5.9 if H.is_empty() else H["rijtuigen"][0]["oog"][0]
	var xb: float = 0.0 if H.is_empty() else H["rijtuigen"][0]["xb"]
	for nr in [1, 8]:
		var c: float = q.x if nr == 1 else maten["lengte"] - q.x
		if _hoog():
			if c > xb and c < xb + 2.7 and binnen(q):
				return nr
		elif c > o - 0.4 and c < maxf(o + 1.7, xb + 0.05) and absf(q.y) < 1.0 and q.z > VLOER - 0.35 and q.z < 2.6:
			return nr
	return 0


## Een cabine boven de reizigers (ICMm): daar kun je niet staan, je klimt vanaf het eerste balkon meteen op de bok en er weer af.
func _hoog() -> bool:
	return not H.is_empty() and H["rijtuigen"][0]["oog"][2] > 3.0


func _cabvloer() -> float:
	return 1.25 if H["rijtuigen"][0]["mot"] else float(H["hf"])


## Waar je staat als je opstaat van de bok (m, d, h).
func achter_bok() -> Vector3:
	var L: float = maten["lengte"]
	if H.is_empty():
		return Vector3(7.1 if bezet == 1 else L - 7.1, 0.0, VLOER)
	var c: float = H["rijtuigen"][0]["xb"] - (0.35 if not _hoog() else -0.55)
	var kant := (-1.0 if bezet == 1 else 1.0) * (1.0 if not _hoog() else -1.0)
	return _sta_bij(c if bezet == 1 else L - c, 0.0, _cabvloer() if not _hoog() else VLOER, kant)


## De greep van de tractiehendel in de bezette cabine, voor je hand (personage.gd).
func hendel_greep() -> Node3D:
	return _model.find_child(("Rijtuig_%d_Cabine_Hendel_Greep" if H.is_empty() else "Rijtuig_%d_Tractie_rem_Greep*") % wagen(bezet), true, false)


## Rijtuigmaten naar treinmaten (m, d).
static func trein_maat(r: Dictionary, c: float, e: float) -> Vector2:
	return Vector2(r["x"] + (r["lengte"] - c if r["gedraaid"] else c), -e if r["gedraaid"] else e)


static func rijtuig_maat(r: Dictionary, m: float, d: float) -> Vector2:
	var c: float = m - r["x"]
	return Vector2(r["lengte"] - c, -d) if r["gedraaid"] else Vector2(c, d)


## Routematen (x, y, z) naar treinmaten (m, d, h) en terug: langs het spoor gemeten, dus ook in een bocht of wissel.
func lokaal(plek: Vector3) -> Vector3:
	var m := neus - plek.x
	var d: float = rijden.spoor_y(plek.x + rijden.bouw_van) - plek.y
	return Vector3(m, d, plek.z - RAIL) if voor == 1 else Vector3(STEL - m, -d, plek.z - RAIL)


func wereldplek(m: float, d: float, h: float) -> Vector3:
	if voor == 8:                # achterstevoren: treinmaten tellen altijd vanaf rijtuig 1
		m = STEL - m
		d = -d
	return Vector3(neus - m, rijden.spoor_y(neus - m + rijden.bouw_van) - d, h + RAIL)


# ---------- de trein in de bocht: elk rijtuig hangt tussen zijn twee draaistellen ----------

func _rijtuigen() -> void:
	var k: Node3D = find_child("Rijtuig_1", true, false).get_parent()
	var q: Node = k
	while q != self:
		_nimbus = q.transform * _nimbus
		q = q.get_parent()
	for r in maten["rijtuigen"]:
		var n := k.get_node("Rijtuig_%d" % r["nr"])
		_bak[int(r["nr"])] = [n, n.transform]
		var g := Node3D.new()
		g.name = "Mee_%d" % r["nr"]
		add_child(g)
		_groep[int(r["nr"])] = g
		_wagen[int(r["nr"])] = Transform3D.IDENTITY
	if not H.is_empty():
		return                        # draaistellen zitten daar aan hun rijtuig vast
	for i in 8:
		_steun.append([SCHARNIER[i], SCHARNIER[i + 1]])
	for i in 9:
		var n := k.get_node("Draaistel_%d" % (i + 1))
		_stel.append([n, n.transform, i])
		if i < 7:
			n = k.get_node("Balg_%d" % (i + 1))
			_stel.append([n, n.transform, i + 1])


## Scharnierpunten: de draaistellen, meters achter de neus. Rijtuig i hangt tussen i − 1 en i.
const SCHARNIER: Array[float] = [7.0, 26.95, 51.65, 76.35, 101.05, 125.75, 150.45, 175.15, 195.0]


## De trein neerzetten met de neus op x (langs de route).
func zet(x: float) -> void:
	neus = x
	var stand := []
	var vorig := [NAN, Vector3.ZERO]
	for q in _steun:
		var a: Vector3 = vorig[1] if vorig[0] == q[0] else _op_spoor(x, q[0])
		var e := _op_spoor(x, q[1])
		vorig = [q[1], e]
		var as_ := (a - e).normalized()
		stand.append(Transform3D(Basis(as_, Vector3.UP, as_.cross(Vector3.UP).normalized()), a + as_ * q[0]))
	transform = stand[0]
	var terug: Transform3D = stand[0].affine_inverse()
	var naar := _nimbus.affine_inverse()
	for i in N:
		var d: Transform3D = terug * stand[i] if i > 0 else Transform3D.IDENTITY
		_wagen[i + 1] = d
		_groep[i + 1].transform = d
		_bak[i + 1][0].transform = naar * d * _nimbus * _bak[i + 1][1]
	if _tweede:
		_zet_tweede()
	if _bokplek:
		_bokplek.transform = Transform3D.IDENTITY if bezet == 1 else _wagen[N] * Transform3D(Basis(Vector3.UP, PI), Vector3(-maten["lengte"], 0, 0))
	for q in _stel:
		var i: int = q[2]
		var a: Transform3D = _wagen[maxi(1, i)]
		var b: Transform3D = _wagen[mini(8, i + 1)]
		var plek := Vector3(-SCHARNIER[i], 0, 0)
		var m := Transform3D(Basis(Quaternion(a.basis.orthonormalized()).slerp(Quaternion(b.basis.orthonormalized()), 0.5)), a * plek)
		q[0].transform = naar * m * Transform3D(Basis.IDENTITY, -plek) * _nimbus * q[1]


func _op_spoor(x: float, m: float) -> Vector3:
	var s: float = x - (m if voor == 1 else STEL - m)
	return route.punt(s, rijden.spoor_y(s + rijden.bouw_van), RAIL).origin


## In de andere cabine gaan zitten: de camera van de bok verhuist mee.
func neem_plaats(nr: int, bok: Camera3D) -> void:
	bezet = nr
	if not _bokplek:
		_bokplek = Node3D.new()
		_bokplek.name = "Bokplek"
		add_child(_bokplek)
		bok.reparent(_bokplek, false)
	zet(neus)


func _rijtuig_bij(m: float) -> int:
	if not H.is_empty():
		for i in range(1, N):
			if m < H["rijtuigen"][i]["x"]:
				return i
		return N
	for i in range(1, 8):
		if m < SCHARNIER[i]:
			return i
	return 8


## Treinmaten naar de wereld, op het echte (gedraaide) rijtuig. De richting is die van het rijtuig.
func beeld(m: float, d: float, h: float) -> Transform3D:
	var t: Transform3D = transform * _wagen[_rijtuig_bij(m)]
	return Transform3D(t.basis, t * Vector3(-m, h, d))


## Waar je binnen mag lopen, naar de indeling in hs-nimbus-binnen.js (addBinnen, schot, bistro).
func _loopvakken(r: Dictionary) -> void:
	var L: float = r["lengte"]
	var kop: bool = r["nr"] == 1 or r["nr"] == 8
	var eerste: bool = int(r["klasse"]) == 1
	var a := 10.9 if kop else 2.4
	var b := L - 2.4
	var ais := 0.3 if eerste else 0.0
	var gang := 0.24 if eerste else 0.15       # halve breedte van het gangpad, min je eigen ruimte
	var v: Array = []
	var bl: Array = []
	var vak := func(c0: float, c1: float, e0: float, e1: float): v.append(Rect2(c0, e0, c1 - c0, e1 - e0))
	vak.call(b - 0.3, b + 0.3, ais - 0.2, ais + 0.2)                   # door het schot
	vak.call(b + 0.22, L - 0.25, -1.12, 1.12)                          # balkon
	vak.call(L - 0.5, L + maten["gap"] * 0.5 + 0.1, -0.2, 0.2)         # vouwbalg
	if kop:
		vak.call(8.55, a - 0.25, -1.12, 1.12)      # dienstruimte achter de cabine
		vak.call(7.9, 8.8, -0.76, -0.44)           # cabinedeur
		vak.call(5.95, 8.08, -0.95, 0.95)          # cabine
		bl.append(Rect2(5.9, -0.42, 0.72, 0.84))   # machinistenstoel
		vak.call(a + 0.25, b, ais - gang, ais + gang)
	else:
		vak.call(-maten["gap"] * 0.5 - 0.1, 0.5, -0.2, 0.2)
		vak.call(0.25, a - 0.22, -1.12, 1.12)
		vak.call(a - 0.3, a + 0.3, ais - 0.2, ais + 0.2)
		if r["bistro"]:
			vak.call(a, 10.4, ais - gang, ais + gang)
			vak.call(10.1, 10.7, ais - 0.2, ais + 0.2)
			# bistro B: raambar met krukken links, zitbank met tafels rechts, toog met ruimte voor personeel (maten uit de site)
			var bi: Dictionary = maten["bistro"]
			var t0: float = b + bi["toog"][0]
			var t1: float = b + bi["toog"][1]
			vak.call(10.62, 10.86, -1.12, 1.12)
			vak.call(10.7, t1 + 0.6, bi["kruk"][0][1] + 0.29, bi["front"][0] - 0.14)
			vak.call(10.7, t0 - 0.1, bi["kruk"][0][1] + 0.29, 0.19)
			vak.call(t1 + 0.34, b - 0.22, -1.12, 1.12)
			vak.call(t0 + 0.1, t1 + 0.6, 0.68, 0.84)
			for q in bi["kruk"]:
				var v2 := trein_maat(r, 10.4 + q[0], q[1])
				zitplekken.append([v2.x, v2.y, 1.0, 1.56, 0.0])     # ooghoogte, en de blik naar het raam
			for q in bi["bank"]:
				var v2 := trein_maat(r, 10.4 + q[0], q[1])
				zitplekken.append([v2.x, v2.y, 1.0, 1.24, 0.0])
		else:
			vak.call(a, b, ais - gang, ais + gang)
	_vakken[r["nr"]] = v
	_blokken[r["nr"]] = bl


func _licht(r: Dictionary) -> void:
	for f in [0.3, 0.52, 0.74, 0.93]:
		var v := trein_maat(r, r["lengte"] * f + (2.0 if r["nr"] in [1, 8] and f < 0.5 and H.is_empty() else 0.0), 0.0)
		var l := OmniLight3D.new()
		l.position = Vector3(-v.x, 3.2 if H.is_empty() else (VLOER + 1.75 if not H["dd"] else [1.95, 3.75, 1.95, 3.75][[0.3, 0.52, 0.74, 0.93].find(f)]), v.y)
		l.light_color = Color(1.0, 0.94, 0.85)
		l.light_energy = 0.75
		l.light_specular = 0.2
		l.omni_range = 5.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 34.0
		l.distance_fade_length = 12.0
		_groep[int(r["nr"])].add_child(l)


## Uitschuifbare treden: de vloer ligt 76 cm boven het perron.
func _trede(d: Dictionary) -> Node3D:
	var v := trein_maat(d["r"], d["c"], d["e"])
	var h := Node3D.new()
	h.position = Vector3(-v.x, 0, 0)
	h.visible = false
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.57, 0.60)
	m.metallic = 0.7
	m.roughness = 0.45
	var g := StandardMaterial3D.new()
	g.albedo_color = Color("ffc917")
	g.roughness = 0.6
	var binnen := 1.46
	for t in TREDEN:
		for q in [[Vector3(d["half"] * 1.84, 0.04, t[0] - binnen), (t[0] + binnen) * 0.5, t[1] - 0.02, m], [Vector3(d["half"] * 1.84, 0.042, 0.025), t[0] - 0.014, t[1] - 0.019, g]]:
			var mi := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = q[0]
			mi.mesh = b
			mi.material_override = q[3]
			mi.position = Vector3(0, q[2], signf(v.y) * q[1])
			h.add_child(mi)
		binnen = t[0]
	_groep[int(d["r"]["nr"])].add_child(h)
	return h


## Drukknoppen bij een reizigersdeur: allebei naast de deur, buiten op de bak en binnen op de wand. Groene ring = vrijgegeven.
func _knoppen(d: Dictionary) -> void:
	if not _aan:
		_aan = StandardMaterial3D.new()
		_aan.albedo_color = Color("1fd38a")
		_aan.emission_enabled = true
		_aan.emission = Color("1fd38a")
		_aan.emission_energy_multiplier = 2.2
		_uit = StandardMaterial3D.new()
		_uit.albedo_color = Color(0.20, 0.22, 0.25)
		_uit.roughness = 0.5
	d["ringen"] = []
	var v := trein_maat(d["r"], d["c"], d["e"])
	var naast := trein_maat(d["r"], d["c"] + (0.69 if d["c"] > 10.0 else -0.69), d["e"])
	var s := signf(v.y)
	# buiten: op de bak naast de deur, net voorbij het blad als dat open staat
	var buiten := Node3D.new()
	var bak := trein_maat(d["r"], d["c"] + (-1.13 if d["c"] > 10.0 else 1.13), d["e"])
	buiten.position = Vector3(-bak.x, 1.56, s * 1.452)
	_groep[int(d["r"]["nr"])].add_child(buiten)
	_knop(buiten, s, d)
	var binnen_ := Node3D.new()
	binnen_.position = Vector3(-naast.x, 2.36, s * WAND)
	_groep[int(d["r"]["nr"])].add_child(binnen_)
	_knop(binnen_, -s, d)


func _knop(h: Node3D, naar: float, d: Dictionary) -> void:
	var plaat := StandardMaterial3D.new()
	plaat.albedo_color = Color(0.05, 0.06, 0.08)
	plaat.roughness = 0.4
	for q in [[0.058, 0.014, plaat, 0.004], [0.043, 0.012, null, 0.010], [0.031, 0.016, plaat, 0.014]]:
		var c := CylinderMesh.new()
		c.top_radius = q[0]
		c.bottom_radius = q[0]
		c.height = q[1]
		c.radial_segments = 28
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = q[2] if q[2] else _uit
		mi.rotation.x = PI / 2
		mi.position.z = naar * q[3]
		mi.visibility_range_end = 40.0
		h.add_child(mi)
		if not q[2]:
			d["ringen"].append(mi)
	var l := Label3D.new()          # pijltjes: open
	l.text = "◄►"
	l.font_size = 40
	l.pixel_size = 0.0009
	l.position.z = naar * 0.0235
	l.rotation.y = 0.0 if naar > 0.0 else PI
	l.outline_size = 0
	l.modulate = Color("eef3fc")
	l.visibility_range_end = 10.0
	h.add_child(l)


## Reizigersdeur vlakbij, van binnen of van buiten (of null).
func reizigersdeur(q: Vector3) -> Variant:
	for d in deuren:
		var v := trein_maat(d["r"], d["c"], d["e"])
		var a := q.y * signf(v.y)
		if absf(q.x - v.x) < 1.4 and a > 0.35 and a < 3.0 and q.z > 0.2 and q.z < 2.2:
			return d
	return null


## Op de knop drukken. Geeft "open", "dicht" of "nee" (niet vrijgegeven: de trein rijdt, vertrekt, of er is geen perron).
func druk(d: Dictionary) -> String:
	var v := trein_maat(d["r"], d["c"], d["e"])
	if not d["vrij"]:
		_klink("poort_fout", v)
		return "nee"
	_klink("deur_knop", v)
	if d["vraag"] > 0.0:
		d["vraag"] = 0.0
		return "dicht"
	d["vraag"] = OPEN_SEC
	return "open"


## Alle vrijgegeven deuren tegelijk (conducteur bij een deur, of de machinist). Staat er één open, dan gaan ze dicht.
func alle_deuren() -> String:
	var vrij := deuren.filter(func(d): return d["vrij"])
	if vrij.is_empty():
		return "nee"
	var dicht := vrij.any(func(d): return d["vraag"] > 0.0)
	for d in vrij:
		d["vraag"] = 0.0 if dicht else 1e9      # centraal geopend blijft open
	return "dicht" if dicht else "open"


func deuren_open() -> int:
	return deuren.filter(func(d): return d["open"] > 0.02).size()


## Koppeling van kopwagen nr (1 = voor, 8 = achter): boegdeuren open en koppeling uit, of weer in. Alleen bij stilstand.
func koppel(nr: int) -> String:
	if rijden.v > 0.5 or rijden.fase in [rijden.Fase.RIJDEN, rijden.Fase.DEUREN] and nr == bezet and not rijden.te_voet:
		return "nee"
	if not kop.has(nr):
		return "vast"
	kop[nr]["wil"] = not kop[nr]["wil"]
	_klink("koppeling", Vector2(0.0 if nr == 1 else maten["lengte"], 0.0))
	return "open" if kop[nr]["wil"] else "dicht"


func koppeling_uit() -> bool:
	return not kop.is_empty() and (kop[1]["open"] > 0.0 or kop[8]["open"] > 0.0 or kop[1]["wil"] or kop[8]["wil"])


## Sta je buiten bij een neus, of bij de lessenaar van de achterste cabine? Dan het nummer van die kopwagen, anders 0.
func bij_neus(q: Vector3) -> int:
	if kop.is_empty():
		return 0
	if not H.is_empty():
		for nr in [1, 8]:
			var c: float = q.x if nr == 1 else maten["lengte"] - q.x
			if absf(q.y) < 3.4 and q.z < 1.0 and c > -3.0 and c < 2.2:
				return nr
		return 0
	for nr in [1, 8]:
		var m: float = q.x if nr == 1 else maten["lengte"] - q.x
		if absf(q.y) < 3.4 and q.z < 1.0 and m > -3.0 and m < 2.2:
			return nr
	return 8 if q.x > maten["lengte"] - 7.6 and q.x < maten["lengte"] - 5.5 and absf(q.y) < 1.0 and q.z > 0.9 and q.z < 2.0 else 0


func _kant(d: Dictionary) -> float:
	return -d["e"] if d["r"]["gedraaid"] else d["e"]


## Ligt er een perron voor deze deur?
func perron(d: Dictionary) -> bool:
	if not route or not route.wereld or _bak.is_empty():
		return false
	var v := trein_maat(d["r"], d["c"], d["e"])
	var p := wereldplek(v.x, signf(v.y) * 2.2, 0.8)
	return absf(route.wereld.hoogte(p.x, p.y, 0.9) - 0.65) < 0.1


## stand 0..1 van de stroomafnemers, uit de animatie van de site.
func stroomafnemers(a: float) -> void:
	if not _pan:
		return
	a *= _pan_hoogst
	if absf(a - _pan_stand) < 0.002:
		return
	_pan_stand = a
	for s in _pan_sporen:
		if s[2] == Animation.TYPE_POSITION_3D:
			s[0].position = _pan.position_track_interpolate(s[1], a * _pan.length)
		elif s[2] == Animation.TYPE_ROTATION_3D:
			s[0].quaternion = _pan.rotation_track_interpolate(s[1], a * _pan.length)


## Hoe ver mag de stroomafnemer omhoog? Tot het sleepstuk de rijdraad raakt (hij ging er eerst 14 cm doorheen).
var _pan_hoogst := 1.0
const RIJDRAAD := 5.65
func _meet_pan() -> void:
	var stukken := find_children("*Sleepstuk*", "MeshInstance3D", true, false)
	var top := func(a: float) -> float:
		_pan_stand = -1.0
		_pan_hoogst = 1.0
		stroomafnemers(a)
		var h := -INF
		for mi: MeshInstance3D in stukken:
			var t := mi.transform
			var q: Node = mi.get_parent()
			while q != self:
				if q is Node3D:
					t = q.transform * t
				q = q.get_parent()
			h = maxf(h, (t * mi.get_aabb()).end.y + RAIL)
		return h
	var lo := 0.0
	var hi := 1.0
	if stukken.is_empty() or top.call(1.0) < RIJDRAAD - 0.008:
		_pan_hoogst = 1.0
		return
	for i in 14:
		var m := (lo + hi) * 0.5
		if top.call(m) > RIJDRAAD - 0.008:
			hi = m
		else:
			lo = m
	_pan_stand = -1.0
	_pan_hoogst = lo


## Twee stellen: achter dit stel hangt een tweede Nimbus (het lichte model van de andere treinen, dicht en zonder interieur).
var _tweede: Node3D
var _tweede_bak: Array = []
func tweede_stel(aan: bool) -> void:
	if not aan:
		if _tweede:
			_tweede.queue_free()
			_tweede = null
		return
	if _tweede:
		return
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modellen/verkeer/maten.json"))[soort]
	_tweede = load("res://modellen/verkeer/%s.glb" % m.get("bestand", soort)).instantiate()
	_tweede.name = "Tweede_stel"
	preload("res://scripts/verkeer.gd")._lichter(_tweede)
	_tweede.top_level = true
	add_child(_tweede)
	_tweede_bak.clear()
	for i in m["bakken"].size():
		_tweede_bak.append([_tweede.find_child("Bak_%d" % (i + 1), true, false), m["bakken"][i][0], m["bakken"][i][1]])
	zet(neus)


func _zet_tweede() -> void:
	_tweede.global_transform = Transform3D.IDENTITY
	for b in _tweede_bak:
		var xa: float = neus - STEL - 0.7 - b[1]
		var xb: float = xa - b[2]
		var a: Vector3 = route.punt(xa, rijden.spoor_y(xa + rijden.bouw_van), RAIL).origin
		var c: Vector3 = route.punt(xb, rijden.spoor_y(xb + rijden.bouw_van), RAIL).origin
		var r := (c - a).normalized()
		b[0].transform = Transform3D(Basis(r, Vector3.UP, r.cross(Vector3.UP).normalized()), a)


func _stand(d: Dictionary) -> void:
	for b in d.get("hs", []):        # eerst 9 cm naar buiten, dan opzij (zoals zetDeuren op de site)
		b[0].position = b[1] + Vector3(b[2] * clampf((d["open"] - 0.2) / 0.8, 0.0, 1.0), d["e"] * 0.09 * clampf(d["open"] / 0.25, 0.0, 1.0), 0)
	for b in d["bladen"]:
		var a: Animation = b[1]
		if a.track_get_type(b[2]) == Animation.TYPE_POSITION_3D:
			b[0].position = a.position_track_interpolate(b[2], d["open"] * a.length)
		else:
			b[0].quaternion = a.rotation_track_interpolate(b[2], d["open"] * a.length)


func _process(dt: float) -> void:
	stap(dt)


func stap(dt: float) -> void:
	var F = rijden.Fase
	var mag: bool = rijden.v < 0.5 and rijden.fase in [F.INSTAPPEN, F.AANGEKOMEN, F.LADEN]
	for d in deuren:
		if mag != d.get("mag", false):      # net tot stilstand gekomen: alleen vrijgeven waar een perron ligt
			d["mag"] = mag
			d["vrij"] = mag and perron(d)
			for m in d["ringen"]:
				m.material_override = _aan if d["vrij"] else _uit
		if not d["vrij"]:
			d["vraag"] = 0.0
		elif d["vraag"] > 0.0 and d["open"] >= 1.0:
			d["vraag"] = maxf(0.0, d["vraag"] - dt)
		var wil: bool = d["vraag"] > 0.0
		if d["open"] > 0.05 and not wil and _in_deur(d):
			wil = true                      # niet dicht op iemand
		if wil != d["wil"]:
			d["wil"] = wil
			if not wil:
				_klink("deur_piep", trein_maat(d["r"], d["c"], d["e"]))
		_beweeg(d, dt / (2.6 if wil else DICHT_SEC), dt)
	for d in pers:
		d["tijd"] = maxf(0.0, d["tijd"] - dt)
		d["wil"] = rijden.v < 0.5 and (d["tijd"] > 0.0 or d["open"] > 0.05 and _in_deur(d))
		_beweeg(d, dt / 1.1, dt)
	for nr in kop:
		var k: Dictionary = kop[nr]
		var was_: float = k["open"]
		k["open"] = move_toward(was_, 1.0 if k["wil"] else 0.0, dt / 4.0)
		if k["open"] != was_:
			for s in k["sporen"]:
				if s[2] == Animation.TYPE_POSITION_3D:
					s[0].position = k["anim"].position_track_interpolate(s[1], k["open"] * k["anim"].length)
				else:
					s[0].quaternion = k["anim"].rotation_track_interpolate(s[1], k["open"] * k["anim"].length)
	for t in tussen:
		var bij := false
		if absf(speler.x) < 1e5 and speler.z > (0.9 if H.is_empty() else 0.2) and absf(speler.y) < 1.5:
			var v := trein_maat(t["r"], t["c"], t["e"])
			bij = absf(speler.x - v.x) < (1.0 if t["draait"] else 1.35) and absf(speler.y - v.y) < 0.75 and (not t.has("h") or absf(speler.z - t["h"]) < 0.8)
		var was: float = t["open"]
		t["open"] = move_toward(t["open"], 1.0 if bij else 0.0, dt / 0.55)
		if t["open"] == was:
			continue
		if was == 0.0 or was == 1.0:
			_klink("poort_deur", trein_maat(t["r"], t["c"], t["e"]))
		var o := smoothstep(0.0, 1.0, t["open"])
		if t.has("breed"):
			t["n"].position = t["p0"] + Vector3(0, signf(t["e"]) * (-1.0 if t["om"] else 1.0) * t["breed"] * 0.94 * o, 0)
		elif t["draait"]:
			t["n"].rotation.z = -o * 1.5     # de dienstruimte in, zodat hij de stoel niet raakt
		else:
			t["n"].position = t["p0"] + Vector3(0, (-0.80 if t["e"] >= 0.0 else 0.80) * o, 0)


func _beweeg(d: Dictionary, stapje: float, _dt: float) -> void:
	var was: float = d["open"]
	d["open"] = move_toward(d["open"], 1.0 if d["wil"] else 0.0, stapje)
	if d["open"] == was:
		return
	_stand(d)
	var v := trein_maat(d["r"], d["c"], d["e"])
	if was == 0.0 or was == 1.0:
		_klink("poort_deur", v)
		if was == 0.0:
			d["met_trede"] = perron(d)
	d["trede"].visible = d["open"] > 0.03 and d.get("met_trede", false)
	d["trede"].position.z = -signf(v.y) * 0.42 * (1.0 - clampf(d["open"] * 2.5, 0.0, 1.0))


func _klink(n: String, v: Vector2) -> void:
	# alleen wat je kunt horen: 28 deuren tegelijk is één geluid genoeg
	if _geluid.has(n) and (not _geluid[n].playing or _geluid[n].get_playback_position() > 0.1):
		if absf(speler.x) > 1e5 or absf(speler.x - v.x) < 12.0:
			_geluid[n].position = _wagen[_rijtuig_bij(v.x)] * Vector3(-v.x, 1.8, v.y)
			_geluid[n].play()


func _in_deur(d: Dictionary) -> bool:
	var v := trein_maat(d["r"], d["c"], d["e"])
	return absf(speler.x - v.x) < 0.7 and speler.y * signf(v.y) > 0.95 and speler.y * signf(v.y) < 1.95 and speler.z < 2.5


## Open deur waar je nu in staat (of null). half = hoe ver uit het midden je mag.
func _doorgang(m: float, d: float) -> Variant:
	if absf(d) < 0.9 or absf(d) > 1.95:
		return null
	for q in deuren + pers:
		if q["open"] > 0.85:
			var v := trein_maat(q["r"], q["c"], q["e"])
			if signf(v.y) == signf(d) and absf(m - v.x) < q["half"] - R + 0.03:
				return q
	return null


## Kan je hier niet staan? q = (m, d, h) van je voeten.
func vast(q: Vector3) -> bool:
	if _tweede:                  # het stel erachter zit dicht
		var achter: float = q.x - STEL if voor == 1 else -q.x
		if achter > 0.3 and achter < STEL + 1.0 and q.z < 3.45 and absf(q.y) < 1.87:
			return true
	if not H.is_empty():
		return _vast_hs(q)
	if q.z > 3.45 or q.x < -0.35 or q.x > maten["lengte"] + 0.35 or absf(q.y) > 1.87:      # tot de perronrand, anders val je in de spleet
		return false
	if _doorgang(q.x, q.y) != null:
		return false
	for r in maten["rijtuigen"]:
		if q.x < r["x"] - 0.6 or q.x > r["x"] + r["lengte"] + 0.6:
			continue
		var c := rijtuig_maat(r, q.x, q.y)
		if _vakken[r["nr"]].any(func(v): return v.has_point(c)) and not _blokken[r["nr"]].any(func(v): return v.has_point(c)):
			var dicht := false
			for t in tussen:           # een deur die nog niet open is
				if t["r"] == r and absf(c.x - t["c"]) < 0.22 and t["open"] < 0.6:
					dicht = true
			if not dicht:
				return false
	return true


func _vast_hs(q: Vector3) -> bool:
	if q.z > H["zt"] + 0.1 or q.x < -0.35 or q.x > maten["lengte"] + 0.35 or absf(q.y) > 1.87:
		return false
	if _doorgang(q.x, q.y) != null:
		return false
	if absf(q.y) > 1.46:
		return true
	for t in tussen:           # een glazen deur die nog niet open is
		var v := trein_maat(t["r"], t["c"], t["e"])
		if absf(q.x - v.x) < 0.2 and absf(q.y - v.y) < 0.45 and absf(q.z - t["h"]) < 0.8 and t["open"] < 0.6:
			return true
	var h := vloer_bij(q.x, q.y, q.z, 1)
	return is_nan(h) or absf(h - q.z) > STAPJE


const STAPJE := 0.47            # zo hoog kun je in één keer stappen


## Vloer van de trein of een trede op deze plek, in wereldhoogte; NAN als je er niet op staat.
func hoogte(q: Vector3) -> float:
	if q.z > (3.45 if H.is_empty() else float(H["zt"])) or q.x < 0.0 or q.x > maten["lengte"] or absf(q.y) > TREDEN[-1][0]:
		return NAN
	if not H.is_empty() and absf(q.y) < 1.46:
		var h := vloer_bij(q.x, q.y, q.z, 1)
		return NAN if is_nan(h) and _doorgang(q.x, q.y) == null else RAIL + (VLOER if is_nan(h) else h)
	if absf(q.y) < 1.46:
		return RAIL + VLOER + (0.10 if cabine(q) else 0.0)
	var d = _doorgang(q.x, q.y)
	if d == null or not d.get("met_trede", false):
		return NAN
	return RAIL + (TREDEN[0][1] if absf(q.y) < TREDEN[0][0] else TREDEN[-1][1])


func binnen(q: Vector3) -> bool:
	if not H.is_empty():
		return q.x > 0.0 and q.x < maten["lengte"] and absf(q.y) < 1.46 and q.z > 0.2 and q.z < H["zt"] - 0.5
	return q.x > 0.0 and q.x < maten["lengte"] and absf(q.y) < 1.46 and q.z > 0.5 and q.z < 3.4


## In een cabine (voor of achter)?
func cabine(q: Vector3) -> bool:
	if not H.is_empty():
		var x: float = H["rijtuigen"][0]["xb"]
		return q.x < x or q.x > maten["lengte"] - x
	return q.x < 8.3 or q.x > maten["lengte"] - 8.3


## Personeelsdeur vlakbij, van binnen of van buiten (ook vanaf de grond).
func personeelsdeur(q: Vector3) -> Variant:
	for d in pers:
		var v := trein_maat(d["r"], d["c"], d["e"])
		if absf(q.x - v.x) < 1.1 and q.y * signf(v.y) > 0.35 and q.y * signf(v.y) < 3.2 and q.z < 2.2:
			return d
	return null


func open_pers(d: Dictionary, goed: bool) -> void:
	_klink("poort_goed" if goed else "poort_fout", trein_maat(d["r"], d["c"], d["e"]))
	if goed:
		d["tijd"] = 5.0


## Dichtstbijzijnde stoel, of leeg. Naast elkaar: de stoel waar je naar kijkt (kijk = richting op de grond, in de wereld).
func stoel(q: Vector3, kijk := Vector3.ZERO) -> Array:
	var best := []
	var af := 1.25 if not H.is_empty() else 0.95
	var k := Vector2.ZERO
	if kijk != Vector3.ZERO:
		var p := wereldplek(q.x, q.y, 0.0)
		var l := lokaal(Vector3(p.x + kijk.x * 0.5, p.y + kijk.y * 0.5, p.z))
		k = Vector2(l.x - q.x, l.y - q.y).normalized()
	for s in zitplekken:
		if s.size() > 5 and absf(s[5] - q.z) > 0.7:      # op het andere dek
			continue
		var d := Vector2(s[0] - q.x, s[1] - q.y)
		if d.length() > (1.25 if not H.is_empty() else 0.95):
			continue
		var a := d.length() - 0.6 * k.dot(d.normalized())
		if a < af:
			af = a
			best = s
	return best


## Waar in de trein ben je? Voor de regel bovenin.
func plaatsnaam(q: Vector3) -> String:
	if cabine(q):
		return "Cabine"
	for r in maten["rijtuigen"]:
		if q.x >= r["x"] - 0.45 and q.x <= r["x"] + r["lengte"] + 0.45:
			var c := rijtuig_maat(r, q.x, q.y).x
			if not H.is_empty():
				return "Rijtuig %d" % r["nr"] + ((" · bovendek" if q.z > 1.8 else " · benedendek") if H["dd"] and not r["mot"] else "")
			if r["nr"] in [1, 8] and c < 10.9:
				return "Dienstruimte"
			return "Rijtuig %d · %s" % [r["nr"], "bistro" if r["bistro"] and c > 10.4 else ("%de klas" % int(r["klasse"]) + (" · stiltecoupé" if r["stilte"] else ""))]
	return ""
