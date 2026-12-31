@tool
extends RefCounted
## HS Godot: bovenleiding. Waar portalen, sporen en rijdraadhoogte staan en welke spanning er is, komt uit het
## routebestand; hier krijgt het alleen vorm.
##   3 kV            A = vakwerkportaal, twee rijdraden
##   25 kV, HSL      C = losse H-mast per spoor met schuine uitligger, voedingsdraad aan de buitenkant, aarddraad (LGV-stijl)
##   25 kV, station  B = portaal met slanke stalen balk (meer dan twee sporen naast elkaar)

const Land := preload("res://scripts/landschap.gd")
const ONDER := 7.55          # onderkant van de balk
const MAX_OVERSPANNING := 46.0
const AFSPAN := 14.0         # lengte van de afspanning bij een stootjuk
const MAST_C := 3.6          # afstand mast C tot hart spoor
const ANKER := 18            # om de zoveel masten C een mast met tuidraden

var wereld
var bocht = null            # scripts/baan.gd: de baan heeft hier bochten
static var _vormen := {}    # mastvormen, één keer gemaakt
var ouder: Node3D
var R := {}
var H := 5.65                # hoogte rijdraad
var staal := {}              # per ontwerp
var beton: StandardMaterial3D
var zwart: StandardMaterial3D
var glas: StandardMaterial3D
var koper: StandardMaterial3D


func bouw(naar: Node3D, route: Dictionary) -> void:
	ouder = naar
	R = route
	H = R.get("rijdraadHoogte", 5.65)
	staal = {"A": _mat(Color(0.33, 0.37, 0.36), 0.6, 0.55), "B": _mat(Color(0.55, 0.58, 0.60), 0.6, 0.55), "C": _mat(Color(0.64, 0.68, 0.71), 0.42, 0.65)}
	beton = _mat(Color(0.55, 0.54, 0.51), 0.95, 0.0)
	zwart = _mat(Color(0.05, 0.05, 0.055), 0.6, 0.0)
	glas = _mat(Color(0.30, 0.13, 0.08), 0.25, 0.0)
	koper = _mat(Color(0.22, 0.16, 0.12), 0.45, 0.7)

	var sporen := []
	for s in R["sporen"]:
		if s.get("kaal", false):   # spoor van een wissel: de draden staan er apart bij
			continue
		var a := PackedVector2Array()
		for q in s["pts"]:
			a.append(Vector2(q[0], q[1]))
		sporen.append(a)

	var vakmaat := {"A": 1.2, "B": 3.0}
	var masten := {"A": [], "B": [], "C": []}
	var balken := {"A": [], "B": []}
	var armen := {"A": [], "B": []}
	var tuien := []
	var rij_c := []          # [x, y rechts, y links] van de masten C, voor voedings- en aarddraad
	for po in R["portalen"]:
		var x: float = po["x"]
		var ys := []          # sporen onder dit portaal, dubbele weg
		for a in sporen:
			var y = spoor_y(a, x)
			if y != null:
				ys.append(y)
		ys.sort()
		var uniek := []
		for y in ys:
			if uniek.is_empty() or y - uniek[-1] > 1.2:
				uniek.append(y)
		var buiten: bool = po.get("buiten", false)     # staat in het volgende stuk; hier alleen de draden ernaartoe
		var o := "A" if po["e"] != "25" else ("C" if uniek.size() == 2 and uniek[1] - uniek[0] < 6.0 else "B")
		if buiten:
			if o == "C":
				rij_c.append([x, uniek[0], uniek[1]])
			continue
		if o == "C":
			# lokaal: spoor in het midden, mast aan de kant −z (links van het spoor); rechts gespiegeld
			masten["C"].append(Transform3D(Basis.IDENTITY, Vector3(x, 0, -uniek[1])))
			masten["C"].append(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, -uniek[0])))
			rij_c.append([x, uniek[0], uniek[1]])
			if wereld:
				wereld.paal(x, uniek[1] + MAST_C, 0.22)
				wereld.paal(x, uniek[0] - MAST_C, 0.22)
			if (int(po["nr"]) if po.has("nr") else rij_c.size()) % ANKER == 0:
				tuien.append(masten["C"][-1])
				tuien.append(masten["C"][-2])
			continue
		var mast_y := steunen(float(po["yrechts"]), float(po["ylinks"]), uniek)
		for y in mast_y:
			if wereld:
				wereld.paal(x, y, 0.32)
			masten[o].append(Transform3D(Basis.IDENTITY, Vector3(x, 0, -y)))
		var a0: float = mast_y[0] - 0.35
		var a1: float = mast_y[-1] + 0.35
		var n := maxi(1, roundi((a1 - a0) / vakmaat[o]))
		var stap := (a1 - a0) / n
		for i in n:
			balken[o].append(Transform3D(Basis.from_scale(Vector3(1, 1, stap / vakmaat[o])), Vector3(x, ONDER, -(a0 + (i + 0.5) * stap))))
		if po.get("eind", false):
			continue          # hier zitten de draden zelf aan de balk vast, zie draden()
		for i in uniek.size():
			# steun aan de kant met de meeste ruimte
			var links: float = (uniek[i + 1] - uniek[i]) if i + 1 < uniek.size() else 99.0
			var rechts: float = (uniek[i] - uniek[i - 1]) if i > 0 else 99.0
			var kant := 1.0 if links >= rechts else -1.0
			if maxf(links, rechts) < 3.4:
				continue
			armen[o].append(Transform3D(Basis(Vector3.UP, 0.0 if kant > 0.0 else PI), Vector3(x, 0, -uniek[i])))

	for o in ["A", "B"]:
		if masten[o].is_empty():
			continue
		zet("Masten", vorm("mast_mesh" + o, func(): return mast_mesh(o)), masten[o], 0.0, 0.0)
		zet("Mastvoeten", vorm("voet_mesh", func(): return voet_mesh()), masten[o], 0.0, 500.0)
		zet("Portaalbalken", vorm("balk_mesh" + o, func(): return balk_mesh(o, vakmaat[o])), balken[o], 0.0, 0.0)
		zet("Hangsteunen", vorm("arm_mesh" + o, func(): return arm_mesh(o)), armen[o], 0.0, 900.0)
	if not masten["C"].is_empty():
		zet("HSL-masten", vorm("hsl_mast_mesh", func(): return hsl_mast_mesh()), masten["C"], 0.0, 0.0)
		zet("HSL-uitliggers", vorm("hsl_arm_mesh", func(): return hsl_arm_mesh()), masten["C"], 0.0, 1500.0)
		zet("HSL-tuidraden", vorm("tui_mesh", func(): return tui_mesh()), tuien, 0.0, 500.0)
	draden(sporen, rij_c)


