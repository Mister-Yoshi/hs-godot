extends Control
## HS Godot: het beeld van de GSM-R in de cabine (ontwerp C, kaart, met het gesprek van B). 800 × 600; rijweg.gd is de baas.

const ROOD := Color("ff4136")
const BLAUW := Color("4d7cff")
const GROEN := Color("1fd38a")
const GEEL := Color("ffc917")
const TEKST := Color("eef3fc")
const DOF := Color("9fb0cf")
const VLAK := Color("111f42")

var baas
var kies := ""                # aangetikt station
var gesprek := false          # gesprek in beeld in plaats van de kaart
var _vet: Font = load("res://fonts/Outfit-Bold.ttf")
var _gewoon: Font = load("res://fonts/Outfit-Regular.ttf")
var _knoppen: Array = []      # [Rect2, Callable]
var _tijd := 0.0


func tik(dt: float) -> void:
	_tijd += dt
	if _tijd > 0.5:           # treintje op de kaart, knipperen bij een radiowissel
		_tijd = 0.0
		queue_redraw()


func klik(p: Vector2) -> void:
	for i in range(_knoppen.size() - 1, -1, -1):
		if _knoppen[i][0].has_point(p):
			_knoppen[i][1].call()
			queue_redraw()
			return


## Enter: de groene knop.
func enter() -> void:
	if baas.radio != baas.radio_moet:
		baas.wissel_radio()
	elif gesprek:
		if baas._tel <= 0.0:
			gesprek = false
			if baas.actief:
				baas.toon(false)
	elif kies != "":
		baas.vraag(kies)
	queue_redraw()


## Cijfer: het zoveelste station hiernaast.
func cijfer(i: int) -> void:
	var b: Array = baas.g.buren(baas.plaats)
	if i < b.size() and baas.kan_vragen():
		gesprek = false
		kies = b[i]
		queue_redraw()


func _t(p: Vector2, t: String, maat: int, k := TEKST, vet := false, b := -1.0, uit := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_vet if vet else _gewoon, p, t, uit, b, maat, k)


