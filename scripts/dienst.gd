extends Node
## HS Godot: een trein van de dienstregeling overnemen (zelf rijden of meerijden), en de automatische machinist.
## De dienst (haltes, sporen, tijden) komt uit HS Net (data/verkeer-….json). De machinist rijdt met de ATO van de echte DMI (bericht auto):
## hier staat alleen wat hij buiten de DMI doet: op tijd vertrekken, deuren, GSM-R omzetten en kopmaken.

const WACHT := 24.0            # seconden halteren als er geen vertrektijd is

var w                          # rijweg.gd
var vi := -1                   # nummer van de dienst in de dienstregeling, −1 = je rijdt vrij
var lijn := ""
var eind := ""
var tijden := {}               # station -> [aankomst, vertrek] in seconden
var auto := false              # de machinist rijdt
var passagier := false
var _stil := 0.0
var _gezegd := ""


# ---------- een trein van de dienstregeling ----------

## Wat rijdt deze trein vanaf hier nog? {pad, sporen, tijden, lijn, naar, om}, of {} als hij hier eindigt of het gewest uitrijdt.
func kijk(t: Dictionary) -> Dictionary:
	if t.is_empty() or not w._treinen.has("namen"):
		return {}
	var V: Dictionary = w._treinen["treinen"][t["rit"]["vi"]]
	var K: Array = V["k"]
	var j := int(t["s"]["lijn"])
	var deel: Array = V["l"][0]
	var tot := K.size() - 1
	for q in V["l"]:
		if int(q[0]) <= j:
			deel = q
		else:
			tot = mini(tot, int(q[0]))
	var id := func(k) -> String: return w._treinen["stations"][int(k[0])]
	var uit := {"pad": [id.call(K[j])], "sporen": {}, "tijden": {id.call(K[j]): [K[j][1] * 60.0, K[j][2] * 60.0]}, "lijn": deel[1], "nr": deel[2], "naar": w._treinen["namen"][int(deel[4][-1])][0]}
	var laatst := 0
	for i in range(j + 1, tot + 1):
		if K[i] == null or id.call(K[i]) in uit["pad"]:
			break
		uit["pad"].append(id.call(K[i]))
		uit["sporen"][id.call(K[i])] = int(K[i][3])
		uit["tijden"][id.call(K[i])] = [K[i][1] * 60.0, K[i][2] * 60.0]
		if int(K[i][3]) > 0:
			laatst = uit["pad"].size() - 1
	if laatst == 0:
		return {}
	uit["pad"] = uit["pad"].slice(0, laatst + 1)
	return uit


## De trein waar je naast staat, en zijn dienst.
func bij(plek: Vector3) -> Dictionary:
	if not w.verkeer:
		return {}
	var t: Dictionary = w.verkeer.bij(plek.x, plek.y)
	if t.is_empty() or not w.trein.SOORTEN.has(t["rit"]["mt"]):
		return {}
	var d := kijk(t)
	d["t"] = t
	return d


## Deze trein wordt van jou. zelf = je gaat op de bok zitten, anders rijdt de machinist en stap je in als reiziger.
func neem(d: Dictionary, zelf: bool) -> bool:
	if not d.has("pad") or w.rijden.v > 0.5:
		return false
	var t: Dictionary = d["t"]
	var rijden = w.rijden
	stop()
	w.actief = false
	w.wacht_kop = false
	w._straks = Callable()
	w._tel = 0.0
	if w._sein_aan >= 0:
		w._sein(w._sein_aan, false)
	vi = t["rit"]["vi"]
	lijn = d["lijn"]
	eind = d["naar"]
	tijden = d["tijden"]
	if rijden.dubbel:
		rijden.dubbel = false
	w._soort(t["rit"]["mt"])
	rijden.dubbel = int(t["rit"]["n"]) > 1
	w.trein.tweede_stel(rijden.dubbel)
	w.route.lang = rijden.lang()
	w.stel = 1
	w.meld = "%s %s" % [lijn.get_slice(" ", 0), d["nr"]] if d["nr"] != "" else lijn
	w.g.meld = lijn
	rijden.lijn = lijn
	w.g.wens = d["sporen"]
	w.plaats = d["pad"][0]
	w.sp = int(t["s"]["sp"])
	w.delen = w.g.knip(d["pad"])
	w.doel = d["pad"][-1]
	w.kop1 = w.g.kant(w.delen[0][0], w.delen[0][1])      # rijtuig 1 wijst naar de rijrichting
	w.trein.voor = 1
	w.trein.neem_plaats(1, rijden.cabine.bok)
	w.spoor_keus = d["sporen"][w.doel]
	w.radio = w.g.D["gewest"]
	w.radio_moet = w.radio
	rijden.pos = float(rijden.haltes[w._hier()]["x"]) + rijden.kopmaat()
	w.actief = true
	w.log.clear()
	w._volgend_deel()
	rijden.zet_trein(rijden.pos)
	w.zeg("vl", "%s, je rijweg naar %s ligt klaar. Vertrek om %s." % [w.meld, w.naam(w.doel), klokt(tijden[w.plaats][1])])
	passagier = not zelf
	zet_auto(passagier)
	_stil = 0.0
	return true


