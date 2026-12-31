@tool
extends RefCounted
## HS Godot: tekent spoor, perrons, bovenleiding, seinen en borden van een stuk route (scripts/route.gd en scripts/stroom.gd).
## Hier wordt niets van HS Net nagerekend: alleen getekend wat in het routebestand staat.
##
## Assen van het bestand (meter): x langs de route, y naar links, z omhoog.
## In Godot: X = x, Y = z, Z = −y  (zie p()). Heeft de baan bochten, dan buigt `bocht` (scripts/baan.gd) alles mee.

const Landschap := preload("res://scripts/landschap.gd")
const Bovenleiding := preload("res://scripts/bovenleiding.gd")

var R: Dictionary = {}
var doel: Node3D             # hier komt alles onder
var wereld                   # vloeren en obstakels
var vertrekseinen: Array = []   # {halte, zet(groen)}: het vertreksein gaat pas op groen als je een rijweg hebt
var bocht = null             # null = rechte baan
static var _m := {}
static var _mesh := {}       # vormen die elk stuk gebruikt, één keer gemaakt


static func p(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3(x, z, -y)


func mat(naam: String, kleur: Color, ruw := 0.85, metaal := 0.0, gloed := 0.0) -> StandardMaterial3D:
	if _m.has(naam):
		return _m[naam]
	var m := StandardMaterial3D.new()
	m.albedo_color = kleur
	m.roughness = ruw
	m.metallic = metaal
	if gloed > 0.0:
		m.emission_enabled = true
		m.emission = kleur
		m.emission_energy_multiplier = gloed
	_m[naam] = m
	return m


## Een lijn van punten opknippen in stukken van ongeveer `stap` meter: [midden x, y, richting, lengte].
static func stukken(pts: Array, stap: float) -> Array:
	var uit := []
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		var d := Vector2(b[0] - a[0], b[1] - a[1])
		var n := maxi(1, ceili(d.length() / stap))
		for k in n:
			var s := Vector2(a[0], a[1]) + d * (float(k) / n)
			var e := Vector2(a[0], a[1]) + d * (float(k + 1) / n)
			var m := (s + e) * 0.5
			uit.append([m.x, m.y, atan2(e.y - s.y, e.x - s.x), (e - s).length()])
	return uit


## Transform voor een blok van 1×1×1: midden (x, y, z), richting h (rad, linksom), maten lang × hoog × breed.
static func blok_t(x: float, y: float, z: float, h: float, lang: float, hoog: float, breed: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, h) * Basis.from_scale(Vector3(lang, hoog, breed)), p(x, y, z))


func veel(naam: String, mesh: Mesh, ts: Array, m: Material, schaduw := true, tot := 0.0) -> void:
	if ts.is_empty():
		return
	if ts.size() > 2000:  # lange dingen in vakken van 300 m: wat achter je of ver weg ligt, tekent Godot dan niet
		var per := {}
		for t: Transform3D in ts:
			var k := floori(t.origin.x / 300.0)
			if not per.has(k):
				per[k] = []
			per[k].append(t)
		for k in per:
			vak(naam, mesh, per[k], m, schaduw, tot)
		return
	vak(naam, mesh, ts, m, schaduw, tot)


