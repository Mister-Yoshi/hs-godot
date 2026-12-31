@tool
extends RefCounted
## HS Godot: het land rond het spoor. Bomen (loofboom, berk, populier, den), struiken, gras, akkers, heuvels,
## hekken en de stad. Alles wordt in code gemaakt (geen losse plaatjes of modellen) met een vaste "toeval":
## elke keer hetzelfde landschap. Er komt niets uit HS Net; alleen de breedte van het spoor is nodig om vrij te blijven.


const KAVEL := Vector2(230.0, 130.0)  # akkers, gelijk aan shaders/land.gdshader
const DRAAI := 0.14
const DICHTBIJ := 260.0       # tot hier de volledige boom, daarna de eenvoudige

# hogesnelheidslijn (ingravingen en dijken, lichte paden, hoog hek) van x tot x; leeg = geen HSL
var hsl_van := INF
var hsl_tot := -INF
var s0 := 0.0                # plek van het vertrekstation (negatief als de route halverwege begint)
var stad_grootte := 1.0      # 1 = grote stad, minder = kleinere plaats
var vrij: Array = []         # [x0, x1, y0, y1]: plek van stationsgebouwen, daar geen bomen of huizen
var wereld
var ouder: Node3D
var L := 0.0
var randen: Array = []        # [x, y links, y rechts] van het spoor, uit de portalen
var rng := RandomNumberGenerator.new()
var ruis := FastNoiseLite.new()
static var _tex := {}


func bouw(naar: Node3D, lengte: float, spoorranden: Array) -> void:
	ouder = naar
	L = lengte
	randen = spoorranden
	rng.seed = 151
	ruis.seed = 151
	ruis.frequency = 0.0009
	ruis.fractal_octaves = 3
	grond()
	bomen()
	gras_en_hek()
	stad()


## Staat hier een stationsgebouw (met plein)?
func bezet(x: float, y: float, marge := 0.0) -> bool:
	for v in vrij:
		if x > v[0] - marge and x < v[1] + marge and y > v[2] - marge and y < v[3] + marge:
			return true
	return false


## Buitenkant van het spoor bij x aan een kant (+1 = links, −1 = rechts), in meters uit het midden (positief).
func rand_bij(x: float, kant: float) -> float:
	var beste := 3.6
	for r in randen:
		if absf(r[0] - x) <= 90.0:
			beste = maxf(beste, r[1] if kant > 0.0 else -r[2])
	return beste


func is_hsl(x: float) -> bool:
	return x >= hsl_van and x < hsl_tot


## HSL: hoeveel het land naast de baan hoger (ingraving) of lager (dijk) ligt. Bij stations vlak.
func insnijding(x: float) -> float:
	if not is_hsl(x):
		return 0.0
	return clampf(ruis.get_noise_2d(x * 1.1, 5000.0) * 22.0 + 1.2, -4.5, 7.0) * smoothstep(900.0, 1500.0, x - s0) * (smoothstep(500.0, 1200.0, x - hsl_van) if hsl_van > s0 + 900.0 else 1.0)


const TALUD := 1.8           # helling 1 : 1,8

func talud_begin(kant: float) -> float:
	return (3.6 if kant > 0.0 else 8.2) + 1.8


## Hoogte van het land: vlak langs het spoor en in de stad, verderop glooiend.
func hoogte(x: float, y: float) -> float:
	var f := smoothstep(220.0, 1900.0, absf(y))
	var h := -0.36 + f * (14.0 + 150.0 * maxf(0.0, ruis.get_noise_2d(x, y) + 0.28))
	var c := insnijding(x)
	if c != 0.0:
		h += c * clampf((absf(y) - talud_begin(signf(y))) / (absf(c) * TALUD), 0.0, 1.0)
	return h


static func shader(naam: String, waarden := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % naam)
	for k in waarden:
		m.set_shader_parameter(k, waarden[k])
	return m