static func vorm(naam: String, maak: Callable) -> Mesh:
	if not _vormen.has(naam):
		_vormen[naam] = maak.call()
	return _vormen[naam]


static func _mat(k: Color, ruw: float, metaal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	m.metallic = metaal
	return m


static func spoor_y(a: PackedVector2Array, x: float):
	if x < a[0].x - 0.05 or x > a[-1].x + 0.05:   # ook als een stuk precies bij een portaal begint
		return null
	for i in range(1, a.size()):
		if x <= a[i].x:
			return lerpf(a[i - 1].y, a[i].y, (x - a[i - 1].x) / maxf(0.001, a[i].x - a[i - 1].x))
	return a[-1].y


## Een brede overspanning krijgt tussenmasten: alleen waar tussen twee sporen genoeg ruimte is.
static func steunen(van: float, tot: float, ys: Array) -> Array:
	var uit := [van]
	var plekken := []
	for i in range(1, ys.size()):
		if ys[i] - ys[i - 1] >= 5.8:
			plekken.append((ys[i] + ys[i - 1]) * 0.5)
	while tot - uit[-1] > MAX_OVERSPANNING:
		var keus = null
		for q in plekken:
			if q > uit[-1] + 6.0 and q - uit[-1] <= MAX_OVERSPANNING and tot - q > 6.0:
				keus = q
		if keus == null:
			break
		uit.append(keus)
	uit.append(tot)
	return uit


## Staaf tussen twee punten (vierkant).
static func staaf(st: SurfaceTool, a: Vector3, b: Vector3, dik: float) -> void:
	var d := b - a
	var z := d.normalized()
	var u := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	Land.blok(st, (a + b) * 0.5, Vector3(dik, dik, d.length()), Basis(u, z.cross(u), z))


static func nieuw() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func mast_mesh(ontwerp: String) -> ArrayMesh:
	var st := nieuw()
	if ontwerp == "A":
		# vakwerkmast: vier hoekprofielen die naar boven iets smaller worden, met diagonalen
		var top := ONDER + 0.95
		var br := func(h: float) -> Vector2: return Vector2(lerpf(0.36, 0.24, h / top), lerpf(0.30, 0.24, h / top))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var o: Vector2 = br.call(0.0)
				var t: Vector2 = br.call(top)
				staaf(st, Vector3(o.x * sx, 0.1, o.y * sz), Vector3(t.x * sx, top, t.y * sz), 0.085)
		var n := 11
		for i in n:
			var h0 := 0.35 + (top - 0.45) * i / n
			var h1 := 0.35 + (top - 0.45) * (i + 1) / n
			var o: Vector2 = br.call(h0)
			var t: Vector2 = br.call(h1)
			var w := 1.0 if i % 2 == 0 else -1.0
			for s in [-1.0, 1.0]:
				staaf(st, Vector3(-o.x * w, h0, o.y * s), Vector3(t.x * w, h1, t.y * s), 0.045)
				staaf(st, Vector3(o.x * s, h0, -o.y * w), Vector3(t.x * s, h1, t.y * w), 0.045)
	else:
		# H-profiel
		Land.blok(st, Vector3(0, 4.05, 0), Vector3(0.24, 8.1, 0.02))
		for s in [-1.0, 1.0]:
			Land.blok(st, Vector3(0.13 * s, 4.05, 0), Vector3(0.022, 8.1, 0.28))
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.5, 0.04, 0.5))
	var m := st.commit()
	m.surface_set_material(0, staal[ontwerp])
	return m


