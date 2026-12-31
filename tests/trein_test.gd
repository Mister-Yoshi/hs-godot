extends SceneTree
## Elke HS-trein: neerzetten, deuren, cabine, lopen van voor naar achter (ook over de trap), zitten, rijden en ruilen in het Technicentre.
var fout := 0
func ok(a: bool, t: String) -> void:
	print(("ok   " if a else "FOUT ") + t)
	if not a: fout += 1

func _initialize() -> void:
	var s = load("res://scenes/gewest.tscn").instantiate()
	root.add_child(s)
	await process_frame
	var r = s.get_node("Rijden")
	var t = r.trein
	var w = r.rijweg
	var lp = s.find_child("Lopen", true, false)
	r.bericht('{"hs3d":"ready"}')
	for k in t.SOORTEN.keys() + ["nimbus"]:
		if k == "nimbus" and t.soort == "nimbus":
			continue
		w._soort(k)
		r.pos = float(r.haltes[0]["x"]) + r.kopmaat()
		r.zet_trein(r.pos)
		var L: float = t.STEL
		ok(t._bak.size() == t.N and not t.deuren.is_empty() and absf(r.trein_lengte - L) < 0.01, "%s: %d rijtuigen, %d deuren, %d zitplaatsen, %.1f m" % [k, t.N, t.deuren.size(), t.zitplekken.size(), L])
		var c: Dictionary = r.cabine._cab
		ok(c.has(1) and c.has(8) and c[1]["dmi"] and c[8]["dmi"] and c[1]["hendel"] and c[8]["hendel"], k + ": twee cabines met DMI en hendel")
		ok(r._bericht()["train"] == k, k + ": de DMI krijgt deze trein")
		if k == "nimbus":
			continue
		var bij := 0
		for d in t.deuren:
			if d["hs"].is_empty(): fout += 1
			if t.perron(d): bij += 1
		ok(bij > 0 and bij <= t.deuren.size() / 2 + 1, k + ": %d deuren aan het perron" % bij)
		# lopen: vul de vloerkaart vanaf elke perrondeur en vanaf de cabine; waar kom je niet?
		var gezien := {}
		var rij := []
		for nr in [1, t.N]:
			var cd: Vector3 = t._sta_bij(t.H["rijtuigen"][0]["xb"] + 0.55 if nr == 1 else L - t.H["rijtuigen"][0]["xb"] - 0.55, 0.0, t.VLOER, 1.0 if nr == 1 else -1.0)
			if not t.H["rijtuigen"][0]["mot"]: rij.append(cd)
			else: break
		if rij.is_empty():
			rij.append(t._sta_bij(t.H["rijtuigen"][1]["x"] + 4.0, 0.0, t.VLOER))
		var eind: Vector3 = rij[-1] if rij.size() > 1 else Vector3(t.H["rijtuigen"][t.N - 1]["x"] - 4.0, 0, t.VLOER)
		rij = [Vector3(snappedf(rij[0].x, 0.1), snappedf(rij[0].y, 0.1), rij[0].z)]
		for q in t.tussen: q["open"] = 1.0
		while rij:
			var p: Vector3 = rij.pop_back()
			for u: Vector3 in [Vector3(0.1, 0, 0), Vector3(-0.1, 0, 0), Vector3(0, 0.1, 0), Vector3(0, -0.1, 0)]:
				var q := p + u
				if absf(q.y) > 1.44 or t.vast(q): continue
				var h: float = t.vloer_bij(q.x, q.y, q.z, 1)
				if is_nan(h): h = t.VLOER
				q.z = h
				var sl := Vector3i(roundi(q.x * 10), roundi(q.y * 10), roundi(q.z * 2.5))
				if gezien.has(sl): continue
				gezien[sl] = true
				rij.append(q)
		var ver := 0.0
		var hoog := 0.0
		for g in gezien:
			ver = maxf(ver, g.x * 0.1); hoog = maxf(hoog, g.z * 0.4)
		ok(ver > eind.x - 1.5, k + ": door de hele trein lopen tot %.0f van %.0f m (vloer tot %.1f m hoog)" % [ver, eind.x, hoog])
		var dicht := 0
		for d in t.deuren:
			var v: Vector2 = t.trein_maat(d["r"], d["c"], d["e"] * 1.1)
			var raak := false
			for dx in range(-5, 6):
				for dy in range(-4, 3):
					for z in range(0, 7):
						if gezien.has(Vector3i(roundi(v.x * 10) + dx, roundi(v.y * 10) + dy, z)): raak = true
			if not raak: dicht += 1
		ok(dicht == 0, k + ": alle deuren vanbinnen te bereiken (%d niet)" % dicht)
		var zit := 0
		for z in t.zitplekken:
			var raak := false
			for dx in range(-12, 13):
				for dy in range(-12, 13):
					if raak or dx * dx + dy * dy > 144: continue
					for gz in range(roundi((z[5] - 0.5) * 2.5), roundi((z[5] + 0.5) * 2.5) + 1):
						if gezien.has(Vector3i(roundi(z[0] * 10) + dx, roundi(z[1] * 10) + dy, gz)): raak = true
			if raak: zit += 1
		ok(zit == t.zitplekken.size() and t.zitplekken.size() > 90, k + ": %d van %d stoelen te bereiken" % [zit, t.zitplekken.size()])
		# opstaan, door de cabinedeur, en terug op de bok
		for nr in [1, 8]:
			t.neem_plaats(nr, r.cabine.bok)
			var a: Vector3 = t.achter_bok()
			ok(t.bij_bok(a) == nr and not t.vast(a + Vector3(0, 0, 0.02)) and (t.cabine(a) or t._hoog()) and t.hendel_greep() != null, k + ": opstaan van bok %d, %s" % [nr, a])
			if t._hoog(): continue
			var b = t.cabinedeur(a)
			ok(b != null and t.cabinedeur(b) != null and t.bij_bok(t.cabinedeur(b)) == nr, k + ": cabinedeur heen %s en terug" % b)
		t.neem_plaats(1, r.cabine.bok)
		if t.elektrisch():
			t.stroomafnemers(1.0)
			t.stroomafnemers(0.0)
	# HSL: een trein zonder HCTS mag er niet op
	w._soort("icmm")
	var mis := 0
	for a in w.g.st:
		for b in w.g.st:
			for d in w.g.delen(a, b):
				for i in range(1, d.size()):
					if not "tc" in d and w.g.vak(d[i - 1], d[i])["hsl"]: mis += 1
	ok(mis == 0, "ICMm krijgt nooit een rijweg over de HSL")
	ok(not w.g.delen(w.plaats, "s41").is_empty(), "ICMm kan wel over het gewone net")
	w._soort("nimbus")
	r.pos = float(r.haltes[0]["x"])
	ok(w.materieel(1) and t.soort == "tgvr" and w.materieel(-1) and t.soort == "nimbus", "M kiest de volgende en vorige trein")
	print("alles goed" if fout == 0 else "%d FOUTEN" % fout)
	quit(1 if fout else 0)
