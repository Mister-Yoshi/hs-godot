# HS Godot: werkafspraken voor Claude

## NOOIT: de DMI en HS Net nabouwen

Dit is de belangrijkste regel van deze repo, zonder uitzondering, ook niet "even", "voorlopig", "om te testen" of "omdat het sneller is":

- **De HS DMI** (`HS_DMI.html` op de site) wordt **nooit** nagebouwd, vertaald of gekopieerd: niet in GDScript, C#, shaders, JavaScript of welke taal ook, ook geen stukjes ervan (snelheidsbewaking, remcurves, cabinesein, niveauwissel HCTS/HTC, ACK, treintabel, rit opbouwen). Rijden gebeurt later met de **echte** DMI (in de webexport als iframe naast Godot, via `JavaScriptBridge` en `postMessage`; op de pc via een webview-add-on).
- **HS Net** (`hs-net.js`, het net in de Worker) wordt **nooit** nagebouwd of gekopieerd: geen eigen dienstregeling, routes, afstanden, stations of lijnen. Route en sporen komen uit `tools/hsroute.mjs`, dat de echte `hs-net.js` laadt.
- **Moet er iets in de DMI of in HS Net veranderen**, dan gebeurt dat **alleen in de site-repo** (`Mister-Yoshi/mister-yoshi.github.io`, branch `HS-Look`).
- **Kan iets niet zonder een kopie?** Stop en vraag het de gebruiker.

Bewaking: `tools/test/bron_check.mjs` (ook op GitHub bij elke push) faalt zodra er een kopie of nagebouwde DMI- of HS Net-code in de repo staat.

## Verder
- Godot 4.8 (Forward+). Achtergrond en werkwijze: **README.md**.
- Schrijf in het **Nederlands** met de gebruiker. Zelfde universum en regels als de site (zie daar CLAUDE.md): HS/CFH/HE, één taal per scherm, HST in NL en TGV in FR/DE, in Hoggynesië rijd je links, ETCS heet HCTS, het nationale systeem is HTC.
- Regels voor sporen, wissels en seinen zijn gelijk aan `hs-rit3d.js` op de site: houd ze gelijk.
- Test met de Godot-binary headless (`--headless --import`, scripts laden) en zo mogelijk een schermafdruk; zeg eerlijk wat alleen in de eenvoudige renderer (zonder GPU) is bekeken.
- `.godot/` en de uit `nimbus.glb` gehaalde plaatjes nooit committen.
- Nieuw ontwerp: eerst een mockup. "(talk)", "(praten)", "(vraag)" = alleen gesprek.
- Claude mag zelf pushen als iets getest is, behalve bij een mockup of "push als ik het toesta". Commit-trailer: `Co-Authored-By: Claude <noreply@anthropic.com>`.
- Geen geheimen in de repo.