func voet_mesh() -> ArrayMesh:
	var st := nieuw()
	Land.blok(st, Vector3(0, -0.15, 0), Vector3(1.0, 0.7, 0.9))
	var m := st.commit()
	m.surface_set_material(0, beton)
	return m


## Eén vak van de portaalbalk, langs z, onderkant op 0.
func balk_mesh(ontwerp: String, l: float) -> ArrayMesh:
	var st := nieuw()
	var e := l * 0.5
	if ontwerp == "A":
		var h := 0.85
		var b := 0.27
		for sx in [-1.0, 1.0]:
			staaf(st, Vector3(b * sx, 0.05, -e), Vector3(b * sx, 0.05, e), 0.09)
			staaf(st, Vector3(b * sx, h, -e), Vector3(b * sx, h, e), 0.09)
			staaf(st, Vector3(b * sx, 0.05, -e), Vector3(b * sx, h, 0), 0.05)
			staaf(st, Vector3(b * sx, h, 0), Vector3(b * sx, 0.05, e), 0.05)
		for y in [0.05, h]:
			staaf(st, Vector3(-b, y, -e), Vector3(b, y, 0), 0.04)
			staaf(st, Vector3(b, y, 0), Vector3(-b, y, e), 0.04)
	else:
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.018, 0.40, l))
		for y in [0.012, 0.428]:
			Land.blok(st, Vector3(0, y, 0), Vector3(0.24, 0.024, l))
		Land.blok(st, Vector3(0, 0.22, 0), Vector3(0.2, 0.40, 0.015))
	var m := st.commit()
	m.surface_set_material(0, staal[ontwerp])
	return m


## Hangsteun voor één spoor: hangbuis vanaf de balk naast het spoor, uitligger, isolatoren en beide zijhouders.
## Lokaal: spoor in het midden, buis aan de linkerkant (−z).
func arm_mesh(ontwerp: String) -> ArrayMesh:
	var z := -1.75
	var kabel := H + 1.3
	var st := nieuw()
	staaf(st, Vector3(0, ONDER + 0.1, z), Vector3(0, H + 0.26, z), 0.10)      # blijft boven elke stroomafnemer, ook van het spoor ernaast
	staaf(st, Vector3(0, kabel - 0.02, z + 0.50), Vector3(0, kabel - 0.02, 0.18), 0.055)      # bovenbuis
	staaf(st, Vector3(0, H + 0.38, z + 0.50), Vector3(0, kabel - 0.05, -0.25), 0.05)       # schoor
	staaf(st, Vector3(0, H + 0.38, z + 0.50), Vector3(0, H + 0.38, 0.10), 0.04)            # zijhouderbuis
	staaf(st, Vector3(0, H + 0.36, 0.05), Vector3(0, H + 0.03, -0.72), 0.022)
	staaf(st, Vector3(0, H + 0.03, -0.72), Vector3(0, H + 0.03, 0.02), 0.022)
	var m := st.commit()
	st = nieuw()
	for y in [kabel - 0.02, H + 0.38]:   # isolatoren met schotels
		staaf(st, Vector3(0, y, z), Vector3(0, y, z + 0.52), 0.045)
		for i in 5:
			Land.buis(st, Vector3(0, y, z + 0.12 + i * 0.075), Vector3(0, y, z + 0.15 + i * 0.075), 0.085, 0.055, 8)
	st.commit(m)
	m.surface_set_material(0, staal[ontwerp])
	m.surface_set_material(1, glas)
	return m


