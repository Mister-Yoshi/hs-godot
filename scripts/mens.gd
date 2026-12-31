@tool
extends RefCounted
## HS Godot: het lichaam van een reiziger, in code gemaakt. shaders/mens.gdshader beweegt het en geeft het kleur.
## UV = (deel, ledemaat), zie de shader. Kijkrichting −z, voeten op 0, 1,75 m.

enum { HUID, HAAR, JAS, BROEK, SCHOEN, TAS, SJAAL, TELEFOON, OOG, MOND, OOGWIT }
enum { ROMP, BEEN_L, BEEN_R, ARM_L, ARM_R, PAND, HOOFD }

## Uiterlijk per model: haar (kort, lang, staart, muts), lange jas, extra (rugzak, tas, sjaal)
const MODELLEN := [
	{"haar": "kort", "lang": false, "extra": ""},
	{"haar": "lang", "lang": true, "extra": "sjaal"},
	{"haar": "kort", "lang": true, "extra": "sjaal"},
	{"haar": "staart", "lang": false, "extra": "rugzak"},
	{"haar": "muts", "lang": false, "extra": "rugzak"},
	{"haar": "lang", "lang": false, "extra": "tas"},
	{"haar": "staart", "lang": true, "extra": "tas"},
	{"haar": "kort", "lang": false, "extra": "rugzak"},
]


## Ringen [midden, u, v] met elkaar verbinden. `vorm` mag een punt nog verplaatsen.
static func loft(st: SurfaceTool, ringen: Array, deel: int, lid: int, n := 10, vorm := Callable()) -> void:
	var pts := []
	for r in ringen:
		var rij := []
		for i in n:
			var a := TAU * i / n
			var q: Vector3 = r[0] + r[1] * cos(a) + r[2] * sin(a)
			rij.append(vorm.call(q, r[0]) if vorm.is_valid() else q)
		pts.append(rij)
	st.set_uv(Vector2(deel, lid))
	for k in range(1, pts.size()):
		var as_: Vector3 = (ringen[k - 1][0] + ringen[k][0]) * 0.5
		for i in n:
			var j := (i + 1) % n
			for d in [[pts[k - 1][i], pts[k - 1][j], pts[k][j]], [pts[k - 1][i], pts[k][j], pts[k][i]]]:
				var kruis: Vector3 = (d[2] - d[0]).cross(d[1] - d[0])
				if kruis.length_squared() < 1e-14:
					continue
				if kruis.dot((d[0] + d[1] + d[2]) / 3.0 - as_) < 0.0:
					d = [d[0], d[2], d[1]]
				for q in d:
					st.add_vertex(q)


## Liggende ringen: [y, z-midden, straal x, straal z] op x.
static func staand(st: SurfaceTool, x: float, rs: Array, deel: int, lid: int, n := 10, vorm := Callable()) -> void:
	loft(st, rs.map(func(r): return [Vector3(x + (r[4] if r.size() > 4 else 0.0), r[0], r[1]), Vector3(r[2], 0, 0), Vector3(0, 0, r[3])]), deel, lid, n, vorm)


static func bol(st: SurfaceTool, c: Vector3, r: Vector3, deel: int, lid: int, n := 8, m := 5) -> void:
	var rs := []
	for k in m + 1:
		var a := PI * k / m
		var s := maxf(sin(a), 0.02)
		rs.append([c + Vector3(0, -cos(a) * r.y, 0), Vector3(r.x * s, 0, 0), Vector3(0, 0, r.z * s)])
	loft(st, rs, deel, lid, n)


