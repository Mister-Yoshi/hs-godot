extends SceneTree
## Test van de lange rit (scenes/gewest.tscn): ligging van de baan, de wereld die meebouwt, de trein in de bocht en de tussenstops.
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
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var ro = n.get_node("Route"); var s = ro.stroom; var b = s.baan; var R = ro.R
	# de baan: lengte, vloeiend, stations recht
	var som := 0.0; var knik := 0.0; var v0 = b.plek(0.0)
	for i in range(1, 129735, 1):
		var q = b.plek(float(i)); som += sqrt(pow(q[0] - v0[0], 2) + pow(q[1] - v0[1], 2)); knik = maxf(knik, absf(q[2] - v0[2])); v0 = q
	ok(absf(som - 129734.0) < 1.0, "de baan is precies zo lang als in HS Net (%.2f van 129734 m)" % som)
	ok(knik < 1.0 / 1850.0, "geen knik in het spoor (kleinste straal %.0f m)" % (1.0 / knik))
	ok(R["stations"].all(func(q): return b.recht(q["x"] - 1290.0, q["x"] + 1290.0)), "stations liggen op recht spoor")
	ok(R["stations"].map(func(q): return q["naam"]) == ["Rutledge Centraal", "Rutledge Airport", "Monville", "Blokum"], "vier stations")
	# spoor en kaders sluiten op elkaar aan
	var gat := 0.0; for i in range(1, 9000, 7): gat = maxf(gat, b.transform(i * 10.0, 0, 0, b.plek(i * 10.0 + 4.0), true).origin.distance_to(Vector3(-4, 0, 0)))
	ok(gat < 0.01, "4 m rails wijken in de scherpste bocht %.1f mm af" % (gat * 1000.0))
	# begin
	s.meteen()
	ok(s.stations.has(0) and s.klaar() and s.stukken.size() >= 9, "aan het begin staan Rutledge Centraal en %d stukken land" % s.stukken.size())
	ok(t.transform.origin.distance_to(Vector3(0, 0.16, -0.05)) < 0.01, "de trein staat op spoor 8")
	r.bericht('{"hs3d":"ready"}'); var st = JSON.parse_string(r.verstuurd[-1])
	ok(st["from"] == "s2" and st["to"] == "s548" and st["lim"].size() == 5, "de DMI krijgt de hele rit, met de wissels van elk station")
	r.bericht('{"hs3d":"route","stops":[{"pos":0},{"pos":14675.49},{"pos":104987.45},{"pos":129735.18}]}')
	ok(r.stopbord == 14675.49 and r.fase == r.Fase.INSTAPPEN and r.melding.text.contains("J = spring"), "eerste halte is Rutledge Airport: " + r.melding.text)
	var rij := func(p: float, v: float, op := 1): r.bericht(JSON.stringify({"hs3d": "st", "v": v, "pos": p, "on": op, "cab": {"t": ""}, "eb": false, "ack": false, "pp": 1, "vs": 3, "lvl": "HTC"}))
	toets(r, KEY_ENTER); r._process(2.6); ok(r.fase == r.Fase.RIJDEN, "vertrokken")
	# door de eerste bocht: de rijtuigen draaien los van elkaar en zitten op het spoor
	rij.call(3700.0, 160.0); s.meteen()
	var fouten := 0.0; var hoek := 0.0
	for i in 9:
		var m: float = t.SCHARNIER[i]; var w: Vector3 = ro.punt(3700.0 - m, r.spoor_y(3700.0 - m), 0.16).origin
		fouten = maxf(fouten, t.beeld(m, 0.0, 0.0).origin.distance_to(w))
	for i in range(1, 8): hoek = maxf(hoek, t._wagen[i].basis.x.angle_to(t._wagen[i + 1].basis.x))
	ok(fouten < 0.02, "in de bocht zit elk draaistel op het spoor (%.1f mm ernaast)" % (fouten * 1000.0))
	ok(hoek > 0.004 and hoek < 0.02, "rijtuigen draaien %.2f graden ten opzichte van elkaar" % rad_to_deg(hoek))
	var g1: Node3D = t.find_child("Rijtuig_5", true, false); var g2: Node3D = t.find_child("Rijtuig_6", true, false)
	ok(g1.to_global(Vector3(24.7, 0, 0)).distance_to(g2.to_global(Vector3(0, 0, 0))) < 0.02, "de rijtuigen blijven aan elkaar vast")
	var lk: Vector3 = t.lokaal(t.wereldplek(130.0, 0.4, 1.25)); ok(lk.distance_to(Vector3(130.0, 0.4, 1.25)) < 0.001, "plek in de trein klopt ook in de bocht")
	# ver weg: de oorsprong schuift mee, de wereld blijft klein
	var maxst := 0; var maxo := 0.0
	for x in range(4000, 14600, 350):
		rij.call(float(x), 160.0); s._ruim(); s.meteen(); maxst = maxi(maxst, s.stukken.size()); maxo = maxf(maxo, t.position.length())
	ok(maxst <= 15 and maxo < 3400.0, "onderweg hoogstens %d stukken tegelijk, trein nooit verder dan %.0f m van de oorsprong" % [maxst, maxo])
	ok(s.stations.has(1) and not s.stations.has(0) or s.stations.size() == 1, "Rutledge Centraal opgeruimd, Rutledge Airport gebouwd")
	# tussenstop
	rij.call(14670.0, 0.0)
	ok(r.fase == r.Fase.INSTAPPEN and r.halte == 2 and r.verstuurd[-2] == '{"hs3d":"hold","on":1}' and r.melding.text.contains("Netjes") and r.melding.text.contains("Monville"), "tussenstop: " + r.melding.text)
	t.stap(0.1); ok(t.deuren.filter(func(d): return d["vrij"]).size() == 14, "deuren vrijgegeven aan de perronkant (%d)" % t.deuren.filter(func(d): return d["vrij"]).size())
	var l = n.get_node("Lopen"); ok(l.uitstappen() and l._cam.global_position.distance_to(t.beeld(7.1, 0.0, 1.0).origin) < 3.0, "opstaan op Rutledge Airport, de camera staat in de trein")
	l.plek = t.wereldplek(12.0, 3.0, 0.0); l.plek.z = 0.65
	ok(absf(ro.wereld.hoogte(l.plek.x, l.plek.y, 0.7) - 0.65) < 0.01 or absf(ro.wereld.hoogte(l.plek.x, t.wereldplek(12.0, -3.0, 0.0).y, 0.7) - 0.65) < 0.01, "er ligt een perron om op te lopen")
	ok(ro.wereld.vast(14675.0, 1000.0, 0.0) == false and ro.wereld.mensen.size() >= 1, "reizigers op de luchthaven")
	l.te_voet = false; r.te_voet = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# verder: DMI telt door vanaf Rutledge Centraal
	toets(r, KEY_ENTER); r._process(2.6); ok(r.fase == r.Fase.RIJDEN and r.verstuurd[-1] == '{"hs3d":"hold","on":0}', "vertrek naar Monville")
	rij.call(16000.0, 140.0); ok(r.pos == 16000.0, "de DMI telt gewoon door")
	# springen
	rij.call(20000.0, 100.0); ok(not r.spring(), "springen kan niet tijdens het rijden")
	rij.call(20100.0, 0.0); ok(r.fase == r.Fase.RIJDEN, "stoppen op de vrije baan is geen halte"); toets(r, KEY_J)
	st = JSON.parse_string(r.verstuurd[-1])
	ok(st["from"] == "qmx50o550" and absf(st["at"] + 14675.49 - (104987.45 - 4500.0)) < 0.1 and st["lim"][0]["a"] == 0.0 and st["lim"].size() == 4, "J: de DMI begint 4,5 km voor Monville")
	r.bericht('{"hs3d":"route","stops":[]}'); s._ruim(); s.meteen()
	ok(absf(r.pos - 100487.45) < 0.1 and r.fase == r.Fase.INSTAPPEN and s.stations.has(2), "en de wereld ook: " + r.melding.text)
	toets(r, KEY_ENTER); r._process(2.6); rij.call(104990.0 - 14675.49, 0.0)
	ok(r.halte == 3 and absf(r.pos - 104990.0) < 0.1, "stop in Monville: " + r.melding.text)
	t.stap(0.1); ok(t.deuren.filter(func(d): return d["vrij"]).size() == 14, "deuren vrij in Monville")
	s.meteen(); toets(r, KEY_ENTER); r._process(2.6)
	rij.call(129735.18 - 14675.49 + 3.0, 0.0, 0)
	ok(r.fase == r.Fase.AANGEKOMEN and r.melding.text.contains("Blokum"), "eindpunt: " + r.melding.text)
	s._ruim(); s.meteen(); t.stap(0.1); ok(s.stations.has(3) and t.deuren.filter(func(d): return d["vrij"]).size() == 14, "deuren vrij in Blokum")
	toets(r, KEY_R); st = JSON.parse_string(r.verstuurd.filter(func(q): return q.contains("\"start\""))[-1]); ok(st["from"] == "s2" and r.halte == 1, "R na het eindpunt: weer vanaf Rutledge Centraal")
	# op de andere rekenkern bouwen, zoals in het spel
	r.bericht('{"hs3d":"route","stops":[]}'); rij.call(60000.0, 0.0); var i0 := 0
	while (not s.klaar() or s._volgende()) and i0 < 4000: i0 += 1; await process_frame
	ok(s.klaar() and s.stukken.size() >= 9, "bouwen op de achtergrond werkt (%d beelden)" % i0)
	print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout)); quit(fout)
