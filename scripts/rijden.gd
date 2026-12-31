extends Node
## HS Godot: rijden met de ECHTE HS DMI (HS_DMI.html?hs3d=1) in een webview (add-on Godot WRY).
## Dit script rekent niets na: de DMI rekent snelheid, remmen, bewaking en cabinesein.
## Wij sturen de hendel door en zetten de trein op `pos` uit de DMI, langs het spoor van de trein uit het routebestand.
##
## Brug: de DMI stuurt elk bericht als JSON-tekst naar window.ipc.postMessage, dat Godot WRY in de pagina zet
## (zie HS_DMI.html, h3Say); het komt hier binnen als het signaal ipc_message. Terug gaat het via window.postMessage.

const DMI_URL := "https://mister-yoshi.github.io/HS_DMI.html?hs3d=1"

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

enum Fase { LADEN, INSTAPPEN, DEUREN, RIJDEN, AANGEKOMEN, VOORBIJ }

var fase := Fase.LADEN
var hendel := 0  # −100 … 100, stappen van 10, zoals op de site
var pos := 0.0
var v := 0.0
var op := false
var noodrem := false
var ack := false
var cab := ""
var klaar := false
var stopbord := 0.0
var van := ""
var lijn := ""
var pp := 0.0        # stroomafnemer, 1 = op
var in_dashboard := true
var te_voet := false     # uitgestapt (scripts/lopen.gd): toetsen en DMI horen dan niet bij de trein
var _deur := 0.0
var grenzen: Array = []
var niveau := ""       # HTC of HCTS, uit de DMI
var kv := 0            # netspanning, uit de DMI
var wissel_kv := {}    # spanningswissel uit de DMI: to, ph, d
var wissel_niveau := {} # overgang uit de DMI: to, d
var _vak := Rect2()
var _hint := ""
var _panto: Array = []
var _pan := -1.0
var naar := ""  # met spoor
var trein_lengte := 202.0
var spoor: Array[Vector2] = []
var start_bericht := {}
var webview: Control
var status: Label
var melding: Label
var verstuurd: Array[String] = []  # voor de test: wat er naar de DMI ging
var _gezocht := false


func _ready() -> void:
	if not lees_route():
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
	if ClassDB.class_exists("WebView"):
		webview = ClassDB.instantiate("WebView")
		webview.name = "DMI"
		webview.set("url", DMI_URL + "&t=%d" % int(Time.get_unix_time_from_system()))  # altijd de nieuwste DMI, niet uit de cache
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


func _plaats() -> void:
	if not webview:
		return
	var vp := get_viewport().get_visible_rect().size
	var vak := Rect2(vp - dmi_grootte - Vector2(16, 16), dmi_grootte)
	if in_dashboard and cabine:
		var d: Rect2 = cabine.dmi_vak()
		if d.has_area():
			vak = Rect2(d.position.round(), d.size.round())
	if te_voet:
		vak.position = Vector2(-6000, -6000)   # te voet geen DMI in beeld
	if vak == _vak:
		return
	_vak = vak
	webview.size = vak.size
	webview.position = vak.position
	if webview.is_inside_tree() and webview.has_method("resize"):
		webview.call("resize")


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
	for s in j["sporen"]:
		if String(s["id"]).begins_with("trein"):
			for pt in s["pts"]:
				spoor.append(Vector2(pt[0], pt[1]))
	spoor.sort_custom(func(a, b): return a.x < b.x)
	if spoor.size() < 2:
		push_error("HS: geen spoor van de trein in het routebestand")
		return false
	trein_lengte = float(j.get("trein", {}).get("lengte", 202.0))
	stopbord = float(j["lengte"])
	van = String(j["van"]["naam"])
	lijn = String(j["lijn"]["label"])
	naar = "%s, spoor %d" % [j["naar"]["naam"], int(j["naar"]["sp"])]
	start_bericht = (j["dmi"]["start"] as Dictionary).duplicate(true)
	start_bericht["lang"] = taal
	if begin > 0.0:
		start_bericht["at"] = begin
	grenzen = j.get("grenzen", [])
	return true


func spoor_y(x: float) -> float:
	if x <= spoor[0].x:
		return spoor[0].y
	for i in range(1, spoor.size()):
		if x <= spoor[i].x:
			var a := spoor[i - 1]
			var b := spoor[i]
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x)) if b.x > a.x else b.y
	return spoor[-1].y


## Stijf stel zoals op de site: neus op het spoor, richting naar de staart (koorde over de treinlengte).
## Assen: X = x, Y = z, Z = −y.
func zet_trein(p: float) -> void:
	if not trein:
		return
	var y := spoor_y(p)
	var ys := spoor_y(p - trein_lengte)
	trein.position = Vector3(p - bouw_van, 0.16, -y)
	trein.rotation = Vector3(0.0, atan2(y - ys, trein_lengte), 0.0)


