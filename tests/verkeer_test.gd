extends SceneTree
## Test van de andere treinen (scripts/verkeer.gd): dienstregeling uit HS Net, geen botsingen, vertragingen klein, seinen.
## godot --headless --path . -s res://tests/verkeer_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
var bots := {}; var meest := 0; var uitst := 0.0; var gezien := {}; var sprong := {}; var vorig := {}; var groenst := 0; var laat := []
func punten(v, t) -> Array:
	var u := []; var l: float = t["rit"]["lang"]; var n := int(l / 14.0) + 1
	for i in n + 1:
		var x: float = t["x"] - l * 0.5 + l * i / n; u.append(Vector2(x, v._y(t["s"], x)))
	return u
func kijk(v, r) -> void:
	var P := []
	for t in v.treinen:
		if t["wacht"]: continue
		gezien[t["n"].get_instance_id()] = true; if t["uitstel"] > uitst: uitst = t["uitstel"]; laat = [t["n"].name, t["s"]["soort"], t["s"].get("y0", t["s"].get("y")), t["s"]["i"], v._slot.map(func(q): return [q[0], q[1], q[2], q[3], q[4]["n"].name, q[5]])]
		P.append([t, punten(v, t)])
		var k = t["n"].get_instance_id()
		if vorig.has(k) and absf(t["x"] - vorig[k]) > 140.0: sprong[t["n"].name] = [vorig[k], t["x"]]
		vorig[k] = t["x"]
	meest = maxi(meest, P.size())
	var jij := []; for i in 15: var x: float = r.pos - i * 14.4; jij.append(Vector2(x, r.spoor_y(x)))
	P.append([null, jij])
	for i in P.size():
		for j in range(i + 1, P.size()):
			var a = P[i][1]; var b = P[j][1]
			if a[0].x > b[-1].x + 20.0 and a[-1].x > b[0].x + 20.0 and a[0].x > b[0].x + 20.0 or a[0].x < b[0].x - 20.0 and a[-1].x < b[0].x - 20.0 and a[-1].x < b[-1].x - 20.0: continue
			for p in a:
				for q in b:
					if absf(p.x - q.x) < 8.0 and absf(p.y - q.y) < 2.2:
						bots["%s / %s" % [P[i][0]["n"].name, P[j][0]["n"].name if P[j][0] else "JIJ"]] = [v.tijd() if v.has_method("tijd") else "%.0f" % (v.klok / 60.0), P[i][0]["s"]["soort"], P[j][0]["s"]["soort"] if P[j][0] else "", p, q]
	groenst = maxi(groenst, v.stroom.groen.keys().filter(func(k): return k is Array and v.stroom.groen[k]).size())
func nul() -> void: bots = {}; meest = 0; uitst = 0.0; gezien = {}; sprong = {}; vorig = {}; groenst = 0
func verslag(waar: String, minst: int) -> void:
	ok(gezien.size() >= minst - 1, "%s: %d treinen gezien, hoogstens %d tegelijk" % [waar, gezien.size(), meest])
	ok(bots.is_empty(), "%s: nergens rijden treinen door elkaar %s" % [waar, bots if bots.size() < 5 else str(bots.size(), " ", bots.keys().slice(0, 5), bots.values()[0])])
	ok(sprong.is_empty(), "%s: geen trein verspringt %s" % [waar, sprong]); ok(uitst < 1200.0, "%s: grootste vertraging %.1f minuten %s" % [waar, uitst / 60.0, laat if uitst > 1200.0 else ""])
func _initialize():
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var ro = n.get_node("Route"); var w = r.rijweg; var g = ro.gewest
	var v = w.verkeer; v.set_process(false)
	ok(v.plan.size() > 100, "%d stellen op een dag langs Rutledge Centraal en Rutledge Airport" % v.plan.size())
	ok(v.treinen.size() >= 2, "om 07:42 staan of rijden er %d treinen: %s" % [v.treinen.size(), v.treinen.map(func(t): return t["n"].name)])
	# elke rit komt op tijd aan
	var mis := []
	for p in v.plan:
		for s in p["stukken"]:
			if s["soort"] == "vak":
				var a = v._waar(s, s["t0"]).x; var b = v._waar(s, s["t1"]).x
				if absf(a - s["x0"]) > 1.0 or absf(b - s["x1"]) > 1.0 or s.get("vmax", 40.0) * 3.6 > 330.0: mis.append([p["l"], s["t0"] / 60.0, a, b, s])
	ok(mis.is_empty(), "elke tegenligger rijdt van stop naar stop in de tijd van HS Net %s" % [mis.slice(0, 1)])
	# een uur in Rutledge Centraal staan
	nul(); for i in 3600 * 4: v.stap(0.25); if i % 4 == 0: kijk(v, r)
	verslag("Rutledge Centraal, een uur", 20); ok(groenst >= 1, "vertrekseinen gaan op groen (%d tegelijk)" % groenst)
	var hb = v.treinen.filter(func(t): return t["s"]["soort"] == "staat")
	if hb.size(): ok(ro.stroom.wereld.vast(hb[0]["x"], hb[0]["s"]["y"], 0.0), "tegen een andere trein loop je aan")
	# zelf rijden naar Rutledge Airport, met verkeer
	w.vraag("s7"); w._process(3.0); v = w.verkeer; v.set_process(false); nul(); r.fase = r.Fase.RIJDEN; var vs := 0.0; var doel: float = r.haltes[1]["x"]
	while r.pos < doel - 1.0:
		var d: float = doel - r.pos; vs = minf(minf(vs + 0.7 * 0.25, 44.0), sqrt(2.0 * 0.7 * maxf(d, 0.1))); r.v = vs * 3.6; r.pos += maxf(vs, 0.5) * 0.25; r.zet_trein(r.pos); v.stap(0.25); kijk(v, r)
	verslag("rit naar Rutledge Airport", 6)
	r.v = 0.0; r.fase = r.Fase.INSTAPPEN; r._naar_halte(2); w.plaats = "qmx50o550"; w.sp = 10
	nul(); for i in 2400 * 4: v.stap(0.25); if i % 4 == 0: kijk(v, r)
	verslag("Rutledge Airport, 40 minuten", 15)
	# over de HSL naar Adlersbrunn Centraal
	nul(); r.fase = r.Fase.RIJDEN; doel = r.haltes[2]["x"]; vs = 0.0
	while r.pos < doel - 1.0:
		var d: float = doel - r.pos; vs = minf(minf(vs + 0.7 * 0.25, 120.0), sqrt(2.0 * 0.7 * maxf(d, 0.1))); r.v = vs * 3.6; r.pos += maxf(vs, 0.5) * 0.25; r.zet_trein(r.pos); v.stap(0.25); kijk(v, r)
	verslag("rit over de HSL", 4)
	r.v = 0.0; r.fase = r.Fase.INSTAPPEN; nul(); var t0 := Time.get_ticks_usec(); for i in 1800 * 4: v.stap(0.25); if i % 4 == 0: kijk(v, r)
	verslag("Adlersbrunn Centraal, een half uur", 10)
	t0 = Time.get_ticks_usec(); for i in 600: v.stap(1.0 / 60.0)
	print("  rekentijd per beeld: %.2f ms bij %d treinen" % [(Time.get_ticks_usec() - t0) / 600000.0, v.treinen.size()])
	print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout)); n.free(); await process_frame; quit(fout)
