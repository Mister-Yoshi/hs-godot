extends Node3D
## HS Godot: rondlopen, in en buiten de trein. E op de bok (stilstand) = opstaan, E bij de machinistenstoel = weer gaan rijden.
## E bij de personeelsdeur = openen met je HS-Kaart (vanaf de grond klim je naar binnen), E bij een stoel = gaan zitten.
## E bij een poortje = kaart voorhouden, E bij een automaat = kaartje halen, K = HS-Kaart pakken of wegstoppen.
## Muis = kijken, WASD of pijlen = lopen, Shift = rennen, spatie = springen, Esc = muis los (klik = weer vast).

const LOOP := 1.7             # m/s, wandelen
const REN := 5.2
const OOG := 1.68
const UITLEG := "Te voet · muis = kijken · WASD = lopen · Shift = rennen · spatie = springen\nE = gebruiken (deur, stoel, kaart, automaat) · K = HS-Kaart · Esc = muis los · C = jezelf zien, nog eens C = vrije camera"

@export var rijden: Node
@export var route: Node3D
@export var kijken: Node3D
@export var bok: Camera3D
@export var info: Label

var te_voet := false
var van_buiten := false       # C te voet: jezelf van achteren zien
var _was_vrij := false
var ik                        # scripts/personage.gd: je lichaam en je handen
var hud: Control
var plek := Vector3.ZERO       # x, y (links), z van je voeten
var _snel := Vector2.ZERO
var _val := 0.0
var _op_grond := true
var _yaw := 0.0
var _lok_trein := Vector3(1e6, 0, 0)      # je plek in de trein, zodat je meegaat als hij rijdt
var _neus := 0.0
var _pitch := 0.0
var _stap := 0.0
var _voet := 0
var _cam: Camera3D
var _geluid := {}
var _tip: Label
var _zit: Array = []          # stoel waar je op zit (trein.gd)
var _waar := ""
var hs_kaart := true          # personeel: HS-Kaart op zak. Uit = reiziger, dan heb je een kaartje nodig
var kaartje := false
var _hand: MeshInstance3D
var _hand_m := {}
var _hand_op := 0.0
var kaart_plek := Vector3.ZERO  # midden van de kaart, gezien vanaf je ogen
var _scan_t := 0.0
var _melding := ""
var _melding_t := 0.0


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 72.0
	_cam.near = 0.06
	_cam.far = 9000.0
	add_child(_cam)
	var q := QuadMesh.new()
	q.size = Vector2(0.0856, 0.054)
	_hand = MeshInstance3D.new()
	_hand.mesh = q
	_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand.visible = false
	_cam.add_child(_hand)
	for n in ["stap_steen", "stap_gras", "kaartje"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://geluid/%s.wav" % n)
		p.volume_db = -17.0
		p.max_polyphony = 3
		add_child(p)
		_geluid[n] = p
	_tip = Label.new()
	_tip.add_theme_font_size_override("font_size", 22)
	_tip.add_theme_constant_override("outline_size", 8)
	_tip.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.09, 0.9))
	_tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.position.y -= 70.0
	if info:
		info.get_parent().add_child.call_deferred(_tip)
		_tip.visible = false           # de HUD laat de hint zien
		info.visible = false
		hud = preload("res://scripts/hud.gd").new()
		hud.name = "HUD"
		hud.rijden = rijden
		hud.lopen = self
		info.get_parent().add_child.call_deferred(hud)
	ik = preload("res://scripts/personage.gd").new()
	ik.name = "Personage"
	add_child(ik)
	ik.begin(self)


func kan_uit() -> bool:
	return not te_voet and rijden.rijweg != null and rijden.rijweg.dienst.auto or not te_voet and rijden.v < 0.5 and rijden.fase != rijden.Fase.DEUREN and rijden.fase != rijden.Fase.LADEN or _zonder_dmi()


## Zonder de DMI (add-on ontbreekt) staat de trein altijd stil: dan kun je ook gewoon rondlopen.
func _zonder_dmi() -> bool:
	return not te_voet and rijden.webview == null and rijden.v < 0.5


