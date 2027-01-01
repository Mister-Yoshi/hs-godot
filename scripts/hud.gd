extends Control
## HS Godot: de HUD (ontwerp C, dienstkaart, met de hendel van B). Rechtsboven je rit met de volgende haltes en wat je nu moet doen,
## linksonder de hendel, je snelheid en het cabinesein, onderin een hint als je iets kunt gebruiken. Tab = aan of uit, F1 = alle toetsen.
## De rijtijden komen uit HS Net; de DMI blijft de baas en staat op het cabinescherm.

const TEKST := Color("eef3fc")
const DOF := Color("b4c1dc")
const ROOD := Color("ff4136")
const BLAUW := Color("4d7cff")
const GROEN := Color("1fd38a")
const GEEL := Color("ffc917")
const VLAK := Color(0.024, 0.043, 0.094, 0.84)
const TOETSEN := [["Rijden", [["W S", "hendel"], ["X", "hendel op nul"], ["B", "volle rem"], ["Spatie", "bevestigen"], ["Enter", "vertrek"], ["P", "stroomafnemer"], ["O", "deuren"], ["K", "koppeling"], ["U", "tweede stel"], ["M", "andere trein"], ["H", "hoorn"], ["T", "GSM-R"], ["J", "springen, klok vooruit"], ["Y", "machinist rijdt"], ["R", "opnieuw"]]],
	["Te voet", [["E", "opstaan, gebruiken"], ["WASD", "lopen"], ["Shift", "rennen"], ["F", "alle deuren"], ["K", "HS-Kaart"], ["M", "andere trein"], ["C", "jezelf, vrije camera"], ["N", "ander uniform"], ["Esc", "muis los"]]],
	["Altijd", [["C", "vrije camera"], ["V", "DMI groot"], ["Z", "volgend dagdeel"], ["Shift Z", "echte tijd"], ["G", "geluid"], ["Tab", "HUD aan of uit"], ["F1", "deze lijst"]]]]

var rijden
var lopen
var hulp := false
var aan := true
var _vet: Font = load("res://fonts/Outfit-Bold.ttf")
var _gewoon: Font = load("res://fonts/Outfit-Regular.ttf")
var _s := 1.0
var _tel := 0.0
var _hendel := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	_hendel = move_toward(_hendel, rijden.hendel / 100.0, dt * 4.0)
	_tel -= dt
	if _tel <= 0.0 or absf(_hendel - rijden.hendel / 100.0) > 0.001:
		_tel = 0.1
		queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_TAB:
			aan = not aan
		elif e.keycode == KEY_F1:
			hulp = not hulp
		else:
			return
		queue_redraw()
		get_viewport().set_input_as_handled()


func _t(p: Vector2, t: String, maat: float, k := TEKST, vet := false, uit := HORIZONTAL_ALIGNMENT_LEFT, b := -1.0) -> float:
	var f := _vet if vet else _gewoon
	draw_string(f, p, t, uit, b, int(maat * _s), k)
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(maat * _s)).x


func _br(t: String, maat: float, vet := false) -> float:
	return (_vet if vet else _gewoon).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(maat * _s)).x


func _doos(r: Rect2, k: Color, rond := 14.0) -> void:
	var d := StyleBoxFlat.new()
	d.bg_color = k
	d.set_corner_radius_all(int(rond * _s))
	d.anti_aliasing_size = 1.0
	draw_style_box(d, r)


## Welke haltes staan op de kaart: [naam, tijd, 0 = geweest, 1 = nu, 2 = straks, spoor]
func haltes() -> Array:
	var uit := []
	var w = rijden.rijweg
	var onderweg: bool = not w or w.actief and not w.wacht_kop
	if w and not onderweg:
		uit.append([w.naam(w.plaats), "", 1, w.sp])
		if w.actief and w.delen:
			for id in w.delen[0].slice(1, 4):
				uit.append([w.naam(id), "", 2, 0])
		return uit
	var staat: bool = rijden.v < 0.5 and rijden.fase != rijden.Fase.RIJDEN
	for i in range(rijden.halte - 1, mini(rijden.haltes.size(), rijden.halte + 3)):
		var h: Dictionary = rijden.haltes[i]
		var tijd: String = w.plantijd(i) if w else ""
		uit.append([h["naam"], tijd, (1 if staat else 0) if i < rijden.halte else (1 if i == rijden.halte and not staat else 2), int(h["sp"])])
	return uit


