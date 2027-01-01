extends Node
## HS Godot: rijden met de ECHTE HS DMI (HS_DMI.html?hs3d=1) in een webview (add-on Godot WRY).
## Dit script rekent niets na: de DMI rekent snelheid, remmen, bewaking en cabinesein.
## Wij sturen de hendel door en zetten de trein op `pos` uit de DMI, langs het spoor van de trein uit het routebestand.
##
## Brug: de DMI stuurt elk bericht als JSON-tekst naar window.ipc.postMessage, dat Godot WRY in de pagina zet
## (zie HS_DMI.html, h3Say); het komt hier binnen als het signaal ipc_message. Terug gaat het via window.postMessage.

const Gewest := preload("res://scripts/gewest.gd")
var dmi_url := "https://mister-yoshi.github.io/HS_DMI.html?hs3d=1"

@export_file("*.json") var route_bestand := "res://data/route-rutledge-centraal-rutledge-airport.json"
@export var trein: Node3D
@export var scherm: CanvasLayer
## Grootte van de DMI rechtsonder (pixels), als hij niet in het dashboard staat.
@export var dmi_grootte := Vector2(400, 300)
## Taal van de DMI: nl of fr (de DMI kent geen Duits).
@export var taal := "nl"

## De cabine: daar staat het scherm waar de DMI in past.
@export var cabine: Node3D
## Begin van het gebouwde stuk (Route > bouw_van): daar ligt x = 0.
@export var bouw_van := 0.0
## Zoveel meter langs de route begint de rit (0 = aan het perron). De DMI begint daar ook.
@export var begin := 0.0
## Is maar een deel van de route gebouwd (Route > bouw_tot)? Dan komt er op tijd een melding.
@export var bouw_tot := 0.0

signal tik_op(plek: Vector3)
signal hand(wat: String)    # welke knop de machinist indrukt, voor zijn handen (scripts/personage.gd)
const HAND := {KEY_SPACE: "ack", KEY_P: "pan", KEY_O: "deur", KEY_ENTER: "vertrek", KEY_KP_ENTER: "vertrek", KEY_K: "koppel", KEY_T: "gsmr", KEY_H: "hoorn"}

enum Fase { LADEN, INSTAPPEN, DEUREN, RIJDEN, AANGEKOMEN, VOORBIJ }

var fase := Fase.LADEN
var hendel := 0  # −100 … 100, stappen van 10, zoals op de site
var pos := 0.0
var v := 0.0
var op := false
var noodrem := false
var ack := false
var cab := ""
var cab_v := 0         # cabinesein: snelheid en kleur (g, y, b), voor de HUD
var cab_k := ""
var klaar := false
var stopbord := 0.0
var van := ""
var lijn := ""
var pp := 0.0        # stroomafnemer, 1 = op
var in_dashboard := true
var vrije_camera := false    # kijken.gd: WASD, Q en E zijn dan van de camera
var te_voet := false     # uitgestapt (scripts/lopen.gd): toetsen en DMI horen dan niet bij de trein
var _deur := 0.0
var grenzen: Array = []
var niveau := ""       # HTC of HCTS, uit de DMI
var kv := 0            # netspanning, uit de DMI
var wissel_kv := {}    # spanningswissel uit de DMI: to, ph, d
var wissel_niveau := {} # overgang uit de DMI: to, d
var _vak := Rect2()
var _hint := ""
var dmi_pos := 0.0    # meters die de DMI sinds zijn begin telt
var _stil_sinds := -1
var _pan := -1.0
var naar := ""  # met spoor
var trein_lengte := 202.0
var dubbel := false          # twee stellen gekoppeld (U)
var beeld_dmi: ImageTexture  # het beeld van de echte DMI, voor het scherm in de cabine
var _plaat_taak := -1
var _plaat: Image
var _plaat_tijd := -10.0
var spoor: Array[Vector2] = []
var start_bericht := {}
var webview: Control
var status: Label
var melding: Label
var rijweg: Node             # vrij rijden in een gewest: rijweg vragen met de GSM-R (scripts/rijweg.gd)
var rit := {}                # de rit die nu gereden wordt (gewest.gd)
var rit_nr := 0              # telt op bij elke nieuwe rit
var haltes: Array = []       # [{naam, id, sp, x}]: alle stops van de rit
var halte := 1               # nummer van de volgende halte
var vanaf := 0.0             # plek waar de DMI is begonnen (het laatste station); de DMI telt vanaf daar
var begin_bij := 0.0         # meters na dat station (0 = aan het perron)
var scheef := 0.0            # zoveel verder dan het midden van het perron sta je bij het begin
var verstuurd: Array[String] = []  # voor de test: wat er naar de DMI ging
var _gezocht := false


