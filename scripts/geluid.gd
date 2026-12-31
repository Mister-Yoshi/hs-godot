extends Node
## HS Godot: treingeluid. Volgt alleen wat de DMI teruggeeft (snelheid, plek, noodrem) en de hendel.
## De signalen van de DMI zelf (ACK, waarschuwing, remingreep) komen uit de echte DMI in de webview, niet hier vandaan.
## De bestanden in geluid/ zijn berekend met tools/geluid.py; er zitten geen opnames in.

@export var rijden: Node
@export var bok: Camera3D
@export var volume_db := 0.0

const LUSSEN := ["rollen", "wind", "motor", "cabine", "remmen", "vogels"]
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
		lus[n].volume_db = -80.0
		sterkte[n] = 0.0
		lus[n].play()
	for n in LOS:
		los[n] = _speler(load("res://geluid/%s.wav" % n), "Master")
	los["wissel"].max_polyphony = 6
	los["wissel"].bus = "Trein"
	# waar de trein over wissels rijdt: begin, midden en eind van zijn wisselstraten
	_lees_wissels()


var _rit := 0
func _lees_wissels() -> void:
	_wissels.clear()
	_rit = rijden.rit_nr
	var j = rijden.rit if rijden.rit else JSON.parse_string(FileAccess.get_file_as_string(rijden.route_bestand))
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
static func meng(v: float, hendel: int, binnen: bool, afstand: float) -> Dictionary:
	var ver := 1.0 if binnen else clampf(18.0 / maxf(18.0, afstand), 0.0, 1.0)
	var gang := clampf(v / 160.0, 0.0, 1.0)
	var trek := absf(hendel) / 100.0
	return {
		"rollen": [pow(gang, 0.75) * 0.75 * ver, 0.55 + minf(v, 450.0) / 330.0],
		"wind": [clampf((v - 60.0) / 340.0, 0.0, 1.0) * (0.7 if binnen else 0.9) * ver, 0.75 + v / 700.0],
		"motor": [(0.0 if v < 0.3 and hendel <= 0 else (0.10 + 0.34 * trek) * clampf(0.4 + v / 25.0, 0.0, 1.0) * (1.0 - 0.45 * clampf(v / 400.0, 0.0, 1.0))) * ver, clampf(0.28 + v / 105.0, 0.28, 3.2)],
		"cabine": [0.16 if binnen else 0.0, 1.0],
		"remmen": [(clampf(-hendel / 60.0, 0.0, 1.0) * clampf((26.0 - v) / 14.0, 0.0, 1.0) * clampf(v / 3.0, 0.0, 1.0) * 0.22) * ver, 0.86 + v / 160.0],
		"vogels": [(0.05 if binnen else 0.30) * clampf(1.0 - v / 45.0, 0.0, 1.0), 1.0],
	}


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var binnen := cam == bok
	var afstand := 0.0
	if cam and not binnen and rijden.trein:
		# afstand tot het dichtstbijzijnde stuk van de trein
		var q: Vector3 = rijden.trein.global_transform.affine_inverse() * cam.global_position
		afstand = q.distance_to(Vector3(clampf(q.x, -rijden.trein_lengte, 0.0), 1.5, 0.0))
	dicht.cutoff_hz = lerpf(dicht.cutoff_hz, 1500.0 if binnen else 14000.0, minf(1.0, dt * 8.0))
	var m := meng(rijden.v, rijden.hendel, binnen, afstand)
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
			for d in DRAAISTELLEN:
				if _pos - d < w and rijden.pos - d >= w:
					speel("wissel", -7.0 - d * 0.12, randf_range(0.92, 1.08))
	_pos = rijden.pos


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_H:
			speel("hoorn", -8.0)
		elif e.keycode == KEY_G:
			stil = not stil
