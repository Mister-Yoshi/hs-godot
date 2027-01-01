extends Node
## HS Godot: treingeluid. Volgt alleen wat de DMI teruggeeft (snelheid, plek, noodrem) en de hendel.
## De signalen van de DMI zelf (ACK, waarschuwing, remingreep) komen uit de echte DMI in de webview, niet hier vandaan.
## De bestanden in geluid/ zijn berekend met tools/geluid.py; er zitten geen opnames in.

@export var rijden: Node
@export var bok: Camera3D
@export var volume_db := 0.0

const LUSSEN := ["rollen", "wind", "motor", "diesel", "cabine", "remmen", "stad", "werkplaats", "veld", "krekels"]
const PLEKKEN := ["stad", "werkplaats", "veld", "krekels"]      # achtergrond, hangt af van waar je bent
const WERK := ["werk_1", "werk_2", "werk_3", "werk_4"]        # losse geluiden in de werkplaats
const LOS := ["lucht", "deur_dicht", "deur_open", "hoorn", "wissel", "tik"]
const DRAAISTELLEN := [4.0, 23.0, 30.0, 48.0, 55.0, 73.0, 80.0, 97.0]  # meter achter de neus, alleen wat je voorin hoort

var lus := {}
var los := {}
var sterkte := {}           # gladgestreken volume per lus (0…1)
var dicht: AudioEffectLowPassFilter
var stil := false
var _pos := 0.0
var _hendel := 0
var _fase := -1
var _wissels: Array[float] = []
var _werk := 5.0             # seconden tot het volgende geluid in de werkplaats
var _hier := {"station": 0.0, "hal": 0.0, "tc": 0.0}


func _ready() -> void:
	# eigen kanaal: in de cabine klinkt alles van buiten gedempt
	var b := AudioServer.get_bus_index("Trein")
	if b < 0:
		b = AudioServer.bus_count
		AudioServer.add_bus(b)
		AudioServer.set_bus_name(b, "Trein")
		dicht = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(b, dicht)
	else:
		dicht = AudioServer.get_bus_effect(b, 0)
	for n in LUSSEN:
		var w: AudioStreamWAV = load("res://geluid/%s.wav" % n).duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = roundi(w.get_length() * w.mix_rate)
		lus[n] = _speler(w, "Master" if n == "cabine" else "Trein")
		if n in PLEKKEN:           # niet elke keer hetzelfde begin
			lus[n].seek.call_deferred(randf() * w.get_length())
		lus[n].volume_db = -80.0
		sterkte[n] = 0.0
		lus[n].play()
	for n in LOS:
		los[n] = _speler(load("res://geluid/%s.wav" % n), "Master")
	for n in WERK:
		los[n] = _speler(load("res://geluid/%s.wav" % n), "Trein")
	los["wissel"].max_polyphony = 6
	los["wissel"].bus = "Trein"
	# waar de trein over wissels rijdt: begin, midden en eind van zijn wisselstraten
	_lees_wissels()


var _rit := 0
func _lees_wissels() -> void:
	_wissels.clear()
	_rit = rijden.rit_nr
	var j = rijden.rit if rijden.rit else JSON.parse_string(FileAccess.get_file_as_string(rijden.route_bestand))
	if rijden.rijweg or j.has("legs"):       # gewest: waar een wissel op jouw spoor begint of eindigt
		var xs := []
		for s in j["sporen"]:
			if s["soort"] == "wissel":
				for q in [s["pts"][0], s["pts"][-1]]:
					if absf(q[1] - rijden.spoor_y(q[0])) < 0.4:
						xs.append(float(q[0]))
		xs.sort()
		for x in xs:
			if _wissels.is_empty() or x - _wissels[-1] > 8.0:
				_wissels.append(x)
		return
	for s in j["sporen"]:
		if s["soort"] == "wissel" and String(s["id"]).begins_with("trein"):
			var a: float = s["pts"][0][0]
			var e: float = s["pts"][-1][0]
			for k in 5:
				_wissels.append(lerpf(a, e, k / 4.0))