func grond() -> void:
	var ys := [-3600.0, -3000.0, -2500.0, -2100.0, -1750.0, -1450.0, -1200.0, -1080.0, -980.0, -880.0, -790.0, -700.0, -620.0, -545.0, -480.0, -420.0, -370.0, -330.0, -290.0, -255.0, -220.0, -60.0]
	for i in range(ys.size() - 1, -1, -1):
		ys.append(-ys[i])
	var dx := 90.0
	if hsl_tot > hsl_van:  # fijner bij de taluds
		dx = 30.0
		for i in 12:
			ys.append(talud_begin(1.0) + i * 1.25)
			ys.append(-talud_begin(-1.0) - i * 1.25)
		ys.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int((L + 8000.0) / dx)
	for i in nx + 1:
		var x := -4000.0 + i * dx
		for y in ys:
			# in de stad en op het emplacement geen akkers
			var akker := smoothstep(500.0, 900.0, x - s0) if absf(y) < 700.0 else 1.0
			st.set_color(Color(akker, 0, 0))
			st.add_vertex(Vector3(x, hoogte(x, y), -y))
	var n := ys.size()
	for i in nx:
		for k in n - 1:
			var a := i * n + k
			for v in [a, a + 1, a + n, a + n, a + 1, a + n + 1]:
				st.add_index(v)
	st.generate_normals()
	var g := MeshInstance3D.new()
	g.name = "Grond"
	g.mesh = st.commit()
	g.material_override = shader("land")
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ouder.add_child(g)

	# grindbed onder het hele emplacement: volgt de breedte van het spoor; bij de HSL licht grind
	for licht in [false, true]:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var iets := false
		for i in range(1, randen.size()):
			var p: Array = randen[i - 1]
			var q: Array = randen[i]
			if is_hsl(p[0]) != licht:
				continue
			iets = true
			var h := -0.33
			var pl := Vector3(p[0], h, -(p[1] + 1.2))
			var pr := Vector3(p[0], h, -(p[2] - 1.2))
			var ql := Vector3(q[0], h, -(q[1] + 1.2))
			var qr := Vector3(q[0], h, -(q[2] - 1.2))
			st.set_normal(Vector3.UP)
			for v in [pl, ql, pr, pr, ql, qr]:
				st.add_vertex(v)
		if not iets:
			continue
		var b := MeshInstance3D.new()
		b.name = "Grindbed"
		b.mesh = st.commit()
		b.material_override = shader("stenen", {"kleur": Color(0.80, 0.75, 0.66), "maat": 0.05} if licht else {"kleur": Color(0.47, 0.43, 0.38), "maat": 0.05, "roest": 0.35})
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ouder.add_child(b)


# ---------- plaatjes voor blad, naald en gras (één keer gemaakt) ----------

static func plaatje(soort: String) -> ImageTexture:
	if _tex.has(soort):
		return _tex[soort]
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var N := 256
	var im := Image.create(N, N, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.55, 0.55, 0.55, 0.0))
	if soort == "blad":
		for i in 380:
			var a := r.randf() * TAU
			var d := pow(r.randf(), 0.6) * 0.45 * N
			_vlek(im, Vector2(N * 0.5 + cos(a) * d, N * 0.5 + sin(a) * d), r.randf() * TAU, r.randf_range(6.5, 10.5), r.randf_range(3, 5), r.randf_range(0.3, 1.0))
	elif soort == "naald":  # één tak: van links (stam) naar rechts
		_streep(im, Vector2(0, N * 0.5), Vector2(N * 0.93, N * 0.5), 3.0, 0.25)
		for i in 210:
			var t := r.randf()
			var lang := lerpf(0.42, 0.10, t) * N * r.randf_range(0.6, 1.0)
			var van := Vector2(t * N * 0.92, N * 0.5)
			var kant := 1.0 if i % 2 == 0 else -1.0
			_streep(im, van, van + Vector2(cos(0.75), sin(0.75) * kant) * lang, 2.6, r.randf_range(0.35, 1.0))
	else:  # gras: sprieten vanaf de onderkant
		for i in 60:
			var x := r.randf_range(0.12, 0.88) * N
			var top := Vector2(x + r.randf_range(-0.16, 0.16) * N, (lerpf(0.05, 0.75, pow(absf(x / N - 0.5) * 2.3, 1.4)) + r.randf_range(0.0, 0.3)) * N)
			var midden := Vector2(x, N).lerp(top, 0.55) + Vector2((x - top.x) * 0.25, 0)
			var licht := r.randf_range(0.4, 1.0)
			_streep(im, Vector2(x, N - 1), midden, 3.0, licht)
			_streep(im, midden, top, 1.8, licht)
	im.generate_mipmaps()
	_tex[soort] = ImageTexture.create_from_image(im)
	return _tex[soort]