func _ready() -> void:
	if trein.route and trein.route.gewest:
		zet_rit(trein.route.R)
		dmi_url = trein.route.gewest.D["dmiUrl"]
	elif not lees_route():
		return
	zet_trein(begin)
	status = Label.new()
	status.position = Vector2(20, 70)
	status.add_theme_font_size_override("font_size", 18)
	status.add_theme_constant_override("outline_size", 6)
	status.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.09, 0.85))
	melding = status.duplicate()
	melding.position = Vector2(20, 100)
	melding.add_theme_color_override("font_color", Color(1.0, 0.79, 0.09))
	if scherm:
		scherm.add_child(status)
		scherm.add_child(melding)
		status.visible = false      # de HUD (scripts/hud.gd) laat dit zien
		melding.visible = false
	if ClassDB.class_exists("WebView"):
		webview = ClassDB.instantiate("WebView")
		webview.name = "DMI"
		webview.set("url", dmi_url + "&t=%d" % int(Time.get_unix_time_from_system()))  # altijd de nieuwste DMI, niet uit de cache
		webview.set("autoplay", true)
		webview.set("focused_when_created", false)
		webview.set("forward_input_events", true)
		webview.set("full_window_size", false)  # anders vult de DMI het hele venster
		webview.size = dmi_grootte
		_plaats()
		if scherm:
			scherm.add_child(webview)
		_plaats.call_deferred()
		get_viewport().size_changed.connect(_plaats)
		webview.connect("ipc_message", bericht)
		zeg("HS DMI laden…")
	else:
		zeg("Installeer eerst de add-on Godot WRY (AssetLib), dan komt de DMI rechtsonder.")
	if trein.route and trein.route.gewest:
		rijweg = preload("res://scripts/rijweg.gd").new()
		rijweg.name = "Rijweg"
		add_child(rijweg)
		rijweg.begin(self)


## Een rit uit het gewest: spoor en haltes. Elk stuk van station tot station is voor de DMI een eigen rit.
func zet_rit(R: Dictionary) -> void:
	rit = R
	rit_nr += 1
	spoor.clear()
	for pt in R["spoor"]:
		spoor.append(Vector2(pt[0], pt[1]))
	haltes = R.get("haltes", R["stations"])
	lijn = R["lijn"]["label"]
	vanaf = float(haltes[0]["x"])
	begin_bij = 0.0
	scheef = 0.0
	_naar_halte(1)


func _plaats() -> void:
	if not webview:
		return
	var vp := get_viewport().get_visible_rect().size
	var vak := Rect2(vp - dmi_grootte - Vector2(16, 16), dmi_grootte)
	if in_dashboard and cabine:
		var d: Rect2 = cabine.dmi_vak()
		if d.has_area():
			vak = Rect2(d.position.round(), d.size.round())
	if op_scherm() and (in_dashboard or te_voet):
		vak = Rect2(vp - Vector2(4, 3), Vector2(4, 3))   # het beeld staat op het scherm in de cabine; de pagina zelf draait door in een hoekje
	elif te_voet:
		vak.position = Vector2(-6000, -6000)   # te voet geen DMI in beeld
	if vak == _vak:
		return
	_vak = vak
	webview.size = vak.size
	webview.position = vak.position
	if webview.is_inside_tree() and webview.has_method("resize"):
		webview.call("resize")