## HSL-mast (LGV-stijl). Lokaal: spoor in het midden, mast op −z; alles naar buiten is dus nog verder −z.
func hsl_mast_mesh() -> ArrayMesh:
	var z := -MAST_C
	var top := 8.35
	var st := nieuw()
	Land.blok(st, Vector3(0, top * 0.5, z), Vector3(0.012, top, 0.21))         # lijf dwars op het spoor
	for s in [-1.0, 1.0]:
		Land.blok(st, Vector3(0, top * 0.5, z + 0.11 * s), Vector3(0.22, top, 0.016))
	# dwarsbalk bovenop, naar buiten, voor de voedingsdraad
	Land.blok(st, Vector3(0, top + 0.05, z - 0.52), Vector3(0.12, 0.10, 1.35))
	Land.blok(st, Vector3(0, 5.55, z), Vector3(0.26, 0.10, 0.27))
	Land.blok(st, Vector3(0, 7.72, z), Vector3(0.26, 0.10, 0.27))
	var m := st.commit()
	st = nieuw()
	Land.buis(st, Vector3(0, -0.3, z), Vector3(0, 0.02, z), 0.42, 0.42, 14)
	Land.buis(st, Vector3(0, 0.02, z), Vector3(0, 0.021, z), 0.42, 0.0, 14)
	st.commit(m)
	st = nieuw()
	Land.buis(st, Vector3(0, 0.0, z), Vector3(0, 0.34, z), 0.29, 0.22, 12)
	Land.buis(st, Vector3(0, 0.34, z), Vector3(0, 0.341, z), 0.22, 0.0, 12)
	st.commit(m)
	m.surface_set_material(0, staal["C"])
	m.surface_set_material(1, beton)
	m.surface_set_material(2, zwart)
	return m


## Uitligger: bovenbuis en schuine buis vanaf de mast naar de draagkabel, daaronder de zijhouder met gebogen arm.
func hsl_arm_mesh() -> ArrayMesh:
	var z := -MAST_C + 0.12
	var kabel := H + 1.3
	var punt := Vector3(0, kabel + 0.05, 0.12)
	var boven := Vector3(0, 7.72, z)
	var onder := Vector3(0, 5.55, z)
	var st := nieuw()
	buis_(st, boven.lerp(punt, 0.2), punt + Vector3(0, 0.02, 0.0), 0.024)
	buis_(st, onder.lerp(punt, 0.2), punt + (punt - onder).normalized() * 0.2, 0.036)
	# zijhouder: hangstuk aan de schuine buis, horizontale buis en gebogen arm naar de rijdraad
	var h1 := onder.lerp(punt, 0.55)
	var laag := Vector3(0, H + 0.36, h1.z)
	buis_(st, h1, laag, 0.018)
	buis_(st, laag + Vector3(0, 0, -0.25), Vector3(0, H + 0.36, 0.75), 0.022)
	buis_(st, Vector3(0, H + 0.36, 0.72), Vector3(0, H + 0.12, 0.72), 0.018)
	var vorig := Vector3(0, H + 0.14, 0.72)
	for i in range(1, 7):
		var t := i / 6.0
		var q := Vector3(0, H + 0.03 + 0.14 * (1.0 - t) + 0.10 * sin(PI * t), lerpf(0.72, -0.2, t))
		buis_(st, vorig, q, 0.017)
		vorig = q
	var m := st.commit()
	st = nieuw()
	for v in [[boven, boven.lerp(punt, 0.22)], [onder, onder.lerp(punt, 0.22)], [Vector3(0, 8.3, -MAST_C - 1.12), Vector3(0, 7.72, -MAST_C - 1.12)]]:
		buis_(st, v[0], v[1], 0.022)
		for i in 7:
			var t := 0.12 + i * 0.12
			var a: Vector3 = v[0].lerp(v[1], t)
			Land.buis(st, a, a + (v[1] - v[0]).normalized() * 0.03, 0.075, 0.04, 8)
	st.commit(m)
	m.surface_set_material(0, staal["C"])
	m.surface_set_material(1, _mat(Color(0.42, 0.40, 0.40), 0.3, 0.0))
	return m


