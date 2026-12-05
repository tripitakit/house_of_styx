APPROVED

## Riepilogo QA Indipendente
- `pytest -v tests/python/test_godot_project.py`: **348 passed** in 18.31s (0 failed, 0 skipped; include `test_godot_headless_runner` e `test_godot_main_scene_runs_without_errors`).
- `godot --headless --path godot_project --script res://tests/test_runner.gd`: **6039 passati, 0 falliti** (inclusi `wing_pitch_closure_curve`, `wing_segment_rotations`, `wing_no_vertical_spoilers`, `wing_3d_articulation_in_scene`, `wing_balloon_retract_in_scene` e tutta la suite precedente), senza errori di script o runtime.

## Verifica Conformità `.agent-sync/SPEC.md`
1. **Rimozione spoiler verticali:** in `godot_project/src/player_controller.gd` (`_build_wing()`), rimosso il box verticale in rame da `Primaries`; entrambi i nodi `WingLeft/Primaries` e `WingRight/Primaries` contengono solo `Feather_0..4` (`PrismMesh`) e `WingTipLeft`/`WingTipRight`.
2. **Ritrazione automatica con il pallone:** `_update_visuals()` e `_apply_pose()` ritraggono progressivamente le ali (`_balloon_retract` verso `1.0` a `BALLOON_WING_RETRACT_RATE = 2.2`) all'apertura del pallone e le riaprono automaticamente alla chiusura; `_sync_wing_collider()` disattiva `_wing_collider` quando `balloon_active` e' attivo (e lo riattiva alla chiusura in volo).
3. **Curva completa del beccheggio (`pitch_wing_closure`):** aperta a `0.0` in `[0°, +45°]`, chiusura graduale verso dietro sotto `0°` fino a `-75°..-90°` e oltre `+45°` avvicinandosi a `+85°..+90°`, con riapertura continua risalendo a `0°..+45°` o ridiscendendo sotto `+45°`; ingressi `NaN`/`INF` gestiti a `0.0`.
4. **Cinematica 3D naturale sulle 3 giunzioni:** `compute_wing_segment_rotations()` e `_apply_wing_pose()` concatenano i 3 segmenti `WingSegment_0..2` e `Primaries` via `pos += seg.basis * Vector3(side * float(spans[i]) * 0.95, 0.0, 0.0)` con arco da uccello aperto, onda elastica progressiva, chiusura a falco in picchiata/cabrata ripida, piega dorsale compatta per pallone/pad e simmetria perfetta sinistra/destra verificata in scena.