## Een beeld van de DMI (jpeg). Uitpakken gebeurt op een andere rekenkern; loopt dat achter, dan slaan we er een over.
func _nieuw_beeld(d: String) -> void:
	_plaat_tijd = Time.get_ticks_msec() / 1000.0
	if _plaat_taak >= 0:
		if not WorkerThreadPool.is_task_completed(_plaat_taak):
			return
		WorkerThreadPool.wait_for_task_completion(_plaat_taak)
		_plaat_taak = -1
		if _plaat and not _plaat.is_empty():
			if beeld_dmi and Vector2i(beeld_dmi.get_size()) == _plaat.get_size():
				beeld_dmi.update(_plaat)
			else:
				beeld_dmi = ImageTexture.create_from_image(_plaat)
	_plaat_taak = WorkerThreadPool.add_task(func():
		var im := Image.new()
		if im.load_jpg_from_buffer(Marshalls.base64_to_raw(d.get_slice(",", 1))) == OK:
			_plaat = im)


## Komt het beeld van de DMI binnen? Dan staat het echt op het scherm in de cabine.
func op_scherm() -> bool:
	return beeld_dmi != null and Time.get_ticks_msec() / 1000.0 - _plaat_tijd < 2.0


func _exit_tree() -> void:
	if _plaat_taak >= 0:
		WorkerThreadPool.wait_for_task_completion(_plaat_taak)


func zeg(t: String) -> void:
	if melding:
		melding.text = t


## Het routebestand lezen: spoor van de trein als y(x), treinlengte, stopbord en het startbericht voor de DMI.
func lees_route() -> bool:
	var j = JSON.parse_string(FileAccess.get_file_as_string(route_bestand))
	if typeof(j) != TYPE_DICTIONARY:
		push_error("HS: routebestand niet gelezen: %s" % route_bestand)
		return false
	spoor.clear()
	if j.has("spoor"):           # hele rit met tussenstops
		for pt in j["spoor"]:
			spoor.append(Vector2(pt[0], pt[1]))
	else:
		for s in j["sporen"]:
			if String(s["id"]).begins_with("trein"):
				for pt in s["pts"]:
					spoor.append(Vector2(pt[0], pt[1]))
	haltes = j.get("stations", [j["van"].merged({"x": 0.0}), j["naar"].merged({"x": j["lengte"]})])
	spoor.sort_custom(func(a, b): return a.x < b.x)
	if spoor.size() < 2:
		push_error("HS: geen spoor van de trein in het routebestand")
		return false
	trein_lengte = float(j.get("trein", {}).get("lengte", 202.0))
	lijn = String(j["lijn"]["label"])
	start_bericht = (j["dmi"]["start"] as Dictionary).duplicate(true)
	start_bericht["lang"] = taal
	begin_bij = begin
	_naar_halte(1)
	grenzen = j.get("grenzen", [])
	return true


## Waar moet je stoppen? Voor het uitrijsein aan het eind van het perron (rood tot je verder mag); in een kopstation voor het stootjuk.
func stopsein() -> float:
	var h: Dictionary = haltes[halte]
	if h.has("stop"):
		return h["stop"]
	return float(h["x"]) + (Gewest.SEIN if is_nan(h.get("eind_na", NAN)) else float(h["eind_na"]) - 1.5)


## Staat de hele trein langs het perron?
func langs_perron(p: float, h: Dictionary) -> bool:
	return p > float(h["x"]) - 316.0 + lang() - 1.0


## De volgende stop is halte nummer i.
func _naar_halte(i: int) -> void:
	halte = i
	stopbord = float(haltes[i]["stop"]) if haltes[i].has("stop") else float(haltes[i]["x"]) + kopmaat()
	van = String(haltes[i - 1]["naam"])
	naar = "%s, spoor %d" % [haltes[i]["naam"], int(haltes[i]["sp"])]


## Het midden van de trein staat midden op het perron: met twee stellen stopt de neus verder, met een korte trein eerder.
func kopmaat() -> float:
	return (lang() - 202.0) * 0.5


func lang() -> float:
	return trein_lengte * (2.0 if dubbel else 1.0)


