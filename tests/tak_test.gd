extends SceneTree
## Test van de aftakkingen: er staat niets op een spoor, en het land zakt nergens onder of over een ander spoor.
const Gewest := preload("res://scripts/gewest.gd")
const Kaart := preload("res://scripts/wereldkaart.gd")
const Stroom := preload("res://scripts/stroom.gd")
var fout := 0
func ok(a, t) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1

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
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