func _draw() -> void:
	if not rijden or size.y < 100.0:
		return
	_s = size.y / 900.0
	if hulp:
		_hulp()
	if not aan:
		return
	_kaart()
	if lopen.kijken.vrij:
		_hint(lopen.kijken.hint(), 0.955)
		if not lopen.te_voet:
			_bok()
	elif lopen.te_voet:
		_hint(lopen._tip.text if lopen._tip else "")
	else:
		_bok()
		var kan: String = lopen._tip.text if lopen._tip else ""
		if kan != "" and not (rijden.rijweg and rijden.rijweg.open()):
			_hint(kan, 0.955)


func _kaart() -> void:
	var b := 400.0 * _s
	var x := size.x - b - 26.0 * _s
	var y := 24.0 * _s
	var r := haltes()
	var nu: String = rijden.melding.text if rijden.melding else ""
	if lopen.te_voet and lopen._waar != "":
		nu = lopen._waar
	var fs := int(18.0 * _s)
	var hn := _gewoon.get_multiline_string_size(nu, HORIZONTAL_ALIGNMENT_LEFT, b - 40.0 * _s, fs).y if nu != "" else 0.0
	var hoog := (52.0 + 16.0 + r.size() * 34.0) * _s + (hn + 48.0 * _s if nu != "" else 8.0 * _s)
	_doos(Rect2(x, y, b, hoog), VLAK, 16.0)
	_doos(Rect2(x, y, b, 52.0 * _s), Color("101d40"), 16.0)
	draw_rect(Rect2(x, y + 30.0 * _s, b, 22.0 * _s), Color("101d40"))
	for i in 3:                                        # HS-streep, schuin
		var q := Vector2(x + (20.0 + i * 15.0) * _s, y + 17.0 * _s)
		draw_colored_polygon(PackedVector2Array([q + Vector2(5, 0) * _s, q + Vector2(17, 0) * _s, q + Vector2(12, 18) * _s, q + Vector2(0, 18) * _s]), [ROOD, BLAUW, Color("a5a8ab")][i])
	var lijn: String = rijden.lijn if not (rijden.rit.get("rang")) else "Rangeren"
	_t(Vector2(x + 78.0 * _s, y + 34.0 * _s), lijn + (" · 2 stellen" if rijden.dubbel else "") + (" · AUTO" if rijden.rijweg and rijden.rijweg.dienst.auto else ""), 21.0, TEKST, true)
	if rijden.rijweg:
		_t(Vector2(x, y + 34.0 * _s), rijden.rijweg.tijd(), 21.0, TEKST, true, HORIZONTAL_ALIGNMENT_RIGHT, b - 20.0 * _s)
	y += 60.0 * _s
	for i in r.size():
		var h: Array = r[i]
		var m := Vector2(x + 29.0 * _s, y + 17.0 * _s)
		if i > 0:
			draw_line(m - Vector2(0, 26.0 * _s), m - Vector2(0, 9.0 * _s), Color("4a5f94"), 3.0 * _s)
		var k: Color = [GROEN, GEEL, Color("7f93c6")][h[2]]
		draw_circle(m, 7.0 * _s, k)
		if h[2] == 2:
			draw_circle(m, 4.0 * _s, Color("0a1430"))
		var bx := x + 50.0 * _s
		var brd := _t(Vector2(bx, y + 24.0 * _s), h[0], 19.0, TEKST if h[2] else DOF, h[2] == 1)
		if h[3] > 0:
			var sb := _br(str(h[3]), 16.0, true) + 14.0 * _s
			_doos(Rect2(bx + brd + 10.0 * _s, y + 7.0 * _s, sb, 22.0 * _s), GEEL, 5.0)
			_t(Vector2(bx + brd + 10.0 * _s, y + 24.0 * _s), str(h[3]), 16.0, Color("0a1226"), true, HORIZONTAL_ALIGNMENT_CENTER, sb)
		if h[1] != "":
			_t(Vector2(x, y + 24.0 * _s), h[1], 18.0, ROOD if h[1].contains("+") else (TEKST if h[2] == 1 else DOF), h[2] == 1, HORIZONTAL_ALIGNMENT_RIGHT, b - 20.0 * _s)
		y += 34.0 * _s
	if nu != "":
		y += 8.0 * _s
		draw_line(Vector2(x + 20.0 * _s, y), Vector2(x + b - 20.0 * _s, y), Color("2a3c6c"), 1.0)
		var af: float = maxf(0.0, rijden.stopbord - rijden.pos)
		_t(Vector2(x + 20.0 * _s, y + 22.0 * _s), "Nu", 15.0, DOF)
		if not lopen.te_voet and rijden.fase == rijden.Fase.RIJDEN:
			_t(Vector2(x, y + 22.0 * _s), "nog " + (("%.1f km" % (af / 1000.0)).replace(".", ",") if af > 1500.0 else "%d m" % roundi(af)), 15.0, DOF, false, HORIZONTAL_ALIGNMENT_RIGHT, b - 20.0 * _s)
		draw_multiline_string(_vet, Vector2(x + 20.0 * _s, y + 44.0 * _s), nu, HORIZONTAL_ALIGNMENT_LEFT, b - 40.0 * _s, fs, -1, TEKST)