## Tweede stel eraan of eraf (U), alleen bij stilstand aan een perron.
func koppel_stel() -> bool:
	if not rijweg or v >= 0.5 or fase in [Fase.DEUREN, Fase.RIJDEN] or absf(pos - kopmaat() - haltes[rijweg._hier()]["x"]) > 60.0:
		zeg("Een tweede stel aan- of afkoppelen kan alleen bij stilstand aan een perron")
		return false
	if not trein.H.is_empty() and not JSON.parse_string(FileAccess.get_file_as_string("res://modellen/verkeer/maten.json")).has(trein.soort):
		zeg("Voor deze trein is er geen tweede stel")
		return false
	pos -= kopmaat()
	dubbel = not dubbel
	pos += kopmaat()
	stopbord = float(haltes[halte]["stop"]) if haltes[halte].has("stop") else float(haltes[halte]["x"]) + kopmaat()
	trein.tweede_stel(dubbel)
	if trein.route:
		trein.route.lang = lang()
	zet_trein(pos)
	if klaar and rijweg.vrij() and fase == Fase.INSTAPPEN:
		start()
	zeg("Twee stellen %s gekoppeld: %d m. U = weer afkoppelen" % [trein.SOORTEN[trein.soort][0], roundi(lang())] if dubbel else "Tweede stel afgekoppeld")
	return true


## Het startbericht voor de DMI: vanaf het laatste station tot het eind van de rit, met de wissels van dat stuk.
func _bericht() -> Dictionary:
	if rijweg:
		var g: Dictionary = rit["legs"][halte - 1]
		if g.get("rang", false):          # rangeren: geen lijn uit HS Net, de DMI rijdt in stand SH
			return {"hs3d": "start", "rang": {"len": stopbord - kopmaat() - vanaf, "van": haltes[0]["naam"], "naar": haltes[1]["naam"]}, "train": trein.soort, "lang": taal}
		var b := {"hs3d": "start", "line": g["line"], "dir": g["dir"], "from": g["from"], "to": g["to"], "train": trein.soort, "lim": g["lim"].map(func(z): return {"a": z["a"] - kopmaat(), "b": z["b"] + kopmaat(), "v": z["v"]}), "lang": taal}
		if g["line"] == null:             # geen lijn stopt op allebei, of je rijdt ergens door: de DMI neemt de baanvakken zelf uit HS Net
			b["vrij"] = 1
			if g.has("pad"):
				b["pad"] = g["pad"]
		b["ruim"] = [maxf(5.0, 215.0 - lang() * 0.5), maxf(5.0, Gewest.SEIN - kopmaat())]      # overal langs het perron, tot het sein
		if absf(begin_bij + scheef) > 0.5:
			b["at"] = begin_bij + scheef
		return b
	var m := start_bericht.duplicate(true)
	if halte > 1:
		m["from"] = haltes[halte - 1]["id"]
		m["lim"] = m["lim"].filter(func(z): return z["b"] > vanaf).map(func(z): return {"a": z["a"] - vanaf, "b": z["b"] - vanaf, "v": z["v"]})
	if begin_bij > 0.0:
		m["at"] = begin_bij
	return m


## Aankomst: stoppen langs het perron, voor het rode uitrijsein. true = het gaat mis (rood sein voorbij).
func _bij_perron() -> bool:
	var h: Dictionary = haltes[halte]
	if pos > stopsein() + 0.5 and (is_nan(h.get("eind_na", NAN)) or v > 3.0):
		hendel = -100
		stuur({"hs3d": "lv", "lv": -1.0})
		fase = Fase.VOORBIJ
		zeg("ROOD SEIN VOORBIJ. Volle rem. Sta je stil: R = opnieuw vanaf %s" % van)
		return true
	if v < 0.5 and stopbord - pos < 700.0 and dmi_pos > 50.0 and not langs_perron(pos, h):
		zeg("Nog niet langs het perron: rijd nog %d m door, het sein staat over %d m" % [ceili(float(h["x"]) - 316.0 + lang() - pos), roundi(stopsein() - pos)])
	return false


