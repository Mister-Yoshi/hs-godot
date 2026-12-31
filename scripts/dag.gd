extends Node
## HS Godot: de tijd van de dag. De klok van het spel loopt gewoon door (1 seconde = 1 seconde); de zon, de lucht, de mist en de lampen
## gaan mee: nacht, ochtend, middag en avond. Het is eind oktober op 51° noorderbreedte: zon op rond 7 uur, onder rond half zes.
## Z = naar het volgende dagdeel, Shift + Z = de echte tijd van je computer (alleen als de trein stilstaat).

const BREEDTE := deg_to_rad(51.0)
const DECL := deg_to_rad(-10.0)
const ZUID := 12.33            # uur waarop de zon het hoogst staat
const DELEN := [[2.0, "Nacht"], [7.7, "Ochtend"], [13.0, "Middag"], [17.4, "Avond"], [21.5, "Late avond"]]

var rijweg
var zon: DirectionalLight3D
var om: Environment
var lucht: PhysicalSkyMaterial
var donker := 0.0              # 0 = dag, 1 = nacht
var _az0 := 0.0
var _tel := 0.0
var _min := -1
var _lampen: Array = []        # koplampen van jouw trein
var _begin := {}
var _hemel: ImageTexture


## Hoogte en richting (rad) van de zon op uur u.
static func stand(u: float) -> Vector2:
	var h := (u - ZUID) * TAU / 24.0
	var hoog := asin(sin(BREEDTE) * sin(DECL) + cos(BREEDTE) * cos(DECL) * cos(h))
	return Vector2(hoog, atan2(sin(h), cos(h) * sin(BREEDTE) - tan(DECL) * cos(BREEDTE)))


func begin(r) -> void:
	rijweg = r
	var top: Node = rijweg.rijden.get_parent()
	zon = top.get_node_or_null("Zon")
	var we: WorldEnvironment = top.get_node_or_null("Omgeving")
	if not zon or not we:
		set_process(false)
		return
	om = we.environment.duplicate()
	om.sky = om.sky.duplicate()
	lucht = om.sky.sky_material.duplicate()
	om.sky.sky_material = lucht
	we.environment = om
	_hemel = _sterren()
	_az0 = zon.rotation.y + stand(7.7).y       # de zon van de scène is die van 07:42
	_begin = {"licht": zon.light_energy, "mist": om.fog_light_color, "dicht": om.fog_density, "vol": om.volumetric_fog_density, "bel": om.tonemap_exposure}
	for i in 2:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.86)
		l.spot_range = 260.0
		l.spot_angle = 11.0
		l.spot_attenuation = 0.7
		l.spot_angle_attenuation = 0.6
		l.light_volumetric_fog_energy = 0.25
		l.shadow_enabled = false
		rijweg.route.add_child(l)
		_lampen.append(l)
	zet()


