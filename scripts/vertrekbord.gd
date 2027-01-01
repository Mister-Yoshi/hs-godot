extends Node
## HS Godot: levende vertrekborden. De perronborden en het grote vertrekbord lopen mee met de klok van het spel, met de treinen uit HS Net
## (data/verkeer-….json) en de vertraging die een trein hier echt heeft. Het uiterlijk is dat van HS Reisinformatie op de site (borden/).
## Eén klein venster tekent alle borden om de beurt; het plaatje gaat daarna naar het materiaal van het bord (stations.gd, bord()).

const TEKST := Color("eef3fc")
const DOF := Color("9fb0cf")
const DONKER := Color("0b1638")
const BLAUW := Color("4d7cff")
const GEEL := Color("ffc917")
const ROOD := Color("ff4136")

static var maten := {}         # bestand -> materiaal: alle borden die nu ergens hangen
static var _vers: Array = []   # net opgehangen: meteen tekenen
static var _slot := Mutex.new()     # de wereld wordt op een andere rekenkern gebouwd


static func nieuw(bestand: String, m: StandardMaterial3D) -> void:
	_slot.lock()
	_vers.append([bestand, m])
	_slot.unlock()


var w                          # rijweg.gd
var _vp: SubViewport
var _blad: Control
var _nu := {}                  # wat er getekend wordt
var _klaar := {}               # bestand -> minuut waarop het voor het laatst getekend is
var _rij := {}                 # station -> [[vertrek, aankomst, spoor, rit, vi], …] op tijd
var _bezig := false
var _fr := false


func begin(r) -> void:
	w = r
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 540)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_blad = Control.new()
	_blad.size = Vector2(960, 540)
	_blad.draw.connect(_teken)
	_vp.add_child(_blad)
	lees()


## Alle vertrekken per station uit de dienstregeling.
func lees() -> void:
	_rij.clear()
	var D: Dictionary = w._treinen
	if not D.has("namen"):
		return
	var vi := -1
	for t in D["treinen"]:
		vi += 1
		var K: Array = t["k"]
		for j in K.size():
			if K[j] == null or int(K[j][3]) == 0 or j == K.size() - 1:
				continue
			var deel: Array = t["l"][0]
			for q in t["l"]:
				if int(q[0]) <= j:
					deel = q
			var id: String = D["stations"][int(K[j][0])]
			if not _rij.has(id):
				_rij[id] = []
			_rij[id].append([K[j][2] * 60.0, K[j][1] * 60.0, int(K[j][3]), deel, vi, t["mt"], int(t["n"])])
	for id in _rij:
		_rij[id].sort_custom(func(a, b): return a[0] < b[0])


## De volgende treinen van een station (spoor 0 = alle sporen).
func volgende(id: String, spoor: int, n: int) -> Array:
	var uit := []
	var nu: float = w.nu()
	var laat := {}
	if w.verkeer:
		for t in w.verkeer.treinen:
			if t["uitstel"] > 59.0:
				laat[t["rit"]["vi"]] = t["uitstel"]
	for r in _rij.get(id, []):
		var l: float = laat.get(r[4], 0.0)
		if r[0] + l < nu - 5.0 or spoor > 0 and r[2] != spoor:
			continue
		uit.append({"t": r[0], "laat": int(l / 60.0), "sp": r[2], "l": r[3], "mt": r[5], "n": r[6]})
		if uit.size() >= n:
			break
	return uit


func naam(i: int) -> String:
	return w._treinen["namen"][i][1 if _fr else 0]


## De haltes na dit station.
func verder(id: String, l: Array) -> Array:
	var hier := -1
	var eigen: String = w.g.st[id]["naam"]
	for k in l[4].size() - 1:
		if w._treinen["namen"][int(l[4][k])][0] == eigen:
			hier = k
			break
	return l[4].slice(hier + 1).map(func(i): return naam(int(i)))


