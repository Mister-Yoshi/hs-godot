@tool
extends "res://scripts/landschap.gd"
## HS Godot: het land voor één stuk van een lange rit (scripts/stroom.gd). Zelfde bomen, gras en akkers als landschap.gd,
## maar per stuk te bouwen: het "toeval" hangt aan de plek langs de route, dus een stuk is elke keer gelijk en sluit aan op zijn buren.
## Lokaal: x = 0 bij het begin van het stuk. Alles buigt mee met de baan (`bocht`, scripts/baan.gd).

const BREED := 620.0          # tot hier land dat met de baan meebuigt; daarbuiten de horizon (scripts/stroom.gd)

var bocht                     # baan.gd Bocht
var begin := 0.0              # plek van x = 0 langs de route
var van := 0.0
var tot := 0.0
var stations: Array = []      # [x (lokaal), grootte van de stad 0..1]
static var _boom := {}
static var _hek: ArrayMesh
static var _goot: ArrayMesh
static var _lapjes: Array = []


func stuk(naar: Node3D) -> void:
	ouder = naar
	_zaai()
	rng.seed = hash([151, roundi(begin + van)])
	grond()
	bomen()
	gras_en_hek()


func _zaai() -> void:
	ruis.seed = 151
	ruis.frequency = 0.0009
	ruis.fractal_octaves = 3


## Alleen de stad, bij een station (x = 0 is de stopplaats).
func stadje(naar: Node3D, grootte: float) -> void:
	ouder = naar
	stad_grootte = grootte
	rng.seed = 151
	stad()


static func heuvel(r: FastNoiseLite, afstand: float, w: Vector2) -> float:
	var f := smoothstep(220.0, 1900.0, afstand)
	return -0.36 if f <= 0.0 else -0.36 + f * (14.0 + 150.0 * maxf(0.0, r.get_noise_2d(w.x, w.y) + 0.28))


func hoogte(x: float, y: float) -> float:
	if absf(y) <= 220.0:
		return -0.36
	return heuvel(ruis, absf(y), bocht.wereld(x, y))


func rand_bij(x: float, kant: float) -> float:
	var beste := 3.6
	for r in randen:
		if absf(r[0] - x) <= 90.0:
			beste = maxf(beste, r[1] if kant > 0.0 else -r[2])
	return beste


## Hoe ver is het hier van een station? 0 = er middenin, 1 = open land. `stad` telt de huizen mee (die staan voor het station).
func open(x: float, a := 420.0, b := 421.0) -> float:
	var o := 1.0
	for s in stations:
		var d: float = x - s[0]
		var links: float = 900.0 * minf(1.0, s[1] * 4.0)
		o = minf(o, smoothstep(a, b, d if d > 0.0 else -d - links))
	return o


func grond() -> void:
	var half := [0.0, 30.0, 60.0, 130.0, 220.0, 255.0, 290.0, 330.0, 370.0, 420.0, 480.0, 545.0, BREED, BREED + 25.0]
	var ys := []
	for i in range(half.size() - 1, 0, -1):
		ys.append(-half[i])
	ys.append_array(half)
	var n := ys.size()
	var nx := roundi((tot - van) / 50.0)
	var dx := (tot - van) / nx
	# één rij en kolom extra aan elke kant: zo kloppen de normalen ook op de naad
	var pl := []
	for i in range(-1, nx + 2):
		var rij := PackedVector3Array()
		for y in ys:
			var x := van + i * dx
			rij.append(bocht.p(Vector3(x, hoogte(x, y) - (5.0 if absf(y) > BREED else 0.0), -y)))
		pl.append(rij)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var ks := PackedColorArray()
	var ix := PackedInt32Array()
	for i in nx + 1:
		var x := van + i * dx
		var akker := open(x, 500.0, 900.0)
		for k in n:
			vs.append(pl[i + 1][k])
			ns.append((pl[i + 1][maxi(1, k - 1)] - pl[i + 1][mini(n - 2, k + 1)]).cross(pl[i][k] - pl[i + 2][k]).normalized() * -1.0)
			uv.append(Vector2(begin + x, -ys[k]))
			ks.append(Color(akker, 0, 0))
	for i in nx:
		for k in n - 1:
			var a := i * n + k
			ix.append_array([a, a + 1, a + n, a + n, a + 1, a + n + 1])
	if ns[n / 2].y < 0.0:
		for i in ns.size():
			ns[i] = -ns[i]
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = vs
	ar[Mesh.ARRAY_NORMAL] = ns
	ar[Mesh.ARRAY_TEX_UV] = uv
	ar[Mesh.ARRAY_COLOR] = ks
	ar[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	_leg("Grond", m, landmat())
	# grindbed: volgt de breedte van het spoor
	var xs := [van]
	for r in randen:
		if r[0] > van + 0.5 and r[0] < tot - 0.5:
			xs.append(r[0])
	xs.append(tot)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in range(1, xs.size()):
		var d := maxi(1, ceili((xs[i] - xs[i - 1]) / 25.0))
		for k in d:
			var a: float = lerpf(xs[i - 1], xs[i], float(k) / d)
			var b: float = lerpf(xs[i - 1], xs[i], float(k + 1) / d)
			var ra := _rand(a)
			var rb := _rand(b)
			var pl_: Vector3 = bocht.p(Vector3(a, -0.33, -(ra.x + 1.2)))
			var pr: Vector3 = bocht.p(Vector3(a, -0.33, -(ra.y - 1.2)))
			var ql: Vector3 = bocht.p(Vector3(b, -0.33, -(rb.x + 1.2)))
			var qr: Vector3 = bocht.p(Vector3(b, -0.33, -(rb.y - 1.2)))
			for v in [pl_, ql, pr, pr, ql, qr]:
				st.add_vertex(v)
	_leg("Grindbed", st.commit(), preload("res://scripts/bouwer.gd")._mat_shader("stenen", {"kleur": Color(0.47, 0.43, 0.38), "maat": 0.05, "roest": 0.35}))


static func landmat() -> ShaderMaterial:
	return preload("res://scripts/bouwer.gd")._mat_shader("land", {"langs": true})


## Randen van het spoor bij x, recht tussen twee portalen: (links, rechts).
func _rand(x: float) -> Vector2:
	for i in range(1, randen.size()):
		if randen[i][0] >= x:
			var a: Array = randen[i - 1]
			var b: Array = randen[i]
			var t := clampf((x - a[0]) / maxf(0.01, b[0] - a[0]), 0.0, 1.0)
			return Vector2(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t))
	return Vector2(3.6, -8.2) if randen.is_empty() else Vector2(randen[-1][1], randen[-1][2])