func _knop(r: Rect2, t: String, k: Color, doe: Callable, aan := true, maat := 28) -> void:
	draw_style_box(_doos(k if aan else Color(k, 0.3), 12), r)
	_t(Vector2(r.position.x, r.position.y + r.size.y * 0.5 + maat * 0.35), t, maat, TEKST if aan else Color(TEKST, 0.4), true, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if aan:
		_knoppen.append([r, doe])


static func _doos(k: Color, r: int) -> StyleBoxFlat:
	var d := StyleBoxFlat.new()
	d.bg_color = k
	d.set_corner_radius_all(r)
	return d


func _draw() -> void:
	if baas == null:
		return
	_knoppen.clear()
	draw_rect(Rect2(0, 0, 800, 600), Color("040a1c"))
	var los: bool = baas.radio != baas.radio_moet
	_t(Vector2(28, 62), "GSM-R", 38, GROEN, true)
	_t(Vector2(160, 60), "Verkeersleiding " + baas.radio, 24, DOF)
	for i in 4:
		var h := 12.0 + i * 7.0
		draw_rect(Rect2(560 + i * 13, 64 - h, 8, h), (GEEL if fmod(Time.get_ticks_msec() / 500.0, 2.0) < 1.0 else Color(DOF, 0.3)) if los else GROEN)
	_knop(Rect2(632, 22, 144, 60), "ALARM", ROOD, baas.alarm)
	if los or gesprek:
		_gesprek(los)
	else:
		_kaart()


# ---------- kaart ----------

func _plek(id: String) -> Vector2:
	var s: Dictionary = baas.g.st[id]
	if s["schema"]:
		return Vector2(s["schema"][0] * 1.64 + 12.0, s["schema"][1] * 1.72 + 92.0)
	var a := Vector2(INF, INF)
	var b := -a
	for q in baas.g.st.values():
		a = a.min(Vector2(q["kaart"][0], q["kaart"][1]))
		b = b.max(Vector2(q["kaart"][0], q["kaart"][1]))
	var f := minf(700.0 / maxf(1.0, b.x - a.x), 350.0 / maxf(1.0, b.y - a.y))
	return Vector2(50, 120) + (Vector2(s["kaart"][0], s["kaart"][1]) - a) * f


func _kaart() -> void:
	var pad: Array = baas.pad_nu()
	var b: Dictionary = {}
	if pad.is_empty() and kies != "" and kies != baas.plaats:
		b = baas.bekijk(kies)
		pad = b.get("pad", [])
	var kl := GROEN if baas.actief else GEEL
	for v in baas.g.D["vakken"]:
		draw_line(_plek(v["a"]), _plek(v["b"]), Color("ff4136", 0.75) if v["hsl"] else Color("35508f"), 5.0, true)
	if baas.g.st.has("tc"):
		draw_line(_plek(baas.g.tc_station()), _plek("tc"), Color(GEEL, 0.6), 4.0, true)
	for i in range(1, pad.size()):
		draw_line(_plek(pad[i - 1]), _plek(pad[i]), kl, 10.0, true)
	var bu: Array = baas.g.buren(baas.plaats) if baas.kan_vragen() else []
	for id in baas.g.st:
		var p := _plek(id)
		var hier: bool = id == baas.plaats
		var gek: bool = id == (baas.doel if baas.actief else kies)
		draw_circle(p, 15.0 if hier or gek else 11.0, Color("040a1c"))
		draw_circle(p, 12.0 if hier or gek else 8.0, BLAUW if hier else (kl if gek else TEKST))
		var nm: String = baas.naam(id)
		if id in bu:
			nm = "%d  %s" % [bu.find(id) + 1, nm]
		_label(id, p, nm, Color("a9c0ff") if hier else (kl if gek else Color("cdd8ee")), hier or gek)
		if not hier and baas.kan_vragen():
			_knoppen.append([Rect2(p - Vector2(34, 26), Vector2(68, 52)), func(): kies = id])
	if baas.actief and not baas.wacht_kop and baas.rijden.haltes.size() > baas.rijden.halte:   # hier rijdt de trein
		var a: Dictionary = baas.rijden.haltes[baas.rijden.halte - 1]
		var e: Dictionary = baas.rijden.haltes[baas.rijden.halte]
		for h in baas.route.R["stations"]:           # ook waar je doorrijdt
			if a["id"] != "tc" and e["id"] != "tc":
				if h["x"] <= baas.rijden.pos and h["x"] > a["x"]:
					a = h
				elif h["x"] > baas.rijden.pos and h["x"] < e["x"]:
					e = h
		var t := clampf((baas.rijden.pos - a["x"]) / (e["x"] - a["x"]), 0.0, 1.0)
		var q := _plek(a["id"]).lerp(_plek(e["id"]), t)
		draw_circle(q, 13.0, Color("040a1c"))
		draw_circle(q, 10.0, ROOD)
	# onderaan: wat je gekozen hebt
	if baas.actief:
		_t(Vector2(28, 548), "Rijweg naar " + baas.naam(baas.doel), 28, TEKST, true)
		_t(Vector2(28, 580), "Eerst kopmaken" if baas.wacht_kop else "Volgende halte %s" % baas.rijden.naar, 22, DOF)
	elif not baas.kan_vragen():
		_t(Vector2(28, 560), "Een rijweg vragen kan als je stilstaat op een station", 24, DOF)
	else:
		if b:
			_t(Vector2(28, 548), "%s, %d km" % [baas.naam(kies), roundi(b["km"])] if not "tc" in b["pad"] else baas.naam(kies), 28, TEKST, true)
			var via: Array = b["pad"].slice(1, -1)
			var uit: String = "via " + ", ".join(via.map(func(q): return baas.naam(q))) if via else "rechtstreeks"
			if b["kop"]:
				uit = "kopmaken, " + uit
			var sp_: int = baas.keus(kies)
			if sp_:
				_knop(Rect2(388, 520, 46, 58), "‹", VLAK, func(): baas.wissel_keus(kies, -1), true, 34)
				_knop(Rect2(498, 520, 46, 58), "›", VLAK, func(): baas.wissel_keus(kies, 1), true, 34)
				draw_style_box(_doos(GEEL, 8), Rect2(440, 524, 52, 50))
				_t(Vector2(440, 559), str(sp_), 28, Color("0a1226"), true, 52, HORIZONTAL_ALIGNMENT_CENTER)
				if "tc" in b["pad"]:
					uit = "Rangeren" + (", eerst kopmaken" if b["kop"] else "") + ". Kies je spoor"
			_t(Vector2(28, 580), _kort(uit, 500.0 if not sp_ else 350.0, 20), 20, DOF)
		else:
			_t(Vector2(28, 560), "Tik een station aan, of kies een cijfer", 24, DOF)
		_knop(Rect2(556, 516, 220, 66), "Vraag rijweg", Color("0f8f5c"), func(): baas.vraag(kies), not b.is_empty())


func _kort(t: String, b: float, maat: int) -> String:
	while _gewoon.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, maat).x > b and t.length() > 4:
		t = t.left(-4).rstrip(" ,") + "…"
	return t


