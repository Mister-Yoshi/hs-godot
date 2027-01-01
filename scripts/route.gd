@tool
extends Node3D
## HS Godot: bouwt spoor, perrons, bovenleiding, seinen en borden uit het routebestand.
## Het routebestand komt uit tools/hsroute.mjs, dat de ECHTE hs-net.js van de site gebruikt.
## Hier wordt niets van HS Net nagerekend: alleen getekend wat in het bestand staat.
##
## Assen van het bestand (meter): x langs de route, y naar links, z omhoog.
## In Godot: X = x, Y = z, Z = −y  (zie p()).

@export_file("*.json") var route_bestand := "res://data/route-rutledge-centraal-rutledge-airport.json"
## Opnieuw bouwen in de editor (aanvinken).
@export var opnieuw := false:
	set(_v):
		opnieuw = false
		if is_inside_tree():
			bouw()

## Alleen een stuk van de route bouwen, in meters langs de route (tot = 0: alles). Voor lange HSL-ritten.
## `bouw_van` wordt x = 0 in Godot; er wordt ook 1,5 km ervoor gebouwd, zodat je achterom kunt kijken.
@export var bouw_van := 0.0
@export var bouw_tot := 0.0
## Hoeveel reizigers op de stations: 1 = gewone ochtend, 0 = niemand (scheelt rekenwerk).
@export_range(0.0, 2.0, 0.1) var drukte := 1.0

const Landschap := preload("res://scripts/landschap.gd")
const Wereld := preload("res://scripts/wereld.gd")
const Stations := preload("res://scripts/stations.gd")
const Bovenleiding := preload("res://scripts/bovenleiding.gd")
const Bouwer := preload("res://scripts/bouwer.gd")
const Stroom := preload("res://scripts/stroom.gd")
const Gewest := preload("res://scripts/gewest.gd")
const Kaart := preload("res://scripts/wereldkaart.gd")

var R: Dictionary = {}
var stroom: Stroom           # lange rit met bochten : bouwt de wereld onderweg
var gewest                   # heel gewest (gewest-….json): scripts/gewest.gd
var lang := 202.0           # lengte van jouw trein (404 met twee stellen)
var wereld                   # vloeren en obstakels, voor wie uitstapt (scripts/lopen.gd)


func _ready() -> void:
	bouw()


## In de editor rijdt er niets en staat de trein gewoon op de x-as. De wereld ligt op de kompasrichting van de kaart, dus die draait daar mee,
## zodat de trein op zijn spoor staat. Dit wordt niet in de scène bewaard; in de game zet trein.gd de trein op het spoor.
func recht_voor_editor() -> void:
	if stroom:
		stroom.transform = Transform3D.IDENTITY
		stroom.transform = punt(0.0, 0.0, 0.0).affine_inverse()


## Waar ligt (x langs de route, y links, z hoog) in de wereld, en hoe is de baan daar gedraaid?
func punt(x: float, y: float, z: float) -> Transform3D:
	return stroom.punt(x, y, z) if stroom else Transform3D(Basis.IDENTITY, Vector3(x, z, -y))


## Waar kijk je naar als er nog geen rijweg is? Het dichtstbijzijnde station.
func _eerste(id: String) -> String:
	var b: Array = gewest.buren(id)
	b.sort_custom(func(p, q): return gewest.vak(id, p)["len"] < gewest.vak(id, q)["len"])
	return b[0]


## Een andere rit, met de trein op x.
func nieuwe_rit(rit: Dictionary, x: float) -> void:
	R = rit
	if stroom:                    # de wereld staat er al
		stroom.nieuwe_rit(R, x)
	else:
		stroom = Stroom.new()
		stroom.begin(R, x, drukte, Kaart.new(gewest))
		add_child(stroom)
	stroom.meteen(true)
	wereld = stroom.wereld


## De trein rijdt: bij een lange rit bouwt de wereld mee.
func volg(x: float) -> void:
	if stroom:
		stroom.volg(x)
		if gewest:
			stroom.bezet(x, lang)


## Alleen het eerste stuk van de route bouwen (bouw_tot): alles wat verder ligt gaat uit de lijsten.
func knip() -> void:
	if bouw_van > 0.0:
		_verschuif()
		return
	if bouw_tot <= 0.0 or bouw_tot >= R["lengte"]:
		return
	var uit := []
	for s in R["sporen"]:
		var pts: Array = s["pts"].filter(func(q): return q[0] <= bouw_tot)
		if pts.is_empty():
			continue
		if pts.size() < s["pts"].size():
			var q: Array = s["pts"][pts.size()]
			var v: Array = pts[-1]
			pts.append([bouw_tot, lerpf(v[1], q[1], (bouw_tot - v[0]) / (q[0] - v[0]))])
		if pts.size() > 1:
			uit.append({"id": s["id"], "soort": s["soort"], "pts": pts})
	R["sporen"] = uit
	for k in ["portalen", "seinen", "borden", "balises"]:
		R[k] = R[k].filter(func(o): return o["x"] <= bouw_tot)
	R["perrons"] = R["perrons"].filter(func(o): return o["x1"] <= bouw_tot)
	R["lengte"] = bouw_tot


