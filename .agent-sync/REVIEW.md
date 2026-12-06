APPROVED

QA indipendente e profilazione post-ottimizzazione completate con esito positivo:
- `godot --headless --path godot_project --script res://tests/test_runner.gd`: `12374 passati, 0 falliti` (inclusi `scene_performance_budget`, `habitat_lod_physics_and_animation`, `organism_lod_physics_and_animation`, `shared_materials_lights_and_detail_fade`).
- `pytest -v tests/python/test_godot_project.py`: `482 passed in 46.75s` (inclusi tutti i nuovi test `test_perf_*`).
- Profilazione indipendente scena `Main` (pre -> post):
  - Nodi totali: `8848 -> 4806` (`-45.7%`).
  - `Habitats` `MeshInstance3D`: `2142 -> 292` (`-86.4%`, `<= 25` mesh per habitat incluso baking degli spinner `BakedSpin_*`).
  - `Ecosystem` `MeshInstance3D`: `4370 -> 2178` (`-50.2%` preservando tutti i nodi nominati + `VISIBILITY_RANGE_FADE_SELF` graduale a `1250..1500 m` su tentacoli/reti).
  - Materiali unici (`material_override`): `2901 -> 147` in tutta la scena (`<= 85` in `Habitats + Ecosystem`, `-95%`).
  - `OmniLight3D`: `distance_fade_enabled = true` su tutte le `71` luci di habitat e organismi.
  - Fisica & CPU LOD: `collision_layer = 0` e niente `force_update_transform()` oltre `280 m`; animazioni secondarie e `weather.sample_flow` scalati a `15 Hz` (`450..1100 m`) e sospesi oltre `1100 m` con deriva sempre fluida ad ogni frame.
  - Shader `venus_cloud_layer.gdshader`: early-out su `far_fade * close_fade <= 0.001` e `fbm_detail` normalizzato a 3 ottave.
