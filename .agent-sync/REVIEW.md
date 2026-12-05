APPROVED

## Riepilogo QA Indipendente
- `pytest -v tests/python/test_godot_project.py`: **377 passed** in 22.77s (0 failed, 0 skipped; include `test_godot_headless_runner` e `test_godot_main_scene_runs_without_errors`).
- `godot --headless --path godot_project --script res://tests/test_runner.gd`: **6374 passati, 0 falliti** (incluso `launch_outward_from_habitats_in_scene` su tutti i 10 habitat in modalita' `instant`, `landing` con prua entrante verso lo scafo e `respawn`, sia senza beccheggio sia in lieve picchiata `0.35`), senza errori di script o runtime.

## Verifica Conformità `.agent-sync/SPEC.md`
1. **Direzione esterna delle piattaforme (`HabitatStation`):** aggiunto `get_dock_forward() -> Vector3` in `godot_project/src/habitat_station.gd` lungo `+X` locale della piattaforma (opposto allo scafo `-X`).
2. **Corridoio di decollo `+X` e visuale camera sgombri:** blocco serbatoi (mesh + collider `HullBody`) spostato sul fianco `-Z` (`Vector3(0.0, 1.0, -(PAD_RADIUS + 2.2))`), e palo del faro spostato fuori dall'asse della `ChaseCamera` (`BEACON_MAST_XZ = Vector2(-6.4, 6.4)`), mantenendo `_pad_clearance_hits == 0`.
3. **Orientamento allo spawn, respawn e attracco (`PlayerController`):** `dock_at()` in `godot_project/src/player_controller.gd` orienta il pilota verso `station.call("get_dock_forward")` quando disponibile (lasciando invariata la rotta d'arrivo sugli organismi senza `get_dock_forward`). Verificati zero contatti per 120 tick di volo dopo `launch()` su tutti e 10 gli habitat.