static func _vlek(im: Image, c: Vector2, hoek: float, a: float, b: float, licht: float) -> void:
	var u := Vector2(cos(hoek), sin(hoek))
	for y in range(int(c.y - a), int(c.y + a) + 1):
		for x in range(int(c.x - a), int(c.x + a) + 1):
			if x < 1 or y < 1 or x >= im.get_width() - 1 or y >= im.get_height() - 1:
				continue
			var d := Vector2(x, y) - c
			var s := d.dot(u) / a
			var t := absf(d.dot(Vector2(-u.y, u.x))) / b
			if t < 1.0 - s * s:
				var l := licht * (0.72 if t < 0.12 else 1.0)
				im.set_pixel(x, y, Color(l, l, l, 1.0))


static func _streep(im: Image, a: Vector2, b: Vector2, dik: float, licht: float) -> void:
	var n := int(a.distance_to(b)) + 1
	for i in n + 1:
		var t := float(i) / n
		var q := a.lerp(b, t)
		var d := maxf(0.7, dik * (1.0 - 0.6 * t))
		for y in range(int(q.y - d), int(q.y + d) + 1):
			for x in range(int(q.x - d), int(q.x + d) + 1):
				if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
					im.set_pixel(x, y, Color(licht, licht, licht, 1.0))


# ---------- boommodellen ----------

static func buis(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, zijden := 6) -> void:
	var as_ := (b - a).normalized()
	var u := as_.cross(Vector3.RIGHT if absf(as_.x) < 0.8 else Vector3.UP).normalized()
	var v := as_.cross(u)
	for i in zijden:
		var h0 := TAU * i / zijden
		var h1 := TAU * (i + 1) / zijden
		var n0 := u * cos(h0) + v * sin(h0)
		var n1 := u * cos(h1) + v * sin(h1)
		for w in [[a, n0, ra], [b, n0, rb], [b, n1, rb], [a, n0, ra], [b, n1, rb], [a, n1, ra]]:
			st.set_normal(w[1])
			st.add_vertex(w[0] + w[1] * w[2])


## Eén kaartje met blad. `n` = lichtnormaal (uit de kroon), g = hoe hard het meewaait.
static func kaart(st: SurfaceTool, m: Vector3, u: Vector3, v: Vector3, n: Vector3, tint: float, g: float) -> void:
	for w in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
		st.set_color(Color(tint, g, 0))
		st.set_normal(n)
		st.set_uv(Vector2(w[0] * 0.5 + 0.5, 0.5 - w[1] * 0.5))
		st.add_vertex(m + u * w[0] + v * w[1])


static func _willekeurig(r: RandomNumberGenerator) -> Vector3:
	var z := r.randf_range(-1, 1)
	var a := r.randf() * TAU
	var s := sqrt(1.0 - z * z)
	return Vector3(s * cos(a), z, s * sin(a))


