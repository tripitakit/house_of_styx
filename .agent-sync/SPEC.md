# SPEC: Controllo Motore 1-0 / \ / Shift, Correnti a Diametro Doppio e Gauges Integrati Senza Sfondo Nero

## Obiettivo
Realizzare le tre richieste dell'utente in questa iterazione:

1. **Controlli persistenti del motore con `1..9, 0`, spegnimento `\` e impulso temporaneo `Shift` (`PlayerController` + `HudController`):**
   - Tasti numerici `1`..`9` -> potenza motore persistente da `10%` (`0.1`) a `90%` (`0.9`); `0` -> `100%` (`1.0`). Supportare sia riga numerica principale (`KEY_1`..`KEY_9`, `KEY_0`) sia tastierino numerico (`KEY_KP_1`..`KEY_KP_9`, `KEY_KP_0`).
   - Tasto `\` (`KEY_BACKSLASH` oppure `unicode == 92` per compatibilita' con layout italiano e US) -> spegne il motore persistente (`0.0`).
   - `Shift` (azione `thrust`, mantenuta) continua a dare impulso temporaneo `100%` finche' premuto; al rilascio torna al preset numerico impostato (`max(throttle_preset, thrust_action)`, sempre `0.0` se `not suit.can_use_thrust()`).
   - Aggiornare `_hint_label.text` in `HudController` per indicare `1-0/\ thrust (SHIFT 100%)`.
2. **Correnti ascensionali e discensionali a diametro doppio (`venus_atmosphere.json` + `WeatherSystem`):**
   - Raddoppiare `radius_m` (quindi il diametro) di tutte le celle `updraft` e `downdraft` sia in `godot_project/data/venus_atmosphere.json` sia in `WeatherSystem.DEFAULT_CELLS`, lasciando invariati i `storm_vortex`:
     - `colonne_thermique_nord` (`updraft`): `90.0 -> 180.0`
     - `colonne_thermique_ouest` (`updraft`): `80.0 -> 160.0`
     - `chute_des_profondeurs` (`downdraft`): `100.0 -> 200.0`
     - `colonne_thermique_est` (`updraft`): `110.0 -> 220.0`
     - `colonne_thermique_nord_ouest` (`updraft`): `110.0 -> 220.0`
     - `abime_oriental` (`downdraft`): `110.0 -> 220.0`
   - `AtmosphereVisuals` e `RadarMinimap` leggono gia' `cell["radius_m"]` dinamicamente: anelli 3D, flusso fisico e radar si adegueranno automaticamente. Verificato che nessuna cella raddoppiata copre alcun pad di habitat.
3. **Integrazione senza sfondo nero dei 4 gauges inferiori e nuovi gauges ad arco per `THRUST %` e `ACID %` (`CockpitDashboard`):**
   - **Nessuno sfondo nero/scuro interno:** rimuovere il rettangolo scuro di sotto-plancia (`draw_rect(plate, Color(0.035, 0.022, 0.01, 0.9))` e cornice chiusa) da `_draw_suit_gauges()` e rimuovere i dischi neri pieni (`draw_circle(c, ..., Color(0.05, 0.03, 0.01, ...))`) sia dai 4 quadranti inferiori sia dai quadranti superiori: tutti i gauges devono integrarsi direttamente sullo sfondo traslucido unitario `PANEL_BG` del pannello strumenti, delimitati solo dalle cornici/lunette d'ottone e da sottili linee divisorie orizzontali (`y = 166.0` e `y = 302.0`). Anche `BALLOON_PLAQUE_RECT` usa uno sfondo leggero traslucido integrato senza blocco nero opaco.
   - **Gauges ad arco anche per `THRUST %` e `ACID %`:** nella fascia centrale (`y = 166..302`, mantenendo `DASHBOARD_SIZE = Vector2(320.0, 484.0)` cosi' non tocca il radar nemmeno a 1280x720), sostituire micro-barra/testo con **5 quadranti ad arco veri e propri**:
     - Riga 1 (`cy = 200.0`, `radius = 27.0`, `x = 56, 160, 264`): `AIR m/s`, `TEMP °C`, `WIND m/s`
     - Riga 2 (`cy = 266.0`, `radius = 27.0`, `x = 88, 232`): `THRUST %` (arco ambra/ciano con lancetta ed etichetta `"THRUST %"`) e `ACID %` (arco giallo-acido/rosso oltre 50% con lancetta ed etichetta `"ACID %"`), piu' la lettura compatta `P %.2f bar` centrata nello spazio libero tra i due (`x = 160`).
   - **Fascia inferiore della tuta (`y = 302..450`):** mantenere la griglia 2x2 ben spaziata con `SUIT_DIAL_RADIUS = 28.0`, `SUIT_ROW1_Y = 339.0`, `SUIT_ROW2_Y = 410.0`, `SUIT_COL_LEFT_X = 84.0`, `SUIT_COL_RIGHT_X = 236.0`, sopra la targa pallone `BALLOON_PLAQUE_RECT = Rect2(18.0, 452.0, 284.0, 20.0)`.

---

## File coinvolti

### File applicativi
- `godot_project/src/player_controller.gd`
- `godot_project/src/hud_controller.gd`
- `godot_project/data/venus_atmosphere.json`
- `godot_project/src/weather_system.gd`
- `godot_project/src/cockpit_dashboard.gd`

### File di test
- `godot_project/tests/test_runner.gd`
- `tests/python/test_godot_project.py`

---

## Architettura & Interfacce

### 1. Controllo motore (`godot_project/src/player_controller.gd`)
Aggiungere variabile di stato:
```gdscript
var throttle_preset: float = 0.0
```
Helper statici puri:
```gdscript
static func throttle_preset_from_key(keycode: int, physical_keycode: int = 0, unicode: int = 0) -> float:
	# Ritorna 0.1..0.9 per 1..9 (incluso KP_1..KP_9), 1.0 per 0 / KP_0,
	# 0.0 per '\\' (KEY_BACKSLASH o unicode == 92), oppure -1.0 per altri tasti.
