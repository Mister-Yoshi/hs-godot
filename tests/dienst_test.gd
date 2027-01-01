extends SceneTree
## Een dienst overnemen: meerijden met de machinist, en zelf rijden. De DMI wordt nagespeeld door de berichten die hij stuurt (de echte: tools/test/rit_echt.mjs).
var fout := 0
func ok(a: bool, t: String) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate()
	root.add_child(n)
	await process_frame
	var r = n.get_node("Rijden"); var t = n.get_node("Trein"); var l = n.get_node("Lopen"); var w = r.rijweg; var D = w.dienst
	w.verkeer.set_process(false); D.set_process(false); l.set_process(false); w.set_process(false)
	r.bericht('{"hs3d":"ready"}')
	l.uitstappen()
	var soorten := {}
	var route := func(): r.bericht('{"hs3d":"route","stops":[]}')
	var dmi := func(pos, v, on := 1): r.bericht(JSON.stringify({"hs3d": "st", "v": v, "pos": pos, "on": on, "cab": {"t": "", "v": 160, "c": "g"}, "pp": 1, "vs": 3, "lvl": "HTC", "lv": 0.6, "auto": 1}))
	# alle diensten die nu in Rutledge Centraal staan, en later op de dag
	for uur in [7.7, 8.1, 12.3, 17.6, 21.2]:
		w.zet_klok(uur * 3600.0); w.verkeer.set_process(false)
		for tr in w.verkeer.treinen.duplicate():
			if tr["s"]["soort"] != "staat" or tr["s"]["i"] != 0: continue
			var d: Dictionary = D.bij(Vector3(tr["x"], float(tr["s"]["y"]) + 2.4, 0.65))
			if not d.has("pad"): continue
			soorten[tr["rit"]["mt"]] = d["pad"].size()
	ok(soorten.size() >= 4, "diensten om over te nemen in Rutledge Centraal: %s" % soorten)
	for zelf in [false, true]:
		w.zet_klok(7.72 * 3600.0); w.verkeer.set_process(false)
		var gedaan := {}
		for tr in w.verkeer.treinen.duplicate():
			if tr["s"]["soort"] != "staat" or tr["s"]["i"] != 0 or gedaan.has(tr["rit"]["mt"]): continue
			var y: float = tr["s"]["y"]
			l.te_voet = true; r.te_voet = true
			l.plek = Vector3(tr["x"] + 20.0, y + 2.4, 0.65); l._zit = []
			if n.get_node("Route").wereld.hoogte(l.plek.x, l.plek.y, 0.9) < 0.5: l.plek.y = y - 2.4
			var d: Dictionary = D.bij(l.plek)
			if not d.has("pad"): continue
			gedaan[tr["rit"]["mt"]] = true
			var sp: int = tr["s"]["sp"]; var vi: int = tr["rit"]["vi"]
			if zelf: ok(l.kies_trein(1) and not l.te_voet, "%s: zelf rijden, je zit op de bok" % d["lijn"])
			else: ok(l.gebruik() == "meerijden", "%s naar %s: meerijden" % [d["lijn"], d["naar"]])
			w.verkeer.set_process(false)
			ok(t.soort == tr["rit"]["mt"] and w.sp == sp and w.actief and D.auto == (not zelf) and not w.verkeer.treinen.any(func(q): return q["rit"]["vi"] == vi), "%s op spoor %d, %s, en de ander is weg" % [t.soort, sp, "twee stellen" if r.dubbel else "een stel"])
			ok(absf(r.spoor_y(r.pos - r.lang() * 0.5) - w.route.R["stations"][0]["ys"][sp - 1]) < 0.05, "hij staat op zijn spoor")
			ok(r.haltes.size() >= 2 and r.haltes[-1]["id"] == (w.delen[0][0] if w.delen else w.doel) and w.plantijd(r.haltes.size() - 1) != "", "haltes: %s, aankomst %s" % [r.haltes.map(func(h): return "%s %d" % [h["naam"], h["sp"]]), w.plantijd(r.haltes.size() - 1)])
			route.call()
			if zelf: continue
			l._process(0.016)
			ok(t.binnen(l.in_trein()) and not t.vast(l.in_trein() + Vector3(0, 0, 0.02)), "je staat in de trein: %s" % t.plaatsnaam(l.in_trein()))
			# wachten tot het vertrek
			for i in 10: D._process(1.0); t._process(0.5)
			ok(t.deuren_open() > 0, "deuren open aan het perron: %d" % t.deuren_open())
			ok(r.fase == r.Fase.INSTAPPEN, "hij wacht op de vertrektijd: " + r.melding.text)
			ok(D.vooruit(), "J: " + r.melding.text); w.verkeer.set_process(false)
			if t.H.is_empty() == false or true: l._process(0.016); ok(t.binnen(l.in_trein()), "nog steeds binnen")
			w.verkeer.klok += 20.0
			for i in 40: D._process(1.0); t._process(0.3)
			if r.fase == r.Fase.INSTAPPEN: w.verkeer.treinen.clear(); w.verkeer._slot.clear(); D._process(1.0)
			ok(r.fase == r.Fase.DEUREN, "deuren dicht: " + r.melding.text)
			r._process(2.6)
			ok(r.fase == r.Fase.RIJDEN, "weg")
			var q0: Vector3 = l.in_trein()
			for i in 200: dmi.call(i * 10.0, 120.0); l._process(0.016)
			ok(l.in_trein().distance_to(q0) < 0.05 and absf(l.plek.x - r.pos) < 420.0 and r.hendel == 60, "je rijdt mee, 2 km verder op dezelfde plek in de trein (%.2f m)" % l.in_trein().distance_to(q0))
			ok(l.kan_uit() == false and t.reizigersdeur(l.in_trein()) == null or not t.reizigersdeur(l.in_trein())["vrij"], "de deuren zijn onderweg niet vrij")
			D.zet_auto(false); dmi.call(2000.0, 0.0, 0)
			r.fase = r.Fase.INSTAPPEN; w.nieuw() if w.has_method("nieuw") else null
			break
	print("alles goed" if fout == 0 else "%d FOUT" % fout)
	quit(1 if fout else 0)
