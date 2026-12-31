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
	ok(stil.rollen[0] == 0.0 and stil.motor[0] == 0.0, "stilstand: geen rol- of motorgeluid")
	ok(hard.rollen[0] > 0.5 and hard.wind[0] > 0.3 and hard.motor[1] > stil.motor[1], "300 km/h: rollen, wind en een hogere motortoon")
	var pe = g.omgeving(1.0, 0.0, 0.0, 0.0, 1.0); var ha = g.omgeving(1.0, 1.0, 0.0, 0.0, 1.0); var we = g.omgeving(0.0, 0.0, 1.0, 1.0, 1.0); var ve = g.omgeving(0.0, 0.0, 0.0, 0.0, 1.0); var na = g.omgeving(0.0, 0.0, 0.0, 1.0, 1.0)
	ok(pe.stad[0] > 0.2 and pe.veld[0] == 0.0 and ha.stad[0] == 0.0 and we.werkplaats[0] > 0.2 and we.veld[0] == 0.0 and we.krekels[0] == 0.0, "elke plek zijn eigen geluid: station, hal, werkplaats"); ok(ve.veld[0] > 0.1 and ve.krekels[0] == 0.0 and na.krekels[0] > 0.0 and na.krekels[0] < 0.06, "open baan: wind, en alleen 's nachts heel zacht krekels"); ok(not g.lus.has("vogels") and not FileAccess.file_exists("res://geluid/vogels.wav"), "geen vogels meer")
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
	var tn = n.get_node("Trein")
	r.v = 30.0; ok(not l.uitstappen(), "onderweg kun je niet opstaan")
	r.v = 0.0
	var ga := func(doel: Vector2, sec: float) -> bool:
		for i in int(sec * 30.0):
			var d := doel - Vector2(l.plek.x, l.plek.y)
			if d.length() < 0.5: return true
			l._yaw = atan2(-d.x, d.y); l.loop(1.0 / 30.0, Vector2(1, 0), true, false)
		return Vector2(l.plek.x, l.plek.y).distance_to(doel) < 0.6
	var trs := func(sec: float) -> void:
		for i in int(sec * 30.0): tn.speler = l.in_trein() if l.te_voet else Vector3(1e6, 0, 0); tn.stap(1.0 / 30.0)
	# lopen in treinmaten (m achter de neus, dwars), deuren gaan onderweg open
	var gt := func(m: float, d: float, sec: float) -> bool:
		for i in int(sec * 30.0):
			var q_: Vector3 = l.in_trein(); var v_ := Vector2(m - q_.x, d - q_.y)
			if v_.length() < 0.07: return true
			var w3_: Vector3 = tn.wereldplek(m, d, 0.0); var dd_ := Vector2(w3_.x - l.plek.x, w3_.y - l.plek.y)
			l._yaw = atan2(-dd_.x, dd_.y); l._snel = l._snel.limit_length(v_.length() * 8.0); l.loop(1.0 / 30.0, Vector2(minf(1.0, v_.length() * 2.0), 0), false, false)
			tn.speler = l.in_trein(); tn.stap(1.0 / 30.0)
		return Vector2(l.in_trein().x - m, l.in_trein().y - d).length() < 0.12
	ok(tn.deuren.size() == 28 and tn.pers.size() == 4 and tn.zitplekken.size() == 508 + 17, "Nimbus van de site: 28 deuren, 4 personeelsdeuren, 508 stoelen en 17 plekken in de bistro")
	ok(tn.deuren.all(func(d): return d["bladen"].size() == 2) and tn.pers.all(func(d): return d["bladen"].size() == 1), "elke deur heeft zijn bladen en animatie")
	ok(tn.tussen.filter(func(d): return d["draait"]).size() == 2 and tn.tussen.size() > 28, "%d tussendeuren losgemaakt, 2 cabinedeuren" % (tn.tussen.size() - 2))
	ok(tn.tussen.all(func(d): return d["n"].get_child_count() == (3 if d["draait"] else 2)), "elke tussendeur heeft glas en greep")
	trs.call(4.0)
	ok(tn.deuren_open() == 0 and tn.deuren.filter(func(d): return d["vrij"]).size() == 14, "aan het perron: 14 deuren vrijgegeven, nog dicht")
	var dA = tn.deuren.filter(func(d): return d["vrij"])[3]; var dB = tn.deuren.filter(func(d): return not d["vrij"])[3]
	ok(tn.druk(dA) == "open" and tn.druk(dB) == "nee", "knop: deur gaat open, aan de spoorkant niet"); trs.call(3.0)
	ok(tn.deuren_open() == 1 and dA["open"] == 1.0, "alleen die ene deur is open")
	ok(tn.druk(dA) == "dicht", "nog eens drukken: dicht"); trs.call(2.4); ok(tn.deuren_open() == 0, "deur is dicht")
	tn.druk(dA); trs.call(tn.OPEN_SEC + 6.0); ok(tn.deuren_open() == 0, "na een tijd gaat hij vanzelf dicht")
	ok(tn.koppel(1) == "open", "koppeling voor uit"); trs.call(4.2)
	var kp = tn.find_child("Rijtuig_1_Koppeling", true, false)
	ok(kp.position.x < -0.4 and tn.find_child("Rijtuig_8_Koppeling", true, false).position.x > 0.3, "alleen de voorste koppeling is uit (%.2f)" % kp.position.x)
	toets(r, KEY_ENTER); ok(r.fase == r.Fase.INSTAPPEN, "met de koppeling uit kun je niet vertrekken")
	tn.koppel(1); trs.call(4.2); ok(not tn.koppeling_uit() and kp.position.x > 0.3, "koppeling weer in")
	ok(tn.alle_deuren() == "open", "alle deuren in één keer"); trs.call(3.0)
	var op_ = tn.deuren.filter(func(d): return d["open"] == 1.0)
	ok(op_.size() == 14 and op_.all(func(d): return tn.trein_maat(d["r"], d["c"], d["e"]).y < 0.0 and d["trede"].visible), "deuren open aan de perronkant, met treden (%d)" % op_.size())
	r.fase = r.Fase.DEUREN; trs.call(2.4); ok(tn.deuren.all(func(d): return d["open"] == 0.0 and not d["trede"].visible), "en binnen 2,5 s weer dicht")
	r.fase = r.Fase.INSTAPPEN; trs.call(1.0)
	ok(l.uitstappen() and l.te_voet and absf(l.plek.z - 1.51) < 0.02 and tn.cabine(l.in_trein()), "opstaan: je staat in de cabine")
	var stuurde: int = r.verstuurd.size(); toets(r, KEY_W); ok(r.verstuurd.size() == stuurde, "te voet bedien je de hendel niet")
	ok(gt.call(7.6, -0.6, 4.0) and gt.call(9.3, -0.6, 6.0), "door de cabinedeur naar de dienstruimte (%s)" % l.in_trein())
	gt.call(12.0, 0.3, 4.0); ok(l.in_trein().x < 10.8, "de wand naar de reizigers is dicht")
	gt.call(9.35, -0.6, 3.0); gt.call(9.35, -2.6, 2.0); ok(l.in_trein().y > -1.3, "personeelsdeur dicht: je komt er niet uit")
	l.wissel_kaart(); ok(l.gebruik() == "kaart", "zonder HS-Kaart blijft de personeelsdeur dicht"); l.wissel_kaart()
	ok(l.gebruik() == "personeelsdeur", "met HS-Kaart gaat hij open"); trs.call(1.3)
	ok(gt.call(9.35, -2.5, 6.0) and absf(l.plek.z - 0.65) < 0.03, "over de treden het perron op (z %.2f)" % l.plek.z)
	# als reiziger: door deur 2 van rijtuig 1, de hele trein door
	gt.call(24.95, -2.6, 20.0); gt.call(24.95, -0.3, 2.0); ok(l.in_trein().y < -1.4, "deur dicht: je komt er niet in")
	gt.call(24.95, -2.6, 3.0); ok(l.gebruik() == "deur open", "op de knop naast de deur drukken"); trs.call(2.7)
	ok(gt.call(24.95, -2.6, 20.0) and gt.call(24.95, -0.3, 6.0) and absf(l.plek.z - 1.41) < 0.03, "instappen door een reizigersdeur (z %.2f)" % l.plek.z)
	ok(tn.plaatsnaam(l.in_trein()) == "Rijtuig 1 · 1e klas", "bordje: %s" % tn.plaatsnaam(l.in_trein()))
	gt.call(24.95, -0.0, 3.0)
	var goed_ := true; var waar_ := ""
	for c_ in tn.maten["rijtuigen"].slice(1, 7):
		var g_: float = 0.3 if c_["klasse"] == 1 else 0.0
		var pad_ := [[c_["x"] - 0.45, 0.0], [c_["x"] + 1.4, 0.0], [c_["x"] + 1.8, g_], [c_["x"] + 2.9, g_], [c_["x"] + 10.2, g_]]
		if c_["bistro"]: pad_ += [[c_["x"] + 10.75, 0.25], [c_["x"] + 10.78, -0.2], [c_["x"] + 20.45, -0.2], [c_["x"] + 20.8, 0.3]]
		pad_ += [[c_["x"] + 21.0, g_], [c_["x"] + 22.0, g_], [c_["x"] + 22.4, 0.0], [c_["x"] + 23.8, 0.0]]
		for q_ in pad_:
			if goed_ and not gt.call(q_[0], q_[1], 14.0): goed_ = false; waar_ = "%s naar %s" % [l.in_trein(), q_]
	ok(goed_ and l.in_trein().x > 174.0, "door de hele trein gelopen, langs alle tussendeuren %s" % waar_)
	gt.call(160.0, 0.0, 14.0); ok(l.gebruik() == "zitten" and l.gebruik() == "opstaan" and not tn.vast(l.in_trein()), "gaan zitten en weer opstaan (%s)" % l.in_trein())
	l.plek = tn.wereldplek(-1.5, -2.6, 0.0); l.plek.z = 0.65; ok(l.gebruik() == "koppeling open", "bij de neus op het perron: koppeling met je HS-Kaart"); l.gebruik(); trs.call(4.2)
	l.plek = tn.wereldplek(tn.maten["lengte"] - 7.0, 0.0, 0.0); l.plek.z = 1.51; ok(l.gebruik() == "koppeling open", "in de achterste cabine: koppeling achter"); l.gebruik(); trs.call(4.2)
	# bistro (rijtuig 3): op een kruk aan het raam, en achter de toog
	l.plek = tn.wereldplek(52.1 + 13.0, -0.4, 0.0); l.plek.z = 1.41
	ok(l.gebruik() == "zitten" and l._zit.size() == 5 and l._yaw == 0.0, "bistro: op een kruk aan de raambar, blik naar buiten"); ok(l.gebruik() == "opstaan" and not tn.vast(l.in_trein()), "en weer opstaan (%s)" % l.in_trein())
	l.plek = tn.wereldplek(52.1 + 20.8, 0.3, 0.0); l.plek.z = 1.41
	ok(gt.call(52.1 + 20.7, 0.76, 4.0) and gt.call(52.1 + 17.0, 0.76, 8.0), "om de toog heen, op de plek van het personeel")
	gt.call(52.1 + 17.0, 0.0, 3.0); ok(l.in_trein().y > 0.5, "door de toog lopen kan niet")
	# in het veld: naast het spoor en weer naar binnen klimmen
	l.plek = tn.wereldplek(9.35, 2.3, 0.0); l.plek.z = -0.16
	ok(l.gebruik() == "klimmen" and absf(l.plek.z - 1.41) < 0.02, "vanaf de grond met de HS-Kaart naar binnen klimmen")
	trs.call(6.5); ok(tn.pers[0]["open"] == 0.0 and tn.pers[1]["open"] == 0.0, "personeelsdeur valt achter je dicht")
	l.plek = tn.wereldplek(12.0, -2.45, 0.0); l.plek.z = 0.65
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
	ok(ga.call(Vector2(-300.0, -2.3), 20.0) and ga.call(Vector2(-268.0, -2.3), 30.0) and ga.call(Vector2(-265.6, by), 8.0) and l.gebruik() == "open" and _wacht(tik) and ga.call(Vector2(-256.0, by), 10.0) and ga.call(Vector2(-255.0, 3.6), 20.0) and ga.call(Vector2(-9.35, 2.6), 80.0) and l.gebruik() == "personeelsdeur" and _wacht(trs) and _wacht(trs) and _wacht(trs) and gt.call(9.35, -0.7, 6.0) and gt.call(7.5, -0.6, 6.0) and gt.call(7.0, -0.2, 3.0) and l.gebruik() == "instappen" and not r.te_voet, "terug: personeelsdeur, cabinedeur, op de bok (%s)" % l.in_trein())
	# van het perron af en er weer op springen
	l.uitstappen(); r.zet_trein(-400.0); l.plek = Vector3(20.0, 2.4, 0.65)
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
	# in de editor staat de trein op dezelfde plek als in het spel (anders lijkt hij op het perron te staan)
	for q_ in ["rutledge", "hsl", "systeemgrens"]:
		var n_ = load("res://scenes/%s.tscn" % q_).instantiate(); var voor_: Vector3 = n_.get_node("Trein").position
		root.add_child(n_); await process_frame
		ok(n_.get_node("Trein").position.distance_to(voor_) < 0.02, "%s: trein staat ook in de editor op zijn spoor" % q_)
		n_.queue_free(); await process_frame
	print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout))
	quit(fout)
