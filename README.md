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
2. Open `scenes/rutledge.tscn`, dan **F6**. Even wachten tot de DMI geladen is ("Instappen in Rutledge Centraal").
3. **Enter** = vertrek, dan rijden naar het stopbord op spoor 10 in Rutledge Airport.

| Toets | Wat |
|---|---|
| Enter | Vertrek |
| W of pijl omhoog / S of pijl omlaag | hendel +10% / −10% |
| X | hendel nul |
| B | volle rem |
| Spatie | ACK (na een noodrem: eerst stilstaan) |
| R | opnieuw (bij stilstand) |
| P | stroomafnemer neer of op |
| H | hoorn |
| G | treingeluid aan of uit |
| V | DMI in het dashboard of los rechtsonder |

Zonder internet of zonder de add-on blijft de scène gewoon staan, met een melding linksboven.

**Brug.** De DMI stuurt elk bericht als JSON-tekst naar `window.ipc.postMessage` (dat zet Godot WRY in de pagina; komt binnen als het signaal `ipc_message`); Godot stuurt terug met `window.postMessage(bericht, location.origin)`. Controle zonder Godot: `node tools/test/dmi_brug.mjs --site ../mister-yoshi.github.io` (een browser speelt Godot WRY na, met de echte DMI en de laatste back-up van HS Net). Het script zelf: `godot --headless --path . -s res://tests/rijden_test.gd`.

## Cabine en geluid
De cabine is die van de Nimbus op de site. `scripts/cabine.gd` brengt hem tot leven: het beeld van de echte DMI staat op het DMI-scherm, ook als je rondkijkt of door de cabine loopt (de pagina draait in een hoekje van het venster en stuurt 15 keer per seconde haar beeld; klik op het scherm = tikken, **V** = groot in beeld), de tractiehendel beweegt mee, het gele lampje knippert als je moet bevestigen, en het linkerscherm toont de stand van de trein.

`scripts/geluid.gd` speelt rollen, wind, motor, remmen, deuren, wissels en de hoorn. Elke plek heeft een eigen achtergrond (`omgeving()`): geroezemoes in de hal, zacht stadsgeluid op het station, gebrom en gereedschap in het Technicentre, wind op open baan en 's nachts heel zacht krekels. **G** zet al het geluid uit. De geluiden zijn berekend met `python3 tools/geluid.py`: geen opnames. De signalen van de DMI komen uit de DMI zelf.

## Drie ritten
| Scène | Rit | Bovenleiding |
|---|---|---|
| `scenes/rutledge.tscn` (openen, dan F6) | Rutledge Centraal → Rutledge Airport, 14,7 km, 3 kV, HTC | vakwerkportalen, twee rijdraden |
| `scenes/systeemgrens.tscn` (openen, dan F6) | HST 166, begint 5 km voor Hasluisin: HTC en 3 kV worden HCTS en 25 kV | vakwerk gaat over in HSL-masten |
| `scenes/hsl.tscn` (openen, dan F6) | Waldsteig → Genderhout, HSL 450 km/h, 25 kV, HCTS | losse H-masten met schuine uitligger, voedingsdraad en aarddraad (LGV-stijl); op stations een portaal met stalen balk |

De HSL-rit is 74 km; de scène bouwt de eerste 20 km (*Route > Bouw Tot* en *Rijden > Bouw Tot*, 0 = alles). Zes kilometer voor het einde komt er een melding om te remmen.

De vorm van de bovenleiding volgt vanzelf uit de spanning in HS Net (`e` per portaal). Code: `scripts/bovenleiding.gd`.

## Vrij rijden in het gewest Rutledge
`scenes/gewest.tscn` (**F5**, de gewone start van de game): één open wereld met 15 stations, 21 baanvakken en 1016 km spoor, op de echte afstanden van HS Net. Je begint in Rutledge Centraal op spoor 8, met het vertreksein op rood.

1. **T** = GSM-R. Tik op de kaart een station aan (of druk op het cijfer van een station hiernaast) en **Vraag rijweg** (Enter). HS Net bepaalt de route.
2. De verkeersleiding stelt de rijweg in één keer in tot je bestemming. Het vertreksein gaat op groen; **Enter** sluit het gesprek, nog eens **Enter** = vertrek.
3. Onderweg stop je op elk station: deuren vrij, en de verkeersleiding laat je vanzelf door naar het volgende.

