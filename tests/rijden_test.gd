extends SceneTree
## Test van scripts/rijden.gd zonder DMI: we spelen de berichten van de DMI na en kijken wat het script doet.
## godot --headless --path . -s res://tests/rijden_test.gd
var fout := 0
func ok(c: bool, t: String) -> void:
	print(("✓ " if c else "✗ ") + t)
	if not c: fout += 1
func toets(r, k: Key) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.pressed = true; r._unhandled_input(e)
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
	ok(r.fase == r.Fase.RIJDEN and r.verstuurd[-1] == '{"hs3d":"hold","on":0}', "Enter: vertrek (DMI laat de trein los)")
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
	print("%s" % ("alles goed" if fout == 0 else "%d fout" % fout))
	quit(fout)
