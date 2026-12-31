extends SceneTree
## Test van vrij rijden in het gewest (scenes/gewest.tscn): baan, wereld, trein in de bocht, rijweg vragen, kopmaken, HSL en radiowissel.
## godot --headless --path . -s res://tests/gewest_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func toets(r, k: Key) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.pressed = true; r._unhandled_input(e)
func _initialize():
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n)
	await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var ro = n.get_node("Route"); var g = ro.gewest; var w = r.rijweg; var l = n.get_node("Lopen")
	var laatste_start := func(): return JSON.parse_string(r.verstuurd.filter(func(q): return q.contains("\"start\""))[-1])
	var st := func(p: float, v: float, op := 1): r.bericht(JSON.stringify({"hs3d": "st", "v": v, "pos": p, "on": op, "cab": {"t": ""}, "eb": false, "ack": false, "pp": 1, "vs": 3, "lvl": "HTC"}))
	var antwoord := func(): w._process(3.0)
	var id := func(nm: String): return g.st.keys().filter(func(k): return g.st[k]["naam"] == nm)[0]
	# ---- elke route in het gewest: rit sluit aan
	var aantal := 0; var mis := []; var baan = load("res://scripts/baan.gd")
	for k in g.D["routes"]:
		var q = k.split(">"); var dl = g.delen(q[0], q[1]); aantal += 1; var sp := 1
		var heel := []
		for i in dl.size():
			var R = g.rit(dl[i], sp); heel.append_array(dl[i] if i == 0 else dl[i].slice(1)); sp = R["stations"][-1]["sp"]
			for s in range(1, R["spoor"].size()):
				var a = R["spoor"][s - 1]; var b = R["spoor"][s]
				if b[0] - a[0] < 30.0 and absf(b[1] - a[1]) > 1.2 or b[0] < a[0]: mis.append([k, a, b])
			for h in R["stations"]:
				for x in range(int(h["x"]) - 199, int(h["x"]), 40):   # over de hele trein een perron en een spoor op zijn plek
					var y = Array(R["spoor"]).filter(func(p): return p[0] >= x)
					if y.size() and absf(y[0][1] - h["y"]) > 0.01: mis.append([k, "niet recht langs het perron", h["naam"]])
			var pp = -1e9
			for p in R["portalen"]:
				if p["x"] - pp > 75.0 and pp > -1e8 or p["x"] - pp < 1.0: mis.append([k, "portalen", pp, p["x"]])
				pp = p["x"]
			for bo in R["bogen"]:
				if R["stations"].any(func(h): return bo["b"] > h["x"] - 1240.0 and bo["a"] < h["x"] + 1040.0): mis.append([k, "bocht bij station"])
			if i > 0 and int(g.st[dl[i][0]]["kant"][dl[i][1]]) != int(g.st[dl[i][0]]["kant"][dl[i - 1][-2]]): mis.append([k, "onnodig kopmaken"])
		if heel != g.D["routes"][k]: mis.append([k, "andere route"])
	ok(aantal == 210 and mis.is_empty(), "alle %d routes tussen de 15 stations zijn te rijden %s" % [aantal, mis.slice(0, 3)])
	# ---- baan: lengte en trein in de bocht
	var Rl = g.rit(g.D["routes"][id.call("Rutledge Centraal") + ">" + id.call("Lincolndam")], 8)
	var b0 = baan.new(Rl["bogen"], Rl["lengte"]); var som := 0.0; var v0 = b0.plek(0.0); var knik := 0.0
	for i in range(1, int(Rl["lengte"]) + 1, 2):
		var q = b0.plek(float(i)); som += sqrt(pow(q[0] - v0[0], 2) + pow(q[1] - v0[1], 2)); knik = maxf(knik, absf(q[2] - v0[2]) / (2.0 if i > 1 else 1.0)); v0 = q
	ok(absf(som - Rl["lengte"]) < 3.0 and knik < 1.0 / 1850.0, "baan naar Lincolndam: %.1f km, kleinste straal %.0f m" % [som / 1000.0, 1.0 / knik])
	# ---- begin: nog geen rijweg
	ok(w.plaats == "s2" and w.sp == 8 and not w.vrij() and t.position.length() < 0.2, "begin in Rutledge Centraal op spoor 8, zonder rijweg")
	r.bericht('{"hs3d":"ready"}'); ok(not r.verstuurd.any(func(q): return q.contains("\"start\"")) and r.melding.text.contains("T = GSM-R"), "de DMI wacht: " + r.melding.text)
	toets(r, KEY_ENTER); ok(r.fase == r.Fase.INSTAPPEN and r.melding.text.contains("rood"), "zonder rijweg niet vertrekken: " + r.melding.text)
	var seinen := func(): var u := []; for d in ro.stroom.stukken.values(): u.append_array(d["seinen"]); return u
	ok(seinen.call().size() >= 1, "er staat een vertreksein")
	# ---- GSM-R: toetsen en scherm
	toets(r, KEY_T); ok(w.open(), "T opent de GSM-R")
	w.scherm.cijfer(0); ok(w.scherm.kies == g.buren("s2")[0], "cijfer 1 kiest " + w.naam(w.scherm.kies))
	w.scherm.kies = id.call("Turnhout"); var bk = w.bekijk(w.scherm.kies)
	ok(bk["pad"].map(func(q): return w.naam(q)) == ["Rutledge Centraal", "Rutledge Airport", "Adlersbrunn Centraal", "Turnhout"] and absf(bk["km"] - 93.4) < 1.0, "Turnhout: %s, %.0f km" % [bk["pad"].map(func(q): return w.naam(q)), bk["km"]])
	toets(r, KEY_ENTER); ok(w.log[-1][0] == "ik" and not w.vrij(), "gevraagd: " + w.log[-1][1]); antwoord.call()
	ok(w.vrij() and w.log[-1][0] == "vl" and ro.stroom.groen.get(0, false), "antwoord: %s Sein groen." % w.log[-1][1])
	var m = laatste_start.call(); ok(m["from"] == "s2" and m["to"] == "qmx50o550" and m["lim"].size() == 1, "de DMI krijgt het eerste stuk (%s)" % m["line"])
	ro.stroom._ruim(); ro.stroom.meteen(); r.bericht('{"hs3d":"route","stops":[]}'); toets(r, KEY_ENTER); toets(r, KEY_ENTER); r._process(2.6); ok(r.fase == r.Fase.RIJDEN and not w.open(), "gesprek sluiten en vertrekken")
	st.call(3700.0, 160.0); ro.stroom._ruim(); ro.stroom.meteen(); var f := 0.0
	for i in 9:
		var x_: float = 3700.0 - t.SCHARNIER[i]; f = maxf(f, t.beeld(t.SCHARNIER[i], 0.0, 0.0).origin.distance_to(ro.punt(x_, r.spoor_y(x_), 0.16).origin))
	ok(f < 0.02 and not ro.stroom.groen[0], "elk draaistel zit op het spoor (%.1f mm), sein achter je weer rood" % (f * 1000.0))
	# ---- Airport: vanzelf door, de HSL op, radiowissel
	st.call(14675.49 - 4.0, 0.0, 0)
	ok(w.plaats == "qmx50o550" and r.halte == 2 and w.vrij() and w.log[-1][1].contains("Adlersbrunn Centraal"), "Rutledge Airport: " + w.log[-1][1])
	m = laatste_start.call(); ok(m["from"] == "qmx50o550" and m["to"] == "s7" and m["lim"][0]["v"] == 80, "de DMI krijgt de HSL als volgend stuk, wissels van het station 80")
	ro.stroom._ruim(); ro.stroom.meteen(); r.bericht('{"hs3d":"route","stops":[]}'); toets(r, KEY_ENTER); r._process(2.6)
	st.call(2900.0, 130.0); ok(w.radio_moet == "Rutledge", "bij het station nog Rutledge"); st.call(3100.0, 130.0); ok(absf(r.pos - 17775.49) < 0.1 and w.radio == "Rutledge" and w.radio_moet == "HSL" and r.melding.text.contains("RADIOWISSEL"), "HSL op: " + r.melding.text)
	toets(r, KEY_T); toets(r, KEY_ENTER); antwoord.call(); ok(w.radio == "HSL" and w.log[-1][1].contains("Welkom op de HSL"), w.log[-1][1]); toets(r, KEY_T)
	st.call(20000.0, 450.0); ro.stroom._ruim(); ro.stroom.meteen(); var soort := {}
	for d in ro.stroom.stukken.values():
		for k in d["n"].get_children(): soort[String(k.name).rstrip("0123456789")] = true
	ok(soort.has("HSL-masten") and soort.has("Ballastbed HSL"), "HSL-masten en HSL-spoor gebouwd")
	var W = ro.stroom.wereld; var hoog := 0.0; for x in range(34000, 38000, 50): hoog = maxf(hoog, absf(W.hoogte(float(x), 14.0) + 0.36))
	ok(hoog > 1.0, "ingravingen en dijken langs de HSL (tot %.1f m)" % hoog)
	st.call(39700.0, 140.0); ok(w.radio_moet == "Rutledge" and not w.vrij(), "HSL af: weer een radiowissel, 1 km voor de grens"); w.wissel_radio(); antwoord.call()
	st.call(44610.0 - 3.0, 0.0, 0); ok(w.plaats == "s7" and w.vrij(), "Adlersbrunn Centraal"); ro.stroom._ruim(); ro.stroom.meteen(); r.bericht('{"hs3d":"route","stops":[]}'); toets(r, KEY_ENTER); r._process(2.6)
	st.call(r.stopbord - r.vanaf, 0.0, 0); ok(w.plaats == "s25" and not w.actief and r.fase == r.Fase.AANGEKOMEN, "bestemming bereikt: " + w.log[-1][1])
	w.radio = "HSL"; ok(not w.vraag("s2"), "op het verkeerde GSM-R-kanaal geen nieuwe rijweg"); w.wissel_radio(); antwoord.call()
	# ---- terug naar Rutledge Centraal: kopmaken
	ro.stroom._ruim(); ro.stroom.meteen(); t.stap(0.1)
	var deur0 = t.deuren.filter(func(d): return d["vrij"]).size()
	var plek0 = []; for i in [1, 8]: plek0.append(ro.stroom.stations["s25"]["n"].global_transform.affine_inverse() * t.find_child("Rijtuig_%d" % i, true, false).global_transform)
	bk = w.bekijk("s2"); ok(bk["kop"], "terug kan alleen met kopmaken"); w.vraag("s2"); antwoord.call()
	ok(w.actief and w.wacht_kop and not w.vrij() and w.log[-1][1].contains("kopmaken"), w.log[-1][1])
	ok(l.uitstappen() and l.stoel_nr() == 1, "opstaan"); ok(l.gebruik() == "instappen" and w.wacht_kop, "weer in dezelfde cabine: nog steeds geen vertrek"); l.uitstappen()
	l.plek = t.wereldplek(202.0 - 6.6, 0.0, 0.0); l.plek.z = 1.51; ok(l.stoel_nr() == 8 and l.gebruik() == "instappen", "plaatsnemen in de achterste cabine")
	ok(w.vrij() and t.bezet == 8 and t.voor == 8 and r.halte == 1 and r.haltes[0]["id"] == "s25", "rijtuig 8 rijdt nu voorop: " + w.log[-1][1])
	var s0 = ro.stroom.stations["s25"]["n"].global_transform.affine_inverse(); var af := 0.0
	for i in 2: af = maxf(af, (s0 * t.find_child("Rijtuig_%d" % [1, 8][i], true, false).global_transform).origin.distance_to(plek0[i].origin))
	ok(af < 0.05, "de trein staat nog op precies dezelfde plek op het station (%.0f mm)" % (af * 1000.0))
	var bok = n.get_node("Trein").find_child("Bok", true, false); var kijk = -bok.global_basis.z
	ok(kijk.dot(ro.punt(0.0, 0.0, 0.0).basis.x) > 0.9 and bok.global_position.distance_to(ro.punt(-5.72, r.spoor_y(-5.72), 3.09).origin) < 0.6, "de machinist kijkt in de rijrichting, vooraan")
	t.stap(0.1); ok(t.deuren.filter(func(d): return d["vrij"]).size() == deur0 and deur0 == 14, "deuren vrij aan de perronkant (%d)" % deur0)
	ro.stroom._ruim(); ro.stroom.meteen(); r.bericht('{"hs3d":"route","stops":[]}'); toets(r, KEY_ENTER); r._process(2.6); st.call(5000.0, 160.0); f = 0.0
	for i in 9:
		var x_: float = r.pos - (202.0 - t.SCHARNIER[i]); f = maxf(f, t.beeld(t.SCHARNIER[i], 0.0, 0.0).origin.distance_to(ro.punt(x_, r.spoor_y(x_), 0.16).origin))
	ok(f < 0.02, "ook achterstevoren zit elk draaistel op het spoor"); ok(t.lokaal(t.wereldplek(60.0, 0.4, 1.25)).distance_to(Vector3(60.0, 0.4, 1.25)) < 0.001, "en kun je er gewoon in lopen")
	# door naar Rutledge Centraal
	for i in 3:
		w.wissel_radio(); antwoord.call()
		st.call(r.stopbord - r.vanaf, 0.0, 0)
		if i < 2: ro.stroom._ruim(); ro.stroom.meteen(); r.bericht('{"hs3d":"route","stops":[]}'); toets(r, KEY_ENTER); r._process(2.6); st.call(900.0, 100.0)
	w.wissel_radio(); antwoord.call(); ro.stroom._ruim(); ro.stroom.meteen()
	ok(w.plaats == "s2" and not w.actief and w.kop1 == -1 * -1 * w.kop1, "terug in Rutledge Centraal op spoor %d" % w.sp)
	W = ro.stroom.wereld; ok(W.poortjes.size() == 1 and W.stations.any(func(s): return s.om), "het kopstation staat gedraaid, met de hal voor de trein")
	var hal = W.stations.filter(func(s): return s.om)[0]; var px: float = r.pos + 20.0
	ok(absf(W.hoogte(px, r.haltes[-1]["y"] + 4.0, 0.7) - 0.65) < 0.01 or absf(W.hoogte(px, r.haltes[-1]["y"] - 4.0, 0.7) - 0.65) < 0.01, "perron loopt door tot voor de neus")
	ok(hal.lok(r.haltes[-1]["x"], 0.0).x == -202.0, "neus bij de stootjukken")
	bk = w.bekijk("s41"); ok(bk["kop"], "weer weg uit het kopstation: kopmaken")
	# ---- bouwen op de achtergrond
	var i0 := 0
	while (not ro.stroom.klaar() or ro.stroom._volgende()) and i0 < 4000: i0 += 1; await process_frame
	ok(ro.stroom.klaar(), "bouwen op de achtergrond werkt")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout)); quit(fout)