## Sta op deze plek in de trein (treinmaten).
func zet_in_trein(q: Vector3) -> void:
	plek = _uit_trein(q)
	_lok_trein = q


## De plek in de wereld bij treinmaten q: precies het omgekeerde van trein.lokaal().
func _uit_trein(q: Vector3) -> Vector3:
	var t = rijden.trein
	var x: float = t.neus - (q.x if t.voor == 1 else t.STEL - q.x)
	return Vector3(x, rijden.spoor_y(x + rijden.bouw_van) - (q.y if t.voor == 1 else -q.y), q.z + t.RAIL)


## Instappen in een trein van de dienstregeling (dienst.gd): zelf = meteen op de bok, anders door de dichtstbijzijnde deur naar binnen.
func neem_dienst(zelf: bool) -> bool:
	var d: Dictionary = rijden.rijweg.dienst.bij(plek) if rijden.rijweg else {}
	if not d.has("pad"):
		return false
	if zelf and not hs_kaart:
		zeg("Alleen voor personeel. Pak je HS-Kaart (K)")
		return false
	var deel: float = (plek.x - float(d["t"]["x"])) * float(d["t"]["kop"])      # zoveel voor het midden van de trein sta je
	if not rijden.rijweg.dienst.neem(d, zelf):
		return false
	if zelf:
		naar_bok()
		return true
	var t = rijden.trein
	var beste = null
	var m: float = t.STEL * 0.5 - deel
	for q in t.deuren:
		if t.perron(q) and (beste == null or absf(t.trein_maat(q["r"], q["c"], 0.0).x - m) < absf(t.trein_maat(beste["r"], beste["c"], 0.0).x - m)):
			beste = q
	var v: Vector2 = t.trein_maat(beste["r"], beste["c"], 0.0) if beste else Vector2(m, 0)
	zet_in_trein(t._sta_bij(v.x, 0.0, t.VLOER) if not t.H.is_empty() else Vector3(v.x, 0.0, t.VLOER))
	te_voet = true
	rijden.te_voet = true
	_zit = []
	_snel = Vector2.ZERO
	_op_grond = true
	_yaw = PI / 2
	_cam.make_current()
	t._klink("poort_deur", v)
	zeg("Je rijdt mee met %s naar %s. Zoek een plaats" % [d["lijn"], d["naar"]], 6.0)
	return true


## Opstaan van de bok: je staat achter de stoel in de cabine.
func uitstappen() -> bool:
	if not kan_uit() or kijken.vrij:
		return false
	var t = rijden.trein
	var ab: Vector3 = t.achter_bok()
	plek = t.wereldplek(ab.x, ab.y, 0.0)
	plek.z = t.hoogte(Vector3(ab.x, ab.y, ab.z + 0.1))
	if rijden.fase == rijden.Fase.RIJDEN and rijden.hendel > -100 and not (rijden.rijweg and rijden.rijweg.dienst.auto):   # onderweg: eerst de rem erop
		rijden.hendel = -100
		rijden.stuur({"hs3d": "lv", "lv": -1.0})
	te_voet = true
	rijden.te_voet = true
	kijken.actief = false
	_snel = Vector2.ZERO
	_val = 0.0
	_op_grond = true
	_zit = []
	_yaw = PI / 2 + 0.35 + (0.0 if t.bezet == t.voor else PI)      # naar de cabinedeur
	_pitch = -0.05
	_zet_camera()
	_cam.make_current()
	if rijden.webview and rijden.webview.has_method("focus_parent"):
		rijden.webview.call("focus_parent")   # toetsen naar Godot, niet naar de DMI
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if info:
		info.text = UITLEG
	return true


## Bij een machinistenstoel: welke cabine (1 of 8), 0 = nee. De achterste alleen als je vrij door het gewest rijdt (kopmaken).
func stoel_nr() -> int:
	var nr: int = rijden.trein.bij_bok(in_trein())
	return nr if nr == 1 or rijden.rijweg else 0


