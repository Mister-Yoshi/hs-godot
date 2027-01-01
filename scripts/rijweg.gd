extends Node
## HS Godot: vrij rijden in het gewest. Met de GSM-R (T) vraag je de verkeersleiding een rijweg naar elk station; hij geldt in één keer tot het eind.
## De route en de lijnen komen uit HS Net (scripts/gewest.gd), de DMI rijdt elk stuk van station tot station. Moet je ergens kopmaken,
## dan loop je naar de andere cabine en gaat de rijweg vanaf daar verder. Bij de HSL hoort een radiowissel: een andere verkeersleiding.

const Gsmr := preload("res://scripts/gsmr.gd")

var meld := "HST 151"         # hoe jouw trein zich meldt (trein.gd, SOORTEN)
var rijden
var trein
var route
var g                         # gewest.gd
var plaats := ""              # station waar je bent (of het laatste waar je was)
var sp := 0
var kop1 := 1                 # welke kant rijtuig 1 op wijst, in de vaste ligging van dit station
var delen: Array = []         # wat er na deze rit nog komt (steeds na kopmaken)
var doel := ""
var actief := false           # er ligt een rijweg
var wacht_kop := false        # rijweg ligt, maar je zit in de verkeerde cabine
var radio := "Rutledge"       # met welke verkeersleiding je verbonden bent
var radio_moet := "Rutledge"
var log: Array = []           # [wie ("vl", "ik", "sys"), tekst]
var scherm: Control
var _vp: SubViewport
var _groot: TextureRect
var _tel := 0.0
var _straks := Callable()
var _sein_aan := -1
var verkeer: Node3D          # de andere treinen (scripts/verkeer.gd)
var dag                       # zon, lucht en lampen (scripts/dag.gd)
var klok := 27720.0           # 07:42, daarna loopt de tijd gewoon door
const VLOOT := {2: ["nimbus", 2], 4: ["nimbus", 3], 5: ["icng", 1], 6: ["mr08", 1], 7: ["tgvd", 1]}      # wat er bij het begin in het Technicentre staat
var vloot := VLOOT.duplicate(true)       # spoor in het Technicentre -> [soort, nummer]
var stel := 1                 # nummer van jouw trein
var spoor_keus := 0           # gekozen spoor, in het Technicentre of aan het perron
var parkeer: Node3D           # de geparkeerde treinen (scripts/vloot.gd)
var _treinen := {}
var dienst                    # diensten van HS Net en de automatische machinist (scripts/dienst.gd)
var _stop := ""               # hoe netjes je stopte, voor de volgende melding


func begin(r) -> void:
	rijden = r
	trein = r.trein
	route = trein.route
	g = route.gewest
	radio = g.D["gewest"]
	radio_moet = radio
	plaats = g.D["begin"]["station"]
	sp = int(g.D["begin"]["spoor"])
	kop1 = g.kant(plaats, route.R["pad"][1])
	var pad: String = String(route.route_bestand).replace("gewest-", "verkeer-")
	if FileAccess.file_exists(pad):
		_treinen = JSON.parse_string(FileAccess.get_file_as_string(pad))
	dienst = preload("res://scripts/dienst.gd").new()
	dienst.name = "Dienst"
	dienst.w = self
	add_child(dienst)
	_verkeer()
	dag = preload("res://scripts/dag.gd").new()
	dag.name = "Dag"
	add_child(dag)
	dag.begin(self)
	_plan_tijden()
	var vb = preload("res://scripts/vertrekbord.gd").new()
	vb.name = "Vertrekborden"
	add_child(vb)
	vb.begin(self)
	_vp = SubViewport.new()
	_vp.size = Vector2i(800, 600)
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	scherm = Gsmr.new()
	scherm.baas = self
	scherm.size = Vector2(800, 600)
	_vp.add_child(scherm)
	if rijden.cabine:
		rijden.cabine.gsmr_beeld(_vp.get_texture())
	if rijden.scherm:
		_groot = TextureRect.new()
		_groot.texture = _vp.get_texture()
		_groot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_groot.visible = false
		_groot.gui_input.connect(_muis)
		rijden.scherm.add_child.call_deferred(_groot)


