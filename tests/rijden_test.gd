extends SceneTree
## Test van scripts/rijden.gd zonder DMI: we spelen de berichten van de DMI na en kijken wat het script doet.
## godot --headless --path . -s res://tests/rijden_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func toets(r, k: Key) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.pressed = true; r._unhandled_input(e)
func _wacht(tik: Callable) -> bool:
	tik.call(0.5); return true
func _initialize():
	var n = load("res://scenes/rutledge.tscn").instantiate(); root.add_child(n)
	await process_frame
	var r = n.get_node("Rijden"); var t: Node3D = n.get_node("Trein")
	ok(r.spoor.size() > 50, "spoor van de trein gelezen (%d punten)" % r.spoor.size())
	ok(absf(t.position.z + 0.05) < 0.01 and absf(t.position.x) < 0.01, "trein met de neus op de stopplaats van spoor 8")
	ok(r.webview == null, "zonder Godot WRY: nette melding in plaats van een fout")
	r.bericht('{"hs3d":"ready"}')
	var st = JSON.parse_string(r.verstuurd[-1])
	ok(st.hs3d == "start" and st.line == "lmx7kkbm2" and st.from == "s2" and st.to == "qmx50o550" and st.train == "nimbus" and st.lang == "nl", "bij ready: startbericht uit het routebestand naar de DMI")
	r.bericht('{"hs3d":"route","stops":[{"pos":0,"id":"s2"},{"pos":14675.49,"id":"qmx50o550"}]}')
	ok(r.fase == r.Fase.INSTAPPEN, "route ontvangen: instappen")
	toets(r, KEY_W); toets(r, KEY_W)
	ok(r.verstuurd[-1] == '{"hs3d":"lv","lv":0.2}', "W W: hendel 20% naar de DMI")
	toets(r, KEY_ENTER)
	ok(r.fase == r.Fase.DEUREN and not r.verstuurd[-1].contains("hold"), "Enter: eerst de deuren dicht, de DMI houdt de trein nog vast")
	r._process(1.0); ok(r.fase == r.Fase.DEUREN, "na 1 s zijn de deuren nog bezig")
	r._process(1.6)
	ok(r.fase == r.Fase.RIJDEN and r.verstuurd[-1] == '{"hs3d":"hold","on":0}', "na 2,5 s: vertrek (DMI laat de trein los)")
	r.bericht('{"hs3d":"st","v":80,"pos":3000,"on":1,"cab":{"t":"13"},"eb":false,"ack":false}')
	ok(absf(t.position.x - 3000.0) < 0.01 and absf(t.position.z) < 0.01 and absf(t.rotation.y) < 1e-4, "trein op pos 3000 uit de DMI, rechtdoor op de vrije baan")
	r.bericht('{"hs3d":"st","v":60,"pos":14300,"on":1,"cab":{"t":"8"},"eb":false,"ack":false}')
	ok(absf(t.rotation.y) > 0.005, "in de wisselstraat naar spoor 10 staat de trein schuin")
	toets(r, KEY_B)
	ok(r.verstuurd[-1] == '{"hs3d":"lv","lv":-1.0}', "B: volle rem")
	r.bericht('{"hs3d":"st","v":0,"pos":14678,"on":0,"cab":{"t":"8"},"eb":false,"ack":false}')
	ok(r.fase == r.Fase.AANGEKOMEN and r.melding.text.contains("+2.5 m") and r.melding.text.contains("Netjes"), "aankomst: afstand tot het stopbord (" + r.melding.text + ")")
	ok(absf(t.position.z + 8.65) < 0.01, "de trein staat op spoor 10")
	toets(r, KEY_R)
	ok(JSON.parse_string(r.verstuurd[-2]).hs3d == "start" and r.verstuurd[-1] == '{"hs3d":"lv","lv":0.0}' and r.hendel == 0, "R: opnieuw beginnen, hendel terug op nul")
	# geluid: volgt snelheid en hendel
	var g = n.get_node("Geluid")
	var stil = g.meng(0.0, 0, true, 0.0); var hard = g.meng(300.0, 100, true, 0.0)
	ok(stil.rollen[0] == 0.0 and stil.motor[0] == 0.0 and stil.vogels[0] > 0.0, "stilstand: geen rol- of motorgeluid, wel vogels")
	ok(hard.rollen[0] > 0.5 and hard.wind[0] > 0.3 and hard.motor[1] > stil.motor[1] and hard.vogels[0] == 0.0, "300 km/h: rollen, wind en een hogere motortoon")
	ok(g.meng(12.0, -60, true, 0.0).remmen[0] > 0.1 and g.meng(80.0, -60, true, 0.0).remmen[0] == 0.0, "remmen piepen alleen vlak voor stilstand")
	ok(g._wissels.size() == 10, "tikken op de wissels van vertrek en aankomst")
	var c = n.get_node("Trein/Cabine"); var vak: Rect2 = c.dmi_vak(); var vp = root.get_visible_rect().size
	ok(vak.has_area() and Rect2(Vector2.ZERO, vp).encloses(vak) and absf(vak.size.aspect() - 4.0 / 3.0) < 0.03, "de DMI past in het dashboard: %s van %s" % [vak, vp])
	# grens HTC/3 kV -> HCTS/25 kV: alleen wat de DMI meldt
	var z = load("res://scenes/systeemgrens.tscn").instantiate(); root.add_child(z)
	await process_frame
	var q = z.get_node("Rijden"); var tr: Node3D = z.get_node("Trein"); var g0 = q.grenzen[0].x
	ok(absf(tr.position.x) < 0.01, "de rit begint op x = 0, 5 km voor de grens")
	q.bericht('{"hs3d":"ready"}'); ok(absf(JSON.parse_string(q.verstuurd[-1]).at - q.begin) < 0.1, "de DMI begint op dezelfde plek (at)")
	q.bericht('{"hs3d":"route","stops":[{"pos":0,"id":"a"},{"pos":131600,"id":"b"}]}'); q.vertrek()
	q.bericht(JSON.stringify({"hs3d":"st","v":150,"pos":g0-1500,"on":1,"lvl":"HTC","vs":3,"pp":1,"cab":{"t":""},"eb":false,"ack":false,"tc":{"to":25,"ph":0,"d":1500},"tr":{"to":"HCTS","d":1500}}))
	ok(q.melding.text.contains("25 kV") and q.melding.text.contains("P = stroomafnemer neer"), "aankondiging: " + q.melding.text)
	toets(q, KEY_P); ok(q.verstuurd[-1] == '{"hs3d":"pan","on":0}', "P: stroomafnemer neer naar de DMI")
	q.bericht(JSON.stringify({"hs3d":"st","v":150,"pos":g0+100,"on":1,"lvl":"HCTS","vs":3,"pp":0,"cab":{"t":""},"eb":false,"ack":false,"tc":{"to":25,"ph":1,"d":300},"tr":null}))
	ok(q.melding.text.contains("Spanningsloos") and absf(tr.position.x - 5100.0) < 1.0, "in het spanningsloze stuk: " + q.melding.text)
	q.bericht(JSON.stringify({"hs3d":"st","v":150,"pos":g0+450,"on":1,"lvl":"HCTS","vs":25,"pp":0,"cab":{"t":""},"eb":false,"ack":false,"tc":null,"tr":null}))
	ok(q.melding.text == "25 kV. P = stroomafnemer op", "na het bord: " + q.melding.text)
	toets(q, KEY_P); ok(q.verstuurd[-1] == '{"hs3d":"pan","on":1}', "P: stroomafnemer weer op")
	var namen := []; for k in z.get_node("Route/Gebouwd").get_children(): namen.append(String(k.name))
	ok(namen.any(func(s): return s.begins_with("Bord CAB")) and namen.any(func(s): return s.begins_with("Bord HTC")) and namen.any(func(s): return s.begins_with("Eurobalise")), "CAB-bord, doorgestreept HTC-bord en Eurobalises staan er")
	# stations: echte borden en gebouwen
	var gebouwd := []; for k in n.get_node("Route/Gebouwd").get_children(): gebouwd.append(String(k.name))
	var beelden := {}
	for k in n.get_node("Route/Gebouwd").get_children():
		if k is MeshInstance3D and k.mesh is QuadMesh and k.mesh.size.is_equal_approx(Vector2(2.4, 1.35)):
			beelden[k.material_override.albedo_texture.resource_path] = true
	var borden := beelden.size()
	ok(borden == 38, "perronborden bij elk spoor van Centraal en Airport (%d)" % borden)
	for w in ["Glasdak", "Muren", "Golfdak", "Terminal", "Verkeerstoren", "Klok"]:
		ok(gebouwd.any(func(q): return q.begins_with(w)), "station heeft: " + w)
	# kopstation: sporen en bovenleiding houden op bij de stootjukken
	var RR = n.get_node("Route").R
	var x_min: float = RR["sporen"].map(func(q): return q["pts"][0][0]).min()
	# (de draden zelf zijn headless niet te meten: MultiMesh geeft dan geen posities terug; bekijk ze in beeld)
	ok(absf(x_min + 247.0) < 0.1 and RR["portalen"][0]["x"] == x_min and RR["portalen"][0]["eind"], "sporen en eindportaal staan bij de stootjukken (%.1f)" % x_min)
	# reizigers: vijf minuten laten lopen
	var W = n.get_node("Route").wereld; var mz: Array = W.mensen; var rz = mz[0]; var hp = W.poortjes[0]
	ok(mz.size() == 2 and rz.stil.size() > 90 and rz.lopers.size() == 60 and rz.stil.filter(func(a): return a["zit"] > 0.0).size() > 15, "reizigers: %d stil en %d lopers in Rutledge Centraal, %d en %d op de luchthaven" % [rz.stil.size(), rz.lopers.size(), mz[1].stil.size(), mz[1].lopers.size()])
	ok(rz.stil.all(func(a): return a["zit"] > 0.0 or not W.vast(a["p"].x, a["p"].y, a["z"], 0.2)), "niemand staat in een muur of paal")
	var in_muur := {}; var door := {}; var soort := {}; var stilt := {}; var maxstil := 0.0; var los := 0; var wie := ""
	var t0 := Time.get_ticks_usec(); var kost := 0
	for i in 300 * 20:
		var k0 := Time.get_ticks_usec(); rz.stap(0.05, Vector2(1e6, 0)); kost += Time.get_ticks_usec() - k0
		hp.stap(0.05, Vector3(1e6, 0, 0))
		for b in hp.banen: if b.get("bezet", false): door[b["y"]] = true
		if i % 10 == 0:
			for j in rz.lopers.size():
				var a = rz.lopers[j]
				if W.vast(a["p"].x, a["p"].y, a["z"], 0.1) : in_muur[j] = [a["p"], a["pad"][a["k"]], a["soort"]]
				if a["z"] < -0.4 or (a["p"].x > -262.0 and a["z"] < 0.6): los += 1
				if a["wacht"] > 0.0 or not stilt.has(j) or stilt[j][0].distance_to(a["p"]) > 0.4: stilt[j] = [a["p"], i]
				if (i - stilt[j][1]) * 0.05 > maxstil: maxstil = (i - stilt[j][1]) * 0.05; wie = str(a["p"], a["pad"][a["k"]], a["soort"])
	ok(in_muur.is_empty(), "niemand loopt door een muur %s" % [in_muur.values().slice(0, 4)])
	ok(los == 0, "niemand loopt over het spoor of zweeft (%d)" % los)
	ok(door.size() >= 8, "ze gaan door %d verschillende poortjes" % door.size())
	ok(maxstil < 40.0, "niemand zit vast (langst stil in de rij: %.0f s) %s" % [maxstil, wie if maxstil >= 40.0 else ""])
	print("  rekentijd per beeld: %.2f ms" % (kost / 6000.0 / 1000.0))
	var ap0 = mz[1].lopers.map(func(a): return a["p"]); for i in 100: mz[1].stap(0.05, Vector2(1e6, 0))
	ok(mz[1].lopers.any(func(a): return a["p"] != ap0[mz[1].lopers.find(a)]), "ook op de luchthaven wordt gelopen")
	var bu = rz.stil.filter(func(a): return a["zit"] == 0.0)[0]["p"]
	ok(rz.raak(bu + Vector2(0.8, 0), bu + Vector2(0.4, 0), 0.65) and not rz.raak(bu + Vector2(0.3, 0), bu + Vector2(0.4, 0), 0.65), "je loopt niet door mensen heen, maar weglopen kan altijd")
	W.mensen = []; for b in hp.banen: b["bezet"] = false
	for i in 60: hp.stap(0.1, Vector3(1e6, 0, 0))
	# te voet: uitstappen, over het perron, door de hal naar het plein, en weer instappen
	var l = n.get_node("Lopen"); var w = n.get_node("Route").wereld
	r.pos = 0.0; r.v = 0.0; r.zet_trein(0.0); r.fase = r.Fase.INSTAPPEN
	r.v = 30.0; ok(not l.uitstappen(), "onderweg kun je niet uitstappen")
	r.v = 0.0; ok(l.uitstappen() and l.te_voet and absf(l.plek.z - 0.65) < 0.01 and l.plek.y > 1.85, "uitstappen: je staat op het perron van spoor 8 (%.1f, %.1f, %.2f)" % [l.plek.x, l.plek.y, l.plek.z])
	var stuurde: int = r.verstuurd.size(); toets(r, KEY_W); ok(r.verstuurd.size() == stuurde, "te voet bedien je de hendel niet")
	var ga := func(doel: Vector2, sec: float) -> bool:
		for i in int(sec * 30.0):
			var d := doel - Vector2(l.plek.x, l.plek.y)
			if d.length() < 0.5: return true
			l._yaw = atan2(-d.x, d.y); l.loop(1.0 / 30.0, Vector2(1, 0), true, false)
		return Vector2(l.plek.x, l.plek.y).distance_to(doel) < 0.6
	ok(ga.call(Vector2(-20.0, 4.2), 20.0), "lopen over het perron")
	var voor: Vector3 = l.plek; ga.call(Vector2(-20.0, -1.0), 4.0)
	ok(l.plek.y > 1.5, "de trein houdt je tegen (y %.2f)" % l.plek.y)
	ok(ga.call(Vector2(-255.0, 3.6), 80.0) and ga.call(Vector2(-256.0, -2.3), 20.0), "naar het dwarsperron voor de hal")
	var po = w.poortjes[0]; var by: float = po.banen[6]["y"]
	var tik := func(sec: float) -> void:
		for i in int(sec * 30.0): po.stap(1.0 / 30.0, l.plek)
	ok(po.banen.size() == 12 and w.automaten.size() == 5, "12 poortjes en 5 automaten")
	ga.call(Vector2(-261.5, by), 8.0); ga.call(Vector2(-280.0, by), 4.0)
	ok(l.plek.x > po.x, "dicht poortje houdt je tegen (x %.2f)" % l.plek.x)
	ok(l.gebruik() == "open", "HS-Kaart scannen: poortje open"); tik.call(0.5)
	ok(ga.call(Vector2(-270.0, by), 8.0) and absf(l.plek.z - 0.65) < 0.02, "door het poortje de stationshal in")
	tik.call(6.0); ok(po.banen[6]["open"] == 0.0 and po.banen[6]["blok"][4] < 1.0, "poortje gaat achter je dicht")
	l.wissel_kaart(); l.plek = Vector3(-265.6, by, 0.65)
	ok(l.gebruik() == "kaart", "reiziger zonder kaartje: rood kruis"); tik.call(0.6)
	ga.call(Vector2(-255.0, by), 3.0); ok(l.plek.x < po.x, "en het poortje blijft dicht")
	l.plek = Vector3(w.automaten[2].x, w.automaten[2].y - 0.9, 0.65); ok(l.gebruik() == "kaartje", "kaartje uit de automaat")
	l.plek = Vector3(-265.6, po.banen[5]["y"], 0.65); ok(l.gebruik() == "kant", "uitgangspoortje: niet naar binnen")
	l.plek = Vector3(-265.6, po.banen[0]["y"], 0.65); ok(l.gebruik() == "open", "met kaartje door het brede poortje"); tik.call(0.5)
	ok(ga.call(Vector2(-258.0, po.banen[0]["y"]), 6.0), "op het dwarsperron")
	l.wissel_kaart(); tik.call(7.0); l.plek = Vector3(-270.0, -2.3, 0.65)
	ok(ga.call(Vector2(-280.0, -2.3), 20.0), "verder de hal door")
	ok(ga.call(Vector2(-310.0, -2.3), 20.0) and l.plek.z < 0.0, "door de deur en de treden af, het stationsplein op (%.2f)" % l.plek.z)
	ga.call(Vector2(-280.0, 9.0), 6.0); ok(l.plek.x < -294.0, "door een muur lopen kan niet (x %.1f)" % l.plek.x)
	ok(not l.instappen(), "ver van de trein kun je niet instappen")
	ok(ga.call(Vector2(-300.0, -2.3), 20.0) and ga.call(Vector2(-268.0, -2.3), 30.0) and ga.call(Vector2(-265.6, by), 8.0) and l.gebruik() == "open" and _wacht(tik) and ga.call(Vector2(-256.0, by), 10.0) and ga.call(Vector2(-255.0, 3.6), 20.0) and ga.call(Vector2(-7.6, 3.2), 80.0) and l.instappen() and not r.te_voet, "terug naar de cabine en instappen")
	# van het perron af en er weer op springen
	l.uitstappen(); l.plek = Vector3(20.0, 2.4, 0.65)
	ga.call(Vector2(20.0, 0.0), 3.0); ok(l.plek.z < 0.0, "van de perronrand af: je staat op het spoor")
	ga.call(Vector2(20.0, 3.0), 2.0); ok(l.plek.y < 1.9, "lopend kom je het perron niet op")
	l.loop(0.03, Vector2(1, 0), false, true)
	ok(ga.call(Vector2(20.0, 3.0), 2.0) and absf(l.plek.z - 0.65) < 0.05, "met een sprong wel")
	# luchthaven: trap op naar de loopbrug
	var ap = r.stopbord; var pr = n.get_node("Route").R["perrons"].filter(func(o): return o["station"] == "Rutledge Airport")[5]
	var pc = (pr["y0"] + pr["y1"]) * 0.5; var tx = pr["x0"] + 45.0 - 14.0
	l.plek = Vector3(tx + 15.0, pc, 0.65)
	ok(ga.call(Vector2(tx - 10.0, pc + 0.0), 20.0) and absf(l.plek.z - 9.7) < 0.1 or ga.call(Vector2(tx - 1.5, pc), 20.0) and absf(l.plek.z - 9.7) < 0.1, "luchthaven: de trap op naar de loopbrug (z %.2f)" % l.plek.z)
	ok(ga.call(Vector2(tx - 1.5, pc + 40.0), 30.0) and absf(l.plek.z - 9.7) < 0.1, "over de loopbrug boven de sporen")
	l.te_voet = false; r.te_voet = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout))
	quit(fout)
