extends SceneTree
## Test van de open wereld (scripts/wereldkaart.gd): sluit alles, liggen de aftakkingen goed, en hoort elk stuk rit bij een strook?
const Gewest := preload("res://scripts/gewest.gd")
const Kaart := preload("res://scripts/wereldkaart.gd")
var fout := 0
func ok(a, t) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

func af(p, q) -> float:
	return sqrt(pow(p[0] - q[0], 2) + pow(p[1] - q[1], 2))

func _initialize() -> void:
	var g = Gewest.lees(JSON.parse_string(FileAccess.get_file_as_string("res://data/gewest-rutledge.json")))
	var t0 := Time.get_ticks_msec()
	var k = Kaart.new(g)
	print("  kaart in %d ms: %d stroken, %d stukken" % [Time.get_ticks_msec() - t0, k.stroken.size(), k.stukken.size()])
	# elk baanvak begint en eindigt precies op zijn stations, in beide richtingen
	var m := 0.0; var h := 0.0
	for v in g.D["vakken"]:
		for r in [[v["a"], v["b"]], [v["b"], v["a"]]]:
			var e = k.baan(r[0], r[1]).plek(v["len"], 0.0); var n = k._neus(r[1], int(g.st[r[1]]["kant"][r[0]])); var a = k._neus(r[0], int(g.st[r[0]]["kant"][r[1]]))
			m = maxf(m, af(e, [n[0] + cos(n[2]) * -202.0 - sin(n[2]) * -4.5, n[1] + sin(n[2]) * -202.0 + cos(n[2]) * -4.5])); m = maxf(m, af(a, k.baan(r[0], r[1]).plek(0.0)))
			h = maxf(h, absf(wrapf(e[2] - n[2] - PI, -PI, PI)))
	ok(m < 0.002 and h < 1e-6, "alle %d baanvakken sluiten op hun stations (%.2f mm)" % [g.D["vakken"].size(), m * 1000.0])
	# aftakkingen
	var n := 0; var ver := 0.0; var los := INF
	for a in g.st:
		if a == "tc": continue
		for b in g.buren(a):
			if g.tak(a, b) == 0: continue
			n += 1; var t = k.aftak(a, b); var p = t["pts"]
			ver = maxf(ver, maxf(absf(p[0][0][1]), absf(p[1][0][1] + 4.5))); los = minf(los, minf(absf(p[0][-1][1]), absf(p[1][-1][1])))
			for e in k.takken(a, b):
				if e["pts"][0][-1][1] * p[0][-1][1] < 0.0: ok(true, "%s: links en rechts een aftakking" % g.st[a]["naam"])
	ok(n > 8 and ver < 0.01 and los > 14.0, "%d aftakkingen beginnen op het hoofdspoor en eindigen los (%.0f m opzij)" % [n, los])
	# elke rit ligt overal op precies één strook, en die ligt daar ook echt
	var mis := []; var teller := 0; var gezien := {}
	for r in g.D["routes"]:
		var ids: PackedStringArray = r.split(">")
		for dl in g.delen(ids[0], ids[1]):
			var R = g.rit(dl, 1); var b = k.rit(R); var on = k.onder(R); var x := -1500.0
			while x < R["lengte"] + 1500.0:
				var q = on.filter(func(o): return x >= o["a"] and x < o["b"]); teller += 1
				if q.size() != 1: mis.append([r, x, q.size()]); x += 333.0; continue
				var s = k.stroken[q[0]["strook"]]; gezien[q[0]["strook"]] = true
				var xh: float = x - q[0]["dx"] if not q[0]["om"] else q[0]["dx"] - 202.0 - x
				if xh < s["van"] - 0.01 or xh > s["tot"] + 0.01: mis.append([r, x, "buiten", xh, s["van"], s["tot"]])
				var d = af(b.plek(x, 1.0), s["baan"].plek(xh, 1.0 if not q[0]["om"] else -5.5))
				if d > (50.0 if q[0]["schuin"] else 0.01): mis.append([r, x, d])
				x += 333.0
	ok(mis.is_empty(), "elke meter van %d ritten ligt op één strook (%d punten) %s" % [g.D["routes"].size(), teller, str(mis.slice(0, 4))])
	ok(k.stroken.keys().filter(func(q): return not q.begins_with("kop") and not gezien.has(q)).is_empty(), "elk baanvak wordt door een route bereikt " + str(k.stroken.keys().filter(func(q): return not gezien.has(q))))
	# seinen: elk vertreksein van een rit staat ook op de kaart
	var ids := {}
	for q in k.stroken:
		var s = k.inhoud(q)
		for w in [[s["R"], false], [s["T"], true]]:
			for z in w[0]["seinen"]:
				var x: float = z["x"] if not w[1] else s["L"] - 202.0 - z["x"]
				if z["soort"] != "etcs" and x >= s["van"] and x < s["tot"]: ids[z.get("id", str(z))] = ids.get(z.get("id", str(z)), 0) + 1
	print("  dubbel: ", ids.keys().filter(func(q): return ids[q] > 1))
	var weg := {}
	for v in g.D["vakken"]:
		for r in [[v["a"], v["b"]], [v["b"], v["a"]]]:
			var a0: float = k.aftak(r[0], r[1])["j"] if g.tak(r[0], r[1]) != 0 else -400.0; var a1: float = v["len"] - (202.0 + k.aftak(r[1], r[0])["j"] if g.tak(r[1], r[0]) != 0 else -200.0)
			for z in g.rit(r, 1)["seinen"]:
				if z["soort"] == "blok" and (z["x"] < a0 or z["x"] > a1): continue   # rijdt daar nog over het rechte stuk
				if z["x"] > -400.0 and z["x"] < v["len"] + 200.0 and z["soort"] != "etcs" and not ids.has(z["id"]): weg[z["id"]] = z["x"]
	ok(weg.is_empty() and ids.values().max() == 1, "%d seinen op de kaart, elk sein van een rit staat er één keer %s" % [ids.size(), str(weg)])
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