# ---------- wat het scherm laat zien ----------

func open() -> bool:
	return _groot != null and _groot.visible


func toon(aan: bool) -> void:
	if _groot:
		_groot.visible = aan
	scherm.queue_redraw()


## Mag de trein weg?
func vrij() -> bool:
	return actief and not wacht_kop and radio == radio_moet


func naam(id: String) -> String:
	return g.st[id]["naam"]


## De route van waar je bent naar een station: [pad, km, moet je eerst kopmaken?]
func bekijk(naar: String) -> Dictionary:
	var d: Array = g.delen(plaats, naar)
	if d.is_empty():
		return {}
	var pad: Array = d[0].duplicate()
	for q in d.slice(1):
		pad.append_array(q.slice(1))
	return {"pad": pad, "km": g.afstand(pad) / 1000.0, "kop": _voor(d[0]) != trein.bezet, "delen": d}


## De andere treinen langs deze rit.
func _verkeer() -> void:
	var laat := {}                # wie te laat was, blijft te laat
	if verkeer:
		klok = verkeer.klok
		for t in verkeer.treinen:
			if t["uitstel"] > 0.5:
				laat[t["rit"]["vi"]] = t["uitstel"]
		route.stroom.wereld.verkeer = null
		verkeer.free()
	if _treinen.is_empty() or route.drukte <= 0.0:
		return
	verkeer = preload("res://scripts/verkeer.gd").new()
	verkeer.name = "Verkeer"
	route.add_child(verkeer)
	verkeer.begin(rijden, route.R, _treinen, klok, laat)
	route.stroom.wereld.verkeer = verkeer
	if dag:
		verkeer.licht(dag.donker)
	_parkeer()


## De treinen in het Technicentre neerzetten.
func _parkeer() -> void:
	if parkeer:
		parkeer.free()
		parkeer = null
	if not route.R.has("extra"):
		return
	parkeer = preload("res://scripts/vloot.gd").new()
	parkeer.name = "Vloot"
	route.add_child(parkeer)
	parkeer.begin(self, route.R["extra"][0])
	route.stroom.wereld.vloot = parkeer


## Sporen waaruit je kunt kiezen als je hierheen vraagt: vrij in het Technicentre, of alle perrons als je daar vandaan komt.
func sporen(naar: String) -> Array:
	if naar == "tc":
		return range(1, g.TC_Y.size() + 1).filter(func(i): return not vloot.has(i))
	return range(1, int(g.st[naar]["n"]) + 1)


var _keus_voor := ""
func keus(naar: String) -> int:
	var b := sporen(naar)
	if b.is_empty():
		return 0
	if not spoor_keus in b:
		spoor_keus = 0
	if spoor_keus == 0 or naar != _keus_voor:      # nog niets gekozen: het spoor van HS Net
		_keus_voor = naar
		if naar == "tc" or plaats == "tc":
			spoor_keus = 3 if naar == "tc" and 3 in b else (8 if 8 in b else b[0])
		else:
			var d := bekijk(naar)
			spoor_keus = int(g.lijn(d["pad"][-2], naar)["naar"]) if d else b[0]
	return spoor_keus


func wissel_keus(naar: String, stap: int) -> void:
	var b := sporen(naar)
	if b:
		spoor_keus = b[posmod(b.find(keus(naar)) + stap, b.size())]
		scherm.queue_redraw()


