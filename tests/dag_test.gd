extends SceneTree
## Test van de dagklok, twee stellen, het DMI-beeld op het cabinescherm, de stroomafnemer en de wisselstraten.
## godot --headless --path . -s res://tests/dag_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func _initialize():
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var ro = n.get_node("Route"); var w = r.rijweg; var g = ro.gewest; var Bov = load("res://scripts/bovenleiding.gd")
	w._process(0.0)
	# ---- dag en nacht
	var St = load("res://scripts/dag.gd"); var zon = n.get_node("Zon")
	ok(St.stand(3.0).x < -0.5 and St.stand(12.33).x > 0.4 and absf(rad_to_deg(St.stand(7.7).x)) < 9.0, "zon: nacht %.0f°, 07:42 %.1f°, middag %.0f°" % [rad_to_deg(St.stand(3.0).x), rad_to_deg(St.stand(7.7).x), rad_to_deg(St.stand(12.33).x)])
	var rij := []
	for i in 5:
		rij.append([w.dag.spring(false), w.dag.donker, w.dag.naam(), zon.light_energy])
	ok(rij[0][0].begins_with("Middag") and rij[0][1] == 0.0 and rij[2][1] == 1.0 and rij[3][0].begins_with("Nacht"), "dagdelen: %s" % [rij.map(func(q): return "%s donker %.1f licht %.2f" % [q[0], q[1], q[3]])])
	w.zet_klok(23.99 * 3600.0); w.verkeer.stap(0.2); ok(w.tijd() == "23:59" and w.verkeer.treinen.size() >= 0, "vlak voor middernacht: %s" % w.tijd())
	w.zet_klok(0.5 * 3600.0); ok(w.tijd() == "00:30" and w.nu() > 86400.0, "na middernacht loopt de dienstregeling door: " + w.tijd())
	w.verkeer.klok = 97201.0; w._process(0.01); ok(w.nu() < 86400.0, "om drie uur begint een nieuwe dag: " + w.tijd()); w.zet_klok(27720.0); w.dag.zet()
	var wij = get_nodes_in_group("wijzer"); ok(wij.size() >= 4 and wij.all(func(q): return q.has_meta("as")), "stationsklokken lopen mee (%d wijzers)" % wij.size())
	# ---- stroomafnemer precies tegen de draad
	t.stroomafnemers(1.0); var top := -1.0
	for m in t.find_children("*Sleepstuk*", "MeshInstance3D", true, false): top = maxf(top, (m.global_transform * m.get_aabb()).end.y)
	ok(top > 5.60 and top < 5.65, "stroomafnemer op: bovenkant %.3f m, rijdraad 5,650 m" % top)
	# ---- draden: op elk punt van elke rit een draad boven het spoor
	var mis := []; var dub := []
	for q in [["s2", "qmx50o550"], ["qmx50o550", "s7"], ["s7", "s25"], ["s25", "s7"], ["s7", "qmx50o550", ], ["qmx50o550", "s2"], ["s24", "s25"]]:
		if not g._vak.has(q[0] + ">" + q[1]): continue
		for sp_ in ([3, 7, 8, 9, 10] if q[0] in ["s2", "qmx50o550"] else [3]):
			var R = g.rit(q, sp_); var dr = R["sporen"].filter(func(s): return not s.get("kaal", false)).map(func(s): return PackedVector2Array(s["pts"].map(func(p): return Vector2(p[0], p[1])))); var ra = R["sporen"].filter(func(s): return s["soort"] != "draad").map(func(s): return PackedVector2Array(s["pts"].map(func(p): return Vector2(p[0], p[1]))))
			var x := 0.0
			while x < R["lengte"]:
				var y0 = r.spoor_y(x) if false else Bov.spoor_y(PackedVector2Array(R["spoor"].map(func(p): return Vector2(p[0], p[1]))), x) if x > R["spoor"][0][0] and x < R["spoor"][-1][0] else null
				if y0 != null:
					for l in [dr, ra]:
						if not l.any(func(a): var y = Bov.spoor_y(a, x); return y != null and absf(y - y0) < 0.12): mis.append([q, x, y0])
				x += 13.0 if x < 1500.0 or x > R["lengte"] - 1500.0 else 400.0
			# geen twee stukken rails over elkaar (behalve waar ze echt samenkomen)
			var hs = R["stations"][0]; for w_ in [hs["maat"].y - 5.0]:
				var ys = ra.map(func(a): return Bov.spoor_y(a, hs["x"] + hs["na"] + 5.0)).filter(func(y): return y != null); ys.sort(); for i in range(1, ys.size()): if ys[i] - ys[i - 1] < 3.0 and ys[i] - ys[i - 1] > 0.01: dub.append([q, ys[i - 1], ys[i]])
	ok(mis.is_empty(), "overal rails en een rijdraad op jouw spoor, ook in de wisselstraten %s" % [mis.slice(0, 3)]); ok(dub.is_empty(), "geen dubbele sporen %s" % [dub.slice(0, 2)])
	# ---- twee stellen
	r.bericht('{"hs3d":"ready"}'); var h: Dictionary = r.haltes[0]; ok(r.koppel_stel() and r.dubbel and absf(r.pos - 101.0) < 0.01 and r.lang() == 404.0, "tweede stel aangekoppeld: neus op %.0f m" % r.pos)
	var p: Dictionary = h["perrons"][0]; var om: bool = h["om"]; var a0: float = -p["x1"] - 202.0 if om else p["x0"]; var a1: float = -p["x0"] - 202.0 if om else p["x1"]
	ok(a1 > r.pos and a0 < r.pos - 404.0, "allebei de stellen passen aan het perron (%.0f … %.0f m)" % [a0, a1]); ok(is_nan(h["eind_voor"]) or h["eind_voor"] < r.pos - 404.0 - 2.0, "en staan niet tegen het stootjuk")
	var bak = t._tweede.find_child("Bak_8", true, false); ok(absf((bak.global_position - ro.punt(r.pos - 404.0 + 28.0, h["y"], 0.16).origin).length()) < 30.0, "het tweede stel hangt achteraan")
	w.scherm.kies = "qmx50o550"; w.vraag("qmx50o550"); w._process(3.0); var m = JSON.parse_string(r.verstuurd.filter(func(q): return q.contains("\"start\""))[-1]); r.bericht('{"hs3d":"route","stops":[]}')
	ok(absf(r.pos - 101.0) < 0.01 and absf(r.stopbord - r.haltes[1]["x"] - 101.0) < 0.01 and m["lim"][-1]["b"] > 0.0, "rit met twee stellen: van %.0f m, stoppen op %.0f m" % [r.pos, r.stopbord])
	# ---- het beeld van de DMI op het scherm
	var im := Image.create(64, 48, false, Image.FORMAT_RGB8); im.fill(Color.RED); var d := "data:image/jpeg;base64," + Marshalls.raw_to_base64(im.save_jpg_to_buffer())
	for i in 4: r.bericht(JSON.stringify({"hs3d": "beeld", "d": d})); OS.delay_msec(60)
	n.get_node("Trein").find_child("Cabine", true, false)._process(0.01) if n.get_node("Trein").find_child("Cabine", true, false).has_method("_process") else null
	var c = t.find_children("Cabine", "", true, false).filter(func(q): return q.has_method("tik"))[0]; c._process(0.01)
	ok(r.op_scherm() and c._dmi.material_override.albedo_texture == r.beeld_dmi and r.beeld_dmi.get_width() == 64, "het beeld van de echte DMI staat op het scherm in de cabine")
	var bok: Camera3D = c.bok; bok.make_current(); var midden: Vector2 = bok.unproject_position(c._dmi.global_position); ok(c.tik(midden), "tikken op het scherm gaat naar de DMI: " + r.verstuurd[-1])
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