func bij_stoel() -> bool:
	return stoel_nr() > 0


func in_trein() -> Vector3:
	return rijden.trein.lokaal(plek)


func instappen() -> bool:
	if not te_voet or not bij_stoel():
		return false
	if rijden.rijweg and not (rijden.rijweg.dienst.auto and rijden.v > 0.5 and stoel_nr() != rijden.trein.bezet):
		rijden.rijweg.neem_plaats(stoel_nr())
	naar_bok()
	return true


func naar_bok() -> void:
	te_voet = false
	rijden.te_voet = false
	rijden.trein.speler = Vector3(1e6, 0, 0)
	kijken.actief = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	kijken._zet(bok)


## Waar je lichaam staat (voeten, kijkrichting), voor personage.gd.
func lijf_plek() -> Transform3D:
	var q := in_trein()
	var t: Transform3D = rijden.trein.beeld(q.x, q.y, q.z) if rijden.trein.binnen(q) else route.punt(plek.x, plek.y, plek.z)
	if rijden.trein.voor == 8 and rijden.trein.binnen(q):
		t.basis = t.basis * Basis(Vector3.UP, PI)
	return Transform3D(t.basis * Basis(Vector3.UP, _yaw), t.origin)


func _zet_camera() -> void:
	var q := in_trein()          # in de trein: vast aan het rijtuig, ook in een bocht
	var t: Transform3D = rijden.trein.beeld(q.x, q.y, q.z + OOG) if rijden.trein.binnen(q) else route.punt(plek.x, plek.y, plek.z + OOG)
	_cam.global_position = t.origin
	if rijden.trein.voor == 8 and rijden.trein.binnen(q):
		t.basis = t.basis * Basis(Vector3.UP, PI)      # het rijtuig staat achterstevoren in de rijrichting
	_cam.global_basis = t.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	if van_buiten:                # schuin achter je; staat daar iets, dan komt de camera dichterbij
		var achter := Vector2(sin(_yaw), -cos(_yaw))
		var naast := Vector2(cos(_yaw), sin(_yaw))
		var ver := 0.5
		while ver < 2.7:
			var p := Vector2(plek.x, plek.y) + achter * (ver + 0.25) * cos(_pitch) + naast * 0.4
			if route.wereld.vast(p.x, p.y, plek.z) or _trein(p.x, p.y, plek.z):
				break
			ver += 0.2
		_cam.global_position += _cam.global_basis * Vector3(0.45, 0.12, ver)


## Staat hier de trein in de weg? Binnen en door open deuren kan je wel lopen (trein.gd).
func _trein(x: float, y: float, z: float) -> bool:
	return rijden.trein.vast(rijden.trein.lokaal(Vector3(x, y, z)))


func _hoogte(p: Vector3) -> float:
	var h: float = rijden.trein.hoogte(in_trein())
	return route.wereld.hoogte(p.x, p.y, p.z) if is_nan(h) else h


## Eén stap van de simulatie. `wil` = gewenste richting (vooruit, rechts), lengte hoogstens 1.
func loop(dt: float, wil: Vector2, rennen: bool, spring: bool) -> void:
	var w = route.wereld
	var v := wil.limit_length(1.0) * (REN if rennen else LOOP)
	# kijkrichting: yaw 0 = −z in Godot = links van het spoor
	var vooruit := Vector2(-sin(_yaw), cos(_yaw))
	var rechts := Vector2(cos(_yaw), sin(_yaw))
	var doel := vooruit * v.x + rechts * v.y
	doel.y = doel.y
	_snel = _snel.lerp(doel, minf(1.0, dt * (11.0 if _op_grond else 2.0)))
	if spring and _op_grond:
		_val = 4.6
		_op_grond = false
	for as_ in 2:     # per richting apart: dan glijd je langs een muur
		var n := plek
		n[as_] += _snel[as_] * dt
		if w.vast(n.x, n.y, n.z) or _trein(n.x, n.y, n.z) or w.mensen.any(func(q): return q.raak(q.wereld.lok(plek.x, plek.y), q.wereld.lok(n.x, n.y), plek.z)):
			# zit je al ergens in, dan mag je er wel uit
			if not (w.vast(plek.x, plek.y, plek.z) or _trein(plek.x, plek.y, plek.z)):
				_snel[as_] = 0.0
				continue
		plek = n
	var h := _hoogte(plek)
	if not _op_grond or plek.z > h + 0.5:
		_val -= 12.0 * dt
		plek.z += _val * dt
		_op_grond = false
		if plek.z <= h:
			plek.z = h
			_val = 0.0
			_op_grond = true
			_voetstap(1.0)
	else:
		plek.z = lerpf(plek.z, h, minf(1.0, dt * 14.0))   # traptreden vloeiend
	if _op_grond and _snel.length() > 0.3:
		_stap += _snel.length() * dt
		if _stap > (1.25 if rennen else 0.78):
			_stap = 0.0
			_voetstap(0.0)