static func buis_(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	Land.buis(st, a, b, r, r, 7)


## Tuidraden van een ankermast, langs het spoor naar de grond.
func tui_mesh() -> ArrayMesh:
	var st := nieuw()
	for y in [7.6, 6.2]:
		staaf(st, Vector3(0, y, -MAST_C), Vector3(5.2, 0.0, -MAST_C - 0.1), 0.018)
	Land.blok(st, Vector3(5.2, -0.1, -MAST_C - 0.1), Vector3(0.7, 0.4, 0.5))
	var m := st.commit()
	m.surface_set_material(0, staal["C"])
	return m


## Rijdraad (3 kV: twee naast elkaar, 25 kV: één; zigzag), draagkabel met zeeg en verticale hangers tussen de portalen.
func draden(sporen: Array, rij_c: Array) -> void:
	var xs := []
	var es := {}
	var nrs := {}
	for po in R["portalen"]:
		if po.has("nr"):
			nrs[float(po["x"])] = int(po["nr"])
		xs.append(float(po["x"]))
		es[float(po["x"])] = po["e"]
	var lijst := []
	var hangers := []
	var isolatoren := []
	var eind := NAN
	for po in R["portalen"]:
		if po.get("eind", false):
			eind = po["x"]
	for a: PackedVector2Array in sporen:
		var stops := [a[0].x]
		for x in xs:
			if x > a[0].x + 1.0 and x < a[-1].x - 1.0:
				stops.append(x)
		stops.append(a[-1].x)
		for i in range(1, stops.size()):
			var x0: float = stops[i - 1]
			var x1: float = stops[i]
			var l := x1 - x0
			var zz := 0.2 if (nrs[x0] if nrs.has(x0) else (nrs[x1] + 1 if nrs.has(x1) else roundi((x0 + 262.0) / 60.0))) % 2 == 0 else -0.2
			var y0: float = spoor_y(a, x0) + zz
			var y1: float = spoor_y(a, x1) - zz
			if i == 1 and absf(x0 - eind) < 0.1:
				# afspanning: de laatste meters lopen de draden omhoog en zitten met isolatoren aan de balk
				var c := x0 + AFSPAN
				for w in [[H, ONDER + 0.12, 0.016, y0], [H + 1.3, ONDER + 0.72, 0.018, spoor_y(a, x0)]]:
					var vast_ := Vector3(x0 + 0.3, w[1], -w[3])
					var los_ := Vector3(c, w[0], -w[3])
					var iso := vast_.move_toward(los_, 0.7)
					isolatoren.append(richt(vast_, iso))
					for d in ([-0.03, 0.03] if w[0] == H and es.get(x0) != "25" else [0.0]):
						lijst.append(draad(iso + Vector3(0, 0, d), los_ + Vector3(0, 0, d), w[2]))
				x0 = c
				l = x1 - x0
			elif i == stops.size() - 1 and absf(x1 - eind) < 0.1:
				var c := x1 - AFSPAN       # hetzelfde aan de andere kant: aankomst op een kopstation
				for w in [[H, ONDER + 0.12, 0.016, y1], [H + 1.3, ONDER + 0.72, 0.018, spoor_y(a, x1)]]:
					var vast_ := Vector3(x1 - 0.3, w[1], -w[3])
					var los_ := Vector3(c, w[0], -w[3])
					var iso := vast_.move_toward(los_, 0.7)
					isolatoren.append(richt(vast_, iso))
					for d in ([-0.03, 0.03] if w[0] == H and es.get(x1) != "25" else [0.0]):
						lijst.append(draad(iso + Vector3(0, 0, d), los_ + Vector3(0, 0, d), w[2]))
				x1 = c
				l = x1 - x0
			# in een wisselstraat volgt de draad het spoor, zodat hij altijd boven het midden van de stroomafnemer blijft
			var delen := 6 if (bocht and not bocht.recht) or a.size() > 2 else 1
			var zy := func(f: float) -> float:
				return spoor_y(a, lerpf(x0, x1, f)) + lerpf(zz, -zz, f)
			for d in ([0.0] if es.get(x0, es.get(x1, "3")) == "25" else [-0.03, 0.03]):
				for k in delen:
					var f0 := float(k) / delen
					var f1 := float(k + 1) / delen
					lijst.append(draad(Vector3(lerpf(x0, x1, f0), H, -zy.call(f0) + d), Vector3(lerpf(x0, x1, f1), H, -zy.call(f1) + d), 0.016))
			var zeeg := 0.95 * pow(l / 60.0, 2.0)
			var n := maxi(1, ceili(l / 7.5))
			var vorig := Vector3(x0, H + 1.3, -y0)
			for k in range(1, n + 1):
				var t := float(k) / n
				var q := Vector3(lerpf(x0, x1, t), H + 1.3 - zeeg * 4.0 * t * (1.0 - t), -zy.call(t))
				lijst.append(draad(vorig, q, 0.018))
				if k < n:
					hangers.append(draad(Vector3(q.x, H, q.z), q, 0.009))
				vorig = q
	# HSL: voedingsdraad onder de dwarsbalk en aarddraad aan de mast, aan beide kanten
	for i in range(1, rij_c.size()):
		var a: Array = rij_c[i - 1]
		var b: Array = rij_c[i]
		if b[0] - a[0] > 100.0:
			continue
		for kant in [1.0, -1.0]:
			var ya: float = a[2] if kant > 0.0 else a[1]
			var yb: float = b[2] if kant > 0.0 else b[1]
			for w in [[MAST_C + 1.12, 7.70, 1.0, 0.024], [MAST_C + 0.14, 6.05, 0.75, 0.016]]:
				var vorig := Vector3(a[0], w[1], -(ya + kant * w[0]))
				for k in range(1, 9):
					var t := k / 8.0
					var q := Vector3(lerpf(a[0], b[0], t), w[1] - w[2] * 4.0 * t * (1.0 - t), -(lerpf(ya, yb, t) + kant * w[0]))
					lijst.append(draad(vorig, q, w[3]))
					vorig = q
	var st := nieuw()
	Land.blok(st, Vector3.ZERO, Vector3.ONE)
	var m := vorm("draad", st.commit)
	m.surface_set_material(0, koper)
	zet("Draden", m, lijst, 0.0, 0.0, false)
	if not isolatoren.is_empty():
		st = nieuw()
		staaf(st, Vector3(0, 0, -0.35), Vector3(0, 0, 0.35), 0.045)
		for i in 7:
			Land.buis(st, Vector3(0, 0, -0.28 + i * 0.085), Vector3(0, 0, -0.25 + i * 0.085), 0.09, 0.055, 8)
		var g := st.commit()
		g.surface_set_material(0, glas)
		zet("Isolatoren", g, isolatoren, 0.0, 400.0, false)
	zet("Hangers", m, hangers, 0.0, 220.0, false)


## Tussen a en b, op ware grootte, z langs de lijn.
static func richt(a: Vector3, b: Vector3) -> Transform3D:
	var z := (b - a).normalized()
	var u := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(u, z.cross(u), z), (a + b) * 0.5)