## Een andere trein uit het Technicentre nemen; de jouwe blijft staan waar hij staat.
func neem_stel(sp_: int) -> bool:
	if plaats != "tc" or actief or rijden.dubbel or rijden.v > 0.5 or not vloot.has(sp_):
		return false
	var nieuw: Array = vloot[sp_]
	vloot.erase(sp_)
	vloot[sp] = [trein.soort, stel]
	stel = nieuw[1]
	_soort(nieuw[0])
	sp = sp_
	var i := _hier()
	var h: Dictionary = rijden.haltes[i]
	var y: float = g.TC_Y[sp - 1]
	h["y"] = -4.5 - y if h["om"] else y
	h["sp"] = sp
	var R: Dictionary = route.R
	var nw: Dictionary = g.rangeer(R["rang"]["erin"], R["rang"]["sp"] if R["rang"]["erin"] else sp, sp if R["rang"]["erin"] else R["rang"]["sp"])
	rijden.spoor.clear()
	for pt in nw["spoor"]:
		rijden.spoor.append(Vector2(pt[0], pt[1]))
	R["spoor"] = nw["spoor"]
	rijden.vanaf = float(h["x"]) - rijden.dmi_pos      # de nieuwe trein staat waar hij geparkeerd stond
	rijden.pos = float(h["x"]) + rijden.kopmaat()
	_stop = ""
	rijden.zeg("%s %02d op spoor %d. Stap in, en vraag met de GSM-R (T) een rijweg: het uitrijsein staat nog op rood" % [trein.SOORTEN[trein.soort][0], stel, sp])
	rijden.zet_trein(rijden.pos)
	_parkeer()
	return true


func _soort(k: String) -> void:
	trein.wissel(k)
	meld = trein.SOORTEN[k][1]
	g.meld = meld
	rijden.lijn = meld
	g.hsl = trein.SOORTEN[k][2]
	if scherm:
		rijden.cabine.gsmr_beeld(_vp.get_texture())
		scherm.queue_redraw()


## Een andere soort trein laten klaarzetten (M), op de plek van de jouwe: aan een perron of in het Technicentre, bij stilstand en zonder rijweg.
func materieel(stap := 1, soort := "") -> bool:
	if actief or rijden.v > 0.5 or rijden.dubbel:
		rijden.zeg("Een andere trein kiezen kan bij stilstand, zonder rijweg en met één stel")
		return false
	var s: Array = trein.SOORTEN.keys()
	var af: float = rijden.pos - rijden.kopmaat()
	dienst.stop()
	_soort(soort if soort != "" else s[posmod(s.find(trein.soort) + stap, s.size())])
	stel = 1
	rijden.pos = af + rijden.kopmaat()
	rijden.stopbord = float(rijden.haltes[rijden.halte].get("stop", float(rijden.haltes[rijden.halte]["x"]) + rijden.kopmaat()))
	rijden.zet_trein(rijden.pos)
	rijden.zeg("%s: %d m, %s. M = volgende trein, Shift+M = vorige, T = rijweg vragen" % [trein.SOORTEN[trein.soort][0], roundi(trein.STEL), "ook voor de HSL" if g.hsl else "niet op de HSL"])
	return true


## Wanneer hoor je waar te zijn? Vertrek over een minuut, daarna de rijtijden van HS Net met een minuut halteren.
var _plan: Array = []
func _plan_tijden() -> void:
	_plan.clear()
	if not rijden.rit.has("legs"):
		return
	if dienst.plan_tijden(_plan):
		return
	var t := ceilf(nu() / 60.0) * 60.0 + 60.0
	_plan.append(t)
	for l in rijden.rit["legs"]:
		if l.get("min") == null:
			_plan.append(NAN)
			continue
		t += float(l["min"]) * 60.0
		_plan.append(t)
		t += 60.0


## Tijd bij halte i, met de vertraging erachter als je te laat bent.
func plantijd(i: int) -> String:
	if not actief or i >= _plan.size() or is_nan(_plan[-1]):
		return ""
	var t := int(_plan[i]) % 86400
	var laat := int((nu() - _plan[i]) / 60.0) if i == rijden.halte else 0
	return "%02d:%02d%s" % [t / 3600, t / 60 % 60, " +%d" % laat if laat > 0 else ""]