func _voetstap(extra: float) -> void:
	var w = route.wereld
	var hard: bool = plek.z > w.land.hoogte(plek.x, plek.y) + 0.08 if w.land else true
	var p: AudioStreamPlayer = _geluid["stap_steen" if hard else "stap_gras"]
	p.volume_db = -17.0 + extra * 5.0
	_voet += 1
	p.pitch_scale = randf_range(0.93, 1.05) * (1.0 if _voet % 2 == 0 else 0.95)
	p.play()


## Je plek in de maten van het station waar q bij hoort.
func _lok(q) -> Vector3:
	var p: Vector2 = q.wereld.lok(plek.x, plek.y)
	return Vector3(p.x, p.y, plek.z)


## De poortjes in de buurt, of null.
func poortje():
	for q in route.wereld.poortjes:
		if q.dichtbij(_lok(q)):
			return q
	return null


## Sta je bij een trein die zijn eigen dienst rijdt? Die is dicht, maar je kunt wel zelf zo'n trein nemen (M). "" = geen.
func _dienst_trein() -> String:
	var v = rijden.rijweg.verkeer if rijden.rijweg and not rijden.trein.binnen(in_trein()) else null
	var k: String = v.soort_bij(plek.x, plek.y) if v else ""
	return k if rijden.trein.SOORTEN.has(k) else ""


func _dienst_tip() -> String:
	var n: String = rijden.trein.SOORTEN[_dienst_trein()][0]
	var d: Dictionary = rijden.rijweg.dienst.bij(plek)
	if d.has("pad"):
		return "%s naar %s, %s, vertrek %s · E = meerijden · M = zelf rijden" % [d["lijn"], d["naar"], n, rijden.rijweg.dienst.klokt(d["tijden"][d["pad"][0]][1])]
	return "Deze %s rijdt hier vandaan niet verder · M = zelf met een %s rijden, op jouw spoor %d" % [n, n, rijden.rijweg.sp] if not d.is_empty() else n


## M te voet: een andere trein op jouw spoor. Naast een trein van de dienstregeling: net zo een.
func kies_trein(stap: int) -> bool:
	var t = rijden.trein
	if neem_dienst(true):
		return true
	if t.binnen(in_trein()):
		zeg("Stap eerst uit, dan kun je een andere trein kiezen (of kies hem op de bok)")
		return false
	if not rijden.rijweg.materieel(stap, _dienst_trein()):
		zeg(rijden.melding.text)
		return false
	zeg("%s staat klaar op spoor %d. E bij een deur of bij de cabine" % [t.SOORTEN[t.soort][0], rijden.rijweg.sp], 5.0)
	return true


## Sta je bij een geparkeerde trein in het Technicentre? Dan het spoor, anders 0.
func _tc_trein() -> int:
	if not rijden.rijweg or not rijden.rijweg.parkeer or not hs_kaart or rijden.trein.binnen(in_trein()):
		return 0
	return rijden.rijweg.parkeer.trein_bij(plek.x, plek.y)


func bij_automaat() -> bool:
	return route.wereld.automaat(plek)