func stuur(m: Dictionary) -> void:
	var s := JSON.stringify(m)
	verstuurd.append(s)
	if webview:
		# de DMI is zelf het bovenste venster: postMessage naar zichzelf (zie HS_DMI.html)
		webview.call("eval", "window.postMessage(%s,location.origin)" % s)


## De stroomafnemers van het Nimbus-model op stand a (0 = neer, 1 = op), zelfde maten als setPan() in hs-nimbus3d.js.
func zet_stroomafnemers(a: float) -> void:
	if not trein:
		return
	if _panto.is_empty():
		for a1 in trein.find_children("Stroomafnemer * a1", "Node3D", true, false):
			var n := {"a1": a1, "p0": a1.position}
			for k in ["a2", "head", "horns"]:
				n[k] = a1.get_parent().get_node(NodePath(String(a1.name).replace(" a1", " " + k)))
			_panto.append(n)
	var t1 := lerpf(0.06, 0.45, a)
	var t2 := lerpf(0.05, 0.5, a)
	for n in _panto:
		var knie: Vector3 = n["p0"] + Vector3(1.5 * cos(t1), 0, 1.5 * sin(t1))
		var top := knie + Vector3(-1.4 * cos(t2), 0, 1.4 * sin(t2))
		n["a1"].rotation = Vector3(0, -t1, 0)
		n["a2"].position = knie
		n["a2"].rotation = Vector3(0, -(PI - t2), 0)
		n["head"].position = top
		n["horns"].position = top + Vector3(0, 0, 0.05)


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
	elif pp < 0.05:
		t = "%d kV. P = stroomafnemer op" % kv
	if ack:
		t = ("Overgang naar %s: spatie = bevestigen. " % wissel_niveau["to"] if wissel_niveau else "Spatie = bevestigen. ") + t
	if t != _hint:
		_hint = t
		zeg(t)


func vertrek() -> void:
	stuur({"hs3d": "hold", "on": 0})
	fase = Fase.RIJDEN
	zeg("Vertrek! W/S = hendel, X = nul, B = volle rem, spatie = ACK")


func start() -> void:
	hendel = 0
	fase = Fase.LADEN
	stuur(start_bericht)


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
		"ready":
			# de DMI meldt zelf ready zodra HS Net echt geladen is (niet zelf vragen: dan kan HS Net nog leeg zijn)
			if not klaar or fase == Fase.LADEN:
				klaar = true
				_gezocht = false
				start()
		"err":
			if String(m.get("why", "")) == "lijn" and not _gezocht:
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
			if stops.size():
				stopbord = float(stops[-1]["pos"])
			fase = Fase.INSTAPPEN
			if begin > 0.0:
				zeg("Op de vrije baan, %.1f km voor de grens bij %s. Enter = Vertrek" % [(grenzen[0]["x"] - begin) / 1000.0, grenzen[0]["bij"]] if grenzen.size() else "Op de vrije baan. Enter = Vertrek")
			else:
				zeg("Instappen in %s. Enter = Vertrek" % van)
		"st":
			pos = float(m.get("pos", 0.0))
			v = float(m.get("v", 0.0))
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
			zet_trein(pos)
			if fase == Fase.RIJDEN and bouw_tot > 0.0 and pos > bouw_tot - 6000.0:
				zeg("Nog %.1f km gebouwd spoor. Rem tot stilstand, dan R = opnieuw" % maxf(0.0, (bouw_tot - pos) / 1000.0))
			if fase == Fase.RIJDEN and not op and v < 0.5:
				fase = Fase.AANGEKOMEN
				var d := pos - stopbord
				zeg("Aangekomen in %s: %+.1f m van het stopbord. %s  (R = opnieuw)" % [naar, d, "Netjes gestopt!" if absf(d) <= 20.0 else "Te ver van het stopbord."])
			elif fase == Fase.RIJDEN and op and pos > stopbord + 150.0:
				fase = Fase.VOORBIJ
				stuur({"hs3d": "hold", "on": 1})
				zeg("Stopbord voorbij! Remmen en opnieuw beginnen (R).")


func _unhandled_input(e: InputEvent) -> void:
	if te_voet or not (e is InputEventKey and e.pressed and not e.echo):
		return
	var oud := hendel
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
			if fase == Fase.INSTAPPEN:
				# eerst de deuren dicht, zoals op de site: na 2,5 s laat de DMI de trein los
				stuur({"hs3d": "snd"})
				fase = Fase.DEUREN
				_deur = 2.5
				zeg("Deuren sluiten…")
		KEY_P:
			stuur({"hs3d": "pan", "on": 0 if pp > 0.5 else 1})
		KEY_V:
			in_dashboard = not in_dashboard
			_plaats()
		KEY_R:
			if klaar and v < 0.5:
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