## Het Technicentre in: geen stopbord, maar seinen. Sta je stil, vrij van de wissels en voor het rode sein, dan is de trein binnen.
func _op_zicht() -> bool:
	if pos > stopbord + 0.5:
		if hendel > -100:
			hendel = -100
			zeg("Rood sein voorbij! Volle rem")
		stuur({"hs3d": "lv", "lv": -1.0})
	if v >= 0.5:
		_stil_sinds = -1
		return false
	if pos - lang() < haltes[halte]["vrij"]:
		if dmi_pos > 50.0:
			zeg("Nog %d m verder: je staart staat nog over de wissels" % ceili(haltes[halte]["vrij"] - pos + lang()))
		return false
	if _stil_sinds < 0:
		_stil_sinds = Time.get_ticks_msec()
	if hendel > 0 or Time.get_ticks_msec() - _stil_sinds < 3000:
		return false
	stuur({"hs3d": "hold", "on": 1})
	fase = Fase.AANGEKOMEN
	rijweg.aangekomen(0.0)
	return true


## Verder vanaf een plek vlak voor de volgende halte (alleen bij stilstand).
## Bij de HSL verder: dan rijd je ook over de grens met de spanningssluis.
func sprong() -> float:
	return 7500.0 if rijweg and rit["legs"][halte - 1]["hsl"] else 4500.0


func spring() -> bool:
	if (haltes.size() < 3 and not rijweg) or (rijweg and not rijweg.vrij()) or not klaar or v >= 0.5 or stopbord - pos < sprong() + 1500.0 or fase == Fase.DEUREN or fase == Fase.LADEN:
		return false
	vanaf = float(haltes[halte - 1]["x"])
	begin_bij = stopbord - kopmaat() - sprong() - vanaf
	scheef = 0.0
	var over := vanaf + kopmaat() + begin_bij - pos
	start()
	if rijweg:
		pos = vanaf + kopmaat() + begin_bij
		zet_trein(pos)
		rijweg.verstreken(over)
	return true


func spoor_y(x: float) -> float:
	if x <= spoor[0].x:
		return spoor[0].y
	if x >= spoor[-1].x:
		return spoor[-1].y
	var l := 0
	var h := spoor.size() - 1
	while h - l > 1:
		var m := (l + h) >> 1
		if spoor[m].x < x:
			l = m
		else:
			h = m
	return lerpf(spoor[l].y, spoor[h].y, (x - spoor[l].x) / maxf(0.0001, spoor[h].x - spoor[l].x))


## De trein neerzetten: elk rijtuig volgt het spoor (scripts/trein.gd). Bij een lange rit bouwt de wereld mee.
func zet_trein(p: float) -> void:
	if not trein:
		return
	if trein.route:
		trein.route.volg(p)
	trein.zet(p - bouw_van)


func stuur(m: Dictionary) -> void:
	var s := JSON.stringify(m)
	verstuurd.append(s)
	if webview:
		# de DMI is zelf het bovenste venster: postMessage naar zichzelf (zie HS_DMI.html)
		webview.call("eval", "window.postMessage(%s,location.origin)" % s)


## De stroomafnemers op stand a (0 = neer, 1 = op); trein.gd gebruikt de animatie van de site.
func zet_stroomafnemers(a: float) -> void:
	if trein and trein.has_method("stroomafnemers"):
		trein.stroomafnemers(a)


## Wat de machinist bij een grens moet doen. Alleen uit wat de DMI meldt; de DMI bewaakt het zelf ook.
func _overgang() -> void:
	var t := ""
	if wissel_kv:
		var d := float(wissel_kv["d"])
		if int(wissel_kv["ph"]) == 0:
			t = "Over %d m wisselt de spanning naar %d kV. " % [roundi(d / 10.0) * 10, int(wissel_kv["to"])]
			t += "Stroomafnemer is neer, laat de trein rollen." if pp < 0.05 else "P = stroomafnemer neer"
		else:
			t = "Spanningsloos stuk, nog %d m. Stroomafnemer neer houden." % (roundi(d / 10.0) * 10)
	elif pp < 0.05 and trein.elektrisch():
		t = "%d kV. P = stroomafnemer op" % kv
	if ack:
		t = ("Overgang naar %s: spatie = bevestigen. " % wissel_niveau["to"] if wissel_niveau else "Spatie = bevestigen. ") + t
	if t != _hint:
		_hint = t
		zeg(t)


## Vanaf nu is de volgende halte aan de beurt. De DMI rijdt gewoon door en telt verder vanaf waar hij begon.
func vanaf_halte() -> void:
	_naar_halte(halte + 1)