func _speler(s: AudioStream, kanaal: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = kanaal
	add_child(p)
	return p


func speel(naam: String, db := 0.0, toon := 1.0) -> void:
	if stil or not los.has(naam):
		return
	los[naam].volume_db = volume_db + db
	los[naam].pitch_scale = toon
	los[naam].play()


## Hoe hard en hoe hoog elke lus klinkt bij deze stand. Los van het afspelen, zodat het te testen is.
static func meng(v: float, hendel: int, binnen: bool, afstand: float, diesel := false) -> Dictionary:
	var ver := 1.0 if binnen else clampf(18.0 / maxf(18.0, afstand), 0.0, 1.0)
	var gang := clampf(v / 160.0, 0.0, 1.0)
	var trek := absf(hendel) / 100.0
	var mix := {
		"diesel": [0.0, 1.0],
		"rollen": [pow(gang, 0.75) * 0.75 * ver, 0.55 + minf(v, 450.0) / 330.0],
		"wind": [clampf((v - 60.0) / 340.0, 0.0, 1.0) * (0.7 if binnen else 0.9) * ver, 0.75 + v / 700.0],
		"motor": [(0.0 if v < 0.3 and hendel <= 0 else (0.10 + 0.34 * trek) * clampf(0.4 + v / 25.0, 0.0, 1.0) * (1.0 - 0.45 * clampf(v / 400.0, 0.0, 1.0))) * ver, clampf(0.28 + v / 105.0, 0.28, 3.2)],
		"cabine": [0.16 if binnen else 0.0, 1.0],
		"remmen": [(clampf(-hendel / 60.0, 0.0, 1.0) * clampf((26.0 - v) / 14.0, 0.0, 1.0) * clampf(v / 3.0, 0.0, 1.0) * 0.22) * ver, 0.86 + v / 160.0],
	}
	if diesel:             # de dieselmotor draait altijd; onder vermogen hoger en harder, en de elektromotoren hoor je nog maar een beetje
		var gas := maxf(0.0, hendel / 100.0)
		mix["diesel"] = [(0.20 + 0.34 * gas) * (0.75 if binnen else 1.0) * ver, 0.8 + 0.95 * gas]
		mix["motor"][0] *= 0.35
	return mix


## Achtergrond per plek: hoeveel station, hal en werkplaats is het hier (0…1), hoe donker, en hoe goed hoor je buiten?
## In de hal zorgt het geroezemoes van de reizigers voor het geluid (reizigers.gd), dus daar blijft het verder stil.
static func omgeving(station: float, hal: float, tc: float, donker: float, buiten: float) -> Dictionary:
	var open_: float = (1.0 - maxf(station, tc)) * (1.0 - hal)
	return {
		"stad": [0.30 * station * (1.0 - hal) * (1.0 - tc) * lerpf(1.0, 0.45, donker) * buiten, 1.0],
		"werkplaats": [0.28 * tc * buiten, 1.0],
		"veld": [0.22 * open_ * buiten, 1.0],
		"krekels": [0.045 * open_ * smoothstep(0.7, 1.0, donker) * buiten, 1.0],
	}


## Waar ben je? Te voet telt jouw plek, anders die van de trein.
func _plek() -> Dictionary:
	var l := get_parent().get_node_or_null("Lopen")
	var x: float = rijden.pos - 20.0
	var y: float = rijden.spoor_y(x)
	if l and l.te_voet:
		x = l.plek.x + rijden.bouw_van
		y = l.plek.y
	var uit := {"station": 0.0, "hal": 0.0, "tc": 0.0}
	for h in rijden.rit.get("stations", rijden.haltes):
		uit["station"] = maxf(uit["station"], 1.0 - smoothstep(260.0, 900.0, absf(x - h["x"] + 101.0)))
	var w = rijden.trein.route.wereld if rijden.trein.route else null
	if w and l and l.te_voet:
		for q in w.poortjes:          # de hal ligt aan de stadskant van de poortjes
			var p: Vector2 = q.wereld.lok(l.plek.x, l.plek.y)
			if absf(p.y) < 60.0:
				uit["hal"] = maxf(uit["hal"], smoothstep(8.0, -2.0, p.x - q.x) * smoothstep(-50.0, -34.0, p.x - q.x))
	for e in rijden.rit.get("extra", []):
		var c: float = e["x"] - 202.0 - x if e["om"] else x - e["x"]       # vaste ligging, zie technicentre.gd
		var z: float = -4.5 - y if e["om"] else y
		var ver := Vector2(maxf(0.0, maxf(1560.0 - c, c - 1802.0)), maxf(0.0, maxf(-65.2 - z, z + 35.4))).length()
		uit["tc"] = maxf(uit["tc"], 1.0 - smoothstep(0.0, 70.0, ver) if ver > 0.0 else 1.0)
	return uit


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var binnen := cam == bok
	var afstand := 0.0
	if cam and not binnen and rijden.trein:
		# afstand tot het dichtstbijzijnde stuk van de trein
		var q: Vector3 = rijden.trein.global_transform.affine_inverse() * cam.global_position
		afstand = q.distance_to(Vector3(clampf(q.x, -rijden.trein_lengte, 0.0), 1.5, 0.0))
	dicht.cutoff_hz = lerpf(dicht.cutoff_hz, 1500.0 if binnen else 14000.0, minf(1.0, dt * 8.0))
	var l := get_parent().get_node_or_null("Lopen")
	var in_trein: bool = l != null and l.te_voet and rijden.trein.binnen(l.in_trein())
	dicht.cutoff_hz = minf(dicht.cutoff_hz, 2600.0) if in_trein else dicht.cutoff_hz
	_hier = _plek()
	var buiten := 0.22 if binnen else (0.35 if in_trein else 1.0)
	if binnen or in_trein or afstand < 60.0:       # een rijdende trein overstemt alles
		buiten *= clampf(1.0 - rijden.v / 45.0, 0.0, 1.0)
	var donker: float = rijden.rijweg.dag.donker if rijden.rijweg and rijden.rijweg.dag else 0.0
	var m := meng(rijden.v, rijden.hendel, binnen, afstand, rijden.trein != null and not rijden.trein.elektrisch())
	m.merge(omgeving(_hier["station"], _hier["hal"], _hier["tc"], donker, buiten))
	# af en toe werkt er iemand: nooit twee keer op hetzelfde moment
	_werk -= dt
	if _werk <= 0.0:
		_werk = randf_range(5.0, 17.0)
		if _hier["tc"] * buiten > 0.15:
			speel(WERK[randi() % WERK.size()], -21.0 + linear_to_db(_hier["tc"] * buiten), randf_range(0.88, 1.12))
	for n in LUSSEN:
		sterkte[n] = lerpf(sterkte[n], 0.0 if stil else m[n][0], minf(1.0, dt * 5.0))
		lus[n].volume_db = volume_db + linear_to_db(maxf(sterkte[n], 0.0001))
		lus[n].pitch_scale = lerpf(lus[n].pitch_scale, maxf(0.1, m[n][1]), minf(1.0, dt * 6.0))

	if rijden.rit_nr != _rit:
		_lees_wissels()
		_pos = rijden.pos
	# hendel: tik, en lucht als de rem loskomt of als de noodrem valt
	if rijden.hendel != _hendel:
		speel("tik", -14.0)
		if _hendel < 0 and rijden.hendel >= 0 or rijden.hendel == -100:
			speel("lucht", -12.0)
		_hendel = rijden.hendel
	# deuren
	if rijden.fase != _fase:
		if rijden.fase == rijden.Fase.DEUREN:
			speel("deur_dicht", -9.0)
		elif rijden.fase == rijden.Fase.AANGEKOMEN or rijden.fase == rijden.Fase.INSTAPPEN and _fase == rijden.Fase.RIJDEN:
			speel("lucht", -10.0, 0.9)
		_fase = rijden.fase
	# wissels: elk draaistel tikt over de punten
	if rijden.pos > _pos and rijden.pos - _pos < 60.0 and rijden.v > 2.0:
		for w in _wissels:
			for d in _stellen():
				if _pos - d < w and rijden.pos - d >= w:
					speel("wissel", -7.0 - d * 0.12, randf_range(0.92, 1.08))
	_pos = rijden.pos


## De draaistellen van jouw trein die je voorin hoort (meter achter de neus).
func _stellen() -> Array:
	if rijden.trein.H.is_empty():
		return DRAAISTELLEN
	var uit := []
	for q in rijden.trein._steun:
		for m in q:
			if m < 100.0 and (uit.is_empty() or m - uit[-1] > 3.0):
				uit.append(m)
	return uit


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_H:
			speel("hoorn", -8.0)
		elif e.keycode == KEY_G:
			stil = not stil
			AudioServer.set_bus_mute(0, stil)       # ook stemmen, voetstappen en poortjes