## Een boom in echte meters: vlak 0 = schors, vlak 1 = blad. `ver` = eenvoudige versie voor in de verte.
static func boom(soort: String, zaad: int, ver: bool) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = zaad
	var hout := SurfaceTool.new()
	hout.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blad := SurfaceTool.new()
	blad.begin(Mesh.PRIMITIVE_TRIANGLES)
	if soort == "den":
		var H := 15.0
		buis(hout, Vector3(0, -0.4, 0), Vector3(0, H * 0.96, 0), 0.24, 0.03, 4 if ver else 7)
		var lagen := 17 if ver else 30
		for i in lagen:
			var t := float(i) / (lagen - 1)
			var y := lerpf(H * 0.13, H * 0.97, t)
			var straal := lerpf(3.4, 0.45, pow(t, 0.8)) * r.randf_range(0.85, 1.1)
			var n := 6 if ver else 9
			for k in n:
				var a := TAU * (k + r.randf_range(-0.25, 0.25)) / n + i * 1.1
				var uit := Vector3(cos(a), r.randf_range(-0.62, -0.12) + t * 0.4, sin(a)).normalized()
				var zij := uit.cross(Vector3.UP).normalized().rotated(uit, r.randf_range(-0.95, 0.95))
				var lang := straal * r.randf_range(0.8, 1.15)
				kaart(blad, Vector3(0, y, 0) + uit * lang * 0.5, uit * lang * 0.5, zij * lang * (0.62 if ver else 0.50), (uit * 0.7 + Vector3.UP * 0.7).normalized(), r.randf(), 0.25 + 0.5 * t)
	else:
		# kroon uit bollen aan het eind van takken: geeft een onregelmatige, natuurlijke rand
		var bollen: Array = []  # [midden, straal]
		var kruin := Vector3(0, 7.4, 0)
		if soort == "loof":
			var top := Vector3(r.randf_range(-0.5, 0.5), 6.2, r.randf_range(-0.5, 0.5))
			buis(hout, Vector3(0, -0.4, 0), Vector3(0.08, 2.6, 0.05), 0.34, 0.25, 5 if ver else 8)
			buis(hout, Vector3(0.08, 2.6, 0.05), top, 0.25, 0.12, 4 if ver else 7)
			bollen.append([top + Vector3(0, 2.6, 0), 2.1])
			for i in 9:
				var a := TAU * i / 9.0 * 2.4 + r.randf_range(-0.3, 0.3)
				var van := Vector3(0.08, 2.6, 0.05).lerp(top, float(i) / 9.0)
				var c := Vector3(cos(a) * r.randf_range(2.0, 3.1), van.y + r.randf_range(1.2, 2.9), sin(a) * r.randf_range(2.0, 3.1))
				buis(hout, van, c, 0.11, 0.03, 3 if ver else 5)
				bollen.append([c, r.randf_range(1.45, 2.1)])
		elif soort == "berk":
			var top := Vector3(r.randf_range(-0.6, 0.6), 10.5, r.randf_range(-0.6, 0.6))
			kruin = Vector3(0, 7.5, 0)
			buis(hout, Vector3(0, -0.4, 0), top, 0.17, 0.04, 4 if ver else 7)
			bollen.append([top + Vector3(0, 0.3, 0), 1.0])
			for i in 30:
				var t := 0.26 + 0.72 * i / 30.0
				var a := i * 2.4 + r.randf_range(-0.4, 0.4)
				var uit := lerpf(2.1, 0.5, t) * r.randf_range(0.5, 1.25)
				var c := top * t + Vector3(cos(a) * uit, r.randf_range(0.1, 0.9), sin(a) * uit)
				buis(hout, top * t, c, 0.05, 0.015, 3 if ver else 4)
				bollen.append([c, r.randf_range(0.65, 1.0)])
		elif soort == "populier":
			kruin = Vector3(0, 10.5, 0)
			buis(hout, Vector3(0, -0.4, 0), Vector3(0, 17.0, 0), 0.3, 0.05, 4 if ver else 7)
			for i in 34:
				var t := i / 33.0
				var uit := 0.85 * sin(PI * clampf(t * 0.85 + 0.12, 0.0, 1.0))
				var a := i * 2.4
				bollen.append([Vector3(cos(a) * uit, lerpf(2.4, 18.6, t) + r.randf_range(-0.3, 0.3), sin(a) * uit), maxf(0.35, 1.15 * sin(PI * clampf(t * 0.86 + 0.14, 0.0, 1.0)) + 0.1) * r.randf_range(0.8, 1.1)])
		else:  # struik
			kruin = Vector3(0, 0.6, 0)
			for i in 6:
				var a := i * 2.4
				var c := Vector3(cos(a) * r.randf_range(0.2, 1.0), r.randf_range(0.5, 1.3), sin(a) * r.randf_range(0.2, 1.0))
				buis(hout, Vector3(0, -0.2, 0), c, 0.04, 0.015, 3)
				bollen.append([c, r.randf_range(0.6, 0.9)])
		for bol in bollen:
			var s: float = bol[1]
			var aantal := maxi(6, int(s * s * (3.2 if ver else 11.0)))
			for i in aantal:
				var n := _willekeurig(r)
				var m: Vector3 = bol[0] + n * s * r.randf_range(0.55, 1.0) * Vector3(1, 0.82, 1)
				var u := n.cross(_willekeurig(r)).normalized()
				# half plat op de bol, half dwars erdoor: van alle kanten dicht
				var v := n.cross(u).lerp(n, r.randf_range(0.0, 0.8)).normalized()
				var g := (0.95 if ver else 0.55) * r.randf_range(0.8, 1.2) * clampf(s, 0.75, 1.5)
				var licht := ((m - kruin).normalized() * 0.65 + n * 0.45 + Vector3(0, 0.25, 0)).normalized()
				kaart(blad, m, u * g, v * g, licht, r.randf(), clampf(m.y / 9.0, 0.15, 1.0))
	var am := hout.commit()
	return blad.commit(am)


