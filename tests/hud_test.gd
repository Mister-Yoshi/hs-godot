extends SceneTree
## Test van de HUD (dienstkaart) en het personage: haltes met rijtijden uit HS Net, uniformen, handen, jezelf van buiten zien, trein nemen te voet.
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func _initialize():
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame; await process_frame
	var r = n.get_node("Rijden"); var l = n.get_node("Lopen"); var w = r.rijweg; var ik = l.ik; var hud = l.hud; w.verkeer.set_process(false)
	ok(hud.haltes() == [["Rutledge Centraal", "", 1, 8]], "zonder rijweg: alleen waar je bent")
	r.bericht('{"hs3d":"ready"}'); w.scherm.kies = "s25"; w.vraag("s25"); w._process(3.0); var h: Array = hud.haltes()
	ok(h.map(func(q): return q[0]) == ["Rutledge Centraal", "Rutledge Airport", "Adlersbrunn Centraal", "Turnhout"] and h[0][1].begins_with("07:4") and h[1][3] == 10, "dienstkaart: %s" % [h])
	var min_: float = w.g.lijn("s2", "qmx50o550")["min"]; var tm := func(s: String): return int(s.left(2)) * 60 + int(s.substr(3, 2))
	ok(tm.call(h[1][1]) - tm.call(h[0][1]) == roundi(min_), "rijtijd uit HS Net: %d minuten" % roundi(min_))
	w.verkeer.klok += 3600.0; ok(hud.haltes()[1][1].contains("+"), "te laat: " + hud.haltes()[1][1]); w.verkeer.klok -= 3600.0
	r.bericht('{"hs3d":"route","stops":[]}')
	# ---- op de bok: hand op de hendel, en naar een knop
	ik._process(0.5); ik._process(0.5); var hendel = r.trein.find_child("Rijtuig_1_Cabine_Hendel_Greep", true, false); var g: Vector3 = hendel.global_transform * hendel.get_aabb().get_center()
	var a = ik._arm[1]["greep"]; ok(a.visible and (a.global_transform * Vector3(0, -0.03, -0.09)).distance_to(g) < 0.09, "rechterhand op de tractiehendel (%.0f mm)" % (1000.0 * (a.global_transform * Vector3(0, -0.03, -0.09)).distance_to(g)))
	var e := InputEventKey.new(); e.keycode = KEY_T; e.pressed = true; r._unhandled_input(e); ik._process(0.2); ok(ik._arm[1]["wijs"].visible, "T: je hand gaat naar de GSM-R"); r._unhandled_input(e); ik._process(1.0); ik._process(0.1); ok(ik._arm[1]["greep"].visible, "en weer terug naar de hendel")
	# ---- te voet
	ok(l.uitstappen(), "opstaan"); ik._process(0.1); ok(ik._mat.get_shader_parameter("eigen") and ik._pak_nu == 1, "machinist, gezien door je eigen ogen")
	e = InputEventKey.new(); e.keycode = KEY_C; e.pressed = true; var c0: Vector3 = l._cam.global_position; l._input(e); l._zet_camera(); ik._process(0.1); ok(l.van_buiten and l._cam.global_position.distance_to(c0) > 0.4 and not ik._mat.get_shader_parameter("eigen"), "C: je ziet jezelf van achteren"); l._input(e); ok(l.kijken.vrij, "nog eens C: vrije camera"); l.kijken.vlieg(false); l.van_buiten = false
	e.keycode = KEY_N; l._input(e); ik._process(0.1); ok(ik._pak_nu == 2, "N: conducteur, met pet")
	# ---- in het Technicentre
	l.instappen(); l.te_voet = false; r.te_voet = false; w.actief = false; w.delen = []; w.spoor_keus = 3; w.vraag("tc"); w._process(3.0); r.bericht('{"hs3d":"route","stops":[]}'); r.fase = r.Fase.RIJDEN
	r.bericht(JSON.stringify({"hs3d": "st", "v": 0, "pos": 1746.0, "on": 0, "cab": {"t": "", "v": 40, "c": "y"}, "pp": 1, "vs": 3, "lvl": "HTC"})); n.get_node("Route").stroom.meteen(); w.parkeer._process(0.1); ok(w.plaats == "tc" and r.cab_v == 40, "in het Technicentre: " + str(hud.haltes()))
	l.te_voet = true; r.te_voet = true; l.plek = Vector3(1650.0, -42.0, 0.1); ik._process(0.1); ok(ik._pak_nu == 3, "daar draag je een hesje en een helm"); l._melding_t = 0.0; l._process(0.01); ok(l._tip.text.contains("Nimbus 03"), "hint: " + l._tip.text)
	ok(l.gebruik() == "stel" and w.stel == 3, "E: " + l._melding); l._process(0.01); ok(not l._tip.text.contains("nemen"), "dat is nu je eigen trein")
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
