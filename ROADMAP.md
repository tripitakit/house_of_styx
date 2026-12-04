# ROADMAP: Venus Wing-Kit (*The House of Styx* — Godot 4)

Documento generale delle linee di sviluppo del gioco. Ogni fase è pensata per essere eseguita in iterazioni incrementali retrocompatibili tramite il workflow `.agent-sync/`.

---

## Stato Attuale (Baseline Completata)

- [x] **Atmosfera VIRA (40–70 km) & Lore *The House of Styx*:** profilo stratificato (temperatura, pressione, densità, vento zonale di super-rotazione, pioggia di acido solforico), banchi nuvolosi procedurali, 4 habitat fluttuanti (*Relais D'Aquillon*, *Causapscal-des-Profondeurs*, *Poste Saint-Laurent*, *Causapscal-des-Vents*).
- [x] **Sopravvivenza Tuta & Pallone di Sicurezza:** consumo/rifornimento energia, ossigeno, gas pallone; morte per surriscaldamento `< 44 km` e ipossia; usura acida; galleggiamento d'emergenza del pallone verso ~53 km.
- [x] **Fisica di Volo Verosimile:** polare $C_L(\alpha)$/$C_D(\alpha)$ con portanza ortogonale a `v_air` (conservazione dell'energia), spinta sub-gravitazionale (`T/W < 1`), stallo aerodinamico ad alto AoA, stallo da rarefazione `> 63.8 km`, planata engine-off e velocità terminale dipendente dalla densità.
- [x] **Meteo, Audio & Strumentazione:** tempeste elettriche con fulmini 3D e tuono ritardato, vortici e correnti ascensionali/discensionali, audio 100% procedurale (`AudioStreamGenerator`), minimappa radar *heading-up* in ottone.
- [x] **Restyling Steampunk & Animazioni Pilota:** ali da falco steampunk, motore `FlatpackEngine`, visiera argentata riflettente `SilverVisor`, rig articolato con postura eretta sul pad, salto dal pad (`LAUNCHING`) e atterraggio con flare/crouch (`LANDING`).
- [ ] *(In corso)* **Ecosistema di Venere:** *wild floaters* (singoli da piccoli a colossali + branchi) e gruppi di *trawlers* bio-ingegnerizzati con attracco sulla sommità, deriva nel vento e rifornimento differenziato.

---

## Fase 1 (Prossima Iterazione) — Immersività, Flight Feel & QoL

Obiettivo: elevare la percezione del volo 3D nella foschia venusiana, il feedback sensoriale della tuta e la navigazione tattica.

1. **Scie Alari & Effetti Motore:**
   - Nastri traslucidi (*wingtip trails*) dalle punte delle ali da falco in virata/alta velocità.
   - Sbuffi di vapore/scia calda dagli ugelli del motore `FlatpackEngine`.
   - Vapore di decontaminazione sul pad quando la tuta rimuove `acid_wear` durante l'attracco sugli habitat.
2. **Effetti sul Visore (Overlay HUD / Shader leggero):**
   - Vignettatura termica rosso-arancio pulsante quando `suit_heat > 50%` (intensa sotto i 44 km).
   - Gocce/condensa di acido solforico sui bordi del visore durante `PIOGGIA ACIDA`.
   - Offuscamento periferico da ipossia quando `oxygen < 20%` e lampo visore sui fulmini vicini.
3. **Navigazione & Strumentazione di Volo:**
   - Selezione target ciclica (`Tab`) tra habitat, mandrie di trawlers e grandi floaters, evidenziato su bussola, radar e marker 3D.
   - Indicatore di assetto / orizzonte artificiale minimale + variometro visivo (angolo di salita ottimale per evitare stallo AoA).
4. **Menu Pausa (`Esc`) & Audio Controls:**
   - Pannello pausa leggero con riepilogo comandi, slider volume audio procedurale (`ProceduralAudio.master_volume`), mute rapido e statistiche di sessione (quota min/max raggiunta, distanza volata, atterraggi).

---

## Fase 2 — Pipeline Modelli 3D Blender (`.glb`) Generati via Codice (`bpy`)

Obiettivo: sostituire progressivamente le mesh procedurali di Godot con modelli 3D ad alta qualità **generati automaticamente in Blender via script Python (`bpy`)** (zero scultura manuale!), esportati in **glTF 2.0 (`.glb`)**, mantenendo il progetto riproducibile, testabile in `godot --headless` e con fallback procedurale pulito.

### Architettura della Pipeline Automatica (`tools/blender/` → `godot_project/assets/models/`)
- **Script generatori versionati:** `tools/blender/` (`build_pilot.py`, `build_habitats.py`, `build_ecosystem.py`, `common_materials.py`) + script `scripts/build-assets.sh` che lancia `blender --background --python ...` per rigenerare tutti i `.glb` in modo deterministico.
- **Qualità visiva superiore rispetto alle primitive Godot:** uso di `bmesh`, *Subdivision Surface*, *Bevel*, *Solidify*, curve Bézier per tubazioni in rame e tentacoli organici, *Smooth Shading*, UV procedurali e materiali PBR (`Principled BSDF` → `StandardMaterial3D` in Godot 4).
- **Verifica visiva in Code Review:** ogni script `bpy` può salvare anche preview PNG (vista ¾, profilo e dall'alto) in una cartella temporanea/preview per ispezionare visivamente silhouette, proporzioni e materiali prima dell'approvazione!
- **Directory output:** `godot_project/assets/models/` (`pilot/`, `habitats/`, `ecosystem/`).
- **Aggiornamento policy QA:** evolvere `test_no_external_binary_assets` per consentire `.glb`/`.gltf` solo dentro `godot_project/assets/models/` con verifiche automatiche di integrità, budget poligoni/dimensione file e assenza di dipendenze rotte (mantenendo zero file audio binari finché si usa `ProceduralAudio`).
- **Pattern `ModelLoader` con fallback procedurale:** ogni entità (`PlayerController`, `HabitatStation`, `FloatingOrganism`) verifica `ResourceLoader.exists("res://assets/models/...")`; se il `.glb` è presente lo istanzia mantenendo intatti collider, `DockArea` e agganci di animazione; se assente usa la geometria procedurale attuale.
- **Standard di esportazione Blender → Godot 4:**
  - Formato: `.glb` (glTF 2.0 binary), `+Y Up`, scala `1 Blender unit = 1 metro Godot`, fronte verso `-Z` (coerente con `Vector3.FORWARD`).
  - Materiali PBR: ottone brunito, rame ossidato, ferro rivettato, pelle scura, visiera argentata (`Metallic 0.95`, `Roughness 0.08`), membrane organiche traslucide con emissione/rim.
  - Ambiente rilevato: Blender installato in `/snap/bin/blender` (eseguibile nativamente da Claude Code in headless `--background --python` o tramite Blender MCP in VS Code).

### Ordine Prioritario di Sostituzione Modelli
1. **Pilota + Wing-Kit Steampunk + Casco con Visiera Argentata** *(massimo impatto: sempre al centro della telecamera in 3ª persona)*:
   - Armatura/rig Blender compatibile con `PilotAnimator` (ossa/pivot per busto, testa, spalle/braccia, anche/ginocchia/caviglie, cerniere alari) oppure `AnimationPlayer` dedicato per `STANDING`, `LAUNCHING`, `FLYING`, `LANDING`.
2. **4 Habitat Fluttuanti Steampunk:**
   - Modelli dedicati per *Relais D'Aquillon*, *Causapscal-des-Profondeurs* (bio-trawler imbragato), *Poste Saint-Laurent* e *Causapscal-des-Vents*, rispettando l'origine al centro del pad di atterraggio (`PAD_RADIUS = 10 m`, `DOCK_HEIGHT = 1.4 m`) e nodi separati per eliche/ingranaggi rotanti.
3. **Wild Floaters & Trawlers:**
   - 2–3 varianti organiche scolpite (piccolo, medio, leviatano) + modello trawler bio-industriale con imbragatura in ottone, anello di attracco sommitale e tentacoli animati via vertex shader/armatura.

---

## Fase 3 — Core Gameplay Loop: Contratti, Raccolta & Progressione

Obiettivo: trasformare il simulatore in un ciclo di gioco completo fedele alla sopravvivenza economica della famiglia D'Aquillon.

1. **Contratti sugli Habitat:**
   - Bacheca missioni rapida da attraccato (raccolta campioni biologici da *wild floaters* sotto i 49 km, prelievo dai *trawlers*, consegne urgenti a *Causapscal-des-Vents*, scansioni ai margini dei vortici elettrici).
2. **Interazione sul Campo (tasto `E` da posato):**
   - Raccolta campioni biologici/minerali da floaters e trawlers.
   - Piazzamento di **radiofari (beacon)** sui *wild floaters* solitari per mapparli permanentemente sul radar e ottenere crediti.
3. **Peso del Carico (*Cargo Mass*):**
   - Il carico raccolto incide sul peso in `FlightPhysics`, rendendo tattica la risalita dalle Profondità e valorizzando le colonne ascensionali (*updraft*).
4. **Economia, Upgrade & Salvataggio:**
   - Ripagamento progressivo del debito coloniale + upgrade di tuta/wing-kit (scudo termico per quote più basse, rivestimento anti-acido, batteria/O₂, portata radar, efficienza flatpack in quota).
   - Salvataggio persistente leggero in `user://save.json`.

---

## Fase 4 — Mondo Vivo & Misteri di *The House of Styx*

1. **L'Anomalia delle Profondità (`~43–44.5 km`):** obiettivo narrativo ad alto rischio nella zona termica letale (picchiata di scansione + fuga d'emergenza col pallone di sicurezza).
2. **Traffico Aereo NPC:** dirigibili cargo de *La Colonie* e altri *coureurs des vents* visibili in volo con luci di navigazione nella foschia.
3. **Tempeste Mobili & Illuminazione Dinamica:** deriva lenta delle celle temporalesche col vento zonale e bagliori elettrici dal basso sotto le coltri nuvolose.