## Kopstation: sporen en bovenleiding houden op bij de stootjukken, met een eindportaal waar de draden aan vastzitten.
func kopeinde() -> void:
	var s: Dictionary = R["van"]
	var ps: Array = R["perrons"].filter(func(o): return o["station"] == s["naam"])
	if not s["kop"] or s["n"] < 8 or ps.is_empty() or R["portalen"].is_empty():
		return
	var x: float = ps[0]["x0"] + Stations.STOOTJUK - 1.4
	var uit := []
	for q in R["sporen"]:
		var pts: Array = q["pts"]
		if pts[0][0] < x:
			var y = Bovenleiding.spoor_y(PackedVector2Array(pts.map(func(o): return Vector2(o[0], o[1]))), x)
			if y == null:
				continue
			pts = [[x, y]] + pts.filter(func(o): return o[0] > x)
		uit.append({"id": q["id"], "soort": q["soort"], "pts": pts})
	R["sporen"] = uit
	var eind: Dictionary = R["portalen"][0].duplicate()
	eind["x"] = x
	eind["eind"] = true
	R["portalen"] = [eind] + R["portalen"].filter(func(o): return o["x"] > x + 20.0)


## Een stuk midden op de vrije baan: alles tussen bouw_van − 1500 en bouw_tot, en daarna opgeschoven zodat bouw_van op 0 ligt
## (dicht bij 0 rekent Godot het nauwkeurigst).
func _verschuif() -> void:
	var a := bouw_van - 1500.0
	var b: float = bouw_tot if bouw_tot > bouw_van else float(R["lengte"])
	var uit := []
	for s in R["sporen"]:
		var pts: Array = s["pts"]
		if pts[-1][0] <= a or pts[0][0] >= b:
			continue
		if s["soort"] == "doorgaand":  # recht: alleen begin en eind afknippen
			pts = [[maxf(pts[0][0], a), pts[0][1]], [minf(pts[-1][0], b), pts[-1][1]]]
		uit.append({"id": s["id"], "soort": s["soort"], "pts": pts.map(func(q): return [q[0] - bouw_van, q[1]])})
	R["sporen"] = uit
	for k in ["portalen", "seinen", "borden", "balises"]:
		R[k] = R[k].filter(func(o): return o["x"] >= a and o["x"] <= b)
		for o in R[k]:
			o["x"] -= bouw_van
	R["perrons"] = R["perrons"].filter(func(o): return o["x0"] >= a and o["x1"] <= b)
	for o in R["perrons"]:
		o["x0"] -= bouw_van
		o["x1"] -= bouw_van
	for g in R["spoorstukken"]:
		g["a"] -= bouw_van
		g["b"] -= bouw_van
	R["lengte"] = b - bouw_van


func bouw() -> void:
	var oud := get_node_or_null("Gebouwd")
	if oud:
		remove_child(oud)
		oud.free()
	if stroom:                    # opnieuw bouwen: de vorige wereld eerst weg
		stroom.free()
	stroom = null
	var g := Node3D.new()
	g.name = "Gebouwd"
	add_child(g)  # bewust zonder owner: wordt niet in de scène opgeslagen, elke keer opnieuw gebouwd

	var txt := FileAccess.get_file_as_string(route_bestand)
	var j = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		push_error("HS: routebestand niet gelezen: %s" % route_bestand)
		return
	R = j
	if R.has("vakken"):
		remove_child(g)
		g.free()
		gewest = Gewest.lees(j)
		var b0: Dictionary = j["begin"]
		nieuwe_rit(gewest.rit([b0["station"], _eerste(b0["station"])], int(b0["spoor"])), 0.0)
		if Engine.is_editor_hint():
			recht_voor_editor()
		return
	knip()
	kopeinde()
	wereld = Wereld.new()
	var b := Bouwer.new()
	b.R = R
	b.doel = g
	b.wereld = wereld
	b.sporen()
	b.perrons()
	b.bovenleiding()
	b.borden()

	# 6. land: bomen, gras, akkers, hekken en de stad (scripts/landschap.gd); vaste "toeval", elke keer gelijk
	var randen := []
	for po in R["portalen"]:
		randen.append([float(po["x"]), float(po["ylinks"]), float(po["yrechts"])])
	var land := Landschap.new()
	for sp in R["spoorstukken"]:
		if sp["hsl"]:
			land.hsl_van = minf(land.hsl_van, sp["a"])
			land.hsl_tot = maxf(land.hsl_tot, sp["b"])
	if b.is_hsl(1.0e9):
		land.hsl_tot = INF
	if b.is_hsl(-1.0e9):
		land.hsl_van = -INF
	land.s0 = -bouw_van
	land.wereld = wereld
	wereld.land = land
	var st_ := Stations.new()
	st_.wereld = wereld
	st_.drukte = drukte
	st_.bouw($Gebouwd, R, bouw_van)
	land.vrij = st_.vrij
	land.stad_grootte = clampf(float(R["van"]["n"]) / 16.0, 0.0, 1.0)
	land.bouw($Gebouwd, R["lengte"], randen)