static func model(m: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		var been := BEEN_L if k == 0 else BEEN_R
		var arm := ARM_L if k == 0 else ARM_R
		staand(st, 0.088 * s, [[0.90, 0, 0.070, 0.085], [0.84, 0, 0.082, 0.092], [0.72, -0.004, 0.077, 0.086], [0.58, -0.006, 0.066, 0.072], [0.50, -0.006, 0.060, 0.066], [0.44, 0.0, 0.058, 0.064], [0.34, 0.008, 0.058, 0.066], [0.20, 0.006, 0.052, 0.058], [0.085, 0.004, 0.052, 0.060], [0.075, 0.004, 0.03, 0.03]], BROEK, been, 10)
		var sch := []
		for q in [[0.080, 0.03, 0.022], [0.070, 0.045, 0.040], [0.02, 0.050, 0.046], [-0.05, 0.043, 0.047], [-0.11, 0.034, 0.047], [-0.155, 0.028, 0.036], [-0.172, 0.022, 0.012], [-0.174, 0.02, 0.0005]]:
			sch.append([Vector3(0.09 * s, q[1], q[0]), Vector3(q[2], 0, 0), Vector3(0, q[1] - 0.001 if q[2] > 0.001 else 0.0005, 0)])
		loft(st, sch, SCHOEN, been, 10)
		staand(st, 0.0, [[1.438, 0.002, 0.018, 0.024, 0.142 * s], [1.424, 0.002, 0.042, 0.048, 0.156 * s], [1.385, 0.002, 0.053, 0.060, 0.176 * s], [1.30, 0.004, 0.051, 0.060, 0.200 * s], [1.18, 0.006, 0.048, 0.055, 0.220 * s], [1.10, 0.004, 0.046, 0.052, 0.225 * s], [0.98, 0, 0.042, 0.047, 0.232 * s], [0.875, 0, 0.038, 0.041, 0.235 * s], [0.872, 0, 0.024, 0.026, 0.235 * s]], JAS, arm, 9)
		staand(st, 0.235 * s, [[0.89, 0, 0.022, 0.027], [0.85, 0, 0.020, 0.036], [0.80, -0.004, 0.019, 0.040], [0.755, -0.008, 0.015, 0.032], [0.73, -0.010, 0.006, 0.014]], HUID, arm, 7)
		bol(st, Vector3(0.235 * s - 0.018 * s, 0.83, -0.036), Vector3(0.010, 0.030, 0.012), HUID, arm, 5, 3)
		# gezicht
		bol(st, Vector3(0.0275 * s, 1.642, -0.0835), Vector3(0.0125, 0.0068, 0.0095), OOGWIT, HOOFD, 8, 4)
		bol(st, Vector3(0.0275 * s, 1.642, -0.0885), Vector3(0.0058, 0.0062, 0.0055), OOG, HOOFD, 6, 4)
		bol(st, Vector3(0.0285 * s, 1.6605, -0.0865), Vector3(0.0165, 0.0035, 0.007), HAAR, HOOFD, 6, 3)
		bol(st, Vector3(0.073 * s, 1.625, 0.012), Vector3(0.010, 0.028, 0.017), HUID, HOOFD, 6, 4)
	staand(st, 0.0, [[0.80, 0, 0.10, 0.07], [0.84, 0, 0.150, 0.100], [0.93, 0.004, 0.163, 0.108], [1.02, 0, 0.140, 0.095]], BROEK, ROMP, 12)
	var boven := [[1.06, 0, 0.158, 0.112], [1.16, 0, 0.162, 0.114], [1.27, -0.004, 0.176, 0.120], [1.35, 0, 0.178, 0.113], [1.405, 0.004, 0.156, 0.098], [1.455, 0.010, 0.105, 0.078], [1.485, 0.010, 0.072, 0.068], [1.515, 0.008, 0.068, 0.066], [1.517, 0.008, 0.05, 0.05]]
	if m["lang"]:
		staand(st, 0.0, [[0.605, 0.0, 0.17, 0.125], [0.60, 0.0, 0.205, 0.158], [0.68, 0.0, 0.197, 0.150], [0.80, 0.0, 0.187, 0.140], [0.92, 0, 0.178, 0.130], [1.02, 0, 0.164, 0.117], [1.06, 0, 0.158, 0.112]], JAS, PAND, 14)
	else:
		staand(st, 0.0, [[0.845, 0, 0.14, 0.10], [0.84, 0, 0.190, 0.138], [0.92, 0, 0.184, 0.133], [1.0, 0, 0.168, 0.121], [1.06, 0, 0.158, 0.112]], JAS, ROMP, 14)
	staand(st, 0.0, boven, JAS, ROMP, 14)
	# sluiting van de jas: een smalle donkere lijn in de sjaalkleur
	staand(st, 0.0, [[0.86, -0.122, 0.006, 0.008], [1.05, -0.110, 0.006, 0.008], [1.27, -0.121, 0.006, 0.008], [1.40, -0.098, 0.006, 0.006]], SCHOEN, ROMP, 5)
	# hals en hoofd
	staand(st, 0.0, [[1.44, 0.012, 0.055, 0.055], [1.50, 0.008, 0.050, 0.053], [1.56, 0.004, 0.050, 0.056]], HUID, HOOFD, 10)
	staand(st, 0.0, [[1.516, -0.048, 0.014, 0.012], [1.522, -0.044, 0.030, 0.030], [1.538, -0.030, 0.045, 0.052], [1.565, -0.016, 0.057, 0.073], [1.60, -0.005, 0.066, 0.086], [1.645, 0.002, 0.0715, 0.091], [1.69, 0.004, 0.0705, 0.092], [1.722, 0.006, 0.058, 0.077], [1.742, 0.008, 0.036, 0.050], [1.750, 0.008, 0.004, 0.005]], HUID, HOOFD, 16)
	loft(st, [[Vector3(0, 1.650, -0.086), Vector3(0.007, 0, 0), Vector3(0, 0, 0.007)], [Vector3(0, 1.625, -0.094), Vector3(0.010, 0, 0), Vector3(0, 0, 0.010)], [Vector3(0, 1.604, -0.099), Vector3(0.015, 0, 0), Vector3(0, 0, 0.013)], [Vector3(0, 1.596, -0.093), Vector3(0.010, 0, 0), Vector3(0, 0, 0.006)]], HUID, HOOFD, 7)
	bol(st, Vector3(0, 1.569, -0.0845), Vector3(0.021, 0.0055, 0.007), MOND, HOOFD, 7, 3)
	haar(st, m["haar"])
	match m["extra"]:
		"rugzak":
			staand(st, 0.0, [[1.02, 0.17, 0.02, 0.01], [1.03, 0.18, 0.125, 0.062], [1.12, 0.185, 0.140, 0.078], [1.30, 0.180, 0.135, 0.072], [1.40, 0.165, 0.110, 0.055], [1.435, 0.155, 0.05, 0.02]], TAS, ROMP, 12)
			for s in [-1.0, 1.0]:
				loft(st, _riem([Vector3(0.10 * s, 1.44, 0.10), Vector3(0.105 * s, 1.472, 0.01), Vector3(0.11 * s, 1.40, -0.105), Vector3(0.12 * s, 1.27, -0.122), Vector3(0.155 * s, 1.12, -0.07), Vector3(0.150 * s, 1.08, 0.09)], 0.019, 0.007), TAS, ROMP, 6)
		"tas":
			staand(st, -0.215, [[0.80, 0.01, 0.02, 0.05], [0.81, 0.01, 0.045, 0.125], [0.94, 0.01, 0.045, 0.125], [1.02, 0.01, 0.030, 0.110], [1.03, 0.01, 0.01, 0.05]], TAS, ROMP, 10)
			for s in [-1.0, 1.0]:
				loft(st, _riem([Vector3(-0.19, 1.00, 0.10 * s), Vector3(-0.10, 1.14, 0.122 * s), Vector3(0.02, 1.29, 0.130 * s), Vector3(0.10, 1.40, 0.108 * s), Vector3(0.115, 1.462, 0.02 * s)], 0.014, 0.006), TAS, ROMP, 6)
		"sjaal":
			staand(st, 0.0, [[1.43, 0.004, 0.085, 0.078], [1.445, 0.0, 0.106, 0.098], [1.485, -0.002, 0.098, 0.094], [1.522, 0.0, 0.082, 0.082], [1.528, 0.0, 0.055, 0.058]], SJAAL, ROMP, 12)
			staand(st, 0.045, [[1.22, -0.128, 0.032, 0.006], [1.32, -0.128, 0.034, 0.012], [1.46, -0.090, 0.028, 0.014]], SJAAL, ROMP, 7)
	# telefoon in de rechterhand (alleen te zien in die houding)
	loft(st, [[Vector3(0.222, 0.72, -0.045), Vector3(0.036, 0, 0), Vector3(0, 0, 0.006)], [Vector3(0.222, 0.86, -0.045), Vector3(0.036, 0, 0), Vector3(0, 0, 0.006)]], TELEFOON, ARM_R, 4)
	st.generate_normals()
	return st.commit()


static func _riem(ps: Array, b: float, d: float) -> Array:
	var uit := []
	for i in ps.size():
		var r: Vector3 = (ps[mini(i + 1, ps.size() - 1)] - ps[maxi(i - 1, 0)]).normalized()
		var u := (Vector3.RIGHT - r * r.x).normalized()
		uit.append([ps[i], u * b, r.cross(u) * d])
	return uit


## Haar als schil om het hoofd; onder de haargrens duikt de schil het hoofd in.
static func haar(st: SurfaceTool, soort: String) -> void:
	var lang := soort == "lang"
	var rs := []
	if lang:
		rs = [[1.33, 0.055, 0.02, 0.012], [1.34, 0.052, 0.085, 0.040], [1.41, 0.045, 0.094, 0.055], [1.47, 0.036, 0.093, 0.066], [1.52, 0.026, 0.090, 0.077]]
	rs += [[1.555, 0.014, 0.079, 0.088], [1.58, 0.010, 0.079, 0.094], [1.605, 0.007, 0.080, 0.099], [1.63, 0.005, 0.081, 0.102], [1.655, 0.004, 0.082, 0.104], [1.68, 0.004, 0.081, 0.104], [1.70, 0.004, 0.077, 0.099], [1.728, 0.005, 0.066, 0.086], [1.752, 0.007, 0.046, 0.060], [1.766, 0.008, 0.022, 0.030], [1.769, 0.008, 0.002, 0.003]]
	var grens := func(q: Vector3, c: Vector3) -> Vector3:
		var d := Vector2(q.x - c.x, q.z - c.z)
		var f := -d.normalized().y if d.length() > 0.004 else 0.0        # 1 = voorkant
		var g := lerpf(1.638, 1.697, smoothstep(0.05, 0.75, f)) if f > 0.0 else lerpf(1.638, 1.545, smoothstep(0.0, 0.7, -f))
		if lang:
			g = lerpf(1.30, 1.697, smoothstep(0.25, 0.72, f))
		return q if q.y >= g - 0.004 else Vector3(c.x + d.x * 0.72, q.y, c.z + d.y * 0.72)
	staand(st, 0.0, rs, HAAR, HOOFD, 20, grens)
	if soort == "staart":
		loft(st, [[Vector3(0, 1.69, 0.095), Vector3(0.014, 0, 0), Vector3(0, 0.014, 0)], [Vector3(0, 1.685, 0.125), Vector3(0.024, 0, 0), Vector3(0, 0.022, 0.008)], [Vector3(0, 1.62, 0.150), Vector3(0.030, 0, 0), Vector3(0, 0.006, 0.024)], [Vector3(0, 1.52, 0.145), Vector3(0.026, 0, 0), Vector3(0, 0, 0.020)], [Vector3(0, 1.44, 0.135), Vector3(0.006, 0, 0), Vector3(0, 0, 0.005)]], HAAR, HOOFD, 8)
	elif soort == "pet":            # conducteurspet met klep
		staand(st, 0.0, [[1.688, 0.004, 0.080, 0.100], [1.686, 0.004, 0.088, 0.110], [1.722, 0.004, 0.088, 0.110], [1.735, 0.004, 0.100, 0.124], [1.768, 0.010, 0.102, 0.126], [1.782, 0.012, 0.070, 0.090], [1.785, 0.012, 0.002, 0.002]], TAS, HOOFD, 18)
		loft(st, [[Vector3(-0.070, 1.690, -0.085), Vector3(0, 0.003, 0), Vector3(0, 0, 0.012)], [Vector3(-0.045, 1.686, -0.120), Vector3(0, 0.003, 0), Vector3(0, -0.004, 0.034)], [Vector3(0, 1.684, -0.132), Vector3(0, 0.003, 0), Vector3(0, -0.006, 0.042)], [Vector3(0.045, 1.686, -0.120), Vector3(0, 0.003, 0), Vector3(0, -0.004, 0.034)], [Vector3(0.070, 1.690, -0.085), Vector3(0, 0.003, 0), Vector3(0, 0, 0.012)]], SCHOEN, HOOFD, 8)
	elif soort == "helm":
		staand(st, 0.0, [[1.692, 0.0, 0.100, 0.134], [1.688, 0.0, 0.122, 0.156], [1.698, 0.0, 0.120, 0.152], [1.705, 0.004, 0.098, 0.124], [1.75, 0.006, 0.094, 0.118], [1.80, 0.008, 0.070, 0.088], [1.822, 0.008, 0.030, 0.040], [1.826, 0.008, 0.002, 0.002]], TAS, HOOFD, 20)
	elif soort == "muts":
		staand(st, 0.0, [[1.662, 0.004, 0.080, 0.100], [1.660, 0.004, 0.090, 0.112], [1.70, 0.004, 0.090, 0.112], [1.703, 0.005, 0.085, 0.106], [1.74, 0.008, 0.075, 0.093], [1.775, 0.012, 0.050, 0.062], [1.79, 0.014, 0.018, 0.022], [1.792, 0.014, 0.002, 0.002]], TAS, HOOFD, 16)


## Rolkoffer, handvat naar voren gekanteld, wieltjes op 0.
static func koffer() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	staand(st, 0.0, [[0.05, 0, 0.10, 0.05], [0.055, 0, 0.19, 0.105], [0.10, 0, 0.205, 0.12], [0.55, 0, 0.205, 0.12], [0.595, 0, 0.19, 0.105], [0.60, 0, 0.10, 0.05]], TAS, ROMP, 12)
	for s in [-1.0, 1.0]:
		staand(st, 0.10 * s, [[0.58, 0.08, 0.008, 0.008], [0.98, 0.08, 0.008, 0.008]], SCHOEN, ROMP, 5)
		bol(st, Vector3(0.15 * s, 0.035, 0.07), Vector3(0.018, 0.035, 0.035), SCHOEN, ROMP, 8, 4)
	loft(st, [[Vector3(-0.115, 0.985, 0.08), Vector3(0, 0.014, 0), Vector3(0, 0, 0.014)], [Vector3(0.115, 0.985, 0.08), Vector3(0, 0.014, 0), Vector3(0, 0, 0.014)]], SCHOEN, ROMP, 6)
	st.generate_normals()
	return st.commit()