func _bok() -> void:
	# hendel: midden = nul, omhoog = tractie, omlaag = rem
	var h := 210.0 * _s
	var x := 34.0 * _s
	var y := size.y - h - 34.0 * _s
	_doos(Rect2(x, y, 16.0 * _s, h), VLAK, 8.0)
	var m := y + h * 0.5
	var u := _hendel * h * 0.5
	if absf(u) > 1.0:
		_doos(Rect2(x, m - u, 16.0 * _s, u) if u > 0.0 else Rect2(x, m, 16.0 * _s, -u), GROEN if u > 0.0 else (ROOD if _hendel < -0.99 else GEEL), 6.0)
	draw_rect(Rect2(x - 7.0 * _s, m - 1.0, 30.0 * _s, 2.0), Color(1, 1, 1, 0.8))
	_doos(Rect2(x - 10.0 * _s, m - u - 6.0 * _s, 36.0 * _s, 12.0 * _s), Color.WHITE, 5.0)
	# snelheid en cabinesein
	var px := x + 46.0 * _s
	var py := size.y - 92.0 * _s
	var v := str(roundi(rijden.v))
	var sein := []
	if rijden.niveau == "HTC" and rijden.cab_v > 0:
		sein = [{"g": Color("19e884"), "y": GEEL, "b": BLAUW}.get(rijden.cab_k, DOF), "BD" if rijden.cab == "BD" else str(rijden.cab_v)]
	elif rijden.niveau != "":
		sein = [BLAUW, rijden.niveau]
	var bv := _br(v, 46.0, true)
	var br := bv + 74.0 * _s + (_br(sein[1], 24.0, true) + 46.0 * _s if sein else 0.0) + 22.0 * _s
	_doos(Rect2(px, py, br, 58.0 * _s), VLAK, 29.0)
	_t(Vector2(px + 22.0 * _s, py + 45.0 * _s), v, 46.0, TEKST, true)
	_t(Vector2(px + 28.0 * _s + bv, py + 45.0 * _s), "km/h", 18.0, DOF)
	if sein:
		draw_circle(Vector2(px + bv + 96.0 * _s, py + 29.0 * _s), 11.0 * _s, sein[0])
		_t(Vector2(px + bv + 114.0 * _s, py + 38.0 * _s), sein[1], 24.0, TEKST, true)
	var t := "nul"
	if rijden.hendel > 0:
		t = "tractie %d%%" % rijden.hendel
	elif rijden.hendel < 0:
		t = "rem %d%%" % -rijden.hendel
	draw_string_outline(_gewoon, Vector2(px + 6.0 * _s, py - 12.0 * _s), t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18.0 * _s), int(6.0 * _s), Color(0.02, 0.04, 0.09, 0.8))
	_t(Vector2(px + 6.0 * _s, py - 12.0 * _s), t, 18.0)
	# waarschuwing midden in beeld
	var roep := ""
	var kleur := GEEL
	if rijden.noodrem:
		roep = "NOODREM: stilstaan, dan spatie"
		kleur = ROOD
	elif rijden.ack:
		roep = "Spatie = bevestigen"
	if roep != "":
		var b := _br(roep, 26.0, true) + 56.0 * _s
		_doos(Rect2((size.x - b) * 0.5, size.y * 0.14, b, 54.0 * _s), Color(kleur, 0.94), 10.0)
		_t(Vector2((size.x - b) * 0.5, size.y * 0.14 + 36.0 * _s), roep, 26.0, Color("0a1226") if kleur == GEEL else Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER, b)