func _process(_dt: float) -> void:
	if _bezig or not w or DisplayServer.get_name() == "headless" or _rij.is_empty() or not w.route.stroom:
		return
	var minuut := int(w.nu() / 60.0)
	_slot.lock()
	for q in _vers:
		if maten.has(q[0]):                # hetzelfde bord hangt er al: meteen het beeld van nu
			q[1].albedo_texture = maten[q[0]].albedo_texture
			q[1].emission_texture = q[1].albedo_texture
		maten[q[0]] = q[1]
		_klaar.erase(q[0])
	_vers.clear()
	_slot.unlock()
	var beste := ""
	var af := 2600.0
	for s in w.route.R["stations"]:
		var d: float = absf(w.rijden.pos - s["x"] + 101.0)
		if d > af:
			continue
		for b in maten:
			if _klaar.get(b, -1) != minuut and b.get_slice("-", 1).trim_suffix(".jpg") == s["id"] and is_instance_valid(maten[b]):
				beste = b
				af = d
				break
	if beste != "":
		_maak(beste, minuut)


func _maak(b: String, minuut: int) -> void:
	_bezig = true
	_klaar[b] = minuut
	var id := b.get_slice("-", 1).trim_suffix(".jpg")
	var sp := int(b.get_slice("-", 2)) if b.begins_with("spoor") else 0
	var s: Dictionary = w.g.st[id]
	_fr = sp > 0 and s["gewest"] == "Rutledge" and ((sp - 1) >> 1) % 2 == 1
	_nu = {"id": id, "sp": sp, "r": volgende(id, sp, 2 if sp else 5), "minuut": minuut}
	_blad.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var im := _vp.get_texture().get_image()
	if im and not im.is_empty():
		im.convert(Image.FORMAT_RGB8)
		im.generate_mipmaps()
		var m: StandardMaterial3D = maten[b]
		var t := ImageTexture.create_from_image(im)
		m.albedo_texture = t
		m.emission_texture = t
	_bezig = false


# ---------- tekenen ----------

func _t(p: Vector2, t: String, maat: int, k := TEKST, vet := true, b := -1.0, uit := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	var f: Font = load("res://fonts/Outfit-Bold.ttf" if vet else "res://fonts/Outfit-Regular.ttf")
	while b > 0.0 and maat > 12 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, maat).x > b:      # past altijd
		maat -= 1
	_blad.draw_string(f, p, t, uit, b, maat, k)
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, maat).x


func _vak(r: Rect2, k: Color, rond := 8, rand := Color.TRANSPARENT) -> void:
	var d := StyleBoxFlat.new()
	d.bg_color = k
	d.set_corner_radius_all(rond)
	if rand.a > 0.0:
		d.border_color = rand
		d.set_border_width_all(2)
	_blad.draw_style_box(d, r)


func _schuin(r: Rect2, k: Color) -> void:
	var s := r.size.y * 0.32
	_blad.draw_colored_polygon(PackedVector2Array([r.position + Vector2(s, 0), r.position + Vector2(r.size.x + s, 0), r.position + Vector2(r.size.x, r.size.y), r.position + Vector2(0, r.size.y)]), k)


## Lijnblokje: S rond, de andere schuin. Geeft de breedte.
func _lijn(p: Vector2, l: Array, maat: int) -> float:
	var L: Dictionary = w._treinen["lijnen"][int(l[3])]
	var t: String = L["l"]
	if _fr:
		t = t.replace("HST", "TGV")
	var k := Color(L["kl"])
	var f: Font = load("res://fonts/Outfit-Bold.ttf")
	var b := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, maat).x + maat * 1.1
	var h := maat * 1.5
	if L["cat"] == "S":
		_vak(Rect2(p, Vector2(b, h)), k, int(h * 0.5))
	else:
		_schuin(Rect2(p, Vector2(b, h)), k)
	_t(p + Vector2(maat * 0.55 + (0.0 if L["cat"] == "S" else h * 0.16), h * 0.5 + maat * 0.36), t, maat, Color("0a1226") if k.get_luminance() > 0.6 else Color.WHITE)
	return b + h * 0.35