const LABEL := {"s2": [-1, 8], "s24": [-1, 6], "s25": [1, 8], "s7": [1, 8], "s41": [-1, -16], "s807": [0, -20], "s4": [0, -20], "s39": [0, -20], "s200": [2, 36], "qmx50o550": [2, 36], "tc": [-1, 8]}

func _label(id: String, p: Vector2, t: String, k: Color, vet: bool) -> void:
	var f := _vet if vet else _gewoon
	var b := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	var l: Array = LABEL.get(id, [0, 36])
	var x := p.x - b * 0.5
	if l[0] == 1:
		x = p.x + 20.0
	elif l[0] == -1:
		x = p.x - 20.0 - b
	elif l[0] == 2:
		x = p.x - 24.0
	x = clampf(x, 8.0, 792.0 - b)
	draw_string_outline(f, Vector2(x, p.y + l[1]), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 7, Color("040a1c"))
	draw_string(f, Vector2(x, p.y + l[1]), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, k)


# ---------- gesprek ----------

func _gesprek(los: bool) -> void:
	var y := 500.0
	var i: int = baas.log.size() - 1
	while i >= 0 and y > 120.0:       # van onder naar boven
		var wie: String = baas.log[i][0]
		var t: String = baas.log[i][1]
		var h := _gewoon.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, 540, 27).y
		var r := Rect2(28 if wie != "ik" else 188, y - h - 58, 584, h + 50)
		if r.position.y < 92.0:
			break
		draw_style_box(_doos(Color("1c3c8f") if wie == "ik" else (Color("5a4a08") if wie == "sys" else VLAK), 16), r)
		_t(r.position + Vector2(20, 28), {"ik": "Jij", "vl": "Verkeersleiding " + baas.radio, "sys": "GSM-R"}[wie], 19, DOF)
		draw_multiline_string(_gewoon, r.position + Vector2(20, 60), t, HORIZONTAL_ALIGNMENT_LEFT, 540, 27, -1, TEKST)
		y = r.position.y - 6.0
		i -= 1
	if los:
		_knop(Rect2(28, 516, 748, 66), "Overschakelen naar Verkeersleiding " + baas.radio_moet, Color("0f8f5c"), baas.wissel_radio)
	else:
		_knop(Rect2(28, 516, 748, 66), "Wachten op antwoord…" if baas._tel > 0.0 else "Begrepen", Color("0f8f5c"), enter, baas._tel <= 0.0)