func _spring_uitleg() -> String:
	return " · J = spring naar vlak voor %s" % haltes[halte]["naam"] if (haltes.size() > 2 or rijweg) and stopbord - pos > sprong() + 1500.0 else ""


## Klaar voor vertrek: eerst de deuren dicht, zoals op de site; na 2,5 s laat de DMI de trein los.
func deuren_en_weg() -> bool:
	if fase != Fase.INSTAPPEN:
		return false
	if trein.route and trein.route.stroom and not trein.route.stroom.klaar():
		zeg("De omgeving wordt nog gebouwd, even wachten…")
		return false
	if trein.koppeling_uit():
		zeg("De koppeling is nog uit. K = koppeling in en boegdeuren dicht, daarna Enter")
		return false
	stuur({"hs3d": "snd"})
	fase = Fase.DEUREN
	_deur = 2.5
	zeg("Deuren sluiten…")
	return true


func vertrek() -> void:
	stuur({"hs3d": "hold", "on": 0})
	fase = Fase.RIJDEN
	zeg("Vertrek! W/S = hendel, X = nul, B = volle rem, spatie = ACK")


func start() -> void:
	hendel = 0
	fase = Fase.LADEN
	stuur(_bericht())


## Lijn opzoeken in het echte HS Net van de pagina (HS.net.get()), voorkeur Nimbus en HS; antwoord als {hs3d:"lijn"}.
func zoek_lijn() -> void:
	if not webview:
		return
	var js := """(function(){try{var N=HS.net.get(),a=%s,b=%s,c=[];N.ln.forEach(function(l){var s=l.stops.map(function(q){return q.s});for(var i=0;i<s.length-1;i++){if(s[i]===a&&s[i+1]===b)c.push({l:l,d:1});if(s[i]===b&&s[i+1]===a)c.push({l:l,d:-1})}});
c.sort(function(x,y){return((y.l.mt==='nimbus')*2+(y.l.cat==='HS'))-((x.l.mt==='nimbus')*2+(x.l.cat==='HS'))});var f=c[0];
ipc.postMessage(JSON.stringify(f?{hs3d:'lijn',line:f.l.id,dir:f.d,nr:f.l.nr}:{hs3d:'lijn',info:N.ln.length+' lijnen, '+(HS.net.st(a)?'':'vertrekstation ontbreekt, ')+(HS.net.st(b)?'':'aankomststation ontbreekt')}))}
catch(e){ipc.postMessage(JSON.stringify({hs3d:'lijn',info:String(e)}))}})()""" % [JSON.stringify(start_bericht["from"]), JSON.stringify(start_bericht["to"])]
	webview.call("eval", js)