func zeg(t: String, sec := 3.0) -> void:
	_melding = t
	_melding_t = sec


## E te voet: wat er het dichtst bij je is.
func gebruik() -> String:
	var uit := _gebruik()
	if uit != "" and ik and not (uit in ["opstaan", "instappen", "zitten", "klimmen"]):
		ik.reik()
	return uit


func _gebruik() -> String:
	var t = rijden.trein
	if not _zit.is_empty():
		_sta_op()
		return "opstaan"
	if instappen():
		return "instappen"
	var lok := in_trein()
	var cd = t.cabinedeur(lok)
	if cd != null:
		if not hs_kaart:
			zeg("Alleen voor personeel. Pak je HS-Kaart (K)")
			return "kaart"
		t._klink("poort_deur", Vector2(lok.x, lok.y))
		plek = t.wereldplek(cd.x, cd.y, 0.0)
		plek.z = t.RAIL + cd.z
		_snel = Vector2.ZERO
		return "cabinedeur"
	var pd = t.personeelsdeur(lok)
	if pd != null:
		t.open_pers(pd, hs_kaart)
		if not hs_kaart:
			zeg("Alleen voor personeel. Pak je HS-Kaart (K)")
			return "kaart"
		_scan_t = 0.5
		if lok.z < 0.35 and absf(lok.y) > 1.5:     # naast het spoor: naar binnen klimmen
			var v: Vector2 = t.trein_maat(pd["r"], pd["c"], 0.0)
			plek = t.wereldplek(v.x, 0.0, 0.0)
			plek.z = t.RAIL + t.VLOER
			return "klimmen"
		return "personeelsdeur"
	var rd = t.reizigersdeur(lok)
	if rd != null:
		var uit: String = t.druk(rd)
		if uit == "nee":
			zeg("Deur niet vrijgegeven")
		return "deur " + uit
	var tn := _tc_trein()
	if tn:
		if rijden.rijweg.neem_stel(tn):
			zeg("%s %02d is nu jouw trein. Stap in bij de %s" % [t.SOORTEN[t.soort][0], rijden.rijweg.stel, "personeelsdeur" if t.H.is_empty() else "cabine"])
			return "stel"
		zeg("Dat kan pas als je eigen trein ook in het Technicentre staat, zonder rijweg en met één stel")
		return "nee"
	var nr: int = t.bij_neus(lok)
	if nr:
		if not hs_kaart:
			zeg("Alleen voor personeel. Pak je HS-Kaart (K)")
			return "kaart"
		var uit: String = t.koppel(nr)
		zeg({"open": "Boegdeuren open, koppeling gaat uit", "dicht": "Koppeling gaat in, boegdeuren dicht", "nee": "Kan alleen bij stilstand"}[uit])
		return "koppeling " + uit
	if t.binnen(lok):
		var s: Array = t.stoel(lok, Vector3(-sin(_yaw), cos(_yaw), 0))
		if not s.is_empty():
			_zit = s
			_yaw = (s[4] if s.size() > 4 else (-PI / 2 if s[2] > 0.0 else PI / 2)) + (0.0 if t.voor == 1 else PI)
			_pitch = 0.0
			return "zitten"
		return ""
	if rijden.rijweg and not t.binnen(lok) and rijden.rijweg.dienst.bij(plek).has("pad"):
		return "meerijden" if neem_dienst(false) else "nee"
	var q = poortje()
	if q:
		var uit: String = q.scan(_lok(q), hs_kaart or kaartje)
		_scan_t = 0.5 if hs_kaart or kaartje else 0.0
		if uit == "kaart":
			zeg("Geen geldig kaartje. Haal er een bij de automaat in de hal, of pak je HS-Kaart (K)")
		elif uit == "kant":
			zeg("Dit poortje is alleen voor de andere kant op")
		return uit
	if bij_automaat():
		if hs_kaart:
			zeg("Niet nodig: je hebt je HS-Kaart op zak")
			return ""
		if kaartje:
			zeg("Je hebt al een kaartje")
			return ""
		kaartje = true
		_geluid["kaartje"].play()
		zeg("Kaartje uit de automaat. Houd het voor een poortje")
		return "kaartje"
	return ""