## "E = deur openen · F = alle deuren" als toetsen met tekst.
func _hint(t: String, waar := 0.90) -> void:
	if t == "":
		return
	var stuk := []
	var b := 0.0
	for q in t.split(" · "):
		var i := q.find(" = ")
		var k := q.left(i) if i > 0 and i < 8 else ""
		var z := q.substr(i + 3) if k != "" else q
		z = z.left(1).to_upper() + z.substr(1)
		var kb := maxf(30.0 * _s, _br(k, 18.0, true) + 16.0 * _s) if k != "" else 0.0
		stuk.append([k, z, kb])
		b += kb + (10.0 * _s if k != "" else 0.0) + _br(z, 21.0) + 26.0 * _s
	b += 18.0 * _s
	var x := (size.x - b) * 0.5
	var y := size.y * waar - 24.0 * _s
	_doos(Rect2(x, y, b, 48.0 * _s), VLAK, 24.0)
	x += 22.0 * _s
	for q in stuk:
		if q[0] != "":
			_doos(Rect2(x, y + 9.0 * _s, q[2], 30.0 * _s), Color.WHITE, 6.0)
			_t(Vector2(x, y + 31.0 * _s), q[0], 18.0, Color("0a1226"), true, HORIZONTAL_ALIGNMENT_CENTER, q[2])
			x += q[2] + 10.0 * _s
		x += _t(Vector2(x, y + 31.0 * _s), q[1], 21.0) + 26.0 * _s


func _hulp() -> void:
	var r := Rect2(size.x * 0.5 - 520.0 * _s, 150.0 * _s, 1040.0 * _s, 560.0 * _s)
	_doos(r, Color(VLAK, 0.95), 18.0)
	for i in TOETSEN.size():
		var x := r.position.x + (40.0 + i * 336.0) * _s
		var y := r.position.y + 56.0 * _s
		_t(Vector2(x, y), TOETSEN[i][0], 26.0, TEKST, true)
		for q in TOETSEN[i][1]:
			y += 36.0 * _s
			var kb := maxf(32.0 * _s, _br(q[0], 16.0, true) + 16.0 * _s)
			_doos(Rect2(x, y - 20.0 * _s, kb, 27.0 * _s), Color.WHITE, 5.0)
			_t(Vector2(x, y), q[0], 16.0, Color("0a1226"), true, HORIZONTAL_ALIGNMENT_CENTER, kb)
			_t(Vector2(x + 90.0 * _s, y), q[1], 19.0, DOF)