func _leg(naam: String, m: Mesh, mt: Material) -> void:
	var g := MeshInstance3D.new()
	g.name = naam
	g.mesh = m
	g.material_override = mt
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ouder.add_child(g)


## De boommodellen, één keer gemaakt voor alle stukken: naam -> [dichtbij, ver].
static func boommodellen() -> Dictionary:
	if not _boom.is_empty():
		return _boom
	var schors := StandardMaterial3D.new()
	schors.albedo_color = Color(0.31, 0.25, 0.20)
	schors.roughness = 1.0
	var berkschors := schors.duplicate()
	berkschors.albedo_color = Color(0.60, 0.58, 0.54)
	var uit := {}
	var soorten := boomsoorten(schors, berkschors)
	for s in soorten:
		var d: Array = soorten[s]
		var ms := []
		for ver in [false, true]:
			var m := boom(d[0], d[1], ver)
			m.surface_set_material(0, d[2])
			m.surface_set_material(1, d[3])
			ms.append(m)
		uit[s] = ms
	_boom = uit
	return _boom


func bomen() -> void:
	var modellen := boommodellen()
	var waar := {}
	for s in modellen:
		waar[s] = []
	var r := rng
	var zet := func(s: String, x: float, y: float, gr: float, rg: RandomNumberGenerator):
		var draai_ := rg.randf() * TAU
		var br := rg.randf_range(0.9, 1.1)
		var di := rg.randf_range(0.9, 1.1)
		if x < van or x >= tot or absf(y) > BREED - 8.0 or absf(y) < rand_bij(x, signf(y)) + (4.5 if s == "struik" else 11.0) or bezet(x, y, 4.0):
			return
		var b := Basis(Vector3.UP, draai_) * Basis.from_scale(Vector3(gr * br, gr, gr * di))
		waar[s].append(bocht.t(Transform3D(b, Vector3(x, hoogte(x, y) - 0.05, -y))))
		if wereld and s != "struik" and absf(y) < 200.0:
			wereld.paal(x, y, 0.28 * gr, -5.0, 60.0)
	# 1. bosjes
	var bos := FastNoiseLite.new()
	bos.seed = 42
	bos.frequency = 0.0042
	var soortruis := FastNoiseLite.new()
	soortruis.seed = 99
	soortruis.frequency = 0.0021
	var x := ceilf((begin + van) / 9.0) * 9.0 - begin
	while x < tot:
		if open(x) > 0.5:
			for kant in [-1.0, 1.0]:
				var y := 13.0
				while y < 420.0:
					var px := x + r.randf_range(-4.5, 4.5)
					var py: float = kant * (y + r.randf_range(-4.5, 4.5))
					if bos.get_noise_2d(begin + px, py) > 0.24 and r.randf() < 0.85:
						var d := soortruis.get_noise_2d(begin + px, py)
						zet.call("den" if d > 0.12 else ("berk" if r.randf() < 0.22 else ("loof1" if r.randf() < 0.6 else "loof2")), px, py, r.randf_range(0.75, 1.35), r)
					y += 9.0 + y * 0.012
		x += 9.0
	# 2. bomenrijen op de kavelgrenzen; elke kavel heeft zijn eigen toeval, zodat een rij over de naad doorloopt
	var c := cos(DRAAI)
	var si := sin(DRAAI)
	var kr := RandomNumberGenerator.new()
	for iu in range(floori((begin + van) * c / KAVEL.x) - 2, floori((begin + tot) * c / KAVEL.x) + 3):
		for iv in range(floori((begin + van) * si / KAVEL.y) - 6, floori((begin + tot) * si / KAVEL.y) + 7):
			kr.seed = hash([iu, iv])
			var keus := kr.randf()
			if keus > 0.42:
				continue
			var langs := kr.randf() < 0.5
			var s := "populier" if keus < 0.14 else ("loof2" if keus < 0.3 else "loof1")
			var stap := 8.0 if s == "populier" else 12.0
			var q := 0.0
			while q < (KAVEL.x if langs else KAVEL.y):
				var rx := iu * KAVEL.x + (q if langs else 0.0)
				var ry := iv * KAVEL.y + (0.0 if langs else q)
				var wx := c * rx + si * ry - begin
				var wz := -si * rx + c * ry
				var gr := kr.randf_range(0.8, 1.15)
				if kr.randf() < 0.92 and wx >= van and wx < tot and open(wx, 520.0, 521.0) > 0.5:
					zet.call(s, wx, -wz, gr, kr)
				else:
					for i in 3:
						kr.randf()
				q += stap * kr.randf_range(0.9, 1.1)
	# 3. struiken en jonge berken in de berm
	x = ceilf((begin + van) / 13.0) * 13.0 - begin
	while x < tot:
		if open(x, 260.0, 261.0) > 0.5:
			for kant in [-1.0, 1.0]:
				var r0 := rand_bij(x, kant)
				if r.randf() < 0.55:
					for i in r.randi_range(1, 4):
						zet.call("struik", x + r.randf_range(-6, 6), kant * (r0 + 5.0 + absf(r.randfn(0.0, 7.0))), r.randf_range(0.6, 1.5), r)
				if r.randf() < 0.16:
					zet.call("berk", x, kant * (r0 + r.randf_range(12, 24)), r.randf_range(0.45, 0.9), r)
		else:   # parkbomen tussen het emplacement en de huizen
			for s in stations:
				if absf(x - s[0]) < 420.0:
					for kant in [-1.0, 1.0]:
						if r.randf() < 0.8:
							zet.call("loof1" if r.randf() < 0.6 else "loof2", x, kant * (rand_bij(x, kant) + r.randf_range(12, 18)), r.randf_range(0.7, 1.05), r)
		x += 13.0
	for s in modellen:
		var klein: bool = s == "struik"
		var grens := 130.0 if klein else DICHTBIJ
		vakken("Bomen %s" % s, modellen[s][0], waar[s], 0.0, grens, true)
		vakken("Bomen %s ver" % s, modellen[s][1], waar[s], grens, 700.0 if klein else 3500.0, false)


