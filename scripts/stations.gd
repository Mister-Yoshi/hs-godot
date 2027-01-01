@tool
extends RefCounted
## HS Godot: de stations. Sporen, perrons, namen en aantallen komen uit het routebestand (HS Net); hier krijgt het vorm:
##   kopstation met veel sporen     grote kap van drie beuken, hoofdgebouw met klokkentoren
##   doorgaand met veel sporen      golvend dak, glazen passerelle over de sporen, terminal (en verkeerstoren bij een luchthaven)
##   de rest                        vlinderkap per eilandperron en een stationsgebouw naast het spoor
## Borden (borden/) zijn echte beelden van de site, gemaakt met tools/borden.mjs: naambord uit HS-Diensten, perronbord uit HS Reisinformatie.

const Vertrekbord := preload("res://scripts/vertrekbord.gd")
const Land := preload("res://scripts/landschap.gd")
const Reizigers := preload("res://scripts/reizigers.gd")
const Poortjes := preload("res://scripts/poortjes.gd")
const Bov := preload("res://scripts/bovenleiding.gd")
const STOOTJUK := 4.4       # stootjukken, meter vanaf het begin van het perron
const UUR := 7
const MINUUT := 42

var wereld                   # wereld.gd: vloeren en obstakels voor wie uitstapt
var ouder: Node3D
var vrij: Array = []         # [x0, x1, y0, y1] van gebouwen, voor landschap.gd
var drukte := 1.0             # hoeveel reizigers (0 = niemand)
var hal_ := {}                # maten van de stationshal, voor de reizigers
var R_perrons: Array = []    # perrons van het station dat gebouwd wordt
var _m := {}
var _tex := {}


func bouw(naar: Node3D, R: Dictionary, _bouw_van: float) -> void:
	ouder = naar
	for kant in ["van", "naar"]:
		een(R[kant], R["perrons"])


## Eén station (perrons van andere stations tellen niet mee).
func een(s: Dictionary, perrons: Array) -> void:
	var ps: Array = perrons.filter(func(o): return o["station"] == s["naam"])
	if ps.is_empty():
		return
	hal_ = {}
	wereld.zitplekken = []
	if s["kop"] and s["n"] >= 8:
		kopstation(s, ps)
	elif s["n"] >= 12:
		luchthaven(s, ps)
	else:
		gewoon(s, ps)
	if drukte > 0.0:
		var rz := Reizigers.new()
		ouder.add_child(rz)
		rz.bouw(self, s, ps, hal_, wereld.zitplekken, drukte)
		wereld.mensen.append(rz)


# ---------- hulpjes ----------

## In het gewest Rutledge ligt de bordtaal in HS Net niet vast: daar is alles NL en FR.
static func tweetalig(s: Dictionary) -> bool:
	return s["gewest"] == "Rutledge"


## Naambord op een perron: perron 1|2 Nederlands, 3|4 Frans, 5|6 Nederlands … (de perronborden zijn net zo gemaakt)
static func naambord(s: Dictionary, spoor: int) -> String:
	return "naam-%s%s.png" % [s["id"], "-fr" if tweetalig(s) and ((spoor - 1) >> 1) % 2 == 1 else ""]


## Verlichte losse letters op een gevel, met het HS-logo ervoor en de S van de S-treinen erachter. h = letterhoogte (em).
## Lokaal gelezen van links naar rechts; `kijk` = draaiing, plek = midden.
## s["geen_s"]: zonder de S van de S-treinen.
func gevelletters(s: Dictionary, plek: Vector3, h: float, kijk: float) -> void:
	var t: String = s["naam"]
	if tweetalig(s) and s["naamFr"] != s["naam"]:
		t += " | " + s["naamFr"]
	var g := Node3D.new()
	g.name = "Gevelletters"
	g.position = plek
	g.rotation_degrees.y = kijk
	ouder.add_child(g)
	var licht := mat("letterlicht", Color(0.97, 0.98, 1.0), 0.4, 0.0, 1.5)
	var tm := TextMesh.new()
	tm.font = load("res://fonts/Outfit-Bold.ttf")
	tm.text = t
	tm.font_size = 64
	tm.pixel_size = h / 64.0
	tm.depth = 0.16
	var b := tm.get_aabb().size.x
	var logo := h * 1.35
	var ring := h * 0.95
	var met_s: bool = not s.get("geen_s", false)
	var totaal := logo + 0.5 * h + b + (0.5 * h + ring if met_s else 0.0)
	var x := -totaal * 0.5
	var los_ := func(m: Mesh, mt: Material, q: Vector3) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mt
		mi.position = q
		g.add_child(mi)
		return mi
	# logo: drie schuine blokken, zelfde verhouding als hs.js
	var hl := logo * 26.0 / 44.0
	for k in 3:
		var st := nieuw()
		var br: float = logo * [12.0, 12.0, 8.0][k] / 44.0
		Land.blok(st, Vector3(br * 0.5 + hl * 4.0 / 26.0, 0, 0), Vector3(br, hl, 0.16), Basis(Vector3(1, 0, 0), Vector3(8.0 / 26.0, 1, 0), Vector3(0, 0, 1)))
		los_.call(st.commit(), mat("logo%d" % k, [Color("ff4136"), Color("4d7cff"), Color("c3c6ca")][k], 0.4, 0.0, 1.1), Vector3(x + logo * k * 14.0 / 44.0, 0, 0))
	x += logo + 0.5 * h
	los_.call(tm, licht, Vector3(x + b * 0.5, 0, 0))
	x += b + 0.5 * h + ring * 0.5
	if met_s:
		var schijf := CylinderMesh.new()
		schijf.top_radius = ring * 0.5
		schijf.bottom_radius = ring * 0.5
		schijf.height = 0.14
		los_.call(schijf, licht, Vector3(x, 0, 0)).rotation_degrees.x = 90.0
		var sm := TextMesh.new()
		sm.font = tm.font
		sm.text = "S"
		sm.font_size = 64
		sm.pixel_size = ring * 0.95 / 64.0
		sm.depth = 0.05
		los_.call(sm, mat("letterzwart", Color(0.01, 0.015, 0.03), 0.5), Vector3(x, 0, 0.08))
	# twee dunne rails waar de letters op staan
	var st := nieuw()
	for y in [-h * 0.18, h * 0.18]:
		Land.blok(st, Vector3(0, y, -0.14), Vector3(totaal, 0.07, 0.07))
	los_.call(st.commit(), staal(), Vector3.ZERO)


