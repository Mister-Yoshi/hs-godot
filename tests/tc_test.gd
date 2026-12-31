extends SceneTree
## Test van het Technicentre: rangeren van elk spoor naar elk perron en terug, trein wisselen, wereld en verkeer.
## godot --headless --path . -s res://tests/tc_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func y_van(pts, x):
	return load("res://scripts/bovenleiding.gd").spoor_y(PackedVector2Array(pts.map(func(p): return Vector2(p[0], p[1]))), x)
func ligt(sporen, draad: bool, x: float, y: float) -> bool:
	for s in sporen:
		if draad and s.get("kaal", false) or not draad and s["soort"] == "draad": continue
		if x < s["pts"][0][0] - 0.1 or x > s["pts"][-1][0] + 0.1: continue
		var z = y_van(s["pts"], x)
		if z != null and absf(z - y) < 0.12: return true
	return false
func _initialize():
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var ro = n.get_node("Route"); var w = r.rijweg; var g = ro.gewest; var l = n.get_node("Lopen")
	var st := func(p: float, v: float, op := 1): r.bericht(JSON.stringify({"hs3d": "st", "v": v, "pos": p, "on": op, "cab": {"t": ""}, "eb": false, "ack": false, "pp": 1, "vs": 3, "lvl": "HTC"}))
	var start := func(): return JSON.parse_string(r.verstuurd.filter(func(q): return q.contains("\"start\""))[-1])
	# ---- elk spoor naar elk perron en terug: vloeiend, met rails eronder en een draad erboven
	var mis := []; var aantal := 0
	for a in range(1, 8):
		for b in range(1, 17):
			for erin in [true, false]:
				if b > 3 and a > 2 and (a + b) % 3: continue
				var R = g.rangeer(erin, b if erin else a, a if erin else b); aantal += 1
				for i in range(1, R["spoor"].size()):
					var p = R["spoor"][i - 1]; var q = R["spoor"][i]
					if q[0] <= p[0] or absf(q[1] - p[1]) > (q[0] - p[0]) * 0.17: mis.append(["knik", erin, a, b, p, q])
				var X0: float = R["haltes"][0]["x"]; var x := X0 - 200.0
				if absf(R["haltes"][1]["x"] - X0 - g.TC_LANG) > 0.01 or absf(y_van(R["spoor"], X0) - R["haltes"][0]["y"]) > 0.01 or absf(y_van(R["spoor"], X0 + g.TC_LANG) - R["haltes"][1]["y"]) > 0.01: mis.append(["halte", erin, a, b])
				while x < X0 + g.TC_LANG:
					var y = y_van(R["spoor"], x)
					for draad in [true, false]:
						if not ligt(R["sporen"], draad, x, y): mis.append(["draad" if draad else "rails", erin, a, b, x, y])
					x += 37.0
	ok(mis.is_empty(), "%d rangeerritten tussen het Technicentre en de perrons kloppen %s" % [aantal, mis.slice(0, 3)])
	# ---- vanaf het perron naar het Technicentre
	r.bericht('{"hs3d":"ready"}'); w.toon(true); w.scherm.kies = "tc"; ok(w.sporen("tc") == [1, 3] and w.keus("tc") == 3, "vrij in het Technicentre: spoor 1 en 3")
	w.wissel_keus("tc", 1); ok(w.keus("tc") == 1, "andere keuze: spoor 1"); w.wissel_keus("tc", 1)
	ok(w.vraag("tc"), "rijweg gevraagd: " + w.log[-1][1]); w._process(3.0); ok(w.vrij() and w.log[-1][1].contains("Rangeren"), w.log[-1][1])
	var m = start.call(); ok(m.has("rang") and absf(m["rang"]["len"] - 1850.0) < 0.1 and m["rang"]["naar"] == "Technicentre Rutledge", "de DMI krijgt een rangeerrit: %s" % m["rang"])
	r.bericht('{"hs3d":"route","stops":[]}'); r.fase = r.Fase.RIJDEN; ro.stroom.meteen(); ok(ro.stroom.stations.has("tc"), "het Technicentre staat er")
	var v = w.verkeer; v.set_process(false); var bots := {}; var rondes := 0
	for i in 1750:
		st.call(float(i), 40.0 if i > 5 and i < 1740 else 5.0); v.stap(0.1)
		for q in v.treinen:
			if q["wacht"]: continue
			for d in range(0, 200, 20):
				var x: float = r.pos - d
				if absf(q["x"] - x) < q["rit"]["lang"] * 0.5 and absf(v._y(q["s"], x) - r.spoor_y(x)) < 2.4: bots[q["n"].name] = [r.pos, q["x"], q["s"]["soort"]]
		if i % 500 == 0: w.parkeer._process(0.1)
	ok(bots.is_empty(), "onderweg geen andere trein geraakt %s" % bots); w.parkeer._process(0.1)
	var af := 0.0
	for i in 9: af = maxf(af, 0.0)
	# ---- geen stopbord in het Technicentre: stoppen op zicht, tussen de wissels en het rode sein
	st.call(1590.0, 0.0); OS.delay_msec(3100); st.call(1590.0, 0.0); ok(w.plaats != "tc" and r.melding.text.contains("over de wissels"), "te vroeg gestopt: " + r.melding.text)
	st.call(1851.5, 20.0); ok(r.hendel == -100 and r.melding.text.contains("Rood sein"), "voorbij het rode sein: " + r.melding.text); r.hendel = 0
	st.call(1702.0, 0.0); ok(w.plaats != "tc", "even stilstaan mag"); OS.delay_msec(3100); st.call(1702.0, 0.0)
	ok(w.plaats == "tc" and w.sp == 3 and not w.actief, "aangekomen: " + w.log[-1][1]); ok(not r.melding.text.contains("stopbord"), "geen woord over een stopbord: " + r.melding.text); ok(w.parkeer.staan.size() == 5, "er staan %d andere treinen" % w.parkeer.staan.size())
	ok(absf(r.spoor_y(r.pos) + 31.0) < 0.01 and absf(r.spoor_y(r.pos - 202.0) + 31.0) < 0.01, "de trein staat recht op spoor 3")
	# ---- op de vloer lopen en de Nimbus van spoor 4 nemen
	var W = ro.stroom.wereld; ok(absf(W.hoogte(1650.0, -49.5, 0.3) - 0.10) < 0.01 and W.vast(1650.0, YR_(), 0.1), "werkvloer en muren in de werkplaats"); ok(W.vast(1650.0, -39.0, 0.1), "een geparkeerde trein houdt je tegen")
	ok(w.parkeer.trein_bij(1650.0, -42.0) == 4 and w.parkeer.trein_bij(1650.0, -49.5) == 5, "bij spoor 4 staat een Nimbus, bij spoor 5 de ICNG")
	var oud = w.stel; ok(w.neem_stel(4) and w.stel == 3 and w.vloot[3] == ["nimbus", oud] and not w.vloot.has(4) and w.sp == 4, "gewisseld: je rijdt nu Nimbus %02d, de oude staat op spoor 3" % w.stel); ok(absf(t.global_position.distance_to(ro.punt(r.pos, -39.0, 0.16).origin)) < 0.01, "jouw trein staat op spoor 4"); st.call(1702.0, 0.0, 0); ok(absf(r.pos - 1746.0) < 0.01 and r.melding.text.contains("Nimbus 03 op spoor 4") and not r.melding.text.contains("stopbord"), "de andere trein staat netjes op zijn plek: " + r.melding.text)
	var gl = n.get_node("Geluid"); l.te_voet = true; l.plek = Vector3(1650.0, -42.0, 0.1); ok(gl._plek()["tc"] == 1.0, "in de werkplaats hoor je de werkplaats"); l.plek = Vector3(-330.0, -2.0, 0.65); var pk = gl._plek(); l.plek = Vector3(-355.0, -2.0, 0.65); var ph = gl._plek(); l.te_voet = false
	ok(pk["tc"] == 0.0 and pk["station"] == 1.0 and ph["hal"] > 0.9 and gl._wissels.size() >= 2, "op het station en in de hal %s %s, wissels op jouw spoor: %d" % [pk, ph, gl._wissels.size()])
	# ---- naar perron 13
	w.scherm.kies = "s2"; w._keus_voor = "s2"; w.spoor_keus = 13; ok(w.sporen("s2").size() == 16 and w.vraag("s2"), "alle 16 perrons te kiezen: " + w.log[-1][1]); w._process(3.0); ok(w.wacht_kop, "eerst kopmaken: " + w.log[-1][1])
	w.neem_plaats(8); ok(w.vrij() and t.voor == 8, "andere cabine: " + w.log[-1][1]); m = start.call(); ok(m["rang"]["van"] == "Technicentre Rutledge", "de DMI krijgt de rit terug, tot het stopbord aan het perron"); ok(absf(m["rang"]["len"] - (r.stopbord - r.pos)) < 0.01, "even lang als het echte stuk (%.0f m)" % m["rang"]["len"]);  var p0: float = r.pos
	ok(ro.stroom.groen.get([100, 4, false], ro.stroom.groen.get([100, 4, true], false)), "uitrijsein van spoor 4 uit de stopstand"); r.bericht('{"hs3d":"route","stops":[]}'); ok(absf(r.pos - p0) < 0.01, "de trein blijft op zijn plek"); r.fase = r.Fase.RIJDEN
	ro.stroom.meteen(); v = w.verkeer; v.set_process(false); bots = {}
	for i in 1750:
		st.call(float(i), 40.0); v.stap(0.1)
		for q in v.treinen:
			if q["wacht"]: continue
			for d in range(0, 200, 20):
				var x: float = r.pos - d
				if absf(q["x"] - x) < q["rit"]["lang"] * 0.5 and absf(v._y(q["s"], x) - r.spoor_y(x)) < 2.4: bots[q["n"].name] = [r.pos, q["x"], q["s"]["soort"]]
	st.call(1746.0, 0.0, 0); ok(w.plaats == "s2" and w.sp == 13 and bots.is_empty(), "op spoor 13 in Rutledge Centraal %s" % bots); t.stap(0.1); ok(t.deuren.any(func(d): return d["vrij"]), "deuren vrij aan het perron")
	w.scherm.kies = "qmx50o550"; ok(w.vraag("qmx50o550"), "en daarna gewoon een rijweg naar " + w.naam("qmx50o550")); w._process(3.0); ok(w.wacht_kop, "kopmaken in het kopstation"); w.neem_plaats(1); ok(w.vrij() and start.call().has("line"), "klaar voor vertrek van spoor 13")
	# ---- vanaf andere stations kun je er niet heen
	ok(g.delen("s25", "tc").is_empty(), "vanuit Turnhout eerst naar Rutledge Centraal")
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
func YR_() -> float: return -65.4