static func boomsoorten(schors: Material, berkschors: Material) -> Dictionary:
	var t := plaatje("blad")
	return {
		"loof1": ["loof", 3, schors, shader("blad", {"blad": t, "kleur_a": Color(0.22, 0.36, 0.11), "kleur_b": Color(0.41, 0.51, 0.16)})],
		"loof2": ["loof", 11, schors, shader("blad", {"blad": t, "kleur_a": Color(0.29, 0.41, 0.13), "kleur_b": Color(0.54, 0.54, 0.16)})],
		"berk": ["berk", 5, berkschors, shader("blad", {"blad": t, "kleur_a": Color(0.41, 0.51, 0.16), "kleur_b": Color(0.69, 0.64, 0.21), "wind": 0.16})],
		"populier": ["populier", 8, schors, shader("blad", {"blad": t, "kleur_a": Color(0.26, 0.39, 0.14), "kleur_b": Color(0.42, 0.52, 0.21), "wind": 0.2})],
		"den": ["den", 9, schors, shader("blad", {"blad": plaatje("naald"), "kleur_a": Color(0.11, 0.20, 0.11), "kleur_b": Color(0.20, 0.29, 0.14), "wind": 0.05, "doorlicht": 0.15})],
		"struik": ["struik", 4, schors, shader("blad", {"blad": t, "kleur_a": Color(0.24, 0.35, 0.11), "kleur_b": Color(0.49, 0.48, 0.19), "wind": 0.05})],
	}


func bomen() -> void:
	var schors := StandardMaterial3D.new()
	schors.albedo_color = Color(0.31, 0.25, 0.20)
	schors.roughness = 1.0
	var berkschors := schors.duplicate()
	berkschors.albedo_color = Color(0.60, 0.58, 0.54)
	var soorten := boomsoorten(schors, berkschors)
	var waar := {}
	for s in soorten:
		waar[s] = []
	var zet := func(s: String, x: float, y: float, gr: float):
		var ruimte := rand_bij(x, signf(y)) + ((20.0 if x - s0 > 900.0 else 11.0) if is_hsl(x) else (4.5 if s == "struik" else 11.0))
		if absf(y) < ruimte or bezet(x, y, 4.0):
			return
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(gr * rng.randf_range(0.9, 1.1), gr, gr * rng.randf_range(0.9, 1.1)))
		waar[s].append(Transform3D(b, Vector3(x, hoogte(x, y) - 0.05, -y)))
		if wereld and s != "struik" and absf(y) < 200.0:
			wereld.paal(x, y, 0.28 * gr, -5.0, 60.0)

	# 1. bosjes: waar de ruis hoog is, dicht op elkaar; dennenbos en loofbos wisselen elkaar af
	var bos := FastNoiseLite.new()
	bos.seed = 42
	bos.frequency = 0.0042
	var soortruis := FastNoiseLite.new()
	soortruis.seed = 99
	soortruis.frequency = 0.0021
	var x := maxf(s0 + 420.0, -2200.0)
	while x < L + 900.0:
		for kant in [-1.0, 1.0]:
			var y: float = 13.0
			while y < 420.0:
				var px := x + rng.randf_range(-4.5, 4.5)
				var py: float = kant * (y + rng.randf_range(-4.5, 4.5))
				if bos.get_noise_2d(px, py) > 0.24 and rng.randf() < 0.85:
					var d := soortruis.get_noise_2d(px, py)
					var s := "den" if d > 0.12 else ("berk" if rng.randf() < 0.22 else ("loof1" if rng.randf() < 0.6 else "loof2"))
					zet.call(s, px, py, rng.randf_range(0.75, 1.35))
				y += 9.0 + y * 0.012
		x += 9.0
	# 2. bomenrijen op de kavelgrenzen: populieren of loofbomen
	var c := cos(DRAAI)
	var si := sin(DRAAI)
	for iu in range(floori(maxf(s0, -2500.0) / KAVEL.x), int((L + 1500.0) / KAVEL.x)):
		for iv in range(-6, 6):
			var keus := rng.randf()
			if keus > 0.42:
				continue
			var langs := rng.randf() < 0.5
			var s := "populier" if keus < 0.14 else ("loof2" if keus < 0.3 else "loof1")
			var stap := 8.0 if s == "populier" else 12.0
			var len := KAVEL.x if langs else KAVEL.y
			var q := 0.0
			while q < len:
				var r := Vector2(iu * KAVEL.x + (q if langs else 0.0), iv * KAVEL.y + (0.0 if langs else q))
				var wx := c * r.x + si * r.y   # terug van het kavelraster naar de wereld
				var wz := -si * r.x + c * r.y
				if wx > s0 + 520.0 and rng.randf() < 0.92:
					zet.call(s, wx, -wz, rng.randf_range(0.8, 1.15))
				q += stap * rng.randf_range(0.9, 1.1)
	# 3. struiken en jonge berken in de berm, los verspreid
	x = maxf(s0 + 260.0, -1500.0)
	while x < L + 600.0:
		for kant in [-1.0, 1.0]:
			var r0 := rand_bij(x, kant)
			if rng.randf() < 0.55:
				for i in rng.randi_range(1, 4):
					zet.call("struik", x + rng.randf_range(-6, 6), kant * (r0 + 5.0 + absf(rng.randfn(0.0, 7.0))), rng.randf_range(0.6, 1.5))
			if rng.randf() < 0.16:
				zet.call("berk", x, kant * (r0 + rng.randf_range(12, 24)), rng.randf_range(0.45, 0.9))
		x += 13.0
	# 4. parkbomen tussen de stad en het emplacement
	x = s0 - 420.0
	while x < s0 + 420.0 and s0 > -3000.0:
		for kant in [-1.0, 1.0]:
			if rng.randf() < 0.8:
				zet.call("loof1" if rng.randf() < 0.6 else "loof2", x, kant * (rand_bij(x, kant) + rng.randf_range(12, 18)), rng.randf_range(0.7, 1.05))
		x += 13.0

	for s in soorten:
		var d: Array = soorten[s]
		var klein: bool = s == "struik"
		var dicht := boom(d[0], d[1], false)
		dicht.surface_set_material(0, d[2])
		dicht.surface_set_material(1, d[3])
		var ver := boom(d[0], d[1], true)
		ver.surface_set_material(0, d[2])
		ver.surface_set_material(1, d[3])
		var grens := 130.0 if klein else DICHTBIJ
		vakken("Bomen %s" % s, dicht, waar[s], 0.0, grens, true)
		vakken("Bomen %s ver" % s, ver, waar[s], grens, 700.0 if klein else 3500.0, false)