## Terug in het gangpad naast je stoel.
func _sta_op() -> void:
	var t = rijden.trein
	var b := Vector3(_zit[0], 0, 0)
	for i in 60:      # dichtstbijzijnde plek waar je kunt staan
		for k in [1.0, -1.0]:
			var q := Vector3(_zit[0], _zit[1] - signf(_zit[1]) * i * 0.03, 1.4 if _zit.size() < 6 else _zit[5] + 0.05) + Vector3(k * i * 0.01, 0, 0)
			if not t.vast(q) and b.z == 0.0:
				b = q
	plek = t.wereldplek(b.x, b.y, 0.0)
	var vh: float = t.hoogte(b) if b.z > 0.0 else NAN
	plek.z = t.RAIL + (t.VLOER if _zit.size() < 6 else _zit[5]) if is_nan(vh) else vh
	_snel = Vector2.ZERO
	_zit = []


func wissel_kaart() -> void:
	hs_kaart = not hs_kaart
	zeg("HS-Kaart gepakt: je loopt als personeel" if hs_kaart else "HS-Kaart weggestopt: je loopt als reiziger")


## Kaart of kaartje in je hand: komt omhoog bij een poortje en gaat naar voren als je scant.
func _toon_hand(dt: float) -> void:
	var heeft := hs_kaart or kaartje
	_scan_t = maxf(0.0, _scan_t - dt)
	_hand_op = move_toward(_hand_op, 1.0 if heeft and (poortje() != null or _scan_t > 0.0 or (_melding_t > 0.0 and _melding.contains("epakt"))) else 0.0, dt * 4.0)
	_hand.visible = _hand_op > 0.01
	if not _hand.visible:
		return
	var fr: bool = route.R.get("dmi", {}).get("lang", "nl") == "fr"
	var n := ("hs-kaart" if hs_kaart else "kaartje") + ("-fr" if fr else "")
	if not _hand_m.has(n):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://borden/%s.png" % n)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.roughness = 0.35
		m.emission_enabled = true          # ook in een donkere hal te lezen
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.35
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_hand_m[n] = m
	_hand.material_override = _hand_m[n]
	_hand.scale = Vector3.ONE if hs_kaart else Vector3(1.0, 0.74, 1.0)
	var o := smoothstep(0.0, 1.0, _hand_op)
	var s := sin(PI * clampf(_scan_t / 0.5, 0.0, 1.0))
	kaart_plek = Vector3(0.085, lerpf(-0.30, -0.085, o) - s * 0.02, -0.25 - s * 0.10)      # personage.gd legt hem in je hand


