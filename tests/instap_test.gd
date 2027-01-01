extends SceneTree
## Elke trein instappen zoals een speler: M, opstaan, vanaf het perron met E de deur open en naar binnen lopen, weer eruit, en via de cabinedeur op de bok.
var fout := 0
func ok(a: bool, t: String) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate()
	root.add_child(n)
	await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var l = n.get_node("Lopen"); var w = r.rijweg
	r.bericht('{"hs3d":"ready"}')
	w.verkeer.set_process(false)
	n.get_node("Route").stroom.meteen()
	var loop := func(naar: Vector2, sec: float):       # recht naar een plek lopen (treinmaten)
		for i in int(sec * 60):
			var q: Vector3 = l.in_trein()
			var d := naar - Vector2(q.x, q.y)
			if d.length() < 0.12: break
			var a: Vector3 = t.wereldplek(naar.x, naar.y, 0.0)
			var v := Vector2(a.x - l.plek.x, a.y - l.plek.y)
			l._yaw = atan2(-v.x, v.y)
			l.loop(1.0 / 60.0, Vector2(1, 0), false, false); t.speler = l.in_trein()
			t._process(1.0 / 60.0)
	for k in t.SOORTEN:
		while t.soort != k:
			if not w.materieel(1): print("M lukt niet: ", r.melding.text); break
		t.neem_plaats(1, r.cabine.bok)
		l.te_voet = false; r.te_voet = false
		ok(l.uitstappen(), k + ": opstaan")
		for i in 3: t._process(1.0 / 60.0)
		var goed := 0; var uit := 0; var tot := 0; var waarom := ""
		for d in t.deuren:
			if not t.perron(d): continue
			tot += 1
			var c: Vector2 = t.trein_maat(d["r"], d["c"], d["e"])
			var kant := signf(c.y)
			l.plek = t.wereldplek(c.x + 0.2, kant * 2.5, 0.0); l.plek.z = 0.65
			l._snel = Vector2.ZERO; l._op_grond = true; l._val = 0.0
			t.speler = l.in_trein()
			var antw: String = l.gebruik()
			for i in 150: t._process(1.0 / 60.0)
			if d["open"] < 0.9 and waarom == "": waarom = "deur %s open %.2f na E: '%s' %s" % [d["r"]["nr"], d["open"], antw, l._melding]
			loop.call(Vector2(c.x, kant * 2.4), 1.0); loop.call(Vector2(c.x, kant * 0.9), 4.0)
			var q: Vector3 = l.in_trein()
			if t.binnen(q): goed += 1
			elif waarom == "": waarom = "blijft staan op %s (deur bij %s, open %.2f)" % [q, c, d["open"]]
			loop.call(Vector2(c.x, kant * 2.5), 4.0)
			if absf(l.in_trein().y) > 2.2: uit += 1
		ok(goed == tot and tot > 0, "%s: %d van %d deuren in gelopen, %d uit. %s" % [k, goed, tot, uit, waarom])
		if not t.H.is_empty():
			var xb: float = t.H["rijtuigen"][0]["xb"]
			l.plek = t.wereldplek(xb - 0.8, signf(t.trein_maat(t.deuren[0]["r"], 0, 1).y) * 2.4, 0.0)
			for z in [1.0, -1.0]:
				var p: Vector3 = t.wereldplek(xb - 0.8, z * 2.4, 0.0)
				if absf(n.get_node("Route").wereld.hoogte(p.x, p.y, 0.9) - 0.65) < 0.1: l.plek = p
			l.plek.z = 0.65; l._snel = Vector2.ZERO
			var a1: String = l.gebruik(); var a2: String = l.gebruik()
			ok(a1 == "cabinedeur" and (a2 == "instappen"), "%s: cabinedeur van buiten '%s', dan '%s'" % [k, a1, a2])
	# naast een trein van de dienstregeling
	l.te_voet = true; r.te_voet = true
	var gevonden := false
	for tr in w.verkeer.treinen:
		if tr["wacht"] or not t.SOORTEN.has(tr["rit"]["mt"]) or absf(tr["x"] + 101.0) > 300.0: continue
		gevonden = true
		l.plek = Vector3(tr["x"], w.verkeer._y(tr["s"], tr["x"]) + 2.4, 0.65);
		if n.get_node("Route").wereld.hoogte(l.plek.x, l.plek.y, 0.9) < 0.5: l.plek.y -= 4.8
		l._melding_t = 0.0; l._process(0.01)
		var e := InputEventKey.new(); e.keycode = KEY_M; e.pressed = true; l._input(e)
		ok(t.soort == tr["rit"]["mt"], "M naast een %s: nu rijd jij er zelf een (%s)" % [tr["rit"]["mt"], l._melding])
		break
	ok(gevonden, "er staat een andere trein op het station")
	l.plek = t.wereldplek(30.0, 0.0, 0.0); l.plek.z = 1.3
	ok(not l.kies_trein(1), "in de trein kun je niet wisselen: " + l._melding)
	print("alles goed" if fout == 0 else "%d FOUT" % fout)
	quit(1 if fout else 0)