## Veel dezelfde dingen, verdeeld in vakken langs de route, elk zichtbaar tussen twee afstanden (0 = geen grens).
func vakken(naam: String, mesh: Mesh, ts: Array, van: float, tot: float, schaduw: bool) -> void:
	var per := {}
	# dichtbij en ver dezelfde vakken: dan neemt de een precies over van de ander
	var maat := 130.0
	for t: Transform3D in ts:
		var k := Vector2i(floori(t.origin.x / maat), floori(t.origin.z / maat))
		if not per.has(k):
			per[k] = []
		per[k].append(t)
	for k in per:
		var lijst: Array = per[k]
		var m := Vector3((k.x + 0.5) * maat, 0.0, (k.y + 0.5) * maat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lijst.size()
		for i in lijst.size():
			mm.set_instance_transform(i, Transform3D(lijst[i].basis, lijst[i].origin - m))
		var mi := MultiMeshInstance3D.new()
		mi.name = naam
		mi.multimesh = mm
		mi.position = m
		mi.visibility_range_begin = van
		mi.visibility_range_end = tot
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schaduw else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		ouder.add_child(mi)


# ---------- gras, hek en kabelgoot langs de baan ----------

static func graslapjes(rng := RandomNumberGenerator.new()) -> Array:
	# een paar lapjes van 50 m die steeds terugkomen: veel gras, weinig geheugen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := PI * i / 3.0
		var u := Vector3(cos(a), 0, sin(a)) * 0.42
		kaart(st, Vector3(0, 0.26, 0), u, Vector3(0, 0.30, 0), Vector3.UP, 0.5, 1.0)
	var pol := st.commit()
	# onderkant donker en stil: hoogte in COLOR.g
	var md := MeshDataTool.new()
	md.create_from_surface(pol, 0)
	for i in md.get_vertex_count():
		md.set_vertex_color(i, Color(0.5, 1.0 if md.get_vertex(i).y > 0.2 else 0.0, 0))
	pol.clear_surfaces()
	md.commit_to_surface(pol)
	var groen := shader("blad", {"blad": plaatje("gras"), "kleur_a": Color(0.36, 0.43, 0.22), "kleur_b": Color(0.55, 0.56, 0.32), "wind": 0.05, "gras": true, "doorlicht": 0.5})
	pol.surface_set_material(0, groen)
	var lapjes := []
	for v in 4:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pol
		mm.instance_count = 4200
		for i in mm.instance_count:
			var y := pow(rng.randf(), 1.3) * 26.0
			var s := rng.randf_range(0.4, 0.95) * (0.7 + 0.02 * y)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(rng.randf_range(0, 50), 0, y)))
		lapjes.append(mm)
	return lapjes