func _process(dt: float) -> void:
	route.wereld.speler = Vector2(plek.x, plek.y) if te_voet else Vector2(1e6, 0)
	if te_voet and _lok_trein.x < 1e5 and rijden.trein.neus != _neus:      # de trein rijdt: jij gaat mee
		plek = _uit_trein(_lok_trein)
	_neus = rijden.trein.neus
	rijden.trein.speler = in_trein() if te_voet else Vector3(1e6, 0, 0)
	for q in route.wereld.poortjes:
		q.stap(dt, _lok(q) if te_voet else Vector3(1e6, 0, 0))
	if not te_voet:
		_lok_trein = Vector3(1e6, 0, 0)
		_tip.text = "E = opstaan" if kan_uit() and get_viewport().get_camera_3d() == bok else ""
		return
	if kijken.vrij:
		_was_vrij = true
	elif _was_vrij:
		_was_vrij = false
		van_buiten = false
	var wil := Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not kijken.vrij:
		wil.x = float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
		wil.y = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	if not _zit.is_empty():
		wil = Vector2.ZERO
		var c: Vector3 = rijden.trein.wereldplek(_zit[0] + _zit[2] * 0.02, _zit[1], rijden.trein.VLOER + (_zit[3] if _zit.size() > 3 else 1.2))
		plek = Vector3(c.x, c.y, c.z - OOG)
	else:
		loop(minf(dt, 0.05), wil, Input.is_key_pressed(KEY_SHIFT) and not kijken.vrij, Input.is_key_pressed(KEY_SPACE) and not kijken.vrij)
	_lok_trein = in_trein() if rijden.trein.binnen(in_trein()) else Vector3(1e6, 0, 0)
	_zet_camera()
	var waar: String = rijden.trein.plaatsnaam(in_trein()) if rijden.trein.binnen(in_trein()) else ""
	if waar != _waar and info:
		_waar = waar
		info.text = (waar + "\n" if waar else "") + UITLEG
	_toon_hand(dt)
	_melding_t -= dt
	if _melding_t > 0.0:
		_tip.text = _melding
	elif not _zit.is_empty():
		_tip.text = "E = opstaan"
	elif bij_stoel():
		_tip.text = "E = plaatsnemen op de bok"
	elif rijden.trein.cabinedeur(in_trein()) != null:
		_tip.text = "E = cabinedeur (HS-Kaart)" if hs_kaart else "Cabinedeur · K = HS-Kaart pakken"
	elif rijden.trein.personeelsdeur(in_trein()) != null:
		_tip.text = "E = personeelsdeur (HS-Kaart)" if hs_kaart else "Personeelsdeur · K = HS-Kaart pakken"
	elif rijden.trein.reizigersdeur(in_trein()) != null:
		var rd = rijden.trein.reizigersdeur(in_trein())
		_tip.text = ("E = deur %s" % ("sluiten" if rd["vraag"] > 0.0 else "openen") + (" · F = alle deuren" if hs_kaart else "")) if rd["vrij"] else "Deur niet vrijgegeven"
	elif _tc_trein():
		_tip.text = "E = %s %02d nemen" % [rijden.trein.SOORTEN[rijden.rijweg.vloot[_tc_trein()][0]][0], rijden.rijweg.vloot[_tc_trein()][1]]
	elif rijden.trein.bij_neus(in_trein()) and hs_kaart:
		_tip.text = "E = koppeling %s" % ("in en boegdeuren dicht" if rijden.trein.kop[rijden.trein.bij_neus(in_trein())]["wil"] else "uit")
	elif rijden.trein.binnen(in_trein()) and not rijden.trein.stoel(in_trein()).is_empty():
		_tip.text = "E = gaan zitten"
	elif _dienst_trein() != "":
		_tip.text = _dienst_tip()
	elif poortje() != null:
		_tip.text = "E = HS-Kaart scannen" if hs_kaart else ("E = kaartje scannen" if kaartje else "Je hebt een kaartje nodig · K = HS-Kaart pakken")
	elif bij_automaat() and not hs_kaart and not kaartje:
		_tip.text = "E = kaartje halen"
	else:
		_tip.text = ""


func _input(e: InputEvent) -> void:
	if kijken.vrij:
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_E:
		if te_voet:
			gebruik()
		else:
			uitstappen()
		get_viewport().set_input_as_handled()
		return
	if not te_voet:
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F and hs_kaart and rijden.trein.reizigersdeur(in_trein()) != null:
		zeg({"open": "Alle deuren open", "dicht": "Alle deuren dicht", "nee": "Deuren niet vrijgegeven"}[rijden.trein.alle_deuren()])
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_C, KEY_N]:
		if e.keycode == KEY_C:
			if van_buiten:            # eigen ogen -> jezelf zien -> vrije camera -> eigen ogen
				kijken.vlieg(true)
			else:
				van_buiten = true
		else:
			zeg("Uniform: " + ik.wissel_pak())
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_M and rijden.rijweg:
		kies_trein(-1 if e.shift_pressed else 1)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_K:
		wissel_kaart()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = wrapf(_yaw - e.relative.x * 0.0024, -PI, PI)
		_pitch = clampf(_pitch - e.relative.y * 0.0024, -1.45, 1.45)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