## Seconden na middernacht; na middernacht telt hij tot 3 uur door (dan is de dienstregeling van die dag klaar).
func nu() -> float:
	return verkeer.klok if verkeer else klok


func zet_klok(t: float) -> void:
	klok = t + 86400.0 if t < 10800.0 else t
	if verkeer:
		verkeer.klok = klok
	_verkeer()
	_plan_tijden()


## Je springt vooruit: dan is het ook later.
func verstreken(m: float) -> void:
	if verkeer:
		verkeer.klok += m / 40.0
	_verkeer()


func tijd() -> String:
	var t := int(nu()) % 86400
	return "%02d:%02d" % [t / 3600, t / 60 % 60]


## Welke cabine moet voorop voor dit deel?
func _voor(deel: Array) -> int:
	return 1 if g.kant(deel[0], deel[1]) == kop1 else 8


## Het pad dat nog voor je ligt, voor de kaart.
func pad_nu() -> Array:
	if not actief:
		return []
	var p: Array = rijden.haltes.slice(rijden.halte - 1).map(func(s): return s["id"]) if not wacht_kop else []
	for q in delen:
		p.append_array(q.slice(1) if p else q)
	return p


func zeg(wie: String, t: String) -> void:
	log.append([wie, t])
	if log.size() > 6:
		log.pop_front()
	scherm.gesprek = true
	scherm.queue_redraw()
	if wie == "vl" and not open():
		rijden.zeg("GSM-R: %s  (T = openen)" % t)


# ---------- rijweg vragen ----------

func kan_vragen() -> bool:
	var F = rijden.Fase
	return rijden.v < 0.5 and not actief and not rijden.te_voet and rijden.fase in [F.LADEN, F.AANGEKOMEN, F.INSTAPPEN]


func vraag(naar: String) -> bool:
	if not kan_vragen() or naar == plaats or radio != radio_moet:
		return false
	var b := bekijk(naar)
	if b.is_empty():
		if not g.hsl and not g.D["routes"].get(plaats + ">" + naar, []).is_empty():
			log.clear()
			zeg("vl", "%s, naar %s kan alleen over de HSL, en daar mag een %s niet op (geen HCTS)." % [meld, naam(naar), trein.SOORTEN[trein.soort][0]])
		return false
	log.clear()
	var k := keus(naar)
	zeg("ik", "Verkeersleiding, %s in %s. Rijweg naar %s%s graag." % [meld, naam(plaats), naam(naar), ", spoor %d," % k if k else ""])
	doel = naar
	dienst.stop()
	_straks = func(): _antwoord(b)
	_tel = 1.4
	return true


func _antwoord(b: Dictionary) -> void:
	delen = b["delen"]
	actief = true
	var eerste: String = b["pad"][1]
	if "tc" in b["pad"]:
		_volgend_deel()
		zeg("vl", "%s, rijweg ingesteld naar %s, spoor %d. Rangeren, hoogstens 40.%s" % [meld, naam(doel), spoor_keus, " Eerst kopmaken: vertrek vanuit de andere cabine." if wacht_kop else ""])
		return
	var t := "%s, rijweg ingesteld naar %s" % [meld, naam(doel)]
	t += ", spoor %d." % spoor_keus if eerste == doel else ". Eerste halte %s, spoor %d." % [naam(eerste), int(g.lijn(plaats, eerste)["naar"])]
	_volgend_deel()
	t += " Eerst kopmaken: vertrek vanuit de andere cabine." if wacht_kop else " Goede reis."
	zeg("vl", t)