static func hek_mesh() -> ArrayMesh:
	# hek: palen om de 3 m en drie draden, 48 m per stuk
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		blok(st, Vector3(i * 3.0, 0.62, 0), Vector3(0.09, 1.3, 0.09))
	for h in [0.4, 0.8, 1.18]:
		blok(st, Vector3(24.0, h, 0), Vector3(48.0, 0.018, 0.018))
	var hek := st.commit()
	var hout := StandardMaterial3D.new()
	hout.albedo_color = Color(0.36, 0.32, 0.27)
	hout.roughness = 1.0
	hek.surface_set_material(0, hout)
	return hek


static func goot_mesh() -> ArrayMesh:
	# kabelgoot naast het spoor
	var goot := StandardMaterial3D.new()
	goot.albedo_color = Color(0.50, 0.49, 0.46)
	goot.roughness = 0.95
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 50:
		blok(st, Vector3(i + 0.5, 0.0, 0), Vector3(0.985, 0.16, 0.34))
	var deksels := st.commit()
	deksels.surface_set_material(0, goot)
	return deksels


func gras_en_hek() -> void:
	var lapjes := graslapjes(rng)
	gras_hsl(lapjes)
	var hek := hek_mesh()
	var x := maxf(s0 + 220.0, -1500.0)
	while x < L + 850.0:
		for kant in [-1.0, 1.0]:
			if is_hsl(x):
				continue
			var r := maxf(rand_bij(x, kant), rand_bij(x + 50.0, kant)) + 1.3
			var mi := MultiMeshInstance3D.new()
			mi.name = "Gras"
			mi.multimesh = lapjes[rng.randi() % 4]
			mi.position = Vector3(x, -0.36, -kant * r)
			mi.scale = Vector3(1, 1, -kant)
			mi.visibility_range_end = 190.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			ouder.add_child(mi)
		x += 50.0
	x = maxf(s0 + 900.0, -1500.0)
	while x < L - 800.0:
		for kant in [-1.0, 1.0]:
			if is_hsl(x + 48.0):
				continue
			var h := MeshInstance3D.new()
			h.name = "Hek"
			h.mesh = hek
			h.position = Vector3(x, -0.36, -kant * (rand_bij(x, kant) + 7.5))
			h.visibility_range_end = 420.0
			ouder.add_child(h)
		x += 48.0
	var deksels := goot_mesh()
	x = maxf(s0 + 700.0, -1500.0)
	while x < L - 600.0:
		var g := MeshInstance3D.new()
		g.name = "Kabelgoot"
		g.mesh = deksels
		g.position = Vector3(x, -0.3, -2.75)
		g.visibility_range_end = 500.0
		ouder.add_child(g)
		x += 50.0


static func hek_hsl_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		blok(st, Vector3(i * 2.5, 1.0, 0), Vector3(0.07, 2.2, 0.07))
	for i in 9:
		blok(st, Vector3(12.5, 0.15 + i * 0.22, 0), Vector3(25.0, 0.012, 0.012))
	var hek := st.commit()
	var zink := StandardMaterial3D.new()
	zink.albedo_color = Color(0.58, 0.61, 0.61)
	zink.metallic = 0.5
	zink.roughness = 0.5
	hek.surface_set_material(0, zink)
	return hek


