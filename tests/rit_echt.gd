extends SceneTree
## Hele ritten met de ECHTE DMI (tools/test/rit_echt.mjs start hem in een browser en verbindt via TCP). Je stapt als reiziger in, de machinist rijdt.
##   HS_POORT=…  HS_RIT=flirt@7.72  (soort@uur, of tc = naar het Technicentre en terug)
class Brug extends Control:
	var tcp := StreamPeerTCP.new()
	func eval(s: String) -> void:
		tcp.put_data((s.replace("\n", " ") + "\n").to_utf8_buffer())

var fout := 0
var b: Brug
var rest := ""
var r; var t; var l; var w; var D
func ok(a: bool, q: String) -> void:
	print(("✓ " if a else "✗ ") + q)
	if not a: fout += 1

func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate()
	root.add_child(n)
	await process_frame
	r = n.get_node("Rijden"); t = n.get_node("Trein"); l = n.get_node("Lopen"); w = r.rijweg; D = w.dienst
	b = Brug.new()
	b.tcp.connect_to_host("127.0.0.1", int(OS.get_environment("HS_POORT")))
	while b.tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		b.tcp.poll(); await process_frame
	root.add_child(b)
	r.webview = b
	while not r.klaar:
		_lees(); await process_frame
	var keus := OS.get_environment("HS_RIT").split("@")
	if keus[0] == "tc": await _tc()
	else: await _dienst(keus[0], float(keus[1]))
	print("alles goed" if fout == 0 else "%d FOUT" % fout)
	b.tcp.disconnect_from_host()
	quit(1 if fout else 0)

func _lees() -> void:
	b.tcp.poll()
	var k: int = b.tcp.get_available_bytes()
	if k > 0:
		rest += b.tcp.get_utf8_string(k)
		var d := rest.split("\n")
		rest = d[-1]
		for i in d.size() - 1: r.bericht(d[i])

func _dienst(mt: String, uur: float) -> void:
	l.uitstappen()
	var ding := {}
	for stap in 30:            # zoek vanaf dit uur de eerste die hier klaarstaat
		ding = _zoek(mt, uur + stap * 0.05)
		if ding.has("pad"): break
	ok(ding.has("pad"), "een %s om %.2f uur" % [mt, uur])
	if not ding.has("pad"): return
	ok(l.neem_dienst(false), "%s naar %s, pad %s" % [ding["lijn"], ding["naar"], ding["pad"].map(func(q): return w.naam(q))])
	await _rijd(3000)
	ok(w.plaats == ding["pad"][-1], "aangekomen in %s" % w.naam(w.plaats))

func _zoek(mt: String, uur: float) -> Dictionary:
	w.zet_klok(uur * 3600.0)
	var ding := {}
	for tr in w.verkeer.treinen:
		if tr["rit"]["mt"] == mt and tr["s"]["soort"] == "staat" and tr["s"]["i"] == 0:
			for dy in [2.4, -2.4]:
				l.plek = Vector3(tr["x"], float(tr["s"]["y"]) + dy, 0.65)
				ding = D.bij(l.plek)
				if ding.has("pad") and ding["t"]["rit"]["mt"] == mt and (OS.get_environment("HS_HSL") == "" or w.g.vak(ding["pad"][0], ding["pad"][1])["hsl"] or ding["pad"].size() > 2 and w.g.vak(ding["pad"][1], ding["pad"][2])["hsl"]): break
				ding = {}
		if ding.has("pad"): break
	return ding

func _tc() -> void:
	w.spoor_keus = 3; w.scherm.kies = "tc"
	ok(w.vraag("tc"), "rijweg naar het Technicentre"); D.zet_auto(true)
	await _rijd(700)
	ok(w.plaats == "tc", "in het Technicentre: " + r.melding.text)
	w.scherm.kies = "s2"; w._keus_voor = "s2"; w.spoor_keus = 5
	ok(w.vraag("s2"), "en terug naar spoor 5")
	await _rijd(900)
	ok(w.plaats == "s2" and w.sp == 5, "terug in Rutledge Centraal: " + r.melding.text)

## De machinist laten rijden tot het eind van de rijweg.
func _rijd(sec: float) -> void:
	Engine.time_scale = 10.0
	var eb := false
	var mx := 0.0
	var halte: String = w.plaats
	var t0 := Time.get_ticks_msec()
	var binnen := true
	var radio := 0
	var wr: String = w.radio
	var melding := ""
	while Time.get_ticks_msec() - t0 < sec * 1000.0 / 4.0:
		_lees()
		await process_frame
		if r.melding.text != melding:
			melding = r.melding.text
			if OS.get_environment("HS_PRAAT") != "" and r.v < 1.0: print("     ", w.tijd(), " ", melding)
			if melding.contains("VOORBIJ") or melding.contains("fout") or melding.contains("Nog niet langs"): print("   ", melding)
		if r.noodrem and not eb:
			eb = true
			print("   NOODREM bij ", roundi(r.pos), " m, ", roundi(r.v), " km/h, cab ", r.cab_v, " ", r.niveau)
		mx = maxf(mx, r.v)
		if w.radio != wr: wr = w.radio; radio += 1
		if l.te_voet and r.v > 5.0 and not t.binnen(l.in_trein()): binnen = false
		if r.fase == r.Fase.INSTAPPEN and not w.wacht_kop: D.vooruit()
		if w.plaats != halte:
			halte = w.plaats
			var i: int = w._hier()
			var h: Dictionary = r.haltes[i]
			var af: float = r.pos - r.kopmaat() - float(h["x"])
			var p = D.tijden.get(halte)
			print("   %s  %s spoor %d: %+.0f m van het midden, %s%s, deuren vrij %d" % [w.tijd(), w.naam(halte), w.sp, af, "dienst %s" % D.klokt(p[0]) if p else "vrij", "" if r.langs_perron(r.pos, h) or halte == "tc" else " NIET LANGS HET PERRON", t.deuren.filter(func(d): return t.perron(d)).size()])
			if absf(af) > 45.0 and halte != "tc": fout += 1; print("✗ te ver van het midden")
		if not w.actief and w._tel <= 0.0: break
	Engine.time_scale = 1.0
	ok(not w.actief, "de rijweg is uitgereden (%d s echt, hoogstens %d km/h, %d keer radiowissel)" % [(Time.get_ticks_msec() - t0) / 1000, roundi(mx), radio])
	ok(not eb, "zonder noodrem")
	ok(binnen, "je bleef de hele rit in de trein")
