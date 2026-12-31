extends SceneTree
## Test van de vrije camera (scripts/kijken.gd): vliegen, meerijden, loslaten, en de trein blijft te besturen.
var fout := 0
func ok(a, t) -> void:
	print(("✓ " if a else "✗ ") + t)
	if not a: fout += 1
func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate(); root.add_child(n); await process_frame
	var r = n.get_node("Rijden"); var k = n.get_node("Kijken"); var l = n.get_node("Lopen"); var ro = n.get_node("Route"); r.rijweg.verkeer.set_process(false)
	var druk := func(c): var e = InputEventKey.new(); e.keycode = c; e.pressed = true; k._input(e); k._unhandled_input(e) if not k.vrij or c != KEY_C else null
	k.vlieg(true); ok(k.vrij and root.get_camera_3d() == k._cam and k.mee, "C: vrije camera, rijdt mee")
	var t0 = k._trein(); var af0 = k._cam.global_position.distance_to(t0.origin); ok(af0 < 160.0, "begint bij de kop van de trein (%.0f m)" % af0)
	r.pos = 1300.0; r.zet_trein(1300.0); ro.stroom._ruim(); ro.stroom.meteen(); k._process(0.02); ok(absf(k._cam.global_position.distance_to(k._trein().origin) - af0) < 0.1, "en blijft bij de trein")
	for i in 100: k.vlieg_stap(k._cam.global_position, k._trein(), Vector3(0, 20, 0), 0.05)
	ok(k._cam.global_position.y > 60.0, "omhoog vliegen (%.0f m)" % k._cam.global_position.y)
	k.mee = false; var w0 = k._w.duplicate(); r.pos = 5200.0; r.zet_trein(5200.0); k._process(0.02); ok(absf(k._w[0] - w0[0]) < 2700.0 and k._cam.global_position.distance_to(k._trein().origin) < 2700.0, "los: blijft staan, maar niet buiten de wereld")
	r.pos = 5400.0; w0 = k._w.duplicate(); r.zet_trein(5400.0); k._snel = Vector3.ZERO; ro.stroom.O = ro.stroom.baan.plek(5400.0); k._w = [ro.stroom.O[0] + 50.0, ro.stroom.O[1], 20.0]; k._process(0.0); ok(absf(k._cam.global_position.x - 50.0) < 0.01, "ook als de oorsprong van de wereld verschuift")
	for i in 100: k.vlieg_stap(k._cam.global_position, k._trein(), Vector3(0, -60, 0), 0.05)
	ok(k._cam.global_position.y > 0.2, "niet door de grond"); ok("vliegen" in k.hint(), "uitleg: " + k.hint())
	k.vlieg(false); ok(not k.vrij and root.get_camera_3d() == n.get_node("Trein").find_child("Bok", true, false), "terug op de bok")
	print("alles goed" if fout == 0 else "%d fout" % fout); quit(fout)