func vak(naam: String, mesh: Mesh, ts: Array, m: Material, schaduw: bool, tot: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, bocht.t(ts[i]) if bocht else ts[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = naam
	mi.multimesh = mm
	mi.material_override = m
	mi.visibility_range_end = tot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	doel.add_child(mi)


func los(naam: String, mesh: Mesh, t: Transform3D, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = naam
	mi.mesh = mesh
	mi.transform = bocht.t(t) if bocht else t
	mi.material_override = m
	doel.add_child(mi)
	return mi


func tekst(t: String, pos: Vector3, grootte := 1.0, kleur := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.position = pos              # tekst() op een gebogen baan: zie borden(), dat draait en buigt daarna
	l.pixel_size = 0.01 * grootte
	l.font_size = 64
	l.outline_size = 0
	l.modulate = kleur
	l.double_sided = false  # eenzijdig: anders zie je de tekst ook gespiegeld door het bord heen
	doel.add_child(l)
	return l


func is_hsl(x: float) -> bool:
	for g in R["spoorstukken"]:
		if x >= g["a"] and x < g["b"]:
			return g["hsl"]
	var rand: Dictionary = R["spoorstukken"][0 if x < 0.0 else -1]
	return rand["hsl"]


## HSL-dwarsligger: twee betonblokken met een stalen staaf ertussen, en de railbevestiging.
static func tweeblok() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		Landschap.blok(st, Vector3(0, 0, 0.78 * s), Vector3(0.29, 0.17, 0.84))
	var m := st.commit()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Landschap.blok(st, Vector3(0, 0.0, 0), Vector3(0.05, 0.05, 0.8))
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			Landschap.blok(st, Vector3(0, 0.1, 0.7175 * s + 0.1 * t), Vector3(0.12, 0.05, 0.09))
	st.commit(m)
	m.surface_set_material(0, _vast(Color(0.66, 0.64, 0.60), 0.95, 0.0))
	m.surface_set_material(1, _vast(Color(0.20, 0.13, 0.10), 0.8, 0.3))
	return m


static func _vast(k: Color, ruw: float, metaal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = k
	m.roughness = ruw
	m.metallic = metaal
	return m


## Vlak bordje dwars op het spoor, naar de trein toe (kijkend in de rijrichting): midden, maten, draai in het vlak (rad).
func plaat(naam: String, x: float, y: float, z: float, b: float, h: float, m: Material, draai := 0.0, dik := 0.02) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(dik, h, b)
	los(naam, mesh, Transform3D(Basis(Vector3.RIGHT, draai), p(x, y, z)), m)


## CAB of HTC: zwart vierkant met witte binnenrand; het systeem dat ophoudt is wit doorgestreept (ontwerp B, zoals op de site).
func systeembord(x: float, y: float, z: float, t: String, streep: bool) -> void:
	var zw := mat("bordzwart", Color(0.015, 0.015, 0.015), 0.6)
	var w := mat("bordwit", Color(0.95, 0.95, 0.95), 0.5, 0.0, 0.35)
	plaat("Bord %s" % t, x, y, z, 1.2, 1.2, zw)
	for s in [-1.0, 1.0]:
		plaat("rand", x - 0.012, y, z + 0.52 * s, 1.09, 0.05, w)
		plaat("rand", x - 0.012, y + 0.52 * s, z, 0.05, 1.09, w)
	var l := tekst(t, p(x - 0.026, y, z), 0.62)
	l.rotation.y = -PI / 2
	if bocht:
		l.transform = bocht.t(l.transform)
	if streep:  # van linksonder naar rechtsboven
		plaat("streep zwart", x - 0.032, y, z, 1.10, 0.19, zw, PI / 4)
		plaat("streep", x - 0.044, y, z, 1.14, 0.12, w, PI / 4)


## Bovenleidingsbord: blauwe ruit met witte rand. Aankondiging = twee liggende strepen, neer = één liggende, op = één staande.
func spanningsbord(x: float, y: float, teken: String, t: String) -> void:
	var blauw := mat("bordblauw", Color(0.02, 0.10, 0.42), 0.5, 0.0, 0.25)
	var w := mat("bordwit", Color(0.95, 0.95, 0.95), 0.5, 0.0, 0.35)
	var mast_ := mat("mast", Color(0.44, 0.47, 0.51), 0.5, 0.6)
	los("Spanningsbord paal", BoxMesh.new(), blok_t(x + 0.1, y, 2.0, 0.0, 0.12, 4.0, 0.12), mast_)
	plaat("Spanningsbord %s" % teken, x, y, 3.7, 1.0, 1.0, w, PI / 4)
	plaat("ruit", x - 0.012, y, 3.7, 0.9, 0.9, blauw, PI / 4)
	if teken == "op":
		plaat("teken", x - 0.026, y, 3.7, 0.14, 0.66, w)
	elif teken == "neer":
		plaat("teken", x - 0.026, y, 3.7, 0.66, 0.14, w)
	else:
		plaat("teken", x - 0.026, y + 0.17, 3.82, 0.36, 0.13, w)
		plaat("teken", x - 0.026, y - 0.17, 3.58, 0.36, 0.13, w)
	if t != "":
		plaat("onderbord", x, y, 2.62, 1.0, 0.42, w)
		var l := tekst(t, p(x - 0.02, y, 2.62), 0.48, Color.BLACK)
		l.rotation.y = -PI / 2
		if bocht:
			l.transform = bocht.t(l.transform)


## Ballastbed van 1 m lang en 1 hoog, met schuine kanten (halve breedte boven en onder).
static func ballastbed(boven := 1.75, onder := 2.7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := [Vector3(0, -0.5, -onder), Vector3(0, 0.5, -boven), Vector3(0, 0.5, boven), Vector3(0, -0.5, onder)]
	for i in 3:
		var n := Vector3(0, 1, [-0.32, 0.0, 0.32][i]).normalized()
		var a: Vector3 = q[i] - Vector3(0.5, 0, 0)
		var b: Vector3 = q[i + 1] - Vector3(0.5, 0, 0)
		for v in [a, a + Vector3.RIGHT, b, b, a + Vector3.RIGHT, b + Vector3.RIGHT]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()



## Eén keer gemaakte vormen en shadermaterialen: elk stuk baan gebruikt dezelfde.
static func _vorm(naam: String, maak: Callable) -> Mesh:
	if not _mesh.has(naam):
		_mesh[naam] = maak.call()
	return _mesh[naam]


static func _mat_shader(naam: String, waarden := {}) -> ShaderMaterial:
	var k := naam + str(waarden)
	if not _m.has(k):
		_m[k] = Landschap.shader(naam, waarden)
	return _m[k]


func sporen() -> void:
	var kubus: Mesh = _vorm("kubus", func(): return BoxMesh.new())
	# 1. sporen: twee rails (0,7175 m uit het midden), dwarsligger om de 0,6 m, ballastbed
	var rails := []
	var liggers := []
	var ballast := []
	var liggers_h := []
	var ballast_h := []
	var bed_h := []
	for s in R["sporen"]:
		if s["soort"] == "draad":
			continue
		for st in stukken(s["pts"], 4.0 if s["soort"] != "wissel" else 3.0):
			var h := is_hsl(st[0])
			var c := cos(st[2])
			var sn := sin(st[2])
			for o in [-0.7175, 0.7175]:
				rails.append(blok_t(st[0] - sn * o, st[1] + c * o, 0.08, st[2], st[3] + 0.02, 0.16, 0.07))
			if h and s["soort"] == "doorgaand":
				# HSL: één breed ballastbed onder allebei de sporen
				if s["id"] == "doorgaand-heen":
					bed_h.append(blok_t(st[0], st[1] - 2.25, -0.28, st[2], st[3] + 0.05, 0.3, 1.0))
				continue
			(ballast_h if h else ballast).append(blok_t(st[0], st[1], -0.28, st[2], st[3] + 0.05, 0.3, 1.0))
		if s["soort"] == "wissel":
			continue
		for st in stukken(s["pts"], 0.6):
			if is_hsl(st[0]):
				liggers_h.append(Transform3D(Basis(Vector3.UP, st[2]), p(st[0], st[1], -0.075)))
				continue
			liggers.append(blok_t(st[0], st[1], -0.06, st[2], 0.26, 0.16, 2.6))
	wissels(liggers, liggers_h)
	veel("Rails", kubus, rails, _mat_shader("rail"))
	veel("Dwarsliggers", kubus, liggers, mat("ligger", Color(0.36, 0.34, 0.31)), false, 1400.0)
	veel("Ballast", _vorm("ballast", ballastbed), ballast, _mat_shader("stenen", {"kleur": Color(0.60, 0.56, 0.51), "roest": 0.6}), false)
	var grijs := _mat_shader("stenen", {"kleur": Color(0.60, 0.60, 0.61), "maat": 0.06})
	veel("Ballast", _vorm("ballast", ballastbed), ballast_h, grijs, false)
	veel("Ballastbed HSL", _vorm("bed", func(): return ballastbed(4.1, 5.15)), bed_h, grijs, false)
	veel("Tweeblokdwarsliggers", _vorm("tweeblok", tweeblok), liggers_h, null, false, 1400.0)


## Wisselstraten: waar sporen bij elkaar komen liggen lange dwarsliggers onder allebei, met een puntstuk en strijkregels waar de rails
## kruisen, en een wisselmotor met trekstangen waar ze uit elkaar gaan.
func wissels(liggers: Array, liggers_h: Array) -> void:
	var paden := []
	for s in R["sporen"]:
		if s["soort"] == "wissel":
			paden.append([s["pts"], 0])
	if paden.is_empty():
		return
	var van := INF
	var tot := -INF
	for a in paden:
		van = minf(van, a[0][0][0])
		tot = maxf(tot, a[0][-1][0])
	var punt := []
	var strijk := []
	var motor := []
	var stang := []
	var vorig := {}                # paar sporen -> afstand op de vorige ligger
	var x := ceilf(van / 0.6) * 0.6
	while x < tot:
		var rij := []              # [y, helling, nummer]
		for k in paden.size():
			var pts: Array = paden[k][0]
			var j: int = paden[k][1]
			if x < pts[0][0] or x > pts[-1][0]:
				continue
			while j + 2 < pts.size() and pts[j + 1][0] < x:
				j += 1
			paden[k][1] = j
			var h: float = (pts[j + 1][1] - pts[j][1]) / maxf(0.001, pts[j + 1][0] - pts[j][0])
			rij.append([pts[j][1] + h * (x - pts[j][0]), h, k])
		rij.sort_custom(func(a, b): return a[0] < b[0])
		var i := 0
		while i < rij.size():
			var e := i
			while e + 1 < rij.size() and rij[e + 1][0] - rij[e][0] < 2.95:
				e += 1
			var y0: float = rij[i][0]
			var y1: float = rij[e][0]
			var hel := atan((rij[i][1] + rij[e][1]) * 0.5)
			if is_hsl(x):
				liggers_h.append(Transform3D(Basis(Vector3.UP, hel), p(x, (y0 + y1) * 0.5, -0.075)))
			else:
				liggers.append(blok_t(x, (y0 + y1) * 0.5, -0.06, hel, 0.26, 0.16, 2.6 + y1 - y0))
			for a in range(i, e + 1):
				for b in range(a + 1, e + 1):
					var d: float = rij[b][0] - rij[a][0]
					var sl := Vector2i(mini(rij[a][2], rij[b][2]), maxi(rij[a][2], rij[b][2]))
					if vorig.has(sl):
						var v: float = vorig[sl]
						if (v < 1.435) != (d < 1.435):
							var hm := atan((rij[a][1] + rij[b][1]) * 0.5)
							punt.append(blok_t(x, rij[a][0] + 0.7175, 0.055, hm, 2.6, 0.17, 0.17))
							strijk.append(blok_t(x, rij[a][0] - 0.7175 + 0.115, 0.095, atan(rij[a][1]), 4.2, 0.15, 0.045))
							strijk.append(blok_t(x, rij[b][0] + 0.7175 - 0.115, 0.095, atan(rij[b][1]), 4.2, 0.15, 0.045))
						if (v < 0.035) != (d < 0.035):
							var ruim: float = rij[e + 1][0] - y1 if e + 1 < rij.size() else 99.0
							var my: float = y1 + 1.75 if ruim > 3.9 else y0 - 1.75
							motor.append(blok_t(x, my, 0.06, hel, 0.85, 0.24, 0.42))
							for dx in [-0.18, 0.18]:
								stang.append(blok_t(x + dx, (my + (y0 + y1) * 0.5) * 0.5, 0.03, hel, 0.05, 0.05, absf(my - (y0 + y1) * 0.5) + 1.4))
					vorig[sl] = d
			i = e + 1
		x += 0.6
	var kubus: Mesh = _vorm("kubus", func(): return BoxMesh.new())
	veel("Puntstukken", kubus, punt, mat("puntstuk", Color(0.42, 0.40, 0.38), 0.35, 0.8), false, 500.0)
	veel("Strijkregels", kubus, strijk, mat("puntstuk", Color(0.42, 0.40, 0.38), 0.35, 0.8), false, 400.0)
	veel("Wisselmotoren", kubus, motor, mat("wisselmotor", Color(0.62, 0.60, 0.52), 0.6, 0.3), true, 500.0)
	veel("Trekstangen", kubus, stang, mat("trekstang", Color(0.20, 0.19, 0.18), 0.5, 0.6), false, 250.0)


func perrons() -> void:
	var kubus: Mesh = _vorm("kubus", func(): return BoxMesh.new())
	# 2. perrons (eilanden), witte rand en gele lijn, lantaarns en naamborden
	for pr in R["perrons"]:
		var lang: float = pr["x1"] - pr["x0"]
		var breed: float = pr["y1"] - pr["y0"]
		var cx: float = (pr["x0"] + pr["x1"]) * 0.5
		var cy: float = (pr["y0"] + pr["y1"]) * 0.5
		wereld.vloer(pr["x0"], pr["x1"], pr["y0"], pr["y1"], 0.65)
		los("Perron", kubus, blok_t(cx, cy, 0.1, 0.0, lang, 1.1, breed), Landschap.shader("perron"))
		for ye in [pr["y0"] + 0.2, pr["y1"] - 0.2]:
			los("Perronrand", kubus, blok_t(cx, ye, 0.66, 0.0, lang, 0.02, 0.4), mat("rand", Color(0.92, 0.92, 0.9)))
		for ye in [pr["y0"] + 0.75, pr["y1"] - 0.75]:
			los("Gele lijn", kubus, blok_t(cx, ye, 0.665, 0.0, lang, 0.02, 0.12), mat("geel", Color(1.0, 0.79, 0.09), 0.6))
	# gebouwen, kappen, lantaarns, meubels en borden: scripts/stations.gd (onderaan, bij het land)


func bovenleiding() -> void:
	# 3. bovenleiding: portalen, steunen en draden (scripts/bovenleiding.gd): 3 kV vakwerk, 25 kV losse masten
	var bl := Bovenleiding.new()
	bl.wereld = wereld
	bl.bocht = bocht
	bl.bouw(doel, R)


## Vormen van de seinen en borden van de site (modellen/verkeer/seinen.glb, uit hs-seinen3d.js): naam -> één Mesh.
static var _sein := {}
static func seinvormen() -> Dictionary:
	if not _sein.is_empty():
		return _sein
	var uit := {}
	var n: Node = load("res://modellen/verkeer/seinen.glb").instantiate()
	var top: Node = n.find_child("Seinen", true, false) if n.name != "Seinen" else n
	var mats := {}
	for g in (top if top else n).get_children():
		var m := ArrayMesh.new()
		for c in g.find_children("*", "MeshInstance3D", true, false) + ([g] if g is MeshInstance3D else []):
			var t: Transform3D = Transform3D.IDENTITY
			var q: Node = c
			while q != g:
				t = q.transform * t
				q = q.get_parent()
			for s in c.mesh.get_surface_count():
				var st := SurfaceTool.new()
				st.append_from(c.mesh, s, t)
				st.commit(m)
				var mt: Material = c.mesh.surface_get_material(s)
				if mt is StandardMaterial3D and mt.emission_enabled and mt.emission.get_luminance() > 0.02 and not mt.albedo_texture:
					if not mats.has(mt):          # een lamp heeft de kleur van zijn licht, ook van dichtbij
						var l: StandardMaterial3D = mt.duplicate()
						l.albedo_color = Color(0, 0, 0)
						l.emission_energy_multiplier = 1.0 if mt.emission.s < 0.1 and mt.emission_energy_multiplier <= 1.0 else 3.2
						mats[mt] = l
					mt = mats[mt]
				m.surface_set_material(m.get_surface_count() - 1, mt)
		uit[String(g.name)] = m
	n.free()
	_sein = uit
	return _sein


## Een sein of bord van de site neerzetten; om = voor treinen die de andere kant op rijden.
func langs(soort: String, x: float, y: float, om := false, ver := 1500.0) -> MeshInstance3D:
	var t := Transform3D(Basis(Vector3.UP, PI) if om else Basis.IDENTITY, p(x, y, 0.0))
	var mi := los(soort, seinvormen()[soort], t, null)
	mi.visibility_range_end = ver
	return mi


## Getal of naam op een bord, net voor het vlak (dx) op hoogte z.
func opschrift(t: String, x: float, y: float, z: float, dx: float, hoog: float, k: Color, om := false, ver := 90.0) -> void:
	var r := -1.0 if om else 1.0
	var l := Label3D.new()
	l.text = t
	l.font = load("res://fonts/Outfit-Bold.ttf")
	l.font_size = 64
	l.pixel_size = hoog / 48.0
	l.outline_size = 0
	l.modulate = k
	l.double_sided = false
	var q := Transform3D(Basis(Vector3.UP, (PI / 2 if om else -PI / 2)), p(x + dx * r, y, z))
	l.transform = bocht.t(q) if bocht else q
	l.visibility_range_end = ver
	doel.add_child(l)


## Een HTC-lichtsein dat van beeld kan wisselen. De naam komt op het nummerbord.
func lichtsein(s: Dictionary, beeld: String) -> MeshInstance3D:
	var om: bool = s.get("om", false)
	var smal := "_smal" if s.get("smal", false) else ""
	var mi := langs("Sein_%s%s" % [beeld, smal], s["x"], s["y"], om, 700.0 if s["soort"] == "spoor" else 2200.0)
	var r := -1.0 if om else 1.0
	var bordje := los("Nummerbord", _vorm("kubus", func(): return BoxMesh.new()), blok_t(s["x"] + 0.335 * r, s["y"], 2.35, 0.0, 0.02, 0.24, 0.62), mat("bordwit2", Color(0.95, 0.95, 0.93), 0.5))
	bordje.visibility_range_end = 120.0
	opschrift(String(s["naam"]), s["x"], s["y"], 2.35, 0.32, 0.12, Color(0.05, 0.05, 0.05), om, 45.0)
	if wereld:
		wereld.paal(s["x"] + 0.48 * r, s["y"], 0.35)
	return mi


## Welk beeld toont een sein, uit het cabinesein van de DMI (kleur en cijfer)?
static func beeld_van(kleur: String, cijfer: String) -> String:
	if kleur == "r":
		return "stop"
	if kleur == "g":
		return "140"
	return cijfer + "0" if cijfer != "" else "40"


## Seinen en borden van een rit door het gewest: de vormen van de site.
func seinen_langs() -> void:
	for s in R["seinen"]:
		if s["soort"] == "etcs":
			langs("ETCS", s["x"], s["y"])
			opschrift(String(s["naam"]), s["x"], s["y"], 1.67, -0.03, 0.11, Color(0.05, 0.05, 0.05))
			continue
		var smal := "_smal" if s.get("smal", false) else ""
		var vrij_: String = s["vrij"] if s.has("vrij") else beeld_van(s["groen"]["beeld"], s["groen"]["cijfer"]) if s.has("groen") else beeld_van(s["beeld"], s["cijfer"])
		var mi := lichtsein(s, "stop" if s["soort"] in ["dep", "spoor"] else vrij_)
		var vormen := seinvormen()
		if s.get("bd", false):     # blauw BD: hier houdt het HTC-gebied op
			los("BD-bak", _vorm("kubus", func(): return BoxMesh.new()), blok_t(s["x"], s["y"], 3.05, 0.0, 0.16, 0.52, 0.86), mat("zwart", Color(0.04, 0.04, 0.05), 0.6))
			opschrift("BD", s["x"], s["y"], 3.05, -0.09, 0.30, Color(0.35, 0.62, 1.0), false, 900.0)
		var groen_: Mesh = vormen["Sein_%s%s" % [vrij_, smal]]
		var rood_: Mesh = vormen["Sein_stop" + smal]
		vertrekseinen.append({"soort": s["soort"], "id": s.get("id", ""), "halte": s.get("halte", -1), "x": s["xr"], "om": s.get("om", false), "spoor": s.get("spoor", 0), "zet": func(vrij: bool):
			mi.mesh = groen_ if vrij else rood_})
	for b in R["borden"]:
		match String(b["soort"]):
			"snelheid":
				langs(b["vorm"], b["x"], b["y"])
			"baken":
				langs("Baken_%d" % int(b["n"]), b["x"], b["y"], false, 500.0)
			"km":
				langs("Km", b["x"], b["y"], false, 500.0)
				opschrift(String(b["tekst"]), b["x"], b["y"], 1.5, -0.03, 0.17 if String(b["tekst"]).length() > 2 else 0.25, Color.WHITE, false, 160.0)
			"hm":
				langs("Hm", b["x"], b["y"], false, 200.0)
				opschrift(String(b["tekst"]), b["x"], b["y"], 0.95, -0.03, 0.15, Color(0.05, 0.05, 0.05), false, 70.0)


## Seinen, borden, kilometerpaaltjes en balises.
func borden() -> void:
	var kubus: Mesh = _vorm("kubus", func(): return BoxMesh.new())
	var mast := mat("mast", Color(0.44, 0.47, 0.51), 0.5, 0.6)
	var bol: Mesh = _vorm("bol", func():
		var b := SphereMesh.new()
		b.radius = 0.5
		b.height = 1.0
		return b)
	var nieuw: bool = R.get("van_site", false)
	if nieuw:
		seinen_langs()
	# 4. seinen: mast, zwart paneel, drie lampen (groen boven, geel, rood); het beeld uit het bestand
	var zwart := mat("zwart", Color(0.04, 0.04, 0.05), 0.6)
	var lampkleur := {"g": Color(0.1, 1.0, 0.45), "y": Color(1.0, 0.8, 0.1), "r": Color(1.0, 0.12, 0.1)}
	for s in ([] if nieuw else R["seinen"]):
		los("Sein %s mast" % s["naam"], kubus, blok_t(s["x"], s["y"], 2.8, 0.0, 0.2, 5.6, 0.2), mast)
		los("Sein %s paneel" % s["naam"], kubus, blok_t(s["x"], s["y"], 5.2, 0.0, 0.22, 1.75, 0.86), zwart)
		los("Sein %s bovenpaneel" % s["naam"], kubus, blok_t(s["x"], s["y"], 6.45, 0.0, 0.2, 0.58, 0.78), zwart)
		var i := 0
		var lampen := {}
		for k in ["g", "y", "r"]:
			var aan: bool = s["beeld"] == k
			var m := mat("lamp_" + k, lampkleur[k], 0.3, 0.0, 4.0) if aan else mat("uit", Color(0.1, 0.1, 0.1), 0.4)
			lampen[k] = los("Sein %s lamp %s" % [s["naam"], k], bol, blok_t(s["x"] - 0.14, s["y"], 5.75 - i * 0.55, 0.0, 0.32, 0.32, 0.32), m)
			i += 1
		if s.has("groen"):
			var gr: Dictionary = s["groen"]
			var cijf := tekst(String(gr["cijfer"]), p(s["x"] - 0.12, s["y"], 6.45), 0.6, Color(1.0, 0.8, 0.1))
			cijf.rotation.y = -PI / 2
			if bocht:
				cijf.transform = bocht.t(cijf.transform)
			cijf.visible = false
			var uit_ := mat("uit", Color(0.1, 0.1, 0.1), 0.4)
			var aan_ := {}
			for k in ["g", "y", "r"]:
				aan_[k] = mat("lamp_" + k, lampkleur[k], 0.3, 0.0, 4.0)
			vertrekseinen.append({"halte": s["halte"], "zet": func(vrij: bool):
				cijf.visible = vrij
				for k in lampen:
					lampen[k].material_override = aan_[k] if k == (gr["beeld"] if vrij else "r") else uit_})
		if String(s.get("cijfer", "")) != "":
			# BD (blauw) = einde van het HTC-gebied
			var c := tekst(String(s["cijfer"]), p(s["x"] - 0.12, s["y"], 6.45), 0.6, Color(0.35, 0.6, 1.0) if s.get("bd", false) else Color(1.0, 0.8, 0.1))
			c.rotation.y = -PI / 2
			if bocht:
				c.transform = bocht.t(c.transform)

	# 5. borden: stopbord en kilometerpaaltjes (dwars op het spoor, leesbaar vanuit de cabine)
	var wit := mat("wit", Color(0.95, 0.95, 0.95), 0.5)
	for b in R["borden"]:
		if b["soort"] == "stopbord":
			los("Stopbord", kubus, blok_t(b["x"], b["y"], 2.6, 0.0, 0.05, 0.8, 0.8), wit)
			los("Stopbord paal", kubus, blok_t(b["x"], b["y"], 1.1, 0.0, 0.1, 2.2, 0.1), mast)
			var st := tekst("STOP", p(b["x"] - 0.04, b["y"], 2.6), 0.5, Color.BLACK)
			st.rotation.y = -PI / 2
			if bocht:
				st.transform = bocht.t(st.transform)
		elif b["soort"] == "km" and not nieuw:
			los("Km %s" % b["tekst"], kubus, blok_t(b["x"], b["y"], 1.2, 0.0, 0.05, 0.7, 0.5), wit)
			var kt := tekst(String(b["tekst"]), p(b["x"] - 0.04, b["y"], 1.2), 0.6, Color.BLACK)
			kt.rotation.y = -PI / 2
			if bocht:
				kt.transform = bocht.t(kt.transform)
		elif b["soort"] == "systeemgrens":
			los("Grens paal", kubus, blok_t(b["x"] + 0.1, b["y"], 2.3, 0.0, 0.14, 4.6, 0.14), mast)
			systeembord(b["x"], b["y"], 4.0, b["boven"], false)
			systeembord(b["x"], b["y"], 2.7, b["onder"], b.get("onderDoorgestreept", true))
		elif b["soort"] == "radio":
			los("Radiobord paal", kubus, blok_t(b["x"] + 0.1, b["y"], 1.6, 0.0, 0.1, 3.2, 0.1), mast)
			plaat("Radiobord", b["x"], b["y"], 2.75, 1.5, 0.95, mat("bordblauw", Color(0.02, 0.10, 0.42), 0.5, 0.0, 0.25))
			opschrift("GSM-R", b["x"], b["y"], 2.98, -0.03, 0.17, Color.WHITE, false, 260.0)
			opschrift(String(b["tekst"]), b["x"], b["y"], 2.58, -0.03, 0.25, Color(1.0, 0.79, 0.09), false, 320.0)
		elif b["soort"] == "spanning":
			spanningsbord(b["x"], b["y"], b["teken"], b.get("tekst", ""))
	var geelm := mat("balise", Color(1.0, 0.79, 0.09), 0.6)
	for b in R["balises"]:
		los("Eurobalise %s" % b["groep"], kubus, blok_t(b["x"], b["y"], 0.1, 0.0, 0.5, 0.12, 0.36), geelm)