func _klokt(s: float) -> String:
	var t := int(s) % 86400
	return "%02d:%02d" % [t / 3600, t / 60 % 60]


func _over(r: Dictionary) -> String:
	var m: int = int(r["t"] / 60.0) + r["laat"] - int(_nu["minuut"])
	return ("dans %d min" if _fr else "over %d min") % m if m > 0 else ("maintenant" if _fr else "nu")


func _teken() -> void:
	if _nu.is_empty():
		return
	_blad.draw_rect(Rect2(0, 0, 960, 540), Color("040a1c"))
	if _nu["sp"] > 0:
		_perron()
	else:
		_overzicht()


func _streep(x: float, y: float, b: float, h: float) -> void:
	_blad.draw_rect(Rect2(x, y, b * 0.46, h), ROOD)
	_blad.draw_rect(Rect2(x + b * 0.46, y, b * 0.37, h), BLAUW)
	_blad.draw_rect(Rect2(x + b * 0.83, y, b * 0.17, h), Color("a5a8ab"))


func _perron() -> void:
	var R: Array = _nu["r"]
	var tijd := _klokt(float(_nu["minuut"]) * 60.0)
	_vak(Rect2(776, 20, 164, 52), Color("060f2a"), 8, BLAUW)
	_t(Vector2(776, 59), tijd, 40, TEKST, true, 164, HORIZONTAL_ALIGNMENT_CENTER)
	if R.is_empty() or R[0]["t"] - w.nu() > 5400.0:
		_t(Vector2(60, 250), "Aucun train au départ de cette voie" if _fr else "Geen trein vanaf dit spoor", 42, TEKST, true, 840)
		if R:
			_t(Vector2(60, 310), ("Prochain train à %s vers %s" if _fr else "Volgende trein om %s naar %s") % [_klokt(R[0]["t"]), naam(int(R[0]["l"][4][-1]))], 28, DOF, false, 840)
		_spoor(Rect2(60, 60, 76, 76), 44)
		return
	var q: Dictionary = R[0]
	_vak(Rect2(20, 20, 400, 500), Color("f2f4fa"), 10)
	_streep(20, 20, 400, 6)
	_blad.draw_rect(Rect2(20, 26, 400, 76), Color("dbe2f2"))
	_t(Vector2(36, 86), _klokt(q["t"]), 58, DONKER)
	if q["laat"] > 0:
		_vak(Rect2(300, 44, 104, 40), ROOD, 20)
		_t(Vector2(300, 73), "+%d min" % q["laat"], 25, Color.WHITE, true, 104, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_vak(Rect2(262, 44, 142, 40), Color("f2f4fa"), 20, DONKER)
		_t(Vector2(262, 71), "à l’heure" if _fr else "op tijd", 22, DONKER, true, 142, HORIZONTAL_ALIGNMENT_CENTER)
	_t(Vector2(36, 158), naam(int(q["l"][4][-1])), 42, DONKER, true, 368)
	var b := _lijn(Vector2(36, 176), q["l"], 24)
	_t(Vector2(48 + b, 203), ("train " if _fr else "trein ") + str(q["l"][2]), 21, Color("33415f"), false, 206.0 - b)
	_vak(Rect2(266, 174, 138, 40), Color("22306b"), 8)
	_t(Vector2(266, 202), _over(q), 22, Color.WHITE, true, 138, HORIZONTAL_ALIGNMENT_CENTER)
	_blad.draw_rect(Rect2(36, 234, 368, 3), DONKER)
	_t(Vector2(36, 268), ("Puis" if _fr else "Daarna"), 20, Color("5a6784"), false)
	if R.size() > 1:
		_t(Vector2(36, 310), _klokt(R[1]["t"]), 34, DONKER)
		_t(Vector2(140, 310), naam(int(R[1]["l"][4][-1])), 30, DONKER, true, 264)
		_lijn(Vector2(140, 324), R[1]["l"], 20)
	_blad.draw_rect(Rect2(20, 400, 400, 120), Color("dbe2f2"))
	var mt: String = w.trein.SOORTEN[q["mt"]][0] if w.trein.SOORTEN.has(q["mt"]) else ""
	_t(Vector2(36, 448), ("%d× " % q["n"] if q["n"] > 1 else "") + mt, 28, DONKER, true, 280)
	_t(Vector2(36, 484), "Voie" if _fr else "Spoor", 22, Color("5a6784"), false)
	_spoor(Rect2(328, 420, 76, 76), 46)
	# haltes
	var hs: Array = verder(_nu["id"], q["l"])
	var n := hs.size()
	var eigen: String = w.g.st[_nu["id"]]["naamFr" if _fr else "naam"]
	var lijst := [eigen] + (hs if n <= 8 else hs.slice(0, 6) + ["…"] + hs.slice(-1))
	for i in lijst.size():
		var y := 124.0 + i * 46.0
		if i + 1 < lijst.size():
			_blad.draw_rect(Rect2(485, y, 7, 46), BLAUW)
		_blad.draw_circle(Vector2(488.5, y), 12.0 if i == 0 else 9.5, BLAUW)
		_blad.draw_circle(Vector2(488.5, y), 7.0 if i == 0 else 5.0, Color("040a1c"))
		_t(Vector2(518, y + 11), lijst[i], 34 if i == 0 or i == lijst.size() - 1 else 30, TEKST, i == 0 or i == lijst.size() - 1, 420)


func _spoor(r: Rect2, maat: int) -> void:
	_vak(r, GEEL, 10)
	_t(Vector2(r.position.x, r.position.y + r.size.y * 0.5 + maat * 0.36), str(_nu["sp"]), maat, Color("0a1226"), true, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _overzicht() -> void:
	var s: Dictionary = w.g.st[_nu["id"]]
	for i in 3:
		_schuin(Rect2(18 + i * 15, 16, 12, 28), [ROOD, BLAUW, Color("a5a8ab")][i])
	_t(Vector2(80, 33), s["naam"], 30)
	_t(Vector2(80, 54), "Vertrek", 17, DOF, false)
	_t(Vector2(760, 46), _klokt(float(_nu["minuut"]) * 60.0), 38, TEKST, true, 180, HORIZONTAL_ALIGNMENT_RIGHT)
	_streep(0, 64, 960, 4)
	var R: Array = _nu["r"]
	if R.is_empty():
		_t(Vector2(40, 280), "Vandaag rijden er geen treinen meer", 40)
	for i in R.size():
		var q: Dictionary = R[i]
		var y := 72.0 + i * 92.0
		_blad.draw_rect(Rect2(0, y, 960, 92), Color("0a1430") if i % 2 else Color("060d22"))
		_t(Vector2(20, y + 48), _klokt(q["t"]), 42)
		if q["laat"] > 0:
			_t(Vector2(22, y + 78), "+%d min" % q["laat"], 24, ROOD)
		_lijn(Vector2(140, y + 14), q["l"], 24)
		_t(Vector2(144, y + 78), str(q["l"][2]), 17, DOF, false)
		_t(Vector2(300, y + 48), naam(int(q["l"][4][-1])), 38, TEKST, true, 400)
		var via: Array = verder(_nu["id"], q["l"])
		via.pop_back()
		if via:
			_t(Vector2(300, y + 78), "via " + ", ".join(via.slice(0, 4)), 20, DOF, false, 400)
		_vak(Rect2(716, y + 26, 130, 40), Color("22306b"), 8)
		_t(Vector2(716, y + 54), _over(q), 22, Color.WHITE, true, 130, HORIZONTAL_ALIGNMENT_CENTER)
		_vak(Rect2(872, y + 12, 68, 68), GEEL, 8)
		_t(Vector2(872, y + 61), str(q["sp"]), 42, Color("0a1226"), true, 68, HORIZONTAL_ALIGNMENT_CENTER)