## HSL: gras tegen de taluds op en een hoog hek bovenaan. De lapjes worden schuin gezet, zodat ze het talud volgen.
func gras_hsl(lapjes: Array) -> void:
	var hek := hek_hsl_mesh()
	if hsl_tot <= hsl_van:
		return
	var x := maxf(maxf(s0 + 220.0, hsl_van), -1500.0)
	while x < minf(L, hsl_tot):
		for kant in [-1.0, 1.0]:
			var open := x - s0 > 850.0
			var r0 := talud_begin(kant) if open else maxf(rand_bij(x, kant), rand_bij(x + 25.0, kant)) + 1.5
			var c0 := insnijding(x)
			var c1 := insnijding(x + 25.0)
			var br := clampf(absf(c0 + c1) * 0.5 * TALUD, 0.0, 13.0) if open else 0.0
			# stuk 0 = talud, stuk 1 = het vlakke land erboven
			for stuk in 2:
				var a := r0 if stuk == 0 else r0 + br
				var b := br if stuk == 0 else 26.0
				if b < 1.0:
					continue
				var h00 := hoogte(x, kant * (a + 0.01))
				var hx := hoogte(x + 25.0, kant * (a + 0.01)) - h00
				var hz := hoogte(x + 12.5, kant * (a + b)) - hoogte(x + 12.5, kant * (a + 0.01))
				var mi := MultiMeshInstance3D.new()
				mi.name = "Gras"
				mi.multimesh = lapjes[rng.randi() % 4]
				# lapje: 50 m langs x en 26 m langs z; hier 25 m lang en b breed, met de helling erin
				mi.transform = Transform3D(Basis(Vector3(0.5, hx / 50.0, 0), Vector3(0, 0.8, 0), Vector3(0, hz / 26.0, -kant * b / 26.0)), Vector3(x, h00, -kant * a))
				mi.visibility_range_end = 170.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				ouder.add_child(mi)
			if open:
				var y: float = kant * (r0 + 15.0)
				var h0 := hoogte(x, y)
				var h := MeshInstance3D.new()
				h.name = "Hek"
				h.mesh = hek
				h.transform = Transform3D(Basis(Vector3(1, (hoogte(x + 25.0, y) - h0) / 25.0, 0), Vector3.UP, Vector3.BACK), Vector3(x, h0, -y))
				h.visibility_range_end = 500.0
				ouder.add_child(h)
		x += 25.0


## Een blok toevoegen aan een SurfaceTool (midden, maten).
static func blok(st: SurfaceTool, m: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
	for as_ in 3:
		for teken in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[as_] = teken
			var u := Vector3.ZERO
			u[(as_ + 1) % 3] = 0.5
			var v := Vector3.ZERO
			v[(as_ + 2) % 3] = 0.5
			var hk := [n * 0.5 - u - v, n * 0.5 + u - v, n * 0.5 + u + v, n * 0.5 - u + v]
			for i in ([0, 2, 1, 0, 3, 2] if teken > 0 else [0, 1, 2, 0, 2, 3]):
				st.set_normal(b * n)
				st.add_vertex(m + b * (hk[i] * s))


# ---------- de stad bij het vertrekstation ----------

func stad() -> void:
	if s0 < -3000.0:
		return
	var ts := []
	for i in int(230 * stad_grootte):
		var kant := 1.0 if i % 2 == 0 else -1.0
		var diep := rng.randf()
		var bx := s0 + rng.randf_range(-1300.0, 330.0)
		var y: float = kant * (rand_bij(bx, kant) + lerpf(45.0, 550.0, diep))
		if bezet(bx, y, 26.0):
			continue
		var h := rng.randf_range(9.0, 24.0)
		if rng.randf() < 0.16 * stad_grootte:
			h = rng.randf_range(34.0, 72.0)
		var br := rng.randf_range(14.0, 34.0)
		var di := rng.randf_range(12.0, 24.0)
		var d := Basis(Vector3.UP, 0.08 + (PI * 0.5 if rng.randf() < 0.5 else 0.0))
		var voet := hoogte(bx, y) - 2.0
		if wereld:
			var hx := absf(d.x.x) * br * 0.5 + absf(d.z.x) * di * 0.5
			var hy := absf(d.x.z) * br * 0.5 + absf(d.z.z) * di * 0.5
			wereld.blok(bx - hx, bx + hx, y - hy, y + hy, voet, voet + h)
		ts.append(Transform3D(d * Basis.from_scale(Vector3(br, h, di)), Vector3(bx, voet + h * 0.5, -y)))
		if h > 18.0:  # opbouw op het dak
			ts.append(Transform3D(d * Basis.from_scale(Vector3(br * 0.4, 3.2, di * 0.45)), Vector3(bx, voet + h + 1.6, -y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Stad"
	mi.multimesh = mm
	mi.material_override = shader("gevel")
	ouder.add_child(mi)