## Berichten van de DMI (via ipc.postMessage).
func bericht(json: String) -> void:
	var m = JSON.parse_string(json)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match String(m.get("hs3d", "")):
		"beeld":
			_nieuw_beeld(String(m.get("d", "")))
		"ready":
			stuur({"hs3d": "beeld", "fps": 15})
			if rijweg and rijweg.dienst.auto:
				stuur({"hs3d": "auto", "on": 1})
			# de DMI meldt zelf ready zodra HS Net echt geladen is (niet zelf vragen: dan kan HS Net nog leeg zijn)
			if not klaar or fase == Fase.LADEN:
				klaar = true
				_gezocht = false
				if rijweg and not rijweg.vrij():
					fase = Fase.INSTAPPEN
					zeg("Instappen in %s. T = GSM-R: vraag je rijweg" % van)
				else:
					start()
		"err":
			if rijweg:
				zeg("HS DMI: fout (%s). Staat deze lijn nog in HS Net?" % m.get("why", "?"))
			elif String(m.get("why", "")) == "lijn" and not _gezocht:
				# de lijn uit het routebestand staat niet (meer) in het HS Net dat de DMI laadt:
				# vraag het echte HS Net in de pagina welke lijn tussen deze twee stations rijdt (zoals hs_rit3d.html)
				_gezocht = true
				zoek_lijn()
			else:
				zeg("HS DMI: fout (%s)" % m.get("why", "?"))
		"lijn":
			if m.get("line"):
				start_bericht["line"] = m["line"]
				start_bericht["dir"] = int(m.get("dir", 1))
				zeg("Lijn %s gevonden in HS Net, rit opnieuw aanvragen…" % m.get("nr", m["line"]))
				start()
			else:
				zeg("Geen lijn tussen %s en %s in het HS Net van de DMI (%s)" % [start_bericht["from"], start_bericht["to"], m.get("info", "")])
		"route":
			var stops: Array = m.get("stops", [])
			if stops.size() and haltes.size() == 2 and not rijweg:
				stopbord = float(stops[-1]["pos"])
			fase = Fase.INSTAPPEN
			pos = vanaf + kopmaat() + begin_bij + scheef
			zet_trein(pos)
			if rijweg:
				rijweg.klaar_voor_vertrek()
			elif begin_bij > 0.0 and haltes.size() > 2:
				zeg("Nog %.1f km tot %s. Enter = rijden" % [(stopbord - pos) / 1000.0, naar])
			elif begin > 0.0:
				zeg("Op de vrije baan, %.1f km voor de grens bij %s. Enter = Vertrek" % [(grenzen[0]["x"] - begin) / 1000.0, grenzen[0]["bij"]] if grenzen.size() else "Op de vrije baan. Enter = Vertrek")
			else:
				zeg("Instappen in %s. Enter = Vertrek" % van + _spring_uitleg())
		"st":
			dmi_pos = float(m.get("pos", 0.0))
			pos = vanaf + kopmaat() + dmi_pos
			if haltes[halte].has("stop"):
				pos = minf(pos, stopbord + 6.0)      # verder dan het stootjuk kan niet
			elif rijweg and not is_nan(haltes[halte].get("eind_na", NAN)):
				pos = minf(pos, stopsein() + 1.0)
			v = float(m.get("v", 0.0))
			if rijweg and rijweg.dienst.auto and fase == Fase.RIJDEN:
				hendel = clampi(roundi(float(m.get("lv", 0.0)) * 10.0) * 10, -100, 100)      # de machinist van de DMI houdt de hendel vast
			pp = float(m.get("pp", 0.0))
			niveau = String(m.get("lvl", ""))
			kv = int(m.get("vs", 0))
			wissel_kv = m["tc"] if m.get("tc") else {}
			wissel_niveau = m["tr"] if m.get("tr") else {}
			if fase == Fase.RIJDEN:
				_overgang()
			op = float(m.get("on", 0)) != 0.0
			noodrem = bool(m.get("eb", false))
			ack = bool(m.get("ack", false))
			cab = String(m.get("cab", {}).get("t", ""))
			cab_v = int(m.get("cab", {}).get("v", 0))
			cab_k = String(m.get("cab", {}).get("c", ""))
			zet_trein(pos)
			if fase == Fase.RIJDEN and bouw_tot > 0.0 and pos > bouw_tot - 6000.0:
				zeg("Nog %.1f km gebouwd spoor. Rem tot stilstand, dan R = opnieuw" % maxf(0.0, (bouw_tot - pos) / 1000.0))
			var laatste := halte == haltes.size() - 1
			if fase == Fase.RIJDEN and op and haltes[halte].has("stop") and _op_zicht():
				return
			if rijweg:
				rijweg.rijdt()
				if fase == Fase.RIJDEN and op and not haltes[halte].has("stop") and _bij_perron():
					return
			if fase == Fase.RIJDEN and not rijweg and op and not laatste and v < 0.5 and pos >= stopbord - 40.0:
				# tussenstop: de DMI wacht hier ook; wij houden de trein vast tot het vertrek
				var af := pos - stopbord
				var hier := naar
				stuur({"hs3d": "hold", "on": 1})
				hendel = 0
				stuur({"hs3d": "lv", "lv": 0.0})
				vanaf_halte()
				fase = Fase.INSTAPPEN
				zeg("%s, %+.1f m van het stopbord. %sEnter = vertrek naar %s%s" % [hier, af, "Netjes gestopt! " if absf(af) <= 20.0 else "", haltes[halte]["naam"], _spring_uitleg()])
			elif fase == Fase.RIJDEN and not rijweg and op and not laatste and pos > stopbord + 150.0:
				var gemist := naar
				vanaf_halte()
				zeg("Halte %s voorbij gereden. Volgende: %s" % [gemist, naar])
			elif fase == Fase.RIJDEN and not op and v < 0.5:
				fase = Fase.AANGEKOMEN
				var d := pos - stopbord
				if rijweg:
					rijweg.aangekomen(d)
					return
				zeg("Aangekomen in %s: %+.1f m van het stopbord. %s  (R = opnieuw)" % [naar, d, "Netjes gestopt!" if absf(d) <= 20.0 else "Te ver van het stopbord."])
			elif fase == Fase.RIJDEN and op and pos > stopbord + 150.0:
				fase = Fase.VOORBIJ
				stuur({"hs3d": "hold", "on": 1})
				zeg("Stopbord voorbij! Remmen en opnieuw beginnen (R).")