- **Kopmaken**: ligt de volgende baan achter je (altijd in een kopstation), dan zegt de verkeersleiding dat. **E** = opstaan, loop door de trein naar de andere cabine en ga daar met **E** zitten. Rijtuig 8 rijdt dan voorop.
- **De HSL op en af**: een station ligt altijd in HTC-gebied onder 3 kV, de HSL is altijd HCTS onder 25 kV. Vier kilometer van het station ligt de grens, met alles tegelijk: BD op het laatste lichtsein, het bord CAB (of HTC) met Eurobalises (**spatie** = bevestigen) en een spanningssluis (**P** = stroomafnemer neer, en erna weer op). De regel staat in de DMI (`hslZones`); de game leest hem daar uit.
- **Radiowissel**: bij het GSM-R-bord, een kilometer voor die grens, schakel je over naar de andere verkeersleiding (**T**, **Enter**). Doe je dat niet, dan blijft het sein op het volgende station rood.
- **J** = bij stilstand springen naar 4,5 km voor de volgende halte (HSL: 7,5 km). **R** = terug naar het laatste station. **ALARM** = noodoproep, met volle rem.
- **U** = tweede stel aan- of afkoppelen, aan het perron. Hoe lang je trein ook is, het midden hoort midden op het perron. Het tweede stel is dicht: kopmaken doe je dan met **Enter** (je loopt over het perron). De perrons zijn 430 m lang.
- **Een dienst van HS Net rijden**: loop naar een trein die aan het perron staat. Onderin staan zijn lijn, bestemming en vertrektijd. **M** = die dienst zelf rijden: je zit meteen op de bok, op zijn spoor, met zijn haltes, sporen en tijden; de rijweg ligt klaar. Waar hij niet stopt, rijd je door. **E** = meerijden: je stapt in, de machinist rijdt, en je loopt vrij door de trein. Gaat de trein het gewest uit, dan eindigt je dienst op het laatste station in het gewest.
- **Y** = de machinist rijdt (of weer jij). Hij gebruikt de ATO van de echte DMI (bericht `auto`) en doet zelf de deuren, de GSM-R, het kopmaken en vertrekt op tijd. Pak je de hendel, dan rijd jij weer. Onderweg mag je dan gewoon opstaan. Is het nog even tot het vertrek: **J** zet de klok vooruit. Alles staat in `scripts/dienst.gd`.
- **Stoppen** doe je voor het uitrijsein: er staan geen stopborden meer. Rijd je een rood sein voorbij, dan is de rit voorbij. Je mag overal langs het perron stilstaan, als de hele trein er maar langs staat.
- **M** (en **Shift + M**) = een andere trein op jouw spoor, op de bok of te voet, bij stilstand zonder rijweg. Zie *Alle HS-treinen*.
- **Lordran en Anor Londo** hebben, zoals Noorderkempen, twee doorgaande middensporen en twee perronsporen aan de buitenkant. Stopt je lijn er niet, dan rijd je er met 160 rechtdoor.
- **Snelheden**: 160 op het gewone net en 450 op de HSL; langzamer alleen waar een wissel of HS Net dat vraagt.
- **C** = vrije camera (te voet: eerst jezelf zien, dan vrij). **WASD** vliegen, **Q**/**E** omlaag en omhoog, **Shift** sneller, muiswiel = snelheid, **L** = meerijden met de trein of los, **C** = terug.
- **Z** = naar het volgende dagdeel, **Shift + Z** = de echte tijd van je computer.
- **Je spoor kiezen**: op de GSM-R staat naast je bestemming het aankomstspoor van HS Net; met ‹ › (of de pijltjes) kies je een ander.
- **Herentals – Pullos** is een vrije rit: daar stopt geen lijn van HS Net op allebei. De DMI neemt het baanvak dan zelf uit HS Net (`vrij`).

**Waar wat staat.** `tools/gewest.mjs` haalt het gewest uit de echte `hs-net.js` (`data/gewest-rutledge.json`): stations, baanvakken, sporen per lijn, alle routes, en aan welke kant van een station een baanvak ligt (uit de lijnen die er doorheen rijden). `scripts/gewest.gd` maakt van een route een rit; elk station heeft een vaste ligging, dus het staat er in beide rijrichtingen hetzelfde bij. `scripts/rijweg.gd` is de verkeersleiding, `scripts/gsmr.gd` tekent het scherm (ontwerp C met het gesprek van B). Voor de DMI is elk stuk van station tot station een eigen rit.

**Alle HS-treinen.** Je kunt met alle 14 rijden: Nimbus, TGV Réseau, TGV Duplex, ICNG 5 en 8, ICMm, MR08, MR80, SLT, SNG, FLIRT 3, GTW 2/6 en 2/8 en WINK. Elke trein heeft zijn eigen cabine met de echte DMI, en je kunt er van voor naar achter doorheen lopen en op elke stoel zitten, in de Duplex ook boven. Oudere treinen hebben ronde meters die echt meelopen (snelheid, spanning, stroom, lucht en rem) in plaats van een treinscherm; op het deurcamerascherm kijk je aan het perron echt langs je trein. Voorop brandt wit, achterop rood. De GTW en WINK klinken als een diesel. De cabine ga je in en uit met **E** bij de cabinedeur (HS-Kaart nodig, ook van buiten); bij de ICMm klim je vanaf het voorste balkon zo op de bok. Zonder HCTS mag je de HSL niet op (ICMm, MR80, SLT, SNG, FLIRT, GTW, WINK): dan zoekt de verkeersleiding een weg over het gewone net, of zegt dat het niet kan. De GTW en de WINK zijn diesels, zonder stroomafnemer. De modellen maakt `tools/treinen-rijklaar.mjs` uit de site (`modellen/treinen/`), met een vloerkaart waar je kunt lopen. **Verandert er een trein op de site, draai die tool dan opnieuw** (en `tools/treinen-export.mjs` voor de lichte modellen van het andere verkeer). Tests: `tests/trein_test.gd`, `tests/instap_test.gd` en `tests/dienst_test.gd`. **Hele ritten met de echte DMI**, zonder beeld en tien keer zo snel: `node tools/test/rit_echt.mjs --godot <godot> --rit flirt@7.72,tc`.

**Vertrekborden.** De perronborden en het grote bord in Rutledge Centraal lopen mee met de klok, met de treinen uit HS Net en hun echte vertraging in de game (`scripts/vertrekbord.gd`). De plaatjes in `borden/` zie je alleen nog in de editor.

**Andere treinen.** `scripts/verkeer.gd` laat alle HS-treinen van de dienstregeling rijden: `tools/gewest.mjs` haalt ze uit `HS.net.trips` (`data/verkeer-rutledge.json`), met lijn, tijd, spoor en materieel. Ze wachten op elkaar en op jou, en jij soms op hen. Treinen die dezelfde kant op gaan, verdwijnen in de verte. S 47 en S 62 hebben in HS Net geen treinsoort en rijden dus niet mee. De modellen en de seinen komen van de site: `node tools/treinen-export.mjs`. Naar een andere lijn rijden ze over hun eigen aftakking, en waar lijnen elkaar kruisen wacht de een op de ander. Is hun perron bezet, dan krijgen ze een spoorwijziging.

**Seinen en borden** zijn die van de site: HTC-lichtseinen met het beeld van het cabinesein, ETCS-borden op de HSL, snelheidsborden (aankondiging, oorsprong, einde), bakens, kilometer- en hectometerpalen. Achter een trein springt het sein op rood.

**Wisselstraten.** Aan elke kant van een station ligt per helft één schuin moederspoor waar de perronsporen een voor een vanaf takken; samen vormen ze een kruiswissel (`maat()` en `_wisselstraat()` in `scripts/gewest.gd`). Lange dwarsliggers, puntstukken, strijkregels en wisselmotoren: `wissels()` in `scripts/bouwer.gd`. Dit wijkt af van de HS 3D-rit op de site, die nog de oude vloeiende bogen heeft.

**Technicentre Rutledge.** Naast de baan achter de wisselstraat van Rutledge Centraal: zeven sporen van 430 m (1 en 2 opstellen, 3 wasstraat, 4 tot en met 7 werkplaats). In Rutledge Centraal kies je op de GSM-R *Technicentre* en met ‹ › (of de pijltjes) een vrij spoor; terug kies je een van de 16 perrons. Je rangeert met de echte DMI in stand SH, cabinesein 40. Er is geen stopbord: je rijdt op zicht tot het rode sein bij het stootjuk en stopt ergens daarvoor, vrij van de wissels; na drie seconden stilstand is de trein binnen. Te voet neem je er met **E** een van de andere treinen mee; de jouwe blijft staan. De sporen en ritten staan in `scripts/gewest.gd` (`rangeer()`), de gebouwen in `scripts/technicentre.gd`, de geparkeerde treinen in `scripts/vloot.gd`. HS Net kent het Technicentre niet: de plek en de sporen zijn van de game.

**HUD** (`scripts/hud.gd`): rechtsboven de dienstkaart met je haltes, linksonder de hendel, snelheid en cabinesein. De rijtijden komen uit HS Net, vertrek een minuut na de rijweg. **Tab** = aan of uit, **F1** = alle toetsen.

**Personage** (`scripts/personage.gd`): je handen liggen op de hendel en gaan naar de knop die je gebruikt; te voet zie je je lichaam en met **C** jezelf van achteren. **N** wisselt tussen machinist en conducteur, in het Technicentre draag je een hesje en een helm.

**Tijd.** De klok begint om 07:42 en loopt gewoon door; `scripts/dag.gd` zet de zon (eind oktober), lucht, sterren, mist, ramen, koplampen en stationsklokken erop. De vertrekborden zijn plaatjes van 07:42 en lopen niet mee.

**Eén kaart (open wereld).** `tools/kaart.py` legt alle stations en baanvakken op één kaart die helemaal sluit: elk baanvak is precies zo lang als in HS Net, en de stations liggen waar HS Net ze heeft (hoogstens een kilometer verschoven, en 4,5% dichter bij elkaar omdat het spoor bochten maakt). De bochten zijn verzonnen: straal 1900 m of meer, HSL 7000 m of meer. `scripts/wereldkaart.gd` verdeelt de kaart in stroken: elk baanvak één. Bij een station gaat één lijn rechtdoor, de andere takken voorbij de wisselstraat af, met echte wissels, portalen en draden. Waar je ook rijdt, elk stuk ligt altijd op dezelfde plek; bij een nieuwe rijweg blijft de wereld staan. Alles rekent langs de rit; `scripts/baan.gd`, `baan_om.gd` (andere kant op) en `baan_rit.gd` (hele rit) zeggen waar dat ligt.

**De wereld bouwt mee.** `scripts/stroom.gd` bouwt stukken van 500 m tot 3,7 km vooruit, en alles van de andere lijnen binnen 2,6 km, en ruimt ze achter de trein op, op een andere rekenkern. Het land per stuk staat in `scripts/land_stuk.gd` (ook de taluds en hekken van de HSL), spoor, seinen en borden in `scripts/bouwer.gd`. De oorsprong van de wereld schuift mee, anders rekent Godot na tientallen kilometers te grof.

Is HS Net veranderd, of wil je een ander gewest:
```
node tools/gewest.mjs --gewest Rutledge
python3 tools/kaart.py                          # altijd erna: de kaart (duurt een minuut of drie; numpy en scipy)
node tools/borden.mjs --station s39,s548        # borden van nieuwe stations
godot --headless --path . -s res://tests/gewest_test.gd      # ook kaart_test en tak_test
node tools/test/dmi_rit.mjs                     # elk baanvak op de echte DMI
```

## Overgang HTC/HCTS en 3/25 kV
Waar in HS Net de beveiliging of de spanning wisselt, zet `tools/hsroute.mjs` de borden neer: BD op het laatste HTC-sein, Eurobalises 500 m ervoor en op de grens, CAB boven het doorgestreepte HTC (of andersom), en blauwe bovenleidingsborden: twee strepen = aankondiging, liggende streep = stroomafnemer neer, staande streep = weer op. De lengte van het spanningsloze stuk komt uit de DMI. De DMI kondigt aan en bewaakt; **P** legt de stroomafnemer neer of op. Controle met de echte DMI: `node tools/test/dmi_grens.mjs`.

## Stations
### Uitstappen en rondlopen
Staat de trein stil, dan sta je met **E** op van de bok. Muis = kijken, **WASD** of pijlen = lopen, **Shift** = rennen, spatie = springen, **Esc** = muis los (klik = weer vast). Via de cabinedeur kom je in de dienstruimte; de **personeelsdeur** open je met **E** en je HS-Kaart, ook van buiten. Onderweg klim je er vanaf de grond mee naar binnen. Bij de machinistenstoel ga je met **E** weer rijden.

**De trein in**: staat de trein aan een perron, dan zijn de deuren aan die kant vrijgegeven (groene ring om de knop). Net als in het echt open je een deur zelf: **E** bij de deur, buiten of binnen, en nog eens **E** om hem te sluiten. Na 15 seconden gaat hij vanzelf dicht, behalve als er iemand in staat. Met je HS-Kaart op zak sluit of open je met **F** alle deuren tegelijk; op de bok doet **O** dat. Met Enter gaan ze dicht en vertrek je. Er schuiven treden uit, want de vloer ligt 76 cm boven het perron. Je loopt door alle acht rijtuigen, de tussendeuren gaan vanzelf open, en bij een stoel ga je met **E** zitten. `scripts/trein.gd` regelt dit; alles beweegt met de animaties uit het model.

**Bistro** (rijtuig 3): op de krukken aan de raambar en op de zitbank ga je met **E** zitten, en je kunt achter de toog staan. De plekken komen uit `BISTRO` van de site (in `modellen/nimbus.json`). De trein is tweetalig: vaste opschriften NL en FR, elk scherm één taal, om en om.

**Koppeling**: bij stilstand gaan met **K** op de bok de boegdeuren open en komt de Scharfenbergkoppeling naar buiten; nog eens **K** en hij gaat weer in. Te voet kan het met **E** bij de neus (HS-Kaart nodig), ook achteraan, of in de achterste cabine. Met de koppeling uit kun je niet vertrekken.

**Poortjes en HS-Kaart** (Rutledge Centraal, `scripts/poortjes.gd`): twaalf poortjes tussen de hal en de perrons. **E** bij een poortje = kaart voorhouden. Je begint als personeel met de HS-Kaart; met **K** stop je hem weg en loop je als reiziger, dan haal je met **E** een kaartje bij een automaat. Rood kruis = geen geldig kaartje, of een poortje voor de andere kant op.

**Reizigers** (`scripts/reizigers.gd`, lichaam `scripts/mens.gd`, beweging `shaders/mens.gdshader`): ze wachten, zitten, kijken op het vertrekbord en lopen van het plein door de poortjes naar hun perron en terug. Alles is in code gemaakt en verzonnen, het zijn geen reizigerscijfers. Met **Drukte** op de knoop `Route` kies je hoeveel (0 = niemand, 1 = gewone ochtend, 2 = spits).

**Taal**: in het gewest Rutledge ligt de bordtaal in HS Net niet vast. Daar zijn wegwijzers en gevel NL/FR en wisselen de perrons elkaar af (spoor 1|2 NL, 3|4 FR, 5|6 NL …), naambord en perronbord samen. Wegwijzers, HS-Kaart en kaartje: `node tools/wegwijzers.mjs`; naam- en perronborden: `node tools/borden.mjs --station s2`. Letter: Outfit (`fonts/`, OFL; in Bold zijn overlappende lijnen samengevoegd, anders missen de 3D-letters stukken).

`scripts/lopen.gd` is de loopstand, `scripts/wereld.gd` weet waar vloeren en obstakels zijn. Wie iets bouwt, meldt het daar: `wereld.vloer()` (begaanbaar), `wereld.blok()` en `wereld.paal()` (houdt je tegen). Rutledge Centraal heeft een stationshal waar je in kunt; op Rutledge Airport gaan er trappen naar de loopbrug.

`scripts/stations.gd` kiest de vorm op basis van HS Net: een groot kopstation krijgt een kap van drie beuken en een hoofdgebouw met klokkentoren, een groot doorgaand station een golvend dak, passerelle en terminal, en de rest vlinderkappen en een bakstenen gebouw. De borden in `borden/` zijn echte beelden van de site (`node tools/borden.mjs`): het naambord uit HS-Diensten en de perronborden uit HS Reisinformatie, stand 31 december 2026, 07:42. Ze zijn dus niet live.

## Omgeving
`scripts/landschap.gd` maakt bomen, struiken, gras, akkers, heuvels, hekken en de stad in code, met vast "toeval" (elke keer gelijk). Bij de HSL ook ingravingen en dijken, lichte paden en een hoog hek. Shaders staan in `shaders/`. Traag? Zet eerst SDFGI uit bij *Omgeving*.

## Waar alles vandaan komt (één waarheid)

| Onderdeel | Bron | In Godot |
|---|---|---|
| Route, sporen, wissels, perrons, portalen, seinen, borden | **HS Net** via `tools/hsroute.mjs` (laadt de echte `hs-net.js`) | `data/route-…json`, getekend door `scripts/route.gd` |
| De Nimbus (8 rijtuigen, 202 m, interieur, cabine, animaties) | HS 3D-export van de site (`hs-3dexport.js`) via `tools/nimbus-export.mjs` | `modellen/nimbus.glb` en de maten in `modellen/nimbus.json`; `scripts/nimbus_import.gd` maakt bij het importeren de tussendeuren los en tekent de stoelen samen |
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
node nimbus-export.mjs --site ../../mister-yoshi.github.io
node treinen-rijklaar.mjs --site ../../mister-yoshi.github.io      # de 13 andere treinen om zelf te rijden
node treinen-export.mjs --site ../../mister-yoshi.github.io        # lichte modellen voor het verkeer
```

## Verder
- Webexport van Godot met de DMI als iframe ernaast (`JavaScriptBridge` + `postMessage`), zodat de rit op de site kan. Nooit de DMI nabouwen (zie CLAUDE.md).