## Sterrenhemel als plaatje, met vast "toeval".
static func _sterren() -> ImageTexture:
	var im := Image.create(4096, 2048, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 151
	for i in 2600:
		var h := asin(r.randf_range(-0.05, 1.0))      # gelijk verdeeld over de hemel
		var y := int((0.5 - h / PI) * 2047.0)
		var f := pow(r.randf(), 6.0) * 0.8 + 0.07
		var k := Color(1.0, 0.92, 0.82).lerp(Color(0.80, 0.88, 1.0), r.randf()) * f
		im.set_pixel(r.randi() % 4096, clampi(y, 0, 2047), k)
	return ImageTexture.create_from_image(im)


func uur() -> float:
	return fposmod(rijweg.nu() / 3600.0, 24.0)


func naam() -> String:
	var u := uur()
	if u < 5.5 or u >= 22.5:
		return "nacht"
	return "ochtend" if u < 12.0 else ("middag" if u < 17.0 else "avond")


## Alles op de stand van de klok zetten.
func zet() -> void:
	var q := stand(uur())
	var g := rad_to_deg(q.x)
	donker = 1.0 - smoothstep(-5.0, 6.0, g)
	var dag := smoothstep(-1.5, 9.0, g)
	var laag := 1.0 - smoothstep(4.0, 22.0, g)           # zon laag: warm licht
	if g > -2.5:
		zon.rotation = Vector3(-maxf(q.x, deg_to_rad(-2.5)), _az0 - q.y, 0)
		zon.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.80, 0.60), clampf(laag * 1.25, 0.0, 1.0)).lerp(Color(1.0, 0.5, 0.28), 1.0 - smoothstep(-1.0, 4.0, g))
		zon.light_energy = _begin["licht"] * smoothstep(-2.0, 5.0, g) * lerpf(1.0, 1.25, 1.0 - laag)
		zon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	else:                                                # maanlicht, van de andere kant
		zon.rotation = Vector3(deg_to_rad(-38.0), _az0 + 0.7, 0)
		zon.light_color = Color(0.62, 0.74, 1.0)
		zon.light_energy = 0.10 * smoothstep(-2.5, -8.0, g)
		zon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var ster: Texture2D = _hemel if donker > 0.8 else null
	if lucht.night_sky != ster:
		lucht.night_sky = ster
	om.background_energy_multiplier = lerpf(1.0, 0.5, donker)
	om.ambient_light_color = Color(0.30, 0.40, 0.66)
	om.ambient_light_sky_contribution = lerpf(1.0, 0.25, donker)
	om.ambient_light_energy = lerpf(1.0, 0.16, donker)
	om.tonemap_exposure = lerpf(_begin["bel"], _begin["bel"] * 1.35, donker)
	om.fog_light_color = _begin["mist"].lerp(Color(0.05, 0.07, 0.12), donker)
	om.fog_light_energy = lerpf(0.08, 1.0, maxf(dag, 0.25 * (1.0 - donker)))
	# nevel hoort bij de ochtend; midden op de dag is het helder
	var nevel := clampf(1.0 - absf(uur() - 7.2) / 3.2, 0.0, 1.0)
	om.fog_density = _begin["dicht"] * lerpf(0.55, 1.0, maxf(nevel, donker * 0.4))
	om.volumetric_fog_density = _begin["vol"] * lerpf(0.35, 1.0, maxf(nevel, donker * 0.5))
	RenderingServer.global_shader_parameter_set("nacht", donker)
	if rijweg.verkeer:
		rijweg.verkeer.licht(donker)
	var m := int(rijweg.nu() / 60.0)
	if m != _min:
		_min = m
		for w in get_tree().get_nodes_in_group("wijzer"):
			zet_wijzer(w)


## Een klokwijzer (stations.gd): draait om zijn eigen as.
func zet_wijzer(w: Node3D) -> void:
	var t: float = floorf(rijweg.nu() / 60.0)
	w.basis = w.get_meta("as") * Basis(Vector3.BACK, -TAU * (fposmod(t / 60.0, 12.0) / 12.0 if w.get_meta("uur") else fposmod(t, 60.0) / 60.0))


## Naar het volgende dagdeel, of naar de echte tijd.
func spring(echt: bool) -> String:
	var u := uur()
	if echt:
		var t := Time.get_time_dict_from_system()
		rijweg.zet_klok(t["hour"] * 3600.0 + t["minute"] * 60.0 + t["second"])
		zet()
		return "De echte tijd: %s" % rijweg.tijd()
	var best: Array = DELEN[0]
	for d in DELEN:
		if d[0] > u + 0.25:
			best = d
			break
	rijweg.zet_klok(best[0] * 3600.0)
	zet()
	return "%s, %s" % [best[1], rijweg.tijd()]


func _process(dt: float) -> void:
	_tel -= dt
	if _tel <= 0.0:
		_tel = 4.0
		zet()
	var rij = rijweg.rijden
	var aan := donker > 0.12
	for i in 2:
		var l: SpotLight3D = _lampen[i]
		l.visible = aan
		if aan:
			var x: float = rij.pos + 0.6
			var t: Transform3D = rijweg.route.punt(x, rij.spoor_y(x) + (0.75 if i else -0.75), 1.35)
			l.global_transform = Transform3D(t.basis * Basis(Vector3.UP, -PI / 2) * Basis(Vector3.RIGHT, -0.012), t.origin)
			l.light_energy = 9.0 * donker