## Het volgende deel van de rijweg: zit je in de goede cabine, dan liggen de wissels om.
func _volgend_deel() -> void:
	wacht_kop = _voor(delen[0]) != trein.bezet
	if wacht_kop:
		return
	var mee: Array = dienst.aan_boord()
	var deel: Array = delen.pop_front()
	var nieuw := _voor(deel)
	var af: float = rijden.pos - float(rijden.haltes[_hier()]["x"]) - rijden.kopmaat()   # zoveel naast het stopbord staan we
	var om: bool = nieuw != trein.voor
	if om:
		af = -af
	trein.voor = nieuw
	var R: Dictionary = g.rangeer(deel[1] == "tc", sp, spoor_keus) if "tc" in deel else g.rit(deel, sp, spoor_keus if delen.is_empty() else 0)
	if R.has("rang"):
		R["rang"]["sp"] = sp if deel[1] == "tc" else spoor_keus
	var x0: float = R["haltes"][0]["x"] if R.has("haltes") else 0.0
	route.nieuwe_rit(R, x0 + af + rijden.kopmaat())
	rijden.zet_rit(R)
	rijden.vanaf = x0 + (af if R.has("rang") else 0.0)
	rijden.scheef = 0.0 if R.has("rang") else af
	rijden.pos = x0 + af + rijden.kopmaat()
	rijden.zet_trein(rijden.pos)
	_verkeer()
	_plan_tijden()
	_sein(0, vrij())
	rijden.hendel = 0
	dienst.weer_aan_boord(mee, om)
	if rijden.klaar:
		rijden.start()


## Bij welke halte van de rit staan we?
func _hier() -> int:
	var best := 0
	for i in rijden.haltes.size():
		if absf(rijden.haltes[i]["x"] - rijden.pos) < absf(rijden.haltes[best]["x"] - rijden.pos):
			best = i
	return best


func _sein(i: int, aan: bool) -> void:
	if rijden.haltes[i]["id"] == "tc":        # uitrijsein van het Technicentre: wit licht, voorzichtig rijden
		route.stroom.sein([100, int(rijden.haltes[i]["sp"]), not rijden.haltes[i]["om"]], aan)
		_sein_aan = i if aan else -1
		return
	var S: Array = route.R["stations"]
	var k: int = rijden.haltes[i]["i"]
	route.stroom.sein(k, aan)
	while k + 1 < S.size() and S[k + 1]["rijdt_door"]:      # waar je doorrijdt, staat het sein ook op groen
		k += 1
		route.stroom.sein(k, aan)
	_sein_aan = i if aan else -1


## De machinist gaat zitten in cabine nr.
func neem_plaats(nr: int) -> void:
	if nr != trein.bezet:
		var mee: Array = dienst.aan_boord()
		trein.neem_plaats(nr, rijden.cabine.bok)
		dienst.weer_aan_boord(mee, false)
	if actief and wacht_kop and _voor(delen[0]) == nr:
		zeg("vl", "%s, je mag vertrekken naar %s. Goede reis." % [meld, naam(delen[0][1])])
		_volgend_deel()


# ---------- onderweg (rijden.gd roept dit aan) ----------

## De DMI heeft het stuk klaargezet.
func klaar_voor_vertrek() -> void:
	var h: Dictionary = rijden.haltes[rijden.halte]
	if not vrij():
		rijden.zeg("Vertreksein rood. T = GSM-R")
	elif rijden.begin_bij > 0.5:
		rijden.zeg("Nog %.1f km tot %s. Enter = rijden" % [(rijden.stopbord - rijden.pos) / 1000.0, rijden.naar])
	else:
		rijden.zeg("%sRijweg naar %s, spoor %d. Enter = vertrek%s" % [_stop, h["naam"], int(h["sp"]), rijden._spring_uitleg()])
		_stop = ""


