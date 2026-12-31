extends SceneTree
## Test van stoppen op seinen (geen stopborden) en van doorrijden in Lordran en Anor Londo over de middensporen.
var fout := 0
func ok(a, t) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var ro = n.get_node("Route"); var w = r.rijweg; var g = ro.gewest; var st = ro.stroom; w.verkeer.set_process(false)
	var toets := func(k): var e = InputEventKey.new(); e.keycode = k; e.pressed = true; r._unhandled_input(e)
	var dmi := func(pos, v, on := 1): r.bericht(JSON.stringify({"hs3d": "st", "v": v, "pos": pos, "on": on, "cab": {"t": "", "v": 160, "c": "g"}, "pp": 1, "vs": 3, "lvl": "HTC"}))
	r.bericht('{"hs3d":"ready"}'); w.scherm.kies = "s39"; w.keus("s39"); ok(w.vraag("s39"), "rijweg naar Monville gevraagd"); w._process(3.0); w.verkeer.set_process(false)
	ok(r.haltes.map(func(h): return h["id"]) == ["s2", "s39"] and ro.R["stations"].size() == 4, "HST 151 stopt niet in Lordran en Anor Londo")
	var m: Dictionary = r._bericht()
	ok(m["pad"] == ["s2", "qmxpcuq0p", "qmxy0yscb", "s39"] and m["vrij"] == 1 and m["from"] == "s2" and m["to"] == "s39", "de DMI krijgt één rit met de stations waar je doorrijdt")
	ok(m["lim"].size() == 1 and m["lim"][0]["a"] > 100000.0, "80 alleen in Monville: onderweg 160")
	ok(ro.R["borden"].all(func(b): return b["soort"] != "stopbord") and not st.stukken.values().any(func(d): return d["n"].find_children("Stopbord*", "", true, false).size() > 0), "geen stopborden meer in de stations")
	var L: Dictionary = ro.R["stations"][1]; r.bericht('{"hs3d":"route","stops":[]}'); toets.call(KEY_ENTER); toets.call(KEY_ENTER); r._process(2.6); ok(r.fase == r.Fase.RIJDEN, "vertrokken")
	dmi.call(L["x"] - 1500.0, 160.0); st._ruim(); st.meteen(); ok(absf(r.spoor_y(L["x"])) < 0.01 and absf(r.spoor_y(L["x"] - 400.0)) < 0.01, "door Lordran over het middenspoor, zonder wissels om")
	var groen = func(id): return st.stukken.values().any(func(d): return d["seinen"].any(func(q): return q["id"] == id and q["nu"]))
	ok(groen.call(g.sein_id(L, 0, 1)), "het uitrijsein op het middenspoor staat groen"); ok(not groen.call(g.sein_id(L, 1, 1)) and not groen.call(g.sein_id(L, 2, 1)), "de perronsporen staan op rood")
	var W = st.wereld; ok(absf(W.hoogte(L["x"] - 50.0, 10.0 if not L["om"] else 10.0, 0.9) - 0.65) < 0.01 and absf(W.hoogte(L["x"] - 50.0, -14.0, 0.9) - 0.65) < 0.01 and W.hoogte(L["x"] - 50.0, 0.0, 0.9) < 0.0, "perrons aan de buitenkant, middensporen vrij")
	dmi.call(L["x"] + 600.0, 160.0); ok(not groen.call(g.sein_id(L, 0, 1)) and r.halte == 1, "achter je weer rood, en je rijdt gewoon door")
	# aankomst in Monville: te vroeg stil, dan goed, en daarna een rood sein voorbij
	var M: Dictionary = r.haltes[1]; ok(absf(r.stopsein() - M["x"] - 122.0) < 0.1, "stoppen voor het uitrijsein")
	dmi.call(M["x"] - 300.0, 0.0); ok(r.fase == r.Fase.RIJDEN and r.melding.text.contains("Nog niet langs het perron"), r.melding.text)
	dmi.call(M["x"] + 95.0, 0.0, 0); ok(w.plaats == "s39" and r.melding.text.contains("27 m voor het sein"), "aangekomen: " + r.melding.text)
	w._process(3.0); w.scherm.kies = "s7"; var bk = w.bekijk("s7"); w.vraag("s7"); w._process(3.0); w.verkeer.set_process(false)
	if w.wacht_kop: w.neem_plaats(8); w.verkeer.set_process(false)
	m = r._bericht(); ok(absf(absf(m.get("at", 0.0)) - 95.0) < 0.1 and m["from"] == "s39", "volgende rit begint precies waar je staat (%.0f m naast het midden)" % m.get("at", 0.0))
	r.bericht('{"hs3d":"route","stops":[]}'); toets.call(KEY_ENTER); toets.call(KEY_ENTER); r._process(2.6)
	dmi.call(r.haltes[r.halte]["x"] + 124.0, 60.0); ok(r.fase == r.Fase.VOORBIJ and r.hendel == -100 and r.melding.text.contains("ROOD SEIN"), r.melding.text)
	# stoppen in Lordran zelf
	var R = g.rit(["s2", "qmxpcuq0p"], 11); ok(R["stations"][1]["sp"] == 2 and absf(R["stations"][1]["y"]) > 4.0 and R["legs"][0]["lim"].size() == 2, "Lordran als bestemming: via de wissel naar het perron")
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
