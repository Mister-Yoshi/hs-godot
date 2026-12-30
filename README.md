# HS Godot

De Nimbus TGV op spoor 8 in **Rutledge Centraal**, in ochtendlicht, in [Godot 4.8](https://godotengine.org). Onderdeel van de Hoggynesische Spoorwegen (HS); de site staat in `Mister-Yoshi/mister-yoshi.github.io`.

## Openen
1. Godot starten → **Importeren** → kies `project.godot` in deze map → **Importeren en bewerken**.
2. De eerste keer importeert Godot het model (`modellen/nimbus.glb`); dat duurt even.
3. **F5** (of ▶ rechtsboven) start de scène.

| Toets | Wat |
|---|---|
| C | wisselen tussen de bok (cabine) en het perron |
| rechtermuisknop ingedrukt + muis | rondkijken |
| muiswiel | zoomen |
| Esc | stoppen |

## Waar alles vandaan komt (één waarheid)

| Onderdeel | Bron | In Godot |
|---|---|---|
| Route, sporen, wissels, perrons, portalen, seinen, borden | **HS Net** via `tools/hsroute.mjs` (laadt de echte `hs-net.js`) | `data/route-…json`, getekend door `scripts/route.gd` |
| De Nimbus (8 rijtuigen, 202 m) | `hs-nimbus3d.js` van de site via `tools/nimbus-export.mjs` | `modellen/nimbus.glb`, 180° gedraaid (neus naar +X) |
| Snelheid, bewaking, cabinesein (later) | de **echte HS DMI** | nog niet: zie *Verder* |

**Assen.** Het routebestand is in meters: `x` langs de route (0 = stopplaats in het vertrekstation), `y` naar links, `z` omhoog. In Godot: `X = x`, `Y = z`, `Z = −y`. In Hoggynesië rijd je links; de machinist zit links (camera *Bok*).

`scripts/route.gd` is een `@tool`-script: je ziet het spoor ook in de editor. Vink bij *Route* **Opnieuw** aan om het opnieuw te bouwen. Wat het bouwt (knoop *Gebouwd*) wordt niet in de scène opgeslagen.

## Sfeer: ochtend (07:42)
Alles staat in `scenes/rutledge.tscn`:
- **Omgeving** (`WorldEnvironment`): `PhysicalSkyMaterial` (lucht), AgX-tonemapping, SSAO, SDFGI (licht dat weerkaatst), glow, mist en volumetrische mist (ochtendnevel).
- **Zon** (`DirectionalLight3D`): 6° boven de horizon, warm licht, lange schaduwen. Draai hem (X = hoogte, Y = richting) voor een ander uur.

Op een zwakke pc: zet bij *Omgeving* SDFGI of de volumetrische mist uit.

## Route of trein opnieuw maken
```
cd tools && npm install
node hsroute.mjs --uit ../data/route-rutledge-centraal-rutledge-airport.json
node nimbus-export.mjs --site ../../mister-yoshi.github.io --uit ../modellen/nimbus.glb
```

## Verder
- Rijden met de **echte DMI**: webexport van Godot met de DMI als iframe ernaast (`JavaScriptBridge` + `postMessage`), of op de pc een webview-add-on. Nooit de DMI nabouwen (zie CLAUDE.md).
- Tijd van de dag kiezen (ochtend, middag, zonsondergang, nacht met perronlampen).
- Echte modellen voor seinen (Infrabel-vorm, HTC), CAB/HTC-borden, perronkappen en stations.
