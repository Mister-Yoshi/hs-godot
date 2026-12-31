@tool
extends EditorScenePostImport
## HS Godot: nabewerking bij het importeren van modellen/nimbus.glb (tools/nimbus-export.mjs). De vorm blijft die van de site; hier wordt alleen
## losgemaakt wat moet bewegen (glazen tussendeuren, cabinedeur), en worden de 508 stoelen per rijtuig samen getekend.

var _wortel: Node


func _post_import(scene: Node) -> Object:
	_wortel = scene
	# de beschildering zit in een textuur die over de bak gespannen is: een vereenvoudigde vorm op afstand geeft rafels
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("_Bak") or String(mi.name).ends_with("_Paneel") or String(mi.name).ends_with("_Bekleding"):
			mi.lod_bias = 64.0
	for nr in range(1, 9):
		var bin: Node3D = scene.find_child("Rijtuig_%d_Interieur" % nr, true, false)
		if not bin:
			continue
		_stoelen(bin, nr)
		_tussendeuren(bin, nr)
		var cab: Node3D = bin.find_child("Rijtuig_%d_Cabine" % nr, true, false)
		if cab:
			_cabinedeur(cab, nr)
		for mi in bin.find_children("*", "GeometryInstance3D", true, false):
			var n := String(mi.name)
			var in_cabine: bool = cab != null and cab.is_ancestor_of(mi)
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = 55.0 if in_cabine else (75.0 if n.ends_with("_Stoelen") else (400.0 if n.ends_with("_Wand") or n.ends_with("_Tapijt") else 140.0))
			if n.ends_with("_Glas"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene


func _erbij(ouder: Node, kind: Node, naam: String) -> void:
	kind.name = naam
	ouder.add_child(kind)
	kind.owner = _wortel


## Alle stoelen van een rijtuig in één MultiMesh. De plekken blijven bewaard (meta "plekken"), om op te kunnen gaan zitten.
func _stoelen(bin: Node3D, nr: int) -> void:
	var st: Array = bin.find_children("Rijtuig_%d_Interieur_Stoel_*" % nr, "MeshInstance3D", true, false)
	if st.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st[0].mesh
	mm.instance_count = st.size()
	var plekken: Array[Transform3D] = []
	for i in st.size():
		mm.set_instance_transform(i, st[i].transform)
		plekken.append(st[i].transform)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.set_meta("plekken", plekken)
	_erbij(bin, mi, "Rijtuig_%d_Stoelen" % nr)
	for s in st:
		s.get_parent().remove_child(s)
		s.free()


## Glasplaat (0,86 breed) en handgreep van elk schot met een opening: eigen knoop, die later opzij schuift.
func _tussendeuren(bin: Node3D, nr: int) -> void:
	var glas: MeshInstance3D = bin.find_child("Rijtuig_%d_Interieur_Glas" % nr, true, false)
	var chroom: MeshInstance3D = bin.find_child("Rijtuig_%d_Interieur_Chroom" % nr, true, false)
	if not glas:
		return
	# waar staan de platen? driehoeken die dwars op het rijtuig staan en 2 m hoog zijn
	var platen := {}
	for d in _driehoeken(glas.mesh):
		if absf(d[0].x - d[1].x) < 0.001 and absf(d[0].x - d[2].x) < 0.001:
			var lo := minf(d[0].z, minf(d[1].z, d[2].z))
			var hi := maxf(d[0].z, maxf(d[1].z, d[2].z))
			if hi - lo > 1.9:
				var k := snappedf(d[0].x, 0.01)
				platen[k] = [d[0].x, minf(platen[k][1] if platen.has(k) else 9.0, minf(d[0].y, minf(d[1].y, d[2].y))), maxf(platen[k][2] if platen.has(k) else -9.0, maxf(d[0].y, maxf(d[1].y, d[2].y)))]
	var i := 0
	for k in platen:
		i += 1
		var x: float = platen[k][0]
		var y := (float(platen[k][1]) + float(platen[k][2])) * 0.5
		var h := Node3D.new()
		h.position = Vector3(x, y, 0)
		h.set_meta("x", x)
		h.set_meta("y", y)
		_erbij(bin, h, "Rijtuig_%d_Tussendeur_%d" % [nr, i])
		_knip(glas, AABB(Vector3(x - 0.004, y - 0.45, 1.2), Vector3(0.008, 0.9, 2.2)), h, "Glas")
		if chroom:
			_knip(chroom, AABB(Vector3(x - 0.06, y - 0.36, 2.0), Vector3(0.12, 0.08, 0.6)), h, "Greep")


func _cabinedeur(cab: Node3D, nr: int) -> void:
	var h := Node3D.new()
	h.position = Vector3(8.33, -0.957, 0)       # scharnier aan de kant tegenover de klink
	_erbij(cab, h, "Rijtuig_%d_Cabinedeur" % nr)
	var delen := cab.find_children("*", "MeshInstance3D", true, false)
	for mi in delen:
		_knip(mi, AABB(Vector3(8.3125, -0.97, 1.3), Vector3(0.035, 0.75, 2.1)), h, "Blad")
		_knip(mi, AABB(Vector3(8.24, -0.42, 2.28), Vector3(0.085, 0.17, 0.14)), h, "Klink")


func _driehoeken(m: Mesh) -> Array:
	var uit := []
	var f := m.get_faces()
	for i in range(0, f.size(), 3):
		uit.append([f[i], f[i + 1], f[i + 2]])
	return uit


## Alle driehoeken die helemaal in `vak` liggen (maten van het rijtuig) verhuizen naar een eigen mesh onder `naar`.
func _knip(mi: MeshInstance3D, vak: AABB, naar: Node3D, naam: String) -> void:
	var tr := Transform3D.IDENTITY
	var q: Node = mi
	var stop := naar.get_parent()
	while q != stop and q is Node3D:
		tr = q.transform * tr
		q = q.get_parent()
	if q != stop or not (tr * mi.mesh.get_aabb()).intersects(vak):
		return
	var rest := ArrayMesh.new()
	var los := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a: Array = mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
		var binnen := PackedInt32Array()
		var buiten := PackedInt32Array()
		var ja := PackedByteArray()
		ja.resize(v.size())
		for i in v.size():
			ja[i] = 1 if vak.has_point(tr * v[i]) else 0
		for i in range(0, ix.size(), 3):
			if ja[ix[i]] and ja[ix[i + 1]] and ja[ix[i + 2]]:
				binnen.append_array(ix.slice(i, i + 3))
			else:
				buiten.append_array(ix.slice(i, i + 3))
		for d in [[rest, buiten], [los, binnen]]:
			if d[1].is_empty():
				continue
			var b := a.duplicate()
			b[Mesh.ARRAY_INDEX] = d[1]
			d[0].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
			d[0].surface_set_material(d[0].get_surface_count() - 1, mi.mesh.surface_get_material(s))
	if los.get_surface_count() == 0:
		return
	var nw := MeshInstance3D.new()
	nw.mesh = los
	nw.transform = naar.transform.affine_inverse() * tr
	_erbij(naar, nw, naam)
	if rest.get_surface_count() == 0:
		mi.visible = false
	else:
		mi.mesh = rest