## Een lang ding van `l` meter dat bij x begint: draait om zijn midden mee met de bocht.
func _lang(x: float, l: float, q: Transform3D) -> Transform3D:
	return bocht.t(Transform3D(Basis.IDENTITY, Vector3(x + l * 0.5, 0, 0))) * Transform3D(q.basis, q.origin - Vector3(x + l * 0.5, 0, 0))


func gras_en_hek() -> void:
	if _lapjes.is_empty():
		_lapjes = graslapjes()
		_hek = hek_mesh()
		_goot = goot_mesh()
	var x := van
	while x < tot - 1.0:
		var o := open(x + 25.0, 520.0, 521.0) > 0.5
		for kant in [-1.0, 1.0]:
			if open(x, 220.0, 221.0) > 0.5:
				var r := maxf(rand_bij(x, kant), rand_bij(x + 50.0, kant)) + 1.3
				var mi := MultiMeshInstance3D.new()
				mi.name = "Gras"
				mi.multimesh = _lapjes[rng.randi() % 4]
				mi.transform = _lang(x, 50.0, Transform3D(Basis.from_scale(Vector3(1, 1, -kant)), Vector3(x, -0.36, -kant * r)))
				mi.visibility_range_end = 190.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				ouder.add_child(mi)
			if o:
				var h := MeshInstance3D.new()
				h.name = "Hek"
				h.mesh = _hek
				h.transform = _lang(x, 50.0, Transform3D(Basis.from_scale(Vector3(50.0 / 48.0, 1, 1)), Vector3(x, -0.36, -kant * (rand_bij(x, kant) + 7.5))))
				h.visibility_range_end = 420.0
				ouder.add_child(h)
		if o:
			var g := MeshInstance3D.new()
			g.name = "Kabelgoot"
			g.mesh = _goot
			g.transform = _lang(x, 50.0, Transform3D(Basis.IDENTITY, Vector3(x, -0.3, -2.75)))
			g.visibility_range_end = 500.0
			ouder.add_child(g)
		x += 50.0