```
Controllo esatto:
- Numeri top-row `KEY_1`..`KEY_9` (`49..57`): `(code - KEY_1 + 1) * 0.1`; `KEY_0` (`48`): `1.0`. Gestire sia `keycode` che `physical_keycode` (e `unicode >= 48 and unicode <= 57` come ulteriore fallback? No: controllare in ordine `keycode`, poi `physical_keycode` per `KEY_1..KEY_9, KEY_0, KEY_KP_1..KEY_KP_9, KEY_KP_0` e per spegnimento `keycode == KEY_BACKSLASH or physical_keycode == KEY_BACKSLASH or unicode == 92`! Attenzione: se `unicode == 92` va controllato prima o insieme a `KEY_BACKSLASH` cosi' il tasto `\` su tastiera italiana che in X11 puo' arrivare come `keycode=KEY_BACKSLASH` o `physical_keycode=KEY_QUOTELEFT, unicode=92` funziona sempre!).
```gdscript
static func effective_thrust_ratio(preset: float, boost_action: float, can_thrust: bool) -> float:
	if not can_thrust:
		return 0.0
	return clampf(maxf(clampf(_finite(preset), 0.0, 1.0), clampf(_finite(boost_action), 0.0, 1.0)), 0.0, 1.0)
```
In `_unhandled_input(event: InputEvent) -> void`:
- Ignorare se `state != FlightState.FLYING` o (quando `is_inside_tree()`) `get_tree().paused`.
- Su `InputEventKey` premuto (`event.pressed and not event.echo`):
  - `var preset := throttle_preset_from_key(k.keycode, k.physical_keycode, k.unicode)`
  - Se `preset >= 0.0`: `throttle_preset = preset` e, se in tree, `get_viewport().set_input_as_handled()`.
In `_process_flying(delta, alt)`:
- Sostituire `thrust_ratio = Input.get_action_strength("thrust") if suit.can_use_thrust() else 0.0` con:
  `thrust_ratio = effective_thrust_ratio(throttle_preset, Input.get_action_strength("thrust"), suit.can_use_thrust())`
In `dock_at()`, `launch()`, `respawn()`, `_die()`:
- Azzerare `throttle_preset = 0.0`.

In `godot_project/src/hud_controller.gd`:
- Aggiornare `_hint_label.text` mantenendo `TAB target`, `ESC pause` e larghezza dentro i `884 px`:
  `"W/S pitch  A/D roll  1-0/\\ thrust (SHIFT 100%)  B balloon  SPACE/F dock/take off  R respawn  TAB target  ESC pause\nBelow 44 km = overheating | Above ~64 km = rarefaction stall"`

### 2. Diametro doppio per updraft e downdraft (`venus_atmosphere.json` + `weather_system.gd`)
Aggiornare i valori di `radius_m` nelle 6 celle non-vortex sia in `godot_project/data/venus_atmosphere.json` sia in `WeatherSystem.DEFAULT_CELLS`:
- `colonne_thermique_nord`: `radius_m: 180.0`
- `colonne_thermique_ouest`: `radius_m: 160.0`
- `chute_des_profondeurs`: `radius_m: 200.0`
- `colonne_thermique_est`: `radius_m: 220.0`
- `colonne_thermique_nord_ouest`: `radius_m: 220.0`
- `abime_oriental`: `radius_m: 220.0`

### 3. Cruscotto senza sfondo nero + gauges `THRUST %` e `ACID %` (`godot_project/src/cockpit_dashboard.gd`)
Costanti layout aggiornate (mantenendo `DASHBOARD_SIZE = Vector2(320.0, 484.0)`):
- Sezione centrale (5 quadranti ad arco in 2 righe):
  - `FLIGHT_DIAL_RADIUS: float = 27.0`
  - `FLIGHT_ROW1_Y: float = 200.0` (`AIR m/s` a `x = 56.0`, `TEMP °C` a `x = 160.0`, `WIND m/s` a `x = 264.0`)
  - `FLIGHT_ROW2_Y: float = 266.0` (`THRUST %` a `x = 88.0`, `ACID %` a `x = 232.0`)
  - Pressione `P %.2f bar` disegnata centrata tra i due quadranti di riga 2 (`x = 160.0`).
- Sezione inferiore tuta (4 quadranti 2x2 integrati):
  - `SUIT_DIAL_RADIUS: float = 28.0`
  - `SUIT_ROW1_Y: float = 339.0`
  - `SUIT_ROW2_Y: float = 410.0`
  - `SUIT_COL_LEFT_X: float = 84.0`
  - `SUIT_COL_RIGHT_X: float = 236.0`
  - `SUIT_PANEL_RECT: Rect2 = Rect2(10.0, 302.0, 300.0, 174.0)` (solo area logica di riferimento per i test di contenimento; nessun riempimento scuro disegnato!)
  - `BALLOON_PLAQUE_RECT: Rect2 = Rect2(18.0, 452.0, 284.0, 20.0)`
- Nuova API ispezionabile:
  ```gdscript
  func flight_gauge_specs() -> Array
  ```
  Restituisce i 5 descrittori (`id` in `["airspeed", "temp", "wind", "thrust", "acid"]`) con `label`, `center`, `radius`, `value_text`, `ratio`, `color`, `zones`:
  - `airspeed`: label `"AIR m/s"`, value `"%.0f" % airspeed`, ratio `gauge_ratio(airspeed, 0.0, AIRSPEED_MAX_MS)`
  - `temp`: label `"TEMP °C"`, value `"%.0f°" % temp_c`, zones verde/ambra/rosso (`TEMP_WARN_C`, `TEMP_LETHAL_C`)
  - `wind`: label `"WIND m/s"`, value `"%.0f" % wind_speed_ms`, ratio `gauge_ratio(wind_speed_ms, 0.0, WIND_MAX_MS)`
  - `thrust`: label `"THRUST %"`, value `"%.0f%%" % (thrust * 100.0)`, ratio `clampf(thrust, 0.0, 1.0)`, color `AMBER`, zones `[[0.0, 0.7, AMBER.darkened(0.45)], [0.7, 1.0, AMBER]]`
  - `acid`: label `"ACID %"`, value `"%.0f%%" % (acid_intensity * 100.0)`, ratio `clampf(acid_intensity, 0.0, 1.0)`, color `ALERT_RED if acid_intensity > 0.7 else (ACID_YELLOW if acid_intensity > 0.25 else TEXT)`, zones `[[0.0, 0.25, OK_GREEN.darkened(0.45)], [0.25, 0.6, ACID_YELLOW], [0.6, 1.0, ALERT_RED]]`
- Regole di disegno unificate e senza sfondo nero:
  - In `_draw()`: `draw_rect(rect, PANEL_BG)` + bordo `BRASS` + due linee divisorie orizzontali `BRASS_DARK` a `y = 166.0` e `y = 302.0`.
  - In `_draw_gauges()`: iterare `flight_gauge_specs()` con il metodo di disegno quadrante compatto + scrivere `P %.2f bar` al centro di riga 2 (`x = 160`). Rimuovere completamente vecchie micro-barre/testi sparsi `THRUST %.0f%%` e `ACID %.0f%%`.
  - In `_draw_suit_gauges()`: **rimuovere** il rettangolo scuro `draw_rect(plate, Color(0.035, 0.022, 0.01, 0.9))` e i doppi riquadri chiusi attorno ai 4 quadranti (lasciare i 4 quadranti poggiati direttamente sul fondo unificato `PANEL_BG`, separati dalla sola linea `y = 302.0`); disegnare `BALLOON_PLAQUE_RECT` con sfondo discreto coerente (`Color(BRASS_DARK.r, BRASS_DARK.g, BRASS_DARK.b, 0.45)` + cornice sottile `BRASS`).
  - Nei quadranti (`_draw_arc_gauge` e `_draw_suit_dial`, o un helper condiviso): **non disegnare alcun disco nero opaco di riempimento** (`Color(0.05, 0.03, 0.01, ...)` eliminato); disegnare direttamente pista sottile, zone colorate, tacche, lancetta, perno, valore e etichetta dentro il solo anello circolare/lunetta d'ottone.
  - Verificare che il testo valore (`cy + 14..16`, font ~`13`) ed etichetta (`cy + 27`, font `8.5` o `9`) restino comodi dentro ciascun quadrante senza sovrapporsi tra righe adiacenti.

---

## Criteri di Accettazione

1. **Controlli thrust (`1..9, 0`, `\`, `Shift`):**
   - Unit test + scene test:
     - `1..9 -> 0.1..0.9`, `0 -> 1.0`, `\` (`KEY_BACKSLASH` e `unicode == 92`) `-> 0.0`.
     - Mantenendo `Shift` con preset `< 1.0` (es. `3`), `thrust_ratio == 1.0` se `suit.can_use_thrust()`, e al rilascio di `Shift` torna al preset (`0.3`).
     - A energia esaurita (`not suit.can_use_thrust()`), `thrust_ratio == 0.0` anche con preset > 0 o `Shift`.
     - `dock_at` / `launch` / `respawn` / `_die` azzerano `throttle_preset = 0.0`.
2. **Diametro doppio per `updraft` e `downdraft`:**
   - Tutte e 6 le celle `updraft`/`downdraft` in JSON e `WeatherSystem.DEFAULT_CELLS` hanno `radius_m` raddoppiato (`180, 160, 200, 220, 220, 220`); le 3 `storm_vortex` invariate (`150, 130, 160`).
   - Nessuna cella copre alcun pad degli habitat (`test_weather_cells_do_not_swallow_habitat_pads` verde).
   - Anelli in `AtmosphereVisuals` e raggi su `RadarMinimap` riflettono il raddoppio.
3. **Cruscotto senza sfondo nero + gauges `THRUST %` e `ACID %`:**
   - Tutti i 9 quadranti (`flight_gauge_specs()` = 5 + `suit_gauge_specs()` = 4) sono contenuti dentro `320x484`, nessuno si sovrappone ad altri ne' a `BALLOON_PLAQUE_RECT` ne' alle linee divisorie `y=166` / `y=302`, e rispettano le zone/soglie di colore.
   - Assenza verificata nei sorgenti di `_draw_suit_gauges`, `_draw_suit_dial`, `_draw_arc_gauge` dei vecchi sfondi neri (`Color(0.035, 0.022, 0.01`, `Color(0.05, 0.03, 0.01`, vecchio rettangolo scuro di sotto-plancia).
   - Layout HUD completo ancora non sovrapposto su `1280x720`, `1600x900`, `1920x1080`.
4. **Suite verdi al 100%:**
   - `godot --headless --path godot_project --script res://tests/test_runner.gd` -> zero fallimenti (con nuovi test per throttle `1-0/\`, correnti raddoppiate e 5+4 gauges integrati).
   - `pytest -v tests/python/test_godot_project.py` -> zero fallimenti.