func rijdt() -> void:
	if rijden.fase != rijden.Fase.RIJDEN:
		return
	var i: int = rijden.halte - 1
	var weg: float = rijden.pos - rijden.haltes[i]["x"]
	if _sein_aan == i and weg > 130.0 + rijden.lang():
		route.stroom.sein(rijden.haltes[i].get("i", i), false) if rijden.haltes[i]["id"] != "tc" else _sein(i, false)
		_sein_aan = -1
	for q in route.R["stations"]:
		if q.get("rijdt_door", false) and rijden.pos > q["x"] + 130.0 + rijden.lang() and route.stroom.groen.get(int(q["i"]), false):
			route.stroom.sein(int(q["i"]), false)
	# radiowissel: bij het GSM-R-bord, 1 km voor de grens met de HSL, begint het gebied van de andere verkeersleiding
	var stuk: Dictionary = rijden.rit["legs"][i]
	var hoort: String = "HSL" if stuk["z"] > 0.0 and weg > stuk["z"] - 1000.0 and weg < stuk["len"] - stuk["z"] - 1000.0 else String(g.D["gewest"])
	if weg > 600.0 and rijden.stopbord - rijden.pos > 300.0 and hoort != radio_moet:
		radio_moet = hoort
		if hoort != radio:
			zeg("sys", "Radiowissel: je rijdt %s. Schakel over naar Verkeersleiding %s." % ["de HSL op" if hoort == "HSL" else "van de HSL af", hoort])
			rijden.zeg("RADIOWISSEL: schakel over naar Verkeersleiding %s (T, dan Enter)" % hoort)


func wissel_radio() -> void:
	if radio == radio_moet:
		return
	radio = radio_moet
	log.clear()
	zeg("ik", "Verkeersleiding %s, hier %s." % [radio, meld])
	_straks = func():
		zeg("vl", "%s, goed te horen. %s" % [meld, "Welkom op de HSL, je bestemming is %s." % naam(doel) if radio == "HSL" else "Je bestemming blijft %s." % naam(doel)])
		if rijden.fase == rijden.Fase.INSTAPPEN and vrij():
			_sein(rijden.halte - 1, true)
			klaar_voor_vertrek()
	_tel = 1.2


func aangekomen(af: float) -> void:
	var h: Dictionary = rijden.haltes[rijden.halte]
	plaats = h["id"]
	sp = int(h["sp"])
	# vaste ligging: rijd je vooruit door dit station (niet om), dan wijst de voorkant naar +1
	kop1 = (-1 if h["om"] else 1) * (1 if trein.voor == 1 else -1)
	var over: float = rijden.stopsein() - rijden.pos
	var stop := "%s, spoor %d. Gestopt %d m voor het %s.%s" % [h["naam"], sp, roundi(maxf(0.0, over)), "sein" if is_nan(h.get("eind_na", NAN)) else "stootjuk", " Netjes!" if over < 30.0 or absf(af) <= 20.0 else ""]
	if h["id"] == "tc":           # geen stopbord in het Technicentre
		stop = "%s, spoor %d. Je staat vrij van de wissels." % [h["naam"], sp]
	_stop = stop + " " if h["id"] != "tc" else ""
	rijden.hendel = 0
	rijden.stuur({"hs3d": "lv", "lv": 0.0})
	if rijden.halte < rijden.haltes.size() - 1:
		rijden._naar_halte(rijden.halte + 1)
		rijden.vanaf = float(h["x"])
		rijden.scheef = rijden.pos - rijden.kopmaat() - rijden.vanaf
		rijden.begin_bij = 0.0
		rijden.fase = rijden.Fase.INSTAPPEN
		log.clear()
		if radio == radio_moet:
			zeg("vl", "%s, je mag door naar %s, spoor %d." % [meld, rijden.haltes[rijden.halte]["naam"], int(rijden.haltes[rijden.halte]["sp"])])
		_sein(rijden.halte - 1, vrij())
		rijden.zeg(stop + " Enter = verder naar %s" % rijden.haltes[rijden.halte]["naam"] if vrij() else stop + " Sein rood: eerst de radiowissel (T, dan Enter)")
		rijden.start()
	elif not delen.is_empty():
		wacht_kop = true
		log.clear()
		zeg("vl", "%s, hier kopmaken voor %s. %s, je rijweg ligt dan klaar." % [meld, naam(doel), "Ga naar de andere kop (Enter)" if rijden.dubbel else "Loop naar de andere cabine"])
		rijden.zeg(stop + " Kopmaken: %s" % ("Enter = over het perron naar de andere kop" if rijden.dubbel else "E = opstaan, loop door de trein naar de andere cabine"))
	else:
		actief = false
		dienst.klaar()
		log.clear()
		zeg("vl", "%s, welkom in %s. Vraag een nieuwe rijweg als je verder wilt." % [meld, h["naam"]])
		rijden.zeg(stop + " T = GSM-R voor je volgende rijweg")
	scherm.kies = ""


