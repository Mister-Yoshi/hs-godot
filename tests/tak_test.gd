extends SceneTree
## Test van de aftakkingen: er staat niets op een spoor, en het land zakt nergens onder of over een ander spoor.
const Gewest := preload("res://scripts/gewest.gd")
const Kaart := preload("res://scripts/wereldkaart.gd")
const Stroom := preload("res://scripts/stroom.gd")
var fout := 0
func ok(a, t) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

## Rijden over een aftakking, een rit zonder lijn, en een nieuwe rijweg terwijl de wereld blijft staan.
func rijden(g) -> void:
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var ro = n.get_node("Route"); var w = r.rijweg; var st = ro.stroom
	var oud = st.stukken.duplicate(); w.verkeer.set_process(false)
	r.bericht('{"hs3d":"ready"}'); w.scherm.kies = "s41"; ok(w.keus("s41") == int(g.lijn("s2", "s41")["naar"]) and w.sporen("s41").size() == 6, "naar Daberin stelt de GSM-R spoor %d voor, en je mag kiezen uit 6" % w.keus("s41"))
	w.wissel_keus("s41", 1); var sp: int = w.spoor_keus; ok(w.vraag("s41"), "rijweg gevraagd"); w._process(3.0); w.verkeer.set_process(false)
	ok(int(r.haltes[-1]["sp"]) == sp and w.log[-1][1].contains("spoor %d" % sp), "de rijweg ligt naar het spoor dat je koos (%d)" % sp)
	ok(oud.keys().all(func(k): return st.stukken.has(k) and is_same(st.stukken[k]["n"], oud[k]["n"])), "de wereld blijft staan bij een nieuwe rijweg (%d stukken)" % oud.size())
	var p0: Transform3D = t.global_transform; ok(r.haltes[0]["id"] == "s2" and p0.origin.length() < 5.0, "de trein ook")
	var f := 0.0; var h := 0.0
	for x in [900.0, 1080.0, 1200.0, 1350.0, 1470.0, 1500.0, 1700.0, 2600.0]:
		r.pos = x; r.zet_trein(x); st._ruim(); st.meteen()
		for i in 9: f = maxf(f, t.beeld(t.SCHARNIER[i], 0.0, 0.0).origin.distance_to(ro.punt(x - t.SCHARNIER[i], r.spoor_y(x - t.SCHARNIER[i]), 0.16).origin))
		h = maxf(h, absf(st.wereld.hoogte(x, 6.0, 0.3) + 0.25))
	ok(f < 0.02, "over de aftakking zit elk draaistel op het spoor (%.1f mm)" % (f * 1000.0)); ok(h < 0.2, "naast de aftakking kun je lopen (%.2f m)" % h)
	r.pos = 1700.0; r.zet_trein(1700.0); st._ruim(); st.meteen(); var ernaast = st.stukken.values().filter(func(d): return d["w"].van == INF).size(); ok(ernaast >= 4, "de andere lijnen liggen er ook: %d stukken naast jouw spoor" % ernaast)
	ok(w.verkeer.treinen.size() > 0 and w.verkeer.plan.any(func(q): return q["stukken"].any(func(s): return s.has("baan") and s["baan"].values().any(func(b): return b[0] != null))), "andere treinen rijden over hun eigen lijn")
	# zonder lijn: Herentals – Pullos
	w.plaats = "s24"; w.sp = 1; w.actief = false; w.delen = []; ro.nieuwe_rit(g.rit(["s24", "s4"], 1), 0.0); r.zet_rit(ro.R); r.halte = 1; var m: Dictionary = r._bericht()
	ok(m.get("vrij", 0) == 1 and m["line"] == null and m["from"] == "s24" and m["to"] == "s4" and absf(ro.R["lengte"] - 61944.0) < 1.0, "Herentals – Pullos: een vrije rit van %.1f km" % (ro.R["lengte"] / 1000.0))
	n.free()


func _initialize() -> void:
	var g = Gewest.lees(JSON.parse_string(FileAccess.get_file_as_string("res://data/gewest-rutledge.json")))
	var kaart = Kaart.new(g)
	for q in [["s2", "s41"], ["s2", "qmxpcuq0p"], ["s41", "s7"], ["s7", "s41"], ["s39", "s7"]]:
		var st = Stroom.new(); var R = g.rit(q, 1); st.begin(R, 1500.0, 0.0, kaart); root.add_child(st); st.meteen()
		var lijnen := []                 # de middens van alle sporen, om de 5 m
		var o = Vector2(st.O[0], st.O[1])
		for s in kaart.stroken.values():
			if o.distance_to(s["baan"].plek(0.0)[0] * Vector2.RIGHT + s["baan"].plek(0.0)[1] * Vector2.DOWN) > 6000.0 and o.distance_to(Vector2(s["baan"].plek(s["L"])[0], s["baan"].plek(s["L"])[1])) > 6000.0: continue
			for i in range(int(s["van"]), int(s["tot"]), 5):
				var p = s["baan"].plek(float(i), -2.25); var w = Vector2(p[0], p[1])
				if w.distance_to(o) < 4500.0: lijnen.append(w)
		for t in kaart.takken(q[0], q[1]):
			for w in t["pts"][0]:
				var n = kaart._neus(q[0], int(g.st[q[0]]["kant"][q[1]])); var y = w[1] - 2.25; lijnen.append(Vector2(n[0] + cos(n[2]) * w[0] - sin(n[2]) * y, n[1] + sin(n[2]) * w[0] + cos(n[2]) * y))
		var raster := {}
		for w in lijnen:
			var k = Vector2i(floori(w.x / 20.0), floori(w.y / 20.0))
			if not raster.has(k): raster[k] = []
			raster[k].append(w)
		var mis := []; var n := 0
		for d in st.stukken.values() + st.stations.values():
			for v in d["w"]._blok:               # bomen (−5 … 60) en huizen; zonder scherm weet Godot niet waar de modellen zelf staan
				if not (v[4] == -5.0 and v[5] == 60.0 or not d.has("strook") and v[5] - v[4] > 9.0 and absf(v[2]) > 60.0 and absf(v[3]) > 60.0): continue
				for i in 1:
					var x: float = (v[0] + v[1]) * 0.5; var y: float = (v[2] + v[3]) * 0.5; n += 1
					var p = kaart.stroken[d["strook"]]["baan"].plek(d["i"] * 500.0 + x, y) if d.has("strook") else [d["plek"][0] + cos(d["plek"][2]) * x - sin(d["plek"][2]) * y, d["plek"][1] + sin(d["plek"][2]) * x + cos(d["plek"][2]) * y]
					var w = Vector2(p[0], p[1])
					var c = Vector2i(floori(w.x / 20.0), floori(w.y / 20.0))
					for a in [-1, 0, 1]:
						for b in [-1, 0, 1]:
							for l in raster.get(c + Vector2i(a, b), []):
								if l.distance_to(w) < 9.0: mis.append([d.get("strook", "station"), d.get("i", 0), snappedf(x, 1.0), snappedf(y, 0.1), snappedf(l.distance_to(w), 0.1)]); break
		ok(mis.is_empty() and n > 500, "%s: %d bomen en huizen, geen op het spoor %s" % [g.st[q[0]]["naam"], n, "%d: %s" % [mis.size(), str(mis.slice(0, 5))]])
		st.free()
	await rijden(g)
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
