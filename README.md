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

## Rijden met de echte DMI
De DMI van de site (`HS_DMI.html?hs3d=1`) draait in een webview in het dashboard en rekent alles: snelheid, remmen, bewaking en cabinesein. `scripts/rijden.gd` stuurt alleen de hendel door en zet de trein op de plek die de DMI geeft.

1. Eenmalig: **AssetLib** (bovenaan in de editor) → zoek **Godot WRY** → *Download* → *Install*. Daarna Godot herstarten. De add-on (map `godot_wry/` of `addons/godot_wry/`) gaat niet mee in git.
2. **F5**. Even wachten tot de DMI geladen is ("Instappen in Rutledge Centraal").
3. **Enter** = vertrek, dan rijden naar het stopbord op spoor 10 in Rutledge Airport.

| Toets | Wat |
|---|---|
| Enter | Vertrek |
| W of pijl omhoog / S of pijl omlaag | hendel +10% / −10% |
| X | hendel nul |
| B | volle rem |
| Spatie | ACK (na een noodrem: eerst stilstaan) |
| R | opnieuw (bij stilstand) |
| H | hoorn |
| G | treingeluid aan of uit |
| V | DMI in het dashboard of los rechtsonder |

Zonder internet of zonder de add-on blijft de scène gewoon staan, met een melding linksboven.

**Brug.** De DMI stuurt elk bericht als JSON-tekst naar `window.ipc.postMessage` (dat zet Godot WRY in de pagina; komt binnen als het signaal `ipc_message`); Godot stuurt terug met `window.postMessage(bericht, location.origin)`. Controle zonder Godot: `node tools/test/dmi_brug.mjs --site ../mister-yoshi.github.io` (een browser speelt Godot WRY na, met de echte DMI en de laatste back-up van HS Net). Het script zelf: `godot --headless --path . -s res://tests/rijden_test.gd`.

## Cabine en geluid
`scripts/cabine.gd` bouwt de bok in code: de machinist zit in het midden, achter een schuine voorruit in het vlak van de neus. De echte DMI (webview) wordt precies op het middelste scherm gelegd; kijk je opzij, dan gaat hij naar rechtsonder. De twee andere schermen tonen alleen wat de DMI en het routebestand geven.

`scripts/geluid.gd` speelt rollen, wind, motor, remmen, deuren, wissels, hoorn en vogels. De geluiden zijn berekend met `python3 tools/geluid.py`: geen opnames. De signalen van de DMI komen uit de DMI zelf.

## Twee ritten
| Scène | Rit | Bovenleiding |
|---|---|---|
| `scenes/rutledge.tscn` (F5) | Rutledge Centraal → Rutledge Airport, 14,7 km, 3 kV, HTC | vakwerkportalen, twee rijdraden |
| `scenes/hsl.tscn` (openen, dan F6) | Waldsteig → Genderhout, HSL 450 km/h, 25 kV, HCTS | losse H-masten met schuine uitligger, voedingsdraad en aarddraad (LGV-stijl); op stations een portaal met stalen balk |

De HSL-rit is 74 km; de scène bouwt de eerste 20 km (*Route > Bouw Tot* en *Rijden > Bouw Tot*, 0 = alles). Zes kilometer voor het einde komt er een melding om te remmen.

De vorm van de bovenleiding volgt vanzelf uit de spanning in HS Net (`e` per portaal). Code: `scripts/bovenleiding.gd`.

## Omgeving
`scripts/landschap.gd` maakt bomen, struiken, gras, akkers, heuvels, hekken en de stad in code, met vast "toeval" (elke keer gelijk). Bij de HSL ook ingravingen en dijken, lichte paden en een hoog hek. Shaders staan in `shaders/`. Traag? Zet eerst SDFGI uit bij *Omgeving*.

## Waar alles vandaan komt (één waarheid)

| Onderdeel | Bron | In Godot |
|---|---|---|
| Route, sporen, wissels, perrons, portalen, seinen, borden | **HS Net** via `tools/hsroute.mjs` (laadt de echte `hs-net.js`) | `data/route-…json`, getekend door `scripts/route.gd` |
| De Nimbus (8 rijtuigen, 202 m) | `hs-nimbus3d.js` van de site via `tools/nimbus-export.mjs` | `modellen/nimbus.glb`, 180° gedraaid (neus naar +X) |
| Snelheid, bewaking, cabinesein | de **echte HS DMI** | webview rechtsonder, `scripts/rijden.gd` |

**Assen.** Het routebestand is in meters: `x` langs de route (0 = stopplaats in het vertrekstation), `y` naar links, `z` omhoog. In Godot: `X = x`, `Y = z`, `Z = −y`. In Hoggynesië rijd je links; de machinist zit in het midden van de smalle neus (camera *Bok*).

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
- Webexport van Godot met de DMI als iframe ernaast (`JavaScriptBridge` + `postMessage`), zodat de rit op de site kan. Nooit de DMI nabouwen (zie CLAUDE.md).
- De DMI als scherm in de cabine in plaats van rechtsonder; deuren open en dicht.
- Tijd van de dag kiezen (ochtend, middag, zonsondergang, nacht met perronlampen).
- Echte modellen voor seinen (Infrabel-vorm, HTC), CAB/HTC-borden, perronkappen en stations.