func _unhandled_input(e: InputEvent) -> void:
	if te_voet or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode in HAND:
		hand.emit(HAND[e.keycode])
	if rijweg and rijweg.toets(e.keycode):
		return
	var oud := hendel
	if rijweg and rijweg.dienst.auto and e.keycode in [KEY_W, KEY_UP, KEY_S, KEY_DOWN, KEY_X, KEY_B]:
		rijweg.dienst.zet_auto(false)      # je pakt zelf de hendel
	match e.keycode:
		KEY_W, KEY_UP:
			hendel = mini(100, hendel + 10)
		KEY_S, KEY_DOWN:
			hendel = maxi(-100, hendel - 10)
		KEY_X:
			hendel = 0
		KEY_B:
			hendel = -100
		KEY_SPACE:
			stuur({"hs3d": "ack"})
		KEY_ENTER, KEY_KP_ENTER:
			deuren_en_weg()
		KEY_P:
			stuur({"hs3d": "pan", "on": 0 if pp > 0.5 else 1})
		KEY_O:
			var uit: String = trein.alle_deuren()
			zeg({"open": "Alle deuren aan het perron open. O = sluiten, Enter = vertrek", "dicht": "Deuren sluiten", "nee": "Deuren niet vrijgegeven: alleen bij stilstand aan een perron"}[uit])
		KEY_K:
			var uit: String = trein.koppel(trein.bezet)
			zeg({"open": "Boegdeuren open, koppeling gaat uit. C = vrije camera, K = weer in", "dicht": "Koppeling gaat in, boegdeuren dicht", "nee": "Koppelen kan alleen bij stilstand", "vast": "Bij deze trein zit de koppeling altijd buiten"}[uit])
		KEY_U:
			koppel_stel()
		KEY_V:
			in_dashboard = not in_dashboard
			_plaats()
		KEY_J:
			if not spring():
				zeg("Springen kan alleen bij stilstand, en als de volgende halte nog ver is")
		KEY_R:
			if klaar and v < 0.5:
				if rijweg:
					if not rijweg.vrij() or fase == Fase.AANGEKOMEN:
						return
					vanaf = float(haltes[halte - 1]["x"])
					begin_bij = 0.0
					stuur({"hs3d": "hold", "on": 1})
				elif haltes.size() > 2:        # terug naar het laatste station
					if fase == Fase.AANGEKOMEN and halte == haltes.size() - 1:
						_naar_halte(1)
					vanaf = float(haltes[halte - 1]["x"])
					begin_bij = 0.0
				start()
	if hendel != oud:
		stuur({"hs3d": "lv", "lv": hendel / 100.0})


func _process(dt: float) -> void:
	if absf(pp - _pan) > 0.004:
		_pan = pp
		zet_stroomafnemers(pp)
	_plaats()
	if fase == Fase.DEUREN:
		_deur -= dt
		if _deur <= 0.0:
			vertrek()
	if status and klaar:
		var h := "nul"
		if hendel > 0:
			h = "gas %d%%" % hendel
		elif hendel < 0:
			h = "rem %d%%" % -hendel
		status.text = "Hendel %s   %.0f km/h   cab %s   nog %.0f m%s" % [h, v, cab, maxf(0.0, stopbord - pos),
			"   NOODREM: stilstaan, dan spatie (ACK)" if noodrem else ("   spatie = ACK" if ack else "")]