## Weer vrij rijden.
func stop() -> void:
	vi = -1
	tijden = {}
	passagier = false
	w.g.wens = {}


## Het eindpunt (binnen het gewest) is bereikt.
func klaar() -> void:
	var was := vi >= 0
	vi = -1
	tijden = {}
	w.g.wens = {}
	if was and eind != "" and w.naam(w.plaats) != eind:
		w.rijden.zeg.call_deferred("Hier gaat %s het gewest uit, naar %s. Verder rijden kan hier niet: kies een nieuwe rit" % [lijn, eind])


## Aankomst- en vertrektijden van HS Net voor de kaart en de HUD. false = geen dienst.
func plan_tijden(uit: Array) -> bool:
	if vi < 0:
		return false
	for i in w.rijden.haltes.size():
		var t = tijden.get(w.rijden.haltes[i]["id"])
		uit.append(NAN if t == null else (t[1] if i == 0 else t[0]))
	return true


func vertrektijd() -> float:
	var t = tijden.get(w.rijden.haltes[w.rijden.halte - 1]["id"]) if vi >= 0 and not w.wacht_kop else tijden.get(w.plaats)
	return t[1] if t != null else NAN


static func klokt(s: float) -> String:
	var t := int(s) % 86400
	return "%02d:%02d" % [t / 3600, t / 60 % 60]


# ---------- de machinist ----------

func zet_auto(aan: bool) -> void:
	if aan == auto:
		return
	auto = aan
	_stil = 0.0
	w.rijden.stuur({"hs3d": "auto", "on": 1 if aan else 0})
	if not aan:
		passagier = false
		w.rijden.hendel = 0
	w.rijden.zeg("De machinist rijdt. Y, of zelf de hendel pakken = jij rijdt" if aan else "Jij rijdt. Y = de machinist neemt het over")


## J bij een dienst: niet wachten tot de vertrektijd, de klok gaat vooruit.
func vooruit() -> bool:
	var t := vertrektijd()
	if vi < 0 or w.rijden.v > 0.5 or is_nan(t) or t - w.nu() < 25.0 or w.rijden.fase != w.rijden.Fase.INSTAPPEN and not w.wacht_kop:
		return false
	var mee := aan_boord()
	w.zet_klok(t - 15.0)
	weer_aan_boord(mee, false)
	w.rijden.zeg("De klok staat op %s, vertrek om %s" % [w.tijd(), klokt(t)])
	return true


func _lopen():
	return w.rijden.get_parent().get_node_or_null("Lopen")


## Sta of zit je in de trein? Dan je plek daarin: als de rit opnieuw begint (kopmaken) ga je gewoon mee.
func aan_boord() -> Array:
	var l = _lopen()
	if not l or not l.te_voet or not w.trein.binnen(l.in_trein()):
		return []
	return [l.in_trein()]


func weer_aan_boord(mee: Array, om: bool) -> void:
	if mee.is_empty():
		return
	var l = _lopen()
	l.zet_in_trein(mee[0])
	if om:
		l._yaw = wrapf(l._yaw + PI, -PI, PI)


func _process(dt: float) -> void:
	var r = w.rijden
	if not auto:
		return
	_stil = _stil + dt if r.v < 0.5 else 0.0
	if w.radio != w.radio_moet and w._tel <= 0.0:
		w.wissel_radio()
		return
	if _stil < 3.0 or w._tel > 0.0:
		return
	if r.noodrem or r.ack:
		r.stuur({"hs3d": "ack"})
		_stil = 2.0
		return
	if w.actief and w.wacht_kop:
		w.neem_plaats(w._voor(w.delen[0]))
		_stil = 0.0
		return
	if r.fase != r.Fase.INSTAPPEN or not w.vrij():
		return
	if w.trein.deuren_open() == 0 and _stil < 5.0 and w.trein.deuren.any(func(d): return d["vrij"]):
		w.trein.alle_deuren()
		_stil = 5.0
	var t := vertrektijd()
	if not is_nan(t) and w.nu() < t:
		_zeg("Vertrek om %s%s" % [klokt(t), " · J = klok vooruit" if t - w.nu() > 40.0 else ""])
		return
	if _stil < WACHT + 5.0:
		return
	var l = _lopen()
	if l and l.te_voet and not w.trein.binnen(l.in_trein()):
		_zeg("De trein wacht op je. Stap in")
		return
	if w.verkeer and w.verkeer.blokkeert(r.haltes[r.halte - 1].get("i", r.halte - 1)) != "":
		_zeg("Nog even wachten op een andere trein")
		return
	if r.deuren_en_weg():
		_gezegd = ""


func _zeg(t: String) -> void:
	if t != _gezegd or w.rijden.te_voet and _lopen()._melding_t <= 0.0:
		_gezegd = t
		w.rijden.zeg(t)
		if w.rijden.te_voet:
			_lopen().zeg(t, 2.0)