static func draad(a: Vector3, b: Vector3, dik: float) -> Transform3D:
	var d := b - a
	var z := d.normalized()
	var u := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	return Transform3D(Basis(u * dik, z.cross(u) * dik, d), (a + b) * 0.5)


## Per 240 m één MultiMesh, zodat wat achter je ligt niet meegetekend wordt.
func zet(naam: String, mesh: Mesh, ts: Array, van: float, tot: float, schaduw := true) -> void:
	if ts.is_empty():
		return
	var per := {}
	for t: Transform3D in ts:
		var k := floori(t.origin.x / 240.0)
		if not per.has(k):
			per[k] = []
		per[k].append(t)
	for k in per:
		var m := Vector3((k + 0.5) * 240.0, 0, 0)
		if bocht:
			m = bocht.p(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = per[k].size()
		for i in per[k].size():
			var t: Transform3D = bocht.t(per[k][i]) if bocht else per[k][i]
			mm.set_instance_transform(i, Transform3D(t.basis, t.origin - m))
		var mi := MultiMeshInstance3D.new()
		mi.name = naam
		mi.multimesh = mm
		mi.position = m
		mi.visibility_range_begin = van
		mi.visibility_range_end = tot + 120.0 if tot > 0.0 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		ouder.add_child(mi)