# ---------- bediening ----------

## Toetsen op de bok. true = afgehandeld.
func toets(k: int) -> bool:
	if k == KEY_T:
		toon(not open())
		return true
	if k == KEY_Y:
		dienst.zet_auto(not dienst.auto)
		return true
	if k == KEY_J and dienst.vooruit():
		return true
	if k == KEY_M:
		materieel(-1 if Input.is_key_pressed(KEY_SHIFT) else 1)
		return true
	if k == KEY_Z:
		rijden.zeg(dag.spring(Input.is_key_pressed(KEY_SHIFT)) if rijden.v < 0.5 else "De klok verzetten kan alleen bij stilstand")
		return true
	var enter := k in [KEY_ENTER, KEY_KP_ENTER]
	if enter and wacht_kop and rijden.dubbel and not open():      # door twee stellen kun je niet lopen: je gaat over het perron
		neem_plaats(_voor(delen[0]))
		return true
	if open():
		if enter:
			scherm.enter()
			return true
		if k >= KEY_1 and k <= KEY_9:
			scherm.cijfer(k - KEY_1)
			return true
		if k in [KEY_LEFT, KEY_RIGHT] and kan_vragen() and scherm.kies != "":
			wissel_keus(scherm.kies, 1 if k == KEY_RIGHT else -1)
			return true
		if k == KEY_BACKSPACE:
			toon(false)
			return true
	elif enter and vrij() and verkeer and rijden.fase == rijden.Fase.INSTAPPEN and verkeer.blokkeert(rijden.haltes[rijden.halte - 1].get("i", rijden.halte - 1)) != "":
		rijden.zeg("Nog even wachten: %s heeft de wissels nodig" % verkeer.blokkeert(rijden.haltes[rijden.halte - 1].get("i", rijden.halte - 1)))
		return true
	elif enter and not vrij():
		rijden.zeg("Vertreksein rood: " + ("loop eerst naar de andere cabine (kopmaken)" if wacht_kop else ("eerst de radiowissel (T)" if radio != radio_moet else "vraag een rijweg met de GSM-R (T)")))
		return true
	return false


func _muis(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		scherm.klik(e.position / _groot.size * Vector2(800, 600))


## Alarmknop: noodoproep. Alles stopt, jij ook.
func alarm() -> void:
	rijden.hendel = -100
	rijden.stuur({"hs3d": "lv", "lv": -1.0})
	log.clear()
	zeg("ik", "NOODOPROEP")
	_straks = func(): zeg("vl", "Noodoproep ontvangen, alle treinen in de buurt stoppen. %s, blijf staan. Is alles veilig, dan mag je weer verder." % meld)
	_tel = 1.0


func _process(dt: float) -> void:
	if _tel > 0.0:
		_tel -= dt
		if _tel <= 0.0:
			var f := _straks
			_straks = Callable()
			if f.is_valid():
				f.call()
	if _groot:
		var w: Vector2 = get_viewport().get_visible_rect().size
		var b := minf(w.x * 0.36, w.y * 0.80)
		_groot.size = Vector2(b, b * 0.75)
		_groot.position = Vector2(w.x - b - 16.0, w.y - b * 0.75 - 16.0)
		if rijden.te_voet and _groot.visible:
			_groot.visible = false
	if nu() > 97200.0:            # 3 uur 's nachts: een nieuwe dag
		zet_klok(nu() - 86400.0 + 1.0 if nu() > 97200.0 + 3600.0 else 10801.0)
	scherm.tik(dt)