static func p(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


func mat(naam: String, k: Color, ruw := 0.85, metaal := 0.0, gloed := 0.0) -> StandardMaterial3D:
	if not _m.has(naam):
		var m := StandardMaterial3D.new()
		m.albedo_color = k
		m.roughness = ruw
		m.metallic = metaal
		if k.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if gloed > 0.0:
			m.emission_enabled = true
			m.emission = Color(k, 1.0)
			m.emission_energy_multiplier = gloed
		_m[naam] = m
	return _m[naam]


func steen() -> Material: return mat("steen", Color(0.74, 0.68, 0.58), 0.92)
func plint() -> Material: return mat("plint", Color(0.42, 0.40, 0.38), 0.95)
func leisteen() -> Material: return mat("lei", Color(0.20, 0.23, 0.27), 0.7)
func staal() -> Material: return mat("staal", Color(0.16, 0.24, 0.27), 0.5, 0.6)
func wit() -> Material: return mat("wit", Color(0.86, 0.87, 0.88), 0.55)
func glas() -> Material: return mat("glas", Color(0.62, 0.74, 0.80, 0.24), 0.08, 0.3)
func raam() -> Material: return mat("raam", Color(0.08, 0.10, 0.13), 0.12, 0.4)
func raam_aan() -> Material: return mat("raam_aan", Color(1.0, 0.76, 0.45), 0.4, 0.0, 0.9)
func lamp() -> Material: return mat("lamp", Color(1.0, 0.92, 0.78), 0.4, 0.0, 1.6)


static func nieuw() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func zet(naam: String, st: SurfaceTool, m: Material, plek := Vector3.ZERO, schaduw := true, tot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = naam
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = plek
	mi.visibility_range_end = tot
	if not schaduw or (m is StandardMaterial3D and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ouder.add_child(mi)
	return mi


func rij(naam: String, st: SurfaceTool, m: Material, ts: Array, tot := 0.0, schaduw := true) -> void:
	if ts.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i] if ts[i] is Transform3D else Transform3D(Basis.IDENTITY, ts[i]))
	var mi := MultiMeshInstance3D.new()
	mi.name = naam
	mi.multimesh = mm
	mi.material_override = m
	mi.visibility_range_end = tot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ouder.add_child(mi)


## Blok met x0..x1 langs de route, y0..y1 dwars, z0..z1 omhoog.
static func doos(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	Land.blok(st, p((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(absf(x1 - x0), absf(z1 - z0), absf(y1 - y0)))


## Muur: tekenen én tegenhouden.
func muur(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	doos(st, x0, x1, y0, y1, z0, z1)
	wereld.blok(x0, x1, y0, y1, z0, z1)


## Vloer: tekenen én begaanbaar. z = bovenkant.
func vloer(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	doos(st, x0, x1, y0, y1, -0.5, z)
	wereld.vloer(x0, x1, y0, y1, z)


## Vierhoek met twee zichtbare kanten.
static func vlak(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(d - a).normalized()
	for v in [a, c, b, a, d, c]:
		st.set_normal(n)
		st.add_vertex(v)
	for v in [a, b, c, a, c, d]:
		st.set_normal(-n)
		st.add_vertex(v)


## Plaatje op een vlak. `kijk` = de kant waar het naartoe wijst (graden om de y-as: 0 = rechts van het spoor, 180 = links, -90 = tegen de rijrichting in).
func bord(naam: String, bestand: String, plek: Vector3, b: float, h: float, kijk: float, gloed: float) -> bool:
	var pad := "res://borden/" + bestand
	if not ResourceLoader.exists(pad):
		return false
	if not _tex.has(bestand):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(pad)
		m.roughness = 0.5
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = gloed
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_tex[bestand] = m
		if not Engine.is_editor_hint() and (bestand.begins_with("spoor-") or bestand.begins_with("overzicht-")):      # deze leven mee met de klok
			Vertrekbord.nieuw(bestand, m)
	var q := QuadMesh.new()
	q.size = Vector2(b, h)
	var mi := MeshInstance3D.new()
	mi.name = naam
	mi.mesh = q
	mi.material_override = _tex[bestand]
	mi.position = plek
	mi.rotation_degrees.y = kijk
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 450.0
	ouder.add_child(mi)
	return true


## Stationsklok, straal r, wijst naar `kijk`; de wijzers staan op de tijd van de scène.
func klok(plek: Vector3, r: float, kijk: float) -> void:
	var as_ := Basis(Vector3.UP, deg_to_rad(kijk))
	var uit := as_ * Vector3.BACK
	var st := nieuw()
	Land.buis(st, plek - uit * 0.10, plek, r * 1.09, r * 1.09, 32)
	Land.buis(st, plek, plek + uit * 0.001, r * 1.09, 0.0, 32)
	zet("Klok rand", st, staal())
	st = nieuw()
	Land.buis(st, plek + uit * 0.010, plek + uit * 0.011, r, 0.0, 32)
	zet("Klok", st, mat("wijzerplaat", Color(0.96, 0.96, 0.94), 0.5, 0.0, 0.7), Vector3.ZERO, false)
	st = nieuw()
	var streep := func(hoek: float, van: float, tot: float, breed: float, voor: float):
		var b := as_ * Basis(Vector3.BACK, -hoek)
		Land.blok(st, plek + uit * voor + b * Vector3(0, (van + tot) * 0.5 * r, 0), Vector3(breed * r, (tot - van) * r, 0.004), b)
	for i in 12:
		streep.call(TAU * i / 12.0, 0.78, 0.94, 0.075 if i % 3 == 0 else 0.045, 0.016)
	var zwart_ := mat("wijzers", Color(0.03, 0.03, 0.04), 0.6)
	zet("Uurstrepen", st, zwart_, Vector3.ZERO, false)
	# de wijzers draaien mee met de klok van het spel (scripts/dag.gd)
	for w in [[true, -0.14, 0.56, 0.085, 0.022, (UUR + MINUUT / 60.0) / 12.0], [false, -0.16, 0.84, 0.06, 0.028, MINUUT / 60.0]]:
		st = nieuw()
		Land.blok(st, Vector3(0, (w[1] + w[2]) * 0.5 * r, w[4]), Vector3(w[3] * r, (w[2] - w[1]) * r, 0.004))
		var mi := zet("Wijzer", st, zwart_, plek, false)
		mi.set_meta("as", as_)
		mi.set_meta("uur", w[0])
		mi.basis = as_ * Basis(Vector3.BACK, -TAU * w[5])
		mi.add_to_group("wijzer")


## Raam met ronde boog, in het vlak x = 0; wijst naar beide kanten. b breed, h tot de top.
static func boograam(b: float, h: float) -> SurfaceTool:
	var st := nieuw()
	var r := b * 0.5
	vlak(st, Vector3(0, 0, -r), Vector3(0, 0, r), Vector3(0, h - r, r), Vector3(0, h - r, -r))
	for i in 12:
		var a := PI * i / 12.0
		var c := PI * (i + 1) / 12.0
		var m := Vector3(0, h - r, 0)
		for v in [m, m + Vector3(0, sin(a), cos(a)) * r, m + Vector3(0, sin(c), cos(c)) * r, m, m + Vector3(0, sin(c), cos(c)) * r, m + Vector3(0, sin(a), cos(a)) * r]:
			st.set_normal(Vector3.LEFT)
			st.add_vertex(v)
	return st


# ---------- perrons: borden, bankjes, lantaarns ----------

## `kap` = [x van, x tot, hoogte onderkant] waar het perron overdekt is (daar lampen onder de kap in plaats van lantaarns).
func perron(s: Dictionary, pr: Dictionary, kap: Array) -> void:
	var cy: float = (pr["y0"] + pr["y1"]) * 0.5
	var palen := []
	var koppen := []
	var banken := []
	var bakken := []
	var kasten := []
	var hangers := []
	var x: float = pr["x0"] + 15.0
	var nr := 0
	while x < pr["x1"] - 8.0:
		var binnen: bool = x > kap[0] - 4.0 and x < kap[1] + 4.0
		var laag: bool = binnen and kap[2] < 7.0
		if not laag:
			palen.append(p(x, cy, 0.65))
			koppen.append(p(x, cy, 5.05))
			wereld.paal(x, cy, 0.09)
			var l := OmniLight3D.new()   # licht op het perron, alleen van dichtbij: zo blijft het vlot
			l.position = p(x, cy, 4.7)
			l.light_color = Color(1.0, 0.93, 0.82)
			l.light_energy = 1.5
			l.light_specular = 0.25
			l.omni_range = 13.0
			l.distance_fade_enabled = true
			l.distance_fade_begin = 70.0
			l.distance_fade_length = 40.0
			ouder.add_child(l)
		if nr % 3 == 1:
			var z := 3.55
			for kant in [0.0, 180.0]:
				bord("Naambord " + s["naam"], naambord(s, pr["sporen"][0]), p(x, cy, z) + Vector3(0, 0, 0.09 if kant == 0.0 else -0.09), 5.0, 0.55, kant, 0.25)
			kasten.append(Transform3D(Basis.from_scale(Vector3(5.06, 0.61, 0.16)), p(x, cy, z)))
			if laag:
				for dx in [-2.0, 2.0]:
					hangers.append(Transform3D(Basis.from_scale(Vector3(0.05, kap[2] - z, 0.05)), p(x + dx, cy, (kap[2] + z) * 0.5)))
		elif nr % 3 == 2:
			for dy in [-0.32, 0.32]:
				banken.append(Transform3D(Basis(Vector3.UP, 0.0 if dy < 0.0 else PI), p(x + 6.0, cy + dy, 0.65)))
				wereld.bank(banken[-1])
			bakken.append(p(x + 8.2, cy, 0.65))
			wereld.blok(x + 5.0, x + 7.0, cy - 0.6, cy + 0.6, 0.0, 1.5)
			wereld.paal(x + 8.2, cy, 0.25, 0.0, 1.6)
		x += 20.0
		nr += 1
	# perronborden dwars op het perron, één per spoor, aan de kant van dat spoor; op twee plekken
	for i in 2:
		var t: int = pr["sporen"][i] if i < pr["sporen"].size() else 0
		if t < 1 or t > s["n"]:
			continue
		var y: float = pr["y1"] - 2.35 if i == 0 else pr["y0"] + 2.35
		for bx in [pr["x1"] - 38.0, (pr["x0"] + pr["x1"]) * 0.5 - 28.0]:
			for kant in [-90.0, 90.0]:
				bord("Perronbord spoor %d" % t, "spoor-%s-%d.jpg" % [s["id"], t], p(bx + (-0.08 if kant < 0.0 else 0.08), y, 3.85), 2.4, 1.35, kant, 0.9)
			kasten.append(Transform3D(Basis.from_scale(Vector3(0.14, 1.45, 2.5)), p(bx, y, 3.85)))
			var top: float = kap[2] if bx > kap[0] and bx < kap[1] and kap[2] < 7.0 else 0.0
			if top > 0.0:
				for dy in [-0.9, 0.9]:
					hangers.append(Transform3D(Basis.from_scale(Vector3(0.05, top - 4.5, 0.05)), p(bx, y + dy, (top + 4.5) * 0.5)))
			else:
				hangers.append(Transform3D(Basis.from_scale(Vector3(0.12, 3.9, 0.12)), p(bx, y + (1.32 if i == 1 else -1.32), 2.6)))
				hangers.append(Transform3D(Basis.from_scale(Vector3(0.10, 0.10, 2.6)), p(bx, y, 4.62)))
	var st := nieuw()
	Land.buis(st, Vector3.ZERO, Vector3(0, 4.4, 0), 0.075, 0.055, 10)
	rij("Lantaarnpalen", st, staal(), palen, 700.0)
	st = nieuw()
	Land.blok(st, Vector3.ZERO, Vector3(0.30, 0.09, 1.5))
	rij("Lantaarns", st, lamp(), koppen, 900.0, false)
	st = nieuw()
	Land.blok(st, Vector3.ZERO, Vector3.ONE)
	rij("Bordkasten", st, mat("kast", Color(0.03, 0.04, 0.07), 0.5), kasten, 600.0)
	st = nieuw()
	Land.blok(st, Vector3.ZERO, Vector3.ONE)
	rij("Hangers", st, staal(), hangers, 400.0)
	# bank: zitting, rug en poten
	st = nieuw()
	Land.blok(st, Vector3(0, 0.45, 0.05), Vector3(1.9, 0.05, 0.45))
	Land.blok(st, Vector3(0, 0.75, -0.17), Vector3(1.9, 0.42, 0.05), Basis(Vector3.RIGHT, -0.14))
	rij("Banken", st, mat("bank", Color(0.46, 0.30, 0.17), 0.7), banken, 220.0)
	st = nieuw()
	for dx in [-0.75, 0.75]:
		Land.blok(st, Vector3(dx, 0.22, 0.03), Vector3(0.05, 0.44, 0.4))
	rij("Bankpoten", st, staal(), banken, 220.0)
	st = nieuw()
	Land.buis(st, Vector3.ZERO, Vector3(0, 0.95, 0), 0.24, 0.27, 14)
	Land.buis(st, Vector3(0, 0.95, 0), Vector3(0, 0.951, 0), 0.27, 0.0, 14)
	rij("Prullenbakken", st, mat("bak", Color(0.24, 0.42, 0.85), 0.5, 0.2), bakken, 220.0)


# ---------- Rutledge Centraal en andere grote kopstations ----------

func kopstation(s: Dictionary, ps: Array) -> void:
	R_perrons = ps
	var x0: float = ps[0]["x0"] - 14.0
	var x1: float = ps[0]["x1"] - 12.0
	var hoog := -INF
	var laag := INF
	for pr in ps:
		hoog = maxf(hoog, pr["y1"])
		laag = minf(laag, pr["y0"])
		perron(s, pr, [x0, x1, 9.0])
	hoog += 7.6
	laag -= 7.6
	# drie beuken: kolommen op het midden van de perrons die het dichtst bij een derde liggen
	var lijnen := [hoog]
	for k in [1, 2]:
		var doel := lerpf(hoog, laag, k / 3.0)
		var beste := 0.0
		for pr in ps:
			var c: float = (pr["y0"] + pr["y1"]) * 0.5
			if beste == 0.0 or absf(c - doel) < absf(beste - doel):
				beste = c
		lijnen.append(beste)
	lijnen.append(laag)
	var veer := 9.4          # hoogte waar de bogen beginnen, boven de bovenleiding
	var stap := 13.0
	var n := int((x1 - x0) / stap)
	stap = (x1 - x0) / n
	for k in 3:
		beuk(x0, x1, stap, n, lijnen[k + 1], lijnen[k], veer)
	# kolommen op de perrons en langs de zijmuren
	var kol := []
	for k in [1, 2]:
		for i in n + 1:
			kol.append(p(x0 + i * stap, lijnen[k], 0.0))
			wereld.paal(x0 + i * stap, lijnen[k], 0.38)
	var st := nieuw()
	Land.buis(st, Vector3(0, 0.6, 0), Vector3(0, 1.5, 0), 0.42, 0.34, 12)
	Land.buis(st, Vector3(0, 1.5, 0), Vector3(0, veer - 0.6, 0), 0.23, 0.20, 12)
	Land.buis(st, Vector3(0, veer - 0.6, 0), Vector3(0, veer, 0), 0.20, 0.50, 12)
	rij("Kolommen", st, staal(), kol)
	st = nieuw()
	for k in [1, 2]:
		doos(st, x0, x1, lijnen[k] - 0.3, lijnen[k] + 0.3, veer, veer + 0.55)
	zet("Goten", st, staal())
	# zijmuren met boogramen
	st = nieuw()
	var ramen := []
	for y in [hoog, laag]:
		muur(st, x0, x1, y - 0.5, y + 0.5, -0.4, veer + 0.6)
		doos(st, x0, x1, y - 0.5, y + 0.5, veer + 0.6, veer + 1.0)
		for i in n:
			for d in [-0.38, 0.38]:
				ramen.append(Transform3D(Basis(Vector3.UP, PI / 2), p(x0 + (i + 0.5) * stap, y + d * 1.4, 2.6)))
			doos(st, x0 + i * stap - 0.4, x0 + i * stap + 0.4, y - 0.6, y + 0.6, -0.4, veer + 0.6)
	zet("Zijmuren", st, steen())
	rij("Zijramen", boograam(6.5, 6.0), raam(), ramen, 0.0, false)
	# kap: warm licht binnen
	for k in 3:
		for i in 4:
			var l := OmniLight3D.new()
			l.position = p(lerpf(x0, x1, (i + 0.5) / 4.0), (lijnen[k] + lijnen[k + 1]) * 0.5, 9.0)
			l.light_color = Color(1.0, 0.86, 0.68)
			l.light_energy = 2.2
			l.light_specular = 0.0   # geen felle vlekken op de bovenleiding
			l.omni_range = 48.0
			l.omni_attenuation = 1.3
			l.shadow_enabled = false
			l.distance_fade_enabled = true
			l.distance_fade_begin = 500.0
			ouder.add_child(l)
	# naam en klok op de kopgevel aan de spoorkant (gezien vanaf de baan) en binnen
	var my: float = (lijnen[1] + lijnen[2]) * 0.5
	for kant in [90.0, -90.0]:
		var d := 0.55 if kant > 0.0 else -0.55
		klok(p(x1 + d, my, veer + 7.6), 1.9, kant)
		bord("Gevelbord", "naam-%s.png" % s["id"], p(x1 + d, my, veer + 2.3), 20.0, 2.2, kant, 0.5)
	hoofdgebouw(s, x0, hoog, laag, veer)
	vrij.append([x0 - 150.0, x0 + 2.0, laag - 4.0, hoog + 4.0])
	# stootjukken aan het eind van elk spoor
	var bl := []
	for pr in ps:
		for y in [pr["y1"] + 1.8, pr["y0"] - 1.8]:
			var bx: float = pr["x0"] + STOOTJUK
			bl.append(p(bx, y, 0.0))
			wereld.blok(bx - 0.8, bx + 0.8, y - 1.3, y + 1.3, -0.5, 1.5)
	st = nieuw()
	Land.blok(st, Vector3(-0.4, 0.45, 0), Vector3(0.9, 0.9, 2.3))
	for dz in [-0.8, 0.8]:
		Bov.staaf(st, Vector3(-0.5, 0.1, dz), Vector3(0.45, 1.05, dz), 0.14)
	rij("Stootjukken", st, plint(), bl, 500.0)
	st = nieuw()
	Land.blok(st, Vector3(0.5, 1.05, 0), Vector3(0.14, 0.34, 2.5))
	rij("Stootbalken", st, mat("rood", Color(0.80, 0.09, 0.06), 0.5), bl, 500.0)
	st = nieuw()
	for dz in [-0.875, 0.0, 0.875]:
		Land.blok(st, Vector3(0.58, 1.05, dz), Vector3(0.02, 0.34, 0.36))
	rij("Stootstrepen", st, wit(), bl, 300.0)


## Eén beuk van de kap: bogen als vakwerk, dak van zink met een glazen middenstrook, en een glazen kopgevel.
func beuk(x0: float, x1: float, stap: float, n: int, ya: float, yb: float, veer: float) -> void:
	var r := (yb - ya) * 0.5
	var m := (yb + ya) * 0.5
	var pijl := r * 0.52
	var pt := func(t: float, dik: float) -> Vector3:   # t = 0…1 over de boog
		var a := PI * t
		return Vector3(0, veer + 0.4 + sin(a) * (pijl + dik), -(m - cos(a) * (r - 0.3 + dik * 0.3)))
	var S := 22
	var st := nieuw()
	for i in S:
		var a: Vector3 = pt.call(float(i) / S, 0.0)
		var b: Vector3 = pt.call(float(i + 1) / S, 0.0)
		var c: Vector3 = pt.call(float(i) / S, 0.95)
		var d: Vector3 = pt.call(float(i + 1) / S, 0.95)
		Bov.staaf(st, a, b, 0.16)
		Bov.staaf(st, c, d, 0.16)
		Bov.staaf(st, a, d if i % 2 == 0 else c, 0.08)
		if i % 2 == 1:
			Bov.staaf(st, a, c, 0.08)
			Bov.staaf(st, c, b, 0.08)
	var plek := []
	for i in n + 1:
		plek.append(Vector3(x0 + i * stap, 0, 0))
	rij("Spanten", st, staal(), plek)
	# gordingen
	st = nieuw()
	for i in range(1, S, 2):
		var a: Vector3 = pt.call(float(i) / S, 0.95)
		Land.blok(st, a + Vector3((x0 + x1) * 0.5, 0.05, 0), Vector3(x1 - x0, 0.14, 0.10))
	zet("Gordingen", st, staal())
	var dak := nieuw()
	var licht := nieuw()
	var roeden := nieuw()
	for i in S:
		var a: Vector3 = pt.call(float(i) / S, 1.1)
		var b: Vector3 = pt.call(float(i + 1) / S, 1.1)
		var doel := licht if i >= 6 and i < 16 else dak
		vlak(doel, a + Vector3(x0, 0, 0), a + Vector3(x1, 0, 0), b + Vector3(x1, 0, 0), b + Vector3(x0, 0, 0))
		if i >= 6 and i < 16:
			var k := x0
			while k <= x1 + 0.1:
				Bov.staaf(roeden, a + Vector3(k, 0, 0), b + Vector3(k, 0, 0), 0.05)
				k += stap / 5.0
	zet("Dak", dak, mat("zink", Color(0.36, 0.41, 0.43), 0.6, 0.35))
	zet("Glasdak", licht, glas())
	zet("Roeden", roeden, wit(), Vector3.ZERO, false, 500.0)
	# kopgevel aan de spoorkant: glas met stralen
	st = nieuw()
	var stralen := nieuw()
	var voet := Vector3(x1, veer + 0.4, -m)
	for i in S:
		var a: Vector3 = pt.call(float(i) / S, 0.0) + Vector3(x1, 0, 0)
		var b: Vector3 = pt.call(float(i + 1) / S, 0.0) + Vector3(x1, 0, 0)
		vlak(st, voet, a, b, voet)
		if i % 2 == 0 and i > 0:
			Bov.staaf(stralen, voet, a, 0.12)
		for f in [0.45, 0.75]:
			Bov.staaf(stralen, voet.lerp(a, f), voet.lerp(b, f), 0.08)
	zet("Kopglas", st, glas())
	Land.blok(stralen, Vector3(x1, veer + 0.3, -m), Vector3(0.5, 0.7, r * 2.0))
	zet("Kopstralen", stralen, staal())


## Hoofdgebouw achter de stootjukken: twee vleugels, middenpaviljoen met drie grote bogen, klokkentoren en voorplein.
func hoofdgebouw(s: Dictionary, x: float, hoog: float, laag: float, veer: float) -> void:
	var m := (hoog + laag) * 0.5
	var b0 := x - 25.0
	var mu := nieuw()
	var li := nieuw()
	var pl := nieuw()
	var dk := nieuw()
	for w in [[laag, m - 23.0], [m + 23.0, hoog]]:   # vleugels
		muur(mu, b0, x, w[0], w[1], -0.4, 17.0)
		doos(pl, b0 - 0.35, x + 0.3, w[0] - 0.3 if w[0] == laag else w[0], w[1] + 0.3 if w[1] == hoog else w[1], -0.4, 1.3)
		for z in [8.6, 16.4]:
			doos(li, b0 - 0.5, x + 0.4, w[0] - (0.5 if w[0] == laag else 0.0), w[1] + (0.5 if w[1] == hoog else 0.0), z, z + 0.7)
	hal(s, b0 - 6.0, x + 0.5, m, mu, li, pl)
	doos(li, b0 - 6.7, x + 0.9, m - 23.7, m + 23.7, 24.2, 25.4)
	# daken: schild van leisteen
	for d in [[b0, x, laag, hoog, 17.0, 5.0, 9.0], [b0 - 6.0, x, m - 23.0, m + 23.0, 25.4, 8.0, 11.0]]:
		var u: float = d[6]
		var z0: float = d[4]
		var z1: float = d[4] + d[5]
		var a := [p(d[0], d[2], z0), p(d[1], d[2], z0), p(d[1], d[3], z0), p(d[0], d[3], z0)]
		var c := [p(d[0] + u, d[2] + u, z1), p(d[1] - u, d[2] + u, z1), p(d[1] - u, d[3] - u, z1), p(d[0] + u, d[3] - u, z1)]
		for i in 4:
			vlak(dk, a[i], a[(i + 1) % 4], c[(i + 1) % 4], c[i])
		vlak(dk, c[0], c[1], c[2], c[3])
	# pilasters op de voorgevel en ramen
	var ramen := []
	var aan := []
	var groot := []
	var r := RandomNumberGenerator.new()
	r.seed = 8
	var y := laag + 4.0
	while y < hoog - 2.0:
		if absf(y - m) > 25.5:
			doos(li, b0 - 0.45, b0, y - 2.7, y - 2.0, 1.3, 16.4)
			for z in [2.0, 10.0]:
				for kant in [b0 - 0.06, x + 0.06]:
					if kant > x and z < 9.0:
						continue
					(aan if r.randf() < 0.3 else ramen).append(p(kant, y + 0.6, z))
		y += 5.2
	for k in [-1, 0, 1]:
		groot.append(p(b0 - 6.06, m + k * 14.0, 4.2))
		groot.append(p(b0 - 5.34, m + k * 14.0, 4.2))
		for d in [-5.6, 5.6]:
			doos(li, b0 - 6.6, b0 - 6.0, m + k * 14.0 + d - 0.5, m + k * 14.0 + d + 0.5, 4.0, 24.2)
	rij("Ramen", boograam(2.8, 5.4), raam(), ramen, 0.0, false)
	rij("Ramen verlicht", boograam(2.8, 5.4), raam_aan(), aan, 0.0, false)
	rij("Grote bogen", boograam(9.6, 17.3), raam_aan(), groot, 0.0, false)
	var ro := nieuw()
	for rx in [b0 - 6.2, b0 - 5.33]:   # buiten en binnen
		for k in [-1, 0, 1]:
			for j in range(-2, 3):
				doos(ro, rx, rx + 0.15, m + k * 14.0 + j * 1.6 - 0.08, m + k * 14.0 + j * 1.6 + 0.08, 4.2, 16.7 + sqrt(maxf(0.0, 4.8 * 4.8 - pow(j * 1.6, 2))))
			for z in [6.0, 10.0, 14.0]:
				doos(ro, rx, rx + 0.15, m + k * 14.0 - 4.8, m + k * 14.0 + 4.8, z - 0.1, z + 0.1)
	zet("Roeden bogen", ro, staal(), Vector3.ZERO, false)
	# klokkentoren
	var ty := hoog - 7.0
	var tx := b0 + 5.0
	muur(mu, tx - 5.0, tx + 5.0, ty - 5.0, ty + 5.0, -0.4, 40.0)
	for z in [17.0, 29.5, 39.4]:
		doos(li, tx - 5.6, tx + 5.6, ty - 5.6, ty + 5.6, z, z + 0.9)
	var spits := p(tx, ty, 56.0)
	var q := [p(tx - 5.4, ty - 5.4, 40.3), p(tx + 5.4, ty - 5.4, 40.3), p(tx + 5.4, ty + 5.4, 40.3), p(tx - 5.4, ty + 5.4, 40.3)]
	for i in 4:
		vlak(dk, q[i], q[(i + 1) % 4], spits, spits)
	Bov.staaf(dk, spits, spits + Vector3(0, 4.0, 0), 0.15)
	for kijk in [0.0, 90.0, 180.0, -90.0]:
		klok(p(tx, ty, 34.8) + Basis(Vector3.UP, deg_to_rad(kijk)) * Vector3(0, 0, 5.12), 2.9, kijk)
	zet("Muren", mu, steen())
	zet("Lijsten", li, mat("lijst", Color(0.84, 0.80, 0.72), 0.9))
	zet("Plint", pl, plint())
	zet("Leien dak", dk, leisteen())
	gevelletters(s, p(b0 - 7.0, m, 22.95), 2.15, -90.0)
	# voorplein, en de vloer tussen de stootjukken en het gebouw
	var v := nieuw()
	vloer(v, b0 - 62.0, b0 + 1.0, laag, hoog, -0.24)
	vloer(v, x - 0.5, x + 17.0, laag + 0.4, hoog - 0.4, 0.65)   # dwarsperron, sluit aan op alle perrons
	zet("Voorplein", v, Land.shader("perron"))


## De stationshal: drie deuren onder de grote bogen aan het plein, en open naar het dwarsperron.
func hal(s: Dictionary, xv: float, xa: float, m: float, mu: SurfaceTool, li: SurfaceTool, pl: SurfaceTool) -> void:
	var ya := m - 23.0
	var yb := m + 23.0
	muur(mu, xv, xa, ya, ya + 0.6, -0.4, 25.0)
	muur(mu, xv, xa, yb - 0.6, yb, -0.4, 25.0)
	muur(mu, xv, xv + 0.6, ya, yb, 3.9, 25.0)                       # voorgevel boven de deuren
	muur(mu, xa - 0.6, xa, ya, m - 16.0, -0.4, 25.0)
	muur(mu, xa - 0.6, xa, m + 16.0, yb, -0.4, 25.0)
	muur(mu, xa - 0.6, xa, m - 16.0, m + 16.0, 8.6, 25.0)
	doos(mu, xv, xa, ya, yb, 24.3, 24.9)
	var y := ya
	for k in [-1, 0, 1, 2]:
		var tot: float = m + k * 14.0 - 2.6 if k < 2 else yb
		muur(mu, xv, xv + 0.6, y, tot, -0.4, 3.9)
		doos(pl, xv - 0.35, xv + 0.02, y, tot, -0.4, 1.3)
		if k < 2:   # deuromlijsting en luifel
			for d in [-2.6, 2.6]:
				doos(li, xv - 0.3, xv + 0.7, m + k * 14.0 + d - 0.18, m + k * 14.0 + d + 0.18, 0.65, 3.9)
			doos(li, xv - 1.9, xv + 0.7, m + k * 14.0 - 3.1, m + k * 14.0 + 3.1, 3.75, 4.0)
		y = m + k * 14.0 + 2.6
	# vloer, stoep met treden naar het plein, lambrisering en lijst binnen
	var v := nieuw()
	vloer(v, xv - 0.4, xa - 1.0, ya + 0.5, yb - 0.5, 0.65)      # tot het dwarsperron: twee vloeren op dezelfde hoogte flikkeren
	for i in 3:
		doos(v, xv - 0.4 - (i + 1) * 0.42, xv - 0.4 - i * 0.42, m - 19.0, m + 19.0, -0.5, 0.43 - i * 0.22)
	wereld.vloer(xv - 1.75, xv - 0.4, m - 19.0, m + 19.0, -0.24, 0.65)
	zet("Halvloer", v, mat("marmer", Color(0.60, 0.57, 0.52), 0.22, 0.0))
	v = nieuw()
	var dam := nieuw()
	for i in range(0, 26):
		for k in range(-10, 11):
			if (i + k) % 2 == 0:
				doos(dam, xv + 1.2 + i * 1.1, xv + 1.2 + (i + 0.5) * 1.1, m + k * 2.1 - 0.5, m + k * 2.1 + 0.5, 0.60, 0.653)
	zet("Haltegels", dam, mat("marmer2", Color(0.27, 0.29, 0.32), 0.25), Vector3.ZERO, false, 90.0)
	for q in [ya + 0.6, yb - 0.6]:
		var naar := 1.0 if q < m else -1.0
		doos(li, xv + 0.6, xa - 0.6, q, q + 0.12 * naar, 0.65, 2.1)
		doos(li, xv + 0.6, xa - 0.6, q, q + 0.5 * naar, 14.5, 15.3)
		for i in 6:
			var px := lerpf(xv + 2.2, xa - 2.2, i / 5.0)
			muur(li, px - 0.45, px + 0.45, q, q + 0.45 * naar, 0.65, 14.5)
	# groot vertrekbord boven de doorgang, naam en klok
	var bx := xa - 0.72
	doos(v, bx, xa - 0.6, m - 7.2, m + 7.2, 9.3, 17.5)
	zet("Bordlijst", v, staal())
	bord("Vertrekbord", "overzicht-%s.jpg" % s["id"], p(bx - 0.03, m, 13.4), 13.8, 7.76, -90.0, 0.95)
	klok(p(bx + 0.1, m, 20.3), 1.6, -90.0)
	klok(p(xa + 0.02, m, 11.6), 1.5, 90.0)
	# poortjes in de doorgang naar de perrons, met de wegwijzers erboven
	var po := Poortjes.new()
	ouder.add_child(po)
	po.bouw(self, xa - 0.3, m - 16.0, m + 16.0, m, 0.65)
	po.lampen()
	wereld.poortjes.append(po)
	hal_ = {"xv": xv, "xa": xa, "m": m, "poort": po}
	var lijst_ := nieuw()
	for q in [["links", 8.9], ["midden", 0.0], ["rechts", -8.9]]:
		var wy: float = m + q[1]
		var wx := xa - 0.65
		doos(lijst_, wx - 0.07, wx + 0.07, wy - 4.25, wy + 4.25, 5.55, 7.05)
		bord("Wegwijzer " + q[0], "weg-%s-%s.png" % [s["id"], q[0]], p(wx - 0.08, wy, 6.3), 8.4, 1.4, -90.0, 0.7)
		bord("Wegwijzer uitgang", "weg-%s-uitgang.png" % s["id"], p(wx + 0.08, wy, 6.3), 8.4, 1.4, 90.0, 0.7)
		for d in [-3.4, 3.4]:
			doos(lijst_, wx - 0.025, wx + 0.025, wy + d - 0.025, wy + d + 0.025, 7.0, 8.7)
	for pr in R_perrons:   # kleine wegwijzers aan het begin van elk perron
		var c: float = (pr["y0"] + pr["y1"]) * 0.5
		var wx: float = pr["x0"] + 1.0
		doos(lijst_, wx - 0.06, wx + 0.06, c - 1.45, c + 1.45, 3.62, 4.58)
		for k in [["a", -1.0], ["b", 1.0]]:
			bord("Spoorwijzer", "weg-%s-%d%s.png" % [s["id"], pr["sporen"][0], k[0]], p(wx + k[1] * 0.07, c, 4.1), 2.8, 0.875, 90.0 * k[1], 0.7)
		for d in [-1.36, 1.36]:
			doos(lijst_, wx - 0.04, wx + 0.04, c + d - 0.04, c + d + 0.04, 0.6, 4.1)
			wereld.paal(wx, c + d, 0.08)
	zet("Wegwijzerlijst", lijst_, mat("wegwijzer", Color(0.05, 0.06, 0.08), 0.4, 0.5), Vector3.ZERO, true, 300.0)
	# kaartjesautomaten langs de zijmuur, banken in het midden
	var kast := nieuw()
	for i in 5:
		var ax := xv + 8.0 + i * 2.2
		muur(kast, ax - 0.45, ax + 0.45, yb - 1.45, yb - 0.6, 0.65, 2.55)
		wereld.automaten.append(Vector3(ax, yb - 1.45, 0.65))
		bord("Automaat", "automaat.jpg", p(ax, yb - 1.47, 1.72), 0.62, 0.95, 0.0, 0.9)
	zet("Automaten", kast, mat("automaat", Color(0.012, 0.137, 0.337), 0.4, 0.2))
	var banken := []
	for i in 3:
		for k in [-1.0, 1.0]:
			for d in [0.0, PI]:
				banken.append(Transform3D(Basis(Vector3.UP, d), p(xv + 9.0 + i * 5.0, m + k * 8.0 + (0.32 if d > 0.0 else -0.32), 0.65)))
				wereld.bank(banken[-1])
			wereld.blok(xv + 8.0 + i * 5.0, xv + 10.0 + i * 5.0, m + k * 8.0 - 0.65, m + k * 8.0 + 0.65, 0.0, 1.5)
	var st := nieuw()
	Land.blok(st, Vector3(0, 0.45, 0.05), Vector3(1.9, 0.06, 0.5))
	Land.blok(st, Vector3(0, 0.8, -0.2), Vector3(1.9, 0.55, 0.06), Basis(Vector3.RIGHT, -0.14))
	for dx in [-0.8, 0.8]:
		Land.blok(st, Vector3(dx, 0.22, 0.03), Vector3(0.08, 0.44, 0.45))
	rij("Halbanken", st, mat("bank", Color(0.46, 0.30, 0.17), 0.7), banken, 200.0)
	# kroonluchters
	st = nieuw()
	var kroon := nieuw()
	for i in 2:
		var c := p(lerpf(xv, xa, 0.32 + i * 0.36), m, 0.0)
		Bov.staaf(st, c + Vector3(0, 24.0, 0), c + Vector3(0, 19.0, 0), 0.05)
		for k in 16:
			var a := TAU * k / 16.0
			var b := TAU * (k + 1) / 16.0
			Bov.staaf(st, c + Vector3(cos(a) * 2.4, 19.0, sin(a) * 2.4), c + Vector3(cos(b) * 2.4, 19.0, sin(b) * 2.4), 0.09)
			if k % 4 == 0:
				Bov.staaf(st, c + Vector3(cos(a) * 2.4, 19.0, sin(a) * 2.4), c + Vector3(0, 21.8, 0), 0.03)
			Land.buis(kroon, c + Vector3(cos(a) * 2.4, 19.1, sin(a) * 2.4), c + Vector3(cos(a) * 2.4, 19.55, sin(a) * 2.4), 0.10, 0.14, 8)
		var l := OmniLight3D.new()
		l.position = c + Vector3(0, 15.0, 0)
		l.light_color = Color(1.0, 0.94, 0.85)
		l.light_energy = 3.0
		l.light_specular = 0.2
		l.omni_range = 34.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 300.0
		ouder.add_child(l)
	zet("Kroonluchters", st, mat("messing", Color(0.62, 0.46, 0.20), 0.35, 0.8), Vector3.ZERO, false)
	zet("Kroonlampen", kroon, lamp(), Vector3.ZERO, false)


# ---------- Rutledge Airport en andere grote doorgaande stations ----------

func luchthaven(s: Dictionary, ps: Array) -> void:
	var x0: float = ps[0]["x0"] + 45.0
	var x1: float = ps[0]["x1"] - 25.0
	var hoog := -INF
	var laag := INF
	for pr in ps:
		hoog = maxf(hoog, pr["y1"])
		laag = minf(laag, pr["y0"])
		perron(s, pr, [x0, x1, 9.0])
	hoog += 7.0
	laag -= 7.0
	# golvend dak: één golf per perron, wit van onderen, met lichtstraten boven de sporen
	var z := func(y: float) -> float:
		var best := INF
		for pr in ps:
			best = minf(best, absf(y - (pr["y0"] + pr["y1"]) * 0.5))
		return 11.2 + 2.6 * (0.5 + 0.5 * cos(PI * clampf(best / 8.6, 0.0, 1.0) + PI)) 
	var dak := nieuw()
	var licht := nieuw()
	var rand := nieuw()
	var y := laag
	var i := 0
	while y < hoog - 0.01:
		var e := minf(y + 1.075, hoog)
		var za: float = z.call(y)
		var zb: float = z.call(e)
		var top := (za + zb) * 0.5 > 13.1
		vlak(licht if top else dak, p(x0, y, za), p(x1, y, za), p(x1, e, zb), p(x0, e, zb))
		if not top:
			vlak(dak, p(x0, y, za + 0.45), p(x1, y, za + 0.45), p(x1, e, zb + 0.45), p(x0, e, zb + 0.45))
			for x in [x0, x1]:
				vlak(rand, p(x, y, za - 0.02), p(x, e, zb - 0.02), p(x, e, zb + 0.5), p(x, y, za + 0.5))
		else:
			var k := x0
			while k <= x1 + 0.1:
				Bov.staaf(rand, p(k, y, za), p(k, e, zb), 0.09)
				k += (x1 - x0) / 60.0
		y = e
		i += 1
	zet("Golfdak", dak, wit())
	zet("Lichtstraten", licht, glas())
	zet("Dakrand", rand, mat("dakrand", Color(0.70, 0.72, 0.74), 0.4, 0.5))
	# boomkolommen op de perrons
	var kol := []
	var lampen := []
	for pr in ps:
		var c: float = (pr["y0"] + pr["y1"]) * 0.5
		var x := x0 + 12.0
		while x < x1 - 4.0:
			kol.append(p(x, c, 0.0))
			wereld.paal(x, c, 0.36)
			x += 24.0
		x = x0 + 6.0
		while x < x1 - 4.0:
			for d in [-3.2, 3.2]:
				lampen.append(p(x, c + d, float(z.call(c + d)) - 0.08))
			x += 8.0
	var st := nieuw()
	Land.buis(st, Vector3(0, 0.6, 0), Vector3(0, 6.6, 0), 0.34, 0.26, 14)
	for dx in [-1.0, 1.0]:
		for dz in [-1.0, 1.0]:
			Land.buis(st, Vector3(0, 6.4, 0), Vector3(5.2 * dx, 11.5, 3.1 * dz), 0.17, 0.09, 8)
	rij("Boomkolommen", st, wit(), kol)
	st = nieuw()
	Land.blok(st, Vector3.ZERO, Vector3(2.6, 0.06, 0.22))
	rij("Daklampen", st, lamp(), lampen, 700.0, false)
	for k in 4:
		for d in [0.25, 0.75]:
			var l := OmniLight3D.new()
			l.position = p(lerpf(x0, x1, (k + 0.5) / 4.0), lerpf(laag, hoog, d), 9.5)
			l.light_color = Color(0.95, 0.96, 1.0)
			l.light_energy = 1.6
			l.light_specular = 0.0   # geen felle vlekken op de bovenleiding
			l.omni_range = 55.0
			l.distance_fade_enabled = true
			l.distance_fade_begin = 500.0
			ouder.add_child(l)
	# passerelle over alle sporen, net voor het dak
	var a := x0 - 34.0
	var b := x0 - 14.0
	var ty := hoog + 12.0
	var gl := nieuw()
	var fr := nieuw()
	doos(fr, a, b, laag - 6.0, ty, 9.0, 9.7)
	doos(fr, a - 0.8, b + 0.8, laag - 6.8, ty, 14.4, 15.1)
	wereld.vloer(a, b, laag - 6.0, ty, 9.7)
	wereld.blok(a, b, laag - 6.3, laag - 5.9, 9.0, 14.4)
	wereld.blok(a, b, ty - 0.4, ty, 9.0, 14.4)
	var trap: Array = ps.map(func(pr): return (pr["y0"] + pr["y1"]) * 0.5)   # doorgangen naar de trappen
	for x in [a + 0.2, b - 0.2]:
		y = laag - 6.0
		while y < ty - 0.01:
			var e := minf(y + 0.6, ty)
			var mid := (y + e) * 0.5
			var open: bool = x > a + 1.0 and trap.any(func(c): return absf(mid - c) < 1.35)
			var onder := 12.2 if open else 9.7
			vlak(gl, p(x, y, onder), p(x, e, onder), p(x, e, 14.4), p(x, y, 14.4))
			if not open:
				wereld.blok(x - 0.1, x + 0.1, y, e, 9.0, 14.4)
			y = e
		y = laag - 6.0
		while y <= ty:
			if not (x > a + 1.0 and trap.any(func(c): return absf(y - c) < 1.4)):
				doos(fr, x - 0.09, x + 0.09, y - 0.06, y + 0.06, 9.7, 14.4)
			y += 2.4
	for pr in ps:  # trappen en liften naar de perrons
		var c: float = (pr["y0"] + pr["y1"]) * 0.5
		doos(fr, a + 3.0, a + 3.8, c - 1.4, c + 1.4, 0.6, 9.0)
		doos(gl, b - 6.5, b - 3.5, c - 1.5, c + 1.5, 0.65, 9.0)
		wereld.blok(b - 6.5, b - 3.5, c - 1.5, c + 1.5, 0.0, 9.0)
		wereld.blok(a + 3.0, a + 3.8, c - 1.4, c + 1.4, 0.0, 9.0)
		wereld.vloer(b - 0.3, b + 13.2, c - 1.3, c + 1.3, 9.7, 0.65)
		for d in [-1.36, 1.36]:   # leuningen
			vlak(gl, p(b, c + d, 9.5), p(b + 13.0, c + d, 0.8), p(b + 13.0, c + d, 1.75), p(b, c + d, 10.6))
			Bov.staaf(fr, p(b, c + d, 10.6), p(b + 13.0, c + d, 1.75), 0.07)
		for t in 14:
			var f := t / 14.0
			doos(fr, b + f * 13.0, b + (f + 1.0 / 14.0) * 13.0 + 0.1, c - 1.3, c + 1.3, lerpf(9.0, 0.35, f + 1.0 / 14.0), lerpf(9.68, 0.68, f + 0.5 / 14.0))
	zet("Passerelle glas", gl, glas())
	zet("Passerelle", fr, wit())
	var midden := (hoog + laag) * 0.5
	for kant in [-90.0, 90.0]:
		var bx := a - 0.95 if kant < 0.0 else b + 0.95
		bord("Gevelbord", "naam-%s.png" % s["id"], p(bx, midden, 12.2), 26.0, 2.86, kant, 0.6)
	terminal(s, a, x1, ty)


func terminal(s: Dictionary, x0: float, x1: float, y0: float) -> void:
	var y1 := y0 + 46.0
	var gl := nieuw()
	var fr := nieuw()
	var bin := nieuw()
	doos(gl, x0 - 40.0, x1 + 60.0, y0, y1, 0.0, 19.0)
	wereld.blok(x0 - 40.0, x1 + 60.0, y0, y1, -1.0, 19.0)
	doos(fr, x0 - 46.0, x1 + 66.0, y0 - 6.0, y1 + 8.0, 19.0, 20.4)
	doos(fr, x0 - 41.0, x1 + 61.0, y0 - 0.6, y1 + 0.6, -0.4, 0.5)
	for z in [6.2, 12.4]:
		doos(bin, x0 - 39.0, x1 + 59.0, y0 + 1.5, y1 - 1.0, z, z + 0.5)
	doos(bin, x0 - 20.0, x1 + 40.0, y0 + 16.0, y1 - 8.0, 0.5, 18.0)
	var x := x0 - 40.0
	while x <= x1 + 60.1:
		doos(fr, x - 0.12, x + 0.12, y0 - 0.25, y0, 0.0, 19.0)
		doos(fr, x - 0.12, x + 0.12, y1, y1 + 0.25, 0.0, 19.0)
		x += 4.0
	zet("Terminal glas", gl, mat("terminalglas", Color(0.30, 0.44, 0.52, 0.55), 0.05, 0.6))
	zet("Terminal", fr, wit())
	zet("Terminal binnen", bin, mat("binnen", Color(0.95, 0.82, 0.62), 0.8, 0.0, 0.35))
	bord("Gevelbord", "naam-%s.png" % s["id"], p((x0 + x1) * 0.5, y0 - 6.1, 17.4), 24.0, 2.64, 0.0, 0.6)
	vrij.append([x0 - 60.0, x1 + 80.0, y0 - 14.0, y1 + 90.0])
	if String(s["naam"]).to_lower().contains("airport") or String(s["naam"]).to_lower().contains("luchthaven"):
		# verkeerstoren
		var t := p(x1 - 30.0, y1 + 40.0, 0.0)
		wereld.paal(x1 - 30.0, y1 + 40.0, 4.0, -1.0, 44.0)
		var st := nieuw()
		Land.buis(st, t, t + Vector3(0, 44, 0), 4.2, 3.0, 20)
		Land.buis(st, t + Vector3(0, 44, 0), t + Vector3(0, 47, 0), 3.0, 6.6, 20)
		Land.buis(st, t + Vector3(0, 51.4, 0), t + Vector3(0, 52.4, 0), 7.6, 7.0, 20)
		Land.buis(st, t + Vector3(0, 52.4, 0), t + Vector3(0, 53.4, 0), 7.0, 0.0, 20)
		Bov.staaf(st, t + Vector3(0, 53, 0), t + Vector3(0, 62, 0), 0.25)
		zet("Verkeerstoren", st, mat("toren", Color(0.80, 0.80, 0.78), 0.85))
		st = nieuw()
		Land.buis(st, t + Vector3(0, 47, 0), t + Vector3(0, 51.4, 0), 6.6, 7.4, 20)
		zet("Torenglas", st, raam())


# ---------- gewone stations: vlinderkap en een gebouw naast het spoor ----------

func gewoon(s: Dictionary, ps: Array) -> void:
	var hoog := -INF
	var laag := INF
	var m: float = (ps[0]["x0"] + ps[0]["x1"]) * 0.5 + 20.0
	var half := 78.0 if s["n"] >= 4 else 42.0
	for pr in ps:
		hoog = maxf(hoog, pr["y1"])
		laag = minf(laag, pr["y0"])
		perron(s, pr, [m - half, m + half, 4.75])
		vlinderkap(pr, m - half, m + half)
	for pr in ps:   # klok aan de kop van elke kap
		var c: float = (pr["y0"] + pr["y1"]) * 0.5
		for kant in [-90.0, 90.0]:
			klok(p(m + (half + 0.35) * signf(kant), c, 4.35), 0.42, kant)
	stationsgebouw(s, m, hoog + 9.5)


func vlinderkap(pr: Dictionary, x0: float, x1: float) -> void:
	var c: float = (pr["y0"] + pr["y1"]) * 0.5
	var b: float = (pr["y1"] - pr["y0"]) * 0.5 - 0.35
	var dak := nieuw()
	var rand := nieuw()
	for k in [-1.0, 1.0]:
		vlak(dak, p(x0, c, 4.80), p(x1, c, 4.80), p(x1, c + b * k, 5.35), p(x0, c + b * k, 5.35))
		vlak(dak, p(x0, c, 4.98), p(x1, c, 4.98), p(x1, c + b * k, 5.47), p(x0, c + b * k, 5.47))
		vlak(rand, p(x0, c + b * k, 5.28), p(x1, c + b * k, 5.28), p(x1, c + b * k, 5.54), p(x0, c + b * k, 5.54))
		for x in [x0, x1]:
			vlak(rand, p(x, c, 4.74), p(x, c + b * k, 5.29), p(x, c + b * k, 5.54), p(x, c, 5.04))
	zet("Vlinderkap", dak, wit())
	zet("Kaprand", rand, mat("hsblauw", Color(0.012, 0.137, 0.337), 0.5, 0.2))
	var kol := []
	var licht := []
	var x := x0 + 5.0
	while x < x1 - 2.0:
		kol.append(p(x, c, 0.0))
		wereld.paal(x, c, 0.18)
		for d in [-1.9, 1.9]:
			licht.append(p(x + 5.5, c + d, 4.98))
		x += 11.0
	var st := nieuw()
	Land.buis(st, Vector3(0, 0.6, 0), Vector3(0, 4.8, 0), 0.15, 0.15, 12)
	for dz in [-1.0, 1.0]:
		Bov.staaf(st, Vector3(0, 4.0, 0), Vector3(0, 5.12, (b - 0.8) * dz), 0.11)
	rij("Kapkolommen", st, staal(), kol, 900.0)
	st = nieuw()
	Land.blok(st, Vector3.ZERO, Vector3(3.2, 0.05, 0.16))
	rij("Kaplampen", st, lamp(), licht, 700.0, false)


## Bakstenen gebouw met zadeldak; het middendeel is hoger, met klok en grote ramen. Aan de linkerkant van het spoor.
func stationsgebouw(s: Dictionary, m: float, y0: float) -> void:
	var groot: bool = s["n"] >= 4
	var l := 27.0 if groot else 15.0
	var d := 13.0 if groot else 9.0
	var h := 7.6 if groot else 4.6
	var mb := 8.0 if groot else 4.5
	var hm := h + 3.6
	var baksteen := mat("baksteen", Color(0.46, 0.25, 0.18), 0.95)
	var mu := nieuw()
	var li := nieuw()
	var dk := nieuw()
	muur(mu, m - l, m + l, y0, y0 + d, -0.4, h)
	muur(mu, m - mb, m + mb, y0 - 1.2, y0 + d + 1.2, -0.4, hm)
	doos(li, m - l - 0.2, m + l + 0.2, y0 - 0.2, y0 + d + 0.2, -0.4, 0.9)
	doos(li, m - l - 0.15, m + l + 0.15, y0 - 0.15, y0 + d + 0.15, h - 0.35, h)
	# zadeldak langs het spoor, dwarskap op het middendeel
	var nok := d * 0.5
	var u := 0.7
	for k in [0, 1]:
		var y := y0 - u if k == 0 else y0 + d + u
		vlak(dk, p(m - l - u, y, h - 0.25), p(m + l + u, y, h - 0.25), p(m + l + u, y0 + nok, h + nok * 0.75), p(m - l - u, y0 + nok, h + nok * 0.75))
		var x := m - mb - u if k == 0 else m + mb + u
		vlak(dk, p(x, y0 - 1.8, hm - 0.25), p(x, y0 + d + 1.8, hm - 0.25), p(m, y0 + d + 1.8, hm + mb * 0.75), p(m, y0 - 1.8, hm + mb * 0.75))
	for x in [m - l, m + l]:
		vlak(mu, p(x, y0, h - 0.1), p(x, y0 + d, h - 0.1), p(x, y0 + nok, h + nok * 0.72), p(x, y0 + nok, h + nok * 0.72))
	for y in [y0 - 1.2, y0 + d + 1.2]:
		vlak(mu, p(m - mb, y, hm - 0.1), p(m + mb, y, hm - 0.1), p(m, y, hm + mb * 0.72), p(m, y, hm + mb * 0.72))
	zet("Stationsgebouw", mu, baksteen)
	zet("Banden", li, mat("lijst", Color(0.84, 0.80, 0.72), 0.9))
	zet("Pannendak", dk, mat("pannen", Color(0.33, 0.16, 0.12), 0.85))
	var ramen := []
	var aan := []
	var draai := Basis(Vector3.UP, PI / 2)
	var x := m - l + 2.6
	var i := 0
	while x < m + l - 1.5:
		if absf(x - m) > mb + 1.2:
			for y in [y0 - 0.06, y0 + d + 0.06]:
				for z in ([1.1, 4.7] if groot else [1.1]):
					(aan if (i * 7 + int(z)) % 5 < 2 else ramen).append(Transform3D(draai, p(x, y, z)))
				i += 1
		x += 3.4
	rij("Ramen", boograam(1.5, 2.4), raam(), ramen, 0.0, false)
	rij("Ramen verlicht", boograam(1.5, 2.4), raam_aan(), aan, 0.0, false)
	var deuren := []
	for y in [y0 - 1.26, y0 + d + 1.26]:
		for k in ([-1, 0, 1] if groot else [0]):
			deuren.append(Transform3D(draai, p(m + k * 4.6, y, 0.6)))
	rij("Hoge ramen", boograam(3.4, hm - 3.2), raam_aan(), deuren, 0.0, false)
	klok(p(m, y0 - 1.24, hm + mb * 0.22), 1.0 if groot else 0.7, 0.0)
	klok(p(m, y0 + d + 1.24, hm + mb * 0.22), 1.0 if groot else 0.7, 180.0)
	var bb := 9.0 if groot else 6.5
	bord("Gevelbord", "naam-%s.png" % s["id"], p(m, y0 - 1.36, hm - 1.4), bb, bb * 0.11, 0.0, 0.35)
	bord("Gevelbord", "naam-%s.png" % s["id"], p(m, y0 + d + 1.36, hm - 1.4), bb, bb * 0.11, 180.0, 0.35)
	var v := nieuw()
	vloer(v, m - l - 8.0, m + l + 8.0, y0 - 5.0, y0 + d + 22.0, -0.26)
	zet("Stationsplein", v, Land.shader("perron"))
	vrij.append([m - l - 9.0, m + l + 9.0, y0 - 6.0, y0 + d + 23.0])
