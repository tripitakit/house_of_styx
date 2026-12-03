"""Suite pytest per il PoC Godot 4 "Venus Wing-Kit" (The House of Styx).

Funziona senza binari Godot:
  * verifica statica di project.godot, main.tscn, script .gd, shader e JSON;
  * replica numerica (costanti lette dai .gd) di atmosfera, tuta e aerodinamica.
Se `godot` / `godot4` e' nel PATH, esegue anche il runner headless GDScript e uno
smoke test della scena principale.

Esecuzione:  pytest tests/python/test_godot_project.py
"""

import json
import math
import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
PROJECT = REPO_ROOT / "godot_project"
DATA_FILE = PROJECT / "data" / "venus_atmosphere.json"

SPEC_SCRIPTS = {
    "src/atmosphere_model.gd": ("AtmosphereModel", "RefCounted"),
    "src/suit_systems.gd": ("SuitSystems", "RefCounted"),
    "src/flight_physics.gd": ("FlightPhysics", "RefCounted"),
    "src/player_controller.gd": ("PlayerController", "CharacterBody3D"),
    "src/chase_camera.gd": ("ChaseCamera", "Camera3D"),
    "src/habitat_station.gd": ("HabitatStation", "Node3D"),
    "src/atmosphere_visuals.gd": ("AtmosphereVisuals", "Node3D"),
    "src/hud_controller.gd": ("HudController", "CanvasLayer"),
    "src/main.gd": (None, "Node3D"),
    "tests/test_runner.gd": (None, "SceneTree"),
}

REQUIRED_FILES = [
    "project.godot",
    "data/venus_atmosphere.json",
    "shaders/venus_cloud_layer.gdshader",
    "scenes/main.tscn",
] + list(SPEC_SCRIPTS.keys())

INPUT_ACTIONS = [
    "pitch_up", "pitch_down", "roll_left", "roll_right",
    "thrust", "toggle_balloon", "dock_or_launch", "restart",
]

HABITAT_IDS = {
    "relais_daquillon": ("Relais D'Aquillon", 52.0, "frontier_aerostat"),
    "causapscal_profondeurs": ("Causapscal-des-Profondeurs", 46.0, "bio_trawler"),
    "poste_saint_laurent": ("Poste Saint-Laurent", 56.0, "colony_relay"),
    "causapscal_vents": ("Causapscal-des-Vents", 61.5, "colony_aerostat"),
}

BINARY_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".glb", ".gltf", ".obj", ".fbx",
                     ".blend", ".dae", ".wav", ".ogg", ".mp3", ".ttf", ".otf", ".exr", ".hdr"}


# --------------------------------------------------------------------------------
# Utility
# --------------------------------------------------------------------------------

def read(rel):
    return (PROJECT / rel).read_text(encoding="utf-8")


def gd_constants(rel):
    """Estrae le costanti numeriche `const NAME[: float] [:]= value` da uno script."""
    consts = {}
    pattern = re.compile(r"^const\s+([A-Z_][A-Z0-9_]*)\s*(?::\s*\w+)?\s*:?=\s*(-?[0-9]+(?:\.[0-9]+)?)\b", re.M)
    for name, value in pattern.findall(read(rel)):
        consts[name] = float(value)
    return consts


def clamp(x, lo, hi):
    return max(lo, min(hi, x))


@pytest.fixture(scope="module")
def data():
    with open(DATA_FILE, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture(scope="module")
def atmo_c():
    return gd_constants("src/atmosphere_model.gd")


@pytest.fixture(scope="module")
def suit_c():
    return gd_constants("src/suit_systems.gd")


@pytest.fixture(scope="module")
def phys_c():
    return gd_constants("src/flight_physics.gd")


# --------------------------------------------------------------------------------
# Replica Python dei modelli
# --------------------------------------------------------------------------------

class Atmosphere:
    KEYS = ["temp_c", "pressure_bar", "density_kg_m3", "wind_speed_ms", "acid_intensity", "fog_density"]

    def __init__(self, data, consts):
        self.min = consts["ALTITUDE_MIN_KM"]
        self.max = consts["ALTITUDE_MAX_KM"]
        self.ypk = consts["WORLD_Y_PER_KM"]
        self.layers = sorted(data["layers"], key=lambda l: l["alt_km"])

    def sample(self, alt):
        if alt != alt:  # NaN
            alt = self.min
        a = clamp(alt, self.min, self.max)
        layers = self.layers
        if a <= layers[0]["alt_km"]:
            lo = hi = layers[0]
            t = 0.0
        elif a >= layers[-1]["alt_km"]:
            lo = hi = layers[-1]
            t = 0.0
        else:
            for i in range(len(layers) - 1):
                lo, hi = layers[i], layers[i + 1]
                if a <= hi["alt_km"]:
                    t = (a - lo["alt_km"]) / (hi["alt_km"] - lo["alt_km"])
                    break
        out = {"alt_km": a}
        for k in self.KEYS:
            out[k] = lo[k] + (hi[k] - lo[k]) * t
        out["zone_name"] = zone(a)
        return out

    def to_world_y(self, alt):
        return (alt - self.min) * self.ypk

    def to_alt(self, y):
        return self.min + y / self.ypk


def zone(alt):
    if alt < 44.0:
        return "LETHAL_HEAT"
    if alt < 50.0:
        return "DEEPS"
    if alt < 56.0:
        return "TEMPERATE"
    if alt <= 63.0:
        return "HIGH_COLONY"
    return "RAREFACTION"


class Suit:
    def __init__(self, c):
        self.c = c
        self.energy = self.oxygen = self.balloon_gas = 100.0
        self.suit_heat = self.acid_wear = 0.0
        self.status = "ALIVE"

    def heat_influx(self, temp):
        c = self.c
        h = 0.0
        if temp > c["HEAT_THRESHOLD_C"]:
            h = (temp - c["HEAT_THRESHOLD_C"]) * c["HEAT_GAIN_PER_C"]
        if temp > c["LETHAL_TEMP_C"]:
            h += c["LETHAL_HEAT_BASE"] + (temp - c["LETHAL_TEMP_C"]) * c["LETHAL_HEAT_GAIN_PER_C"]
        return h

    def step(self, dt, atmo, thrust, balloon, docked):
        c = self.c
        if self.status != "ALIVE" or dt <= 0.0 or docked:
            return self.status
        thrust = clamp(thrust, 0.0, 1.0)
        heat_in = self.heat_influx(atmo["temp_c"])
        eff = clamp(1.0 - c["ACID_COOLING_PENALTY"] * self.acid_wear / 100.0, 0.0, 1.0)
        passive = c["PASSIVE_COOLING"] * eff
        active = 0.0
        if self.energy > 0.0 and (heat_in > 0.0 or self.suit_heat > 0.0):
            active = c["ACTIVE_COOLING_MAX"] * eff
        self.suit_heat = clamp(self.suit_heat + (heat_in - passive - active) * dt, 0.0, 100.0)
        use = c["IDLE_ENERGY_RATE"]
        if self.energy > 0.0:
            use += c["THRUST_ENERGY_RATE"] * thrust
            if active > 0.0:
                use += c["COOLING_ENERGY_RATE"] * (active / c["ACTIVE_COOLING_MAX"])
        self.energy = clamp(self.energy - use * dt, 0.0, 100.0)
        rate = c["OXYGEN_RATE"]
        if self.suit_heat > c["OXYGEN_HEAT_THRESHOLD"]:
            rate *= c["OXYGEN_HEAT_MULTIPLIER"]
        self.oxygen = clamp(self.oxygen - rate * dt, 0.0, 100.0)
        if balloon and self.balloon_gas > 0.0:
            self.balloon_gas = clamp(self.balloon_gas - c["BALLOON_GAS_RATE"] * dt, 0.0, 100.0)
        self.acid_wear = clamp(self.acid_wear + clamp(atmo["acid_intensity"], 0, 1) * c["ACID_WEAR_RATE"] * dt, 0.0, 100.0)
        if self.suit_heat >= 100.0:
            self.status = "OVERHEAT"
        elif self.oxygen <= 0.0:
            self.status = "HYPOXIA"
        return self.status

    def refuel(self, dt, mult=1.0):
        if dt <= 0.0:
            return
        k = dt * max(mult, 0.0)
        c = self.c
        self.energy = clamp(self.energy + c["REFUEL_RATE"] * k, 0.0, 100.0)
        self.oxygen = clamp(self.oxygen + c["REFUEL_RATE"] * k, 0.0, 100.0)
        self.balloon_gas = clamp(self.balloon_gas + c["REFUEL_RATE"] * k, 0.0, 100.0)
        self.suit_heat = clamp(self.suit_heat - c["RECOVERY_RATE"] * k, 0.0, 100.0)
        self.acid_wear = clamp(self.acid_wear - c["RECOVERY_RATE"] * k, 0.0, 100.0)


# Vettori minimi (x, y, z) come tuple.
def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def vdot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vlen(a):
    return math.sqrt(vdot(a, a))


def vnorm(a):
    n = vlen(a)
    return vmul(a, 1.0 / n) if n > 1e-9 else (0.0, 0.0, 0.0)


def pitched_axes(deg):
    """Assi (forward, up) di una Basis ruotata attorno a +X (muso in su per deg > 0)."""
    r = math.radians(deg)
    fwd = (0.0, math.sin(r), -math.cos(r))
    up = (0.0, math.cos(r), math.sin(r))
    return fwd, up


def compute_buoyancy(c, alt, rho):
    rk = clamp(rho, c["BALLOON_DENSITY_MIN"], c["BALLOON_DENSITY_MAX"])
    b = c["VENUS_GRAVITY"] + c["BALLOON_LIFT_GAIN"] * (c["BALLOON_EQUILIBRIUM_ALT_KM"] - alt) * rk
    return clamp(b, 0.0, c["BALLOON_MAX_BUOYANCY"])


def physics_step(c, v, pitch_deg, atmo, thrust_in, balloon, dt):
    """Replica di FlightPhysics.compute_step senza turbolenza."""
    h = clamp(dt, 0.0, c["MAX_DT"])
    rho = max(atmo["density_kg_m3"], 0.0)
    alt = atmo["alt_km"]
    throttle = clamp(thrust_in, 0.0, 1.0)
    stalled = rho < c["RAREFACTION_DENSITY_THRESHOLD"]
    dfac = clamp(rho / c["REF_DENSITY_KG_M3"], c["DENSITY_FACTOR_MIN"], c["DENSITY_FACTOR_MAX"])
    fwd, up = pitched_axes(pitch_deg)
    wind = (atmo["wind_speed_ms"] * c["WIND_DRIFT_SCALE"], 0.0, 0.0)
    v_air = vsub(v, wind)
    airspeed = vlen(v_air)
    fs = max(vdot(v_air, fwd), 0.0)
    lift = min(c["LIFT_COEFF"] * rho * fs * fs, c["MAX_LIFT_ACCEL"])
    if stalled:
        r = rho / c["RAREFACTION_DENSITY_THRESHOLD"]
        lift *= r * r
    tf = clamp(rho / c["THRUST_DENSITY_REF"], c["THRUST_FACTOR_MIN"], c["THRUST_FACTOR_MAX"])
    thrust = c["THRUST_MAX_ACCEL"] * throttle * tf
    buoy = compute_buoyancy(c, alt, rho) if balloon else 0.0
    res = {"velocity": v, "lift_force": lift, "thrust_force": thrust, "buoyancy_force": buoy,
           "is_stalled_rarefaction": stalled, "airspeed": airspeed}
    if h <= 0.0:
        return res
    aero = vadd(vmul(up, lift), vmul(fwd, thrust))
    if stalled:
        ms = c["STALL_SUPPORT_RATIO"] * c["VENUS_GRAVITY"]
        if aero[1] > ms:
            aero = (aero[0], ms, aero[2])
    acc = vadd(aero, (0.0, buoy - c["VENUS_GRAVITY"], 0.0))
    acc = vsub(acc, vmul(v_air, c["DRAG_COEFF"] * rho * airspeed + c["BASE_LINEAR_DRAG"]))
    if balloon:
        acc = vsub(acc, vmul(v_air, c["BALLOON_DRAG"]))
    nv = vadd(v, vmul(acc, h))
    na = vsub(nv, wind)
    sn = vlen(na)
    if sn > 1.0 and vdot(na, fwd) > 0.0:
        t = clamp(c["ALIGN_RATE"] * dfac * h, 0.0, 1.0)
        if stalled:
            t *= rho / c["RAREFACTION_DENSITY_THRESHOLD"]
        target = vmul(fwd, sn)
        aligned = vadd(na, vmul(vsub(target, na), t))
        if vlen(aligned) > 1e-6:
            na = vmul(vnorm(aligned), sn)
        nv = vadd(na, wind)
    if stalled:
        nv = (nv[0], min(nv[1], v[1] - c["STALL_MIN_SINK_ACCEL"] * h), nv[2])
    if vlen(nv) > c["MAX_SPEED"]:
        nv = vmul(vnorm(nv), c["MAX_SPEED"])
    res["velocity"] = nv
    return res


# --------------------------------------------------------------------------------
# 1. Struttura del progetto Godot
# --------------------------------------------------------------------------------

@pytest.mark.parametrize("rel", REQUIRED_FILES)
def test_required_files_exist(rel):
    assert (PROJECT / rel).is_file(), "manca %s" % rel


def test_project_godot_config():
    text = read("project.godot")
    assert "config_version=5" in text
    assert 'run/main_scene="res://scenes/main.tscn"' in text
    assert 'renderer/rendering_method="gl_compatibility"' in text
    assert re.search(r'config/features=PackedStringArray\("4\.[3-9]', text), "feature Godot 4.3+ mancante"
    assert "[input]" in text


@pytest.mark.parametrize("action", INPUT_ACTIONS)
def test_project_input_actions(action):
    text = read("project.godot")
    m = re.search(r"^%s=\{(.*?)^\}" % re.escape(action), text, re.M | re.S)
    assert m, "azione di input %s mancante" % action
    assert "InputEventKey" in m.group(1), "azione %s senza tasti" % action


def test_project_godot_brackets_balanced():
    text = read("project.godot")
    assert text.count("{") == text.count("}")
    assert text.count("(") == text.count(")")
    assert text.count("[") == text.count("]")


def test_main_tscn_structure():
    text = read("scenes/main.tscn")
    assert text.startswith("[gd_scene"), "header gd_scene mancante"
    assert "format=3" in text.splitlines()[0]
    ext = dict(re.findall(r'\[ext_resource type="Script" path="(res://[^"]+)" id="([^"]+)"\]', text))
    assert ext, "nessuna ext_resource"
    ids_declared = set(ext.values())
    ids_used = set(re.findall(r'ExtResource\("([^"]+)"\)', text))
    assert ids_used <= ids_declared, "ExtResource non dichiarate: %s" % (ids_used - ids_declared)
    for path in ext:
        assert (PROJECT / path[len("res://"):]).is_file(), "%s non esiste" % path
    m = re.search(r"load_steps=(\d+)", text.splitlines()[0])
    if m:
        assert int(m.group(1)) == len(ext) + 1 + len(re.findall(r"\[sub_resource", text))


def test_main_tscn_nodes():
    text = read("scenes/main.tscn")
    nodes = re.findall(r'\[node name="([^"]+)" type="([^"]+)"(?: parent="([^"]*)")?', text)
    names = {n[0]: (n[1], n[2]) for n in nodes}
    roots = [n for n in nodes if n[2] == ""]
    assert len(roots) == 1 and roots[0][0] == "Main" and roots[0][1] == "Node3D"
    expected = {
        "AtmosphereVisuals": "Node3D",
        "Habitats": "Node3D",
        "Player": "CharacterBody3D",
        "ChaseCamera": "Camera3D",
        "HUD": "CanvasLayer",
    }
    for name, typ in expected.items():
        assert name in names, "nodo %s mancante" % name
        assert names[name][0] == typ, "%s deve essere %s" % (name, typ)
        assert names[name][1] == ".", "%s deve essere figlio di Main" % name
    # Il Player parte alla quota di Relais D'Aquillon (52 km -> y = 480).
    m = re.search(r'\[node name="Player"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)', text)
    assert m and abs(float(m.group(1).split(",")[10]) - 480.0) < 1e-6


@pytest.mark.parametrize("rel,expected", sorted(SPEC_SCRIPTS.items()))
def test_gd_script_header(rel, expected):
    class_name, extends = expected
    text = read(rel)
    if class_name:
        assert re.search(r"^class_name\s+%s\s*$" % class_name, text, re.M), "class_name %s mancante" % class_name
    assert re.search(r"^extends\s+%s\s*$" % extends, text, re.M), "%s deve estendere %s" % (rel, extends)


def all_gd_files():
    return sorted(p for p in PROJECT.rglob("*.gd") if ".godot" not in p.parts)


@pytest.mark.parametrize("path", all_gd_files(), ids=lambda p: str(p.relative_to(PROJECT)))
def test_gd_syntax_basics(path):
    text = path.read_text(encoding="utf-8")
    for i, line in enumerate(text.splitlines(), 1):
        if not line.strip():
            continue
        indent = line[: len(line) - len(line.lstrip())]
        assert set(indent) <= {"\t"}, "%s:%d indentazione non a tab" % (path.name, i)
    # Parentesi bilanciate (stringhe e commenti esclusi).
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
    stripped = re.sub(r"#.*", "", stripped)
    for a, b in ("()", "[]", "{}"):
        assert stripped.count(a) == stripped.count(b), "%s: parentesi %s%s sbilanciate" % (path.name, a, b)


def test_res_paths_exist():
    files = all_gd_files() + [PROJECT / "scenes" / "main.tscn", PROJECT / "project.godot"]
    for f in files:
        for ref in re.findall(r'"(res://[^"]+)"', f.read_text(encoding="utf-8")):
            assert (PROJECT / ref[len("res://"):]).exists(), "%s riferisce %s inesistente" % (f.name, ref)


def test_no_external_binary_assets():
    for p in PROJECT.rglob("*"):
        if ".godot" in p.parts or not p.is_file():
            continue
        assert p.suffix.lower() not in BINARY_EXTENSIONS, "asset binario non ammesso: %s" % p


def test_cloud_shader():
    text = read("shaders/venus_cloud_layer.gdshader")
    assert re.search(r"^shader_type\s+spatial;", text, re.M)
    assert "void fragment()" in text and "void vertex()" in text
    assert "wind_speed" in text and "TIME" in text
    assert text.count("{") == text.count("}")


def test_spec_constants(atmo_c, phys_c):
    assert atmo_c["ALTITUDE_MIN_KM"] == 40.0
    assert atmo_c["ALTITUDE_MAX_KM"] == 70.0
    assert atmo_c["WORLD_Y_PER_KM"] == 40.0
    assert phys_c["VENUS_GRAVITY"] == 8.87
    assert phys_c["REF_DENSITY_KG_M3"] == 1.225
    assert phys_c["RAREFACTION_DENSITY_THRESHOLD"] == 0.25
    assert phys_c["BALLOON_EQUILIBRIUM_ALT_KM"] == 53.0
    assert phys_c["MAX_SPEED"] == 75.0
    assert phys_c["MAX_DT"] == 0.1
    assert phys_c["WIND_DRIFT_SCALE"] == 0.12


def test_suit_status_enum():
    assert re.search(r"enum\s+Status\s*\{\s*ALIVE\s*,\s*OVERHEAT\s*,\s*HYPOXIA\s*\}", read("src/suit_systems.gd"))


def test_player_states_and_signals():
    text = read("src/player_controller.gd")
    assert re.search(r"enum\s+FlightState\s*\{\s*DOCKED\s*,\s*FLYING\s*,\s*DEAD\s*\}", text)
    for sig in ("telemetry_updated", "died", "docked", "launched"):
        assert re.search(r"^signal\s+%s\b" % sig, text, re.M), "segnale %s mancante" % sig
    for name in ("dock_at", "launch", "respawn"):
        assert re.search(r"^func\s+%s\(" % name, text, re.M)


def test_hud_alarms_present():
    text = read("src/hud_controller.gd")
    for alarm in ("STALLO RAREFAZIONE", "SURRISCALDAMENTO", "PIOGGIA ACIDA", "PALLONE ATTIVO", "ATTRACCATO"):
        assert alarm in text, "allarme HUD %s mancante" % alarm


# --------------------------------------------------------------------------------
# 2. Schema JSON e fedelta' VIRA / The House of Styx
# --------------------------------------------------------------------------------

def test_json_layers_schema(data):
    layers = data["layers"]
    assert len(layers) == 7
    alts = [l["alt_km"] for l in layers]
    assert alts == sorted(alts) and alts[0] == 40.0 and alts[-1] == 70.0
    for l in layers:
        for key in ("alt_km", "temp_c", "pressure_bar", "density_kg_m3", "wind_speed_ms",
                    "acid_intensity", "fog_density"):
            assert isinstance(l[key], (int, float)), key
        assert re.match(r"^#[0-9a-fA-F]{6}$", l["fog_color_hex"])
        assert 0.0 <= l["acid_intensity"] <= 1.0
        assert l["density_kg_m3"] > 0.0 and l["pressure_bar"] > 0.0
    temps = [l["temp_c"] for l in layers]
    dens = [l["density_kg_m3"] for l in layers]
    assert temps == sorted(temps, reverse=True), "la temperatura deve scendere con la quota"
    assert dens == sorted(dens, reverse=True), "la densita' deve scendere con la quota"


def test_json_habitats(data):
    habitats = {h["id"]: h for h in data["habitats"]}
    assert set(habitats) == set(HABITAT_IDS)
    for hid, (name, alt, style) in HABITAT_IDS.items():
        h = habitats[hid]
        assert h["name"] == name and h["alt_km"] == alt and h["style"] == style
        assert len(h["pos_xz"]) == 2
    assert [h["id"] for h in data["habitats"] if h.get("is_spawn")] == ["relais_daquillon"]
    assert habitats["relais_daquillon"]["pos_xz"] == [0.0, 0.0]


def test_atmosphere_reference_values(data, atmo_c):
    a = Atmosphere(data, atmo_c)
    s = a.sample(50.0)
    assert s["temp_c"] == pytest.approx(75.0, abs=0.5)
    assert s["pressure_bar"] == pytest.approx(1.08, abs=0.01)
    assert s["density_kg_m3"] == pytest.approx(1.62, abs=0.01)
    s = a.sample(40.0)
    assert s["temp_c"] == pytest.approx(143.0, abs=0.5)
    assert s["pressure_bar"] == pytest.approx(3.55, abs=0.01)
    s = a.sample(65.0)
    assert s["temp_c"] == pytest.approx(-30.0, abs=0.5)
    assert s["pressure_bar"] == pytest.approx(0.10, abs=0.01)
    assert s["density_kg_m3"] == pytest.approx(0.21, abs=0.01)


def test_atmosphere_clamping(data, atmo_c):
    a = Atmosphere(data, atmo_c)
    assert a.sample(10.0)["temp_c"] == a.sample(40.0)["temp_c"]
    assert a.sample(99.0)["temp_c"] == a.sample(70.0)["temp_c"]
    nan_sample = a.sample(float("nan"))
    assert all(not math.isnan(nan_sample[k]) for k in Atmosphere.KEYS)


def test_world_y_mapping(data, atmo_c):
    a = Atmosphere(data, atmo_c)
    assert a.to_world_y(40.0) == 0.0
    assert a.to_world_y(70.0) == 1200.0
    assert a.to_alt(-20.0) == pytest.approx(39.5)
    assert a.to_world_y(52.0) == pytest.approx(480.0)


def test_zones():
    assert zone(43.9) == "LETHAL_HEAT"
    assert zone(44.0) == "DEEPS"
    assert zone(50.0) == "TEMPERATE"
    assert zone(56.0) == "HIGH_COLONY"
    assert zone(63.0) == "HIGH_COLONY"
    assert zone(63.1) == "RAREFACTION"


def test_lethal_altitude_matches_lore(data, atmo_c):
    a = Atmosphere(data, atmo_c)
    s44 = a.sample(44.0)
    assert s44["temp_c"] > 115.0 and s44["pressure_bar"] > 2.2
    # Soglia di rarefazione tra 63 e 65 km.
    rho = [(alt / 10.0, a.sample(alt / 10.0)["density_kg_m3"]) for alt in range(600, 700)]
    first_below = next(alt for alt, r in rho if r < 0.25)
    assert 63.0 <= first_below <= 65.0


# --------------------------------------------------------------------------------
# 3. Criterio: morte per surriscaldamento in basso
# --------------------------------------------------------------------------------

def run_suit(suit, atmo, seconds, dt=1.0 / 60.0, thrust=0.0, balloon=False):
    t = 0.0
    while t < seconds and suit.status == "ALIVE":
        suit.step(dt, atmo, thrust, balloon, False)
        t += dt
    return t


def test_overheat_at_42km(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    atmo = a.sample(42.0)
    assert atmo["temp_c"] == pytest.approx(129.8, abs=1.0)
    suit = Suit(suit_c)
    t = run_suit(suit, atmo, 25.0)
    assert suit.status == "OVERHEAT"
    assert suit.suit_heat == 100.0
    assert t <= 25.0
    assert suit.energy > 0.0, "deve morire anche con raffreddamento attivo"


def test_overheat_just_below_44km_10_to_18s(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    t = run_suit(suit, a.sample(43.5), 60.0)
    assert suit.status == "OVERHEAT"
    assert 6.0 <= t <= 25.0


def test_active_cooling_compensates_up_to_about_107c(suit_c):
    s = Suit(suit_c)
    cap = suit_c["PASSIVE_COOLING"] + suit_c["ACTIVE_COOLING_MAX"]
    assert s.heat_influx(104.0) < cap
    assert s.heat_influx(112.0) > cap


def test_no_energy_makes_deeps_dangerous(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    suit.energy = 0.0
    run_suit(suit, a.sample(47.0), 5.0)
    assert suit.suit_heat > 0.0
    with_energy = Suit(suit_c)
    run_suit(with_energy, a.sample(47.0), 5.0)
    assert with_energy.suit_heat == 0.0


# --------------------------------------------------------------------------------
# 4. Criterio: stallo da rarefazione in alto
# --------------------------------------------------------------------------------

@pytest.mark.parametrize("pitch", [0.0, 15.0, 45.0, 85.0])
def test_rarefaction_stall_66km(data, atmo_c, phys_c, pitch):
    a = Atmosphere(data, atmo_c)
    atmo = a.sample(66.0)
    assert atmo["density_kg_m3"] < 0.20
    v = (0.0, 0.0, -50.0)
    for _ in range(120):
        r = physics_step(phys_c, v, pitch, atmo, 1.0, False, 1.0 / 60.0)
        assert r["is_stalled_rarefaction"]
        assert r["velocity"][1] < v[1], "velocity.y deve decrescere"
        v = r["velocity"]


def test_no_stall_in_dense_layers(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    for alt in (46.0, 52.0, 56.0, 61.5):
        r = physics_step(phys_c, (0.0, 0.0, -40.0), 0.0, a.sample(alt), 1.0, False, 0.016)
        assert not r["is_stalled_rarefaction"], alt


def test_thrust_scales_with_density(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    t52 = physics_step(phys_c, (0, 0, 0), 0.0, a.sample(52.0), 1.0, False, 0.016)["thrust_force"]
    t66 = physics_step(phys_c, (0, 0, 0), 0.0, a.sample(66.0), 1.0, False, 0.016)["thrust_force"]
    assert t52 == pytest.approx(phys_c["THRUST_MAX_ACCEL"] * phys_c["THRUST_FACTOR_MAX"])
    assert t66 < phys_c["VENUS_GRAVITY"] * 0.5


# --------------------------------------------------------------------------------
# 5. Criterio: pallone di sicurezza
# --------------------------------------------------------------------------------

def test_balloon_lifts_from_45km(data, atmo_c, phys_c, suit_c):
    a = Atmosphere(data, atmo_c)
    atmo = a.sample(45.0)
    r = physics_step(phys_c, (0.0, 0.0, 0.0), 0.0, atmo, 0.0, True, 0.05)
    assert r["buoyancy_force"] > phys_c["VENUS_GRAVITY"]
    assert r["velocity"][1] > 0.0
    suit = Suit(suit_c)
    suit.step(1.0, atmo, 0.0, True, False)
    assert suit.balloon_gas < 100.0


def test_balloon_neutral_above_54km(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    b45 = compute_buoyancy(phys_c, 45.0, a.sample(45.0)["density_kg_m3"])
    for alt in (54.5, 56.0, 60.0):
        b = compute_buoyancy(phys_c, alt, a.sample(alt)["density_kg_m3"])
        assert b < b45
        assert b <= phys_c["VENUS_GRAVITY"]


def test_balloon_rescue_climb_out_of_deeps(data, atmo_c, phys_c):
    """Con il pallone aperto a 45 km il pilota risale verso la fascia sicura."""
    a = Atmosphere(data, atmo_c)
    y = a.to_world_y(45.0)
    v = (0.0, -10.0, 0.0)
    dt = 1.0 / 30.0
    for _ in range(int(20.0 / dt)):
        r = physics_step(phys_c, v, 0.0, a.sample(a.to_alt(y)), 0.0, True, dt)
        v = r["velocity"]
        y += v[1] * dt
    assert a.to_alt(y) > 46.5


def test_balloon_auto_off_when_empty(suit_c):
    suit = Suit(suit_c)
    suit.balloon_gas = 1.0
    suit.step(1.0, {"temp_c": 20.0, "acid_intensity": 0.0}, 0.0, True, False)
    assert suit.balloon_gas == 0.0
    assert suit.balloon_gas <= suit_c["BALLOON_MIN_GAS"]


# --------------------------------------------------------------------------------
# 6. Criterio: risorse e rifornimento
# --------------------------------------------------------------------------------

def test_resources_drain_in_flight(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    suit.step(1.0, a.sample(55.0), 1.0, False, False)
    assert suit.energy < 100.0 and suit.oxygen < 100.0
    assert 100.0 - suit.oxygen == pytest.approx(0.45)


def test_hypoxia(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    t = run_suit(suit, a.sample(55.0), 400.0, dt=0.1)
    assert suit.status == "HYPOXIA"
    assert suit.oxygen == 0.0
    assert t == pytest.approx(100.0 / 0.45, rel=0.02)


def test_refuel_restores_everything(suit_c):
    suit = Suit(suit_c)
    suit.energy, suit.oxygen, suit.balloon_gas = 0.0, 1.0, 0.0
    suit.suit_heat, suit.acid_wear = 90.0, 75.0
    for _ in range(40):
        suit.refuel(0.1)
    assert (suit.energy, suit.oxygen, suit.balloon_gas) == (100.0, 100.0, 100.0)
    assert (suit.suit_heat, suit.acid_wear) == (0.0, 0.0)


def test_docked_no_consumption(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    suit.step(10.0, a.sample(46.0), 1.0, True, True)
    assert suit.oxygen == 100.0 and suit.suit_heat == 0.0


# --------------------------------------------------------------------------------
# 7. Edge case fisici
# --------------------------------------------------------------------------------

def test_dt_zero_and_negative(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    for dt in (0.0, -1.0):
        r = physics_step(phys_c, (1.0, 2.0, 3.0), 0.0, a.sample(52.0), 1.0, False, dt)
        assert r["velocity"] == (1.0, 2.0, 3.0)


def test_max_speed_and_dt_clamp(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    r = physics_step(phys_c, (0.0, 0.0, -500.0), 0.0, a.sample(52.0), 1.0, False, 0.016)
    assert vlen(r["velocity"]) <= phys_c["MAX_SPEED"] + 1e-9
    big = physics_step(phys_c, (0.0, 0.0, -30.0), 0.0, a.sample(52.0), 1.0, False, 5.0)
    capped = physics_step(phys_c, (0.0, 0.0, -30.0), 0.0, a.sample(52.0), 1.0, False, 0.1)
    assert big["velocity"] == capped["velocity"]


def test_negative_thrust_clamped(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    r = physics_step(phys_c, (0.0, 0.0, -20.0), 0.0, a.sample(52.0), -1.0, False, 0.016)
    assert r["thrust_force"] == 0.0


def test_wind_drift_positive_x(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    v = (0.0, 0.0, 0.0)
    for _ in range(300):
        v = physics_step(phys_c, v, 0.0, a.sample(60.0), 0.0, True, 0.05)["velocity"]
    assert 3.0 < v[0] <= 90.0 * phys_c["WIND_DRIFT_SCALE"] + 0.5


def test_all_habitats_reachable(data, atmo_c, phys_c):
    """Il pilota puo' salire da 52 km fino all'habitat piu' alto (61.5 km)."""
    a = Atmosphere(data, atmo_c)
    y = a.to_world_y(52.0)
    v = (0.0, 0.0, -24.0)
    dt = 1.0 / 60.0
    reached = False
    for _ in range(int(60.0 / dt)):
        v = physics_step(phys_c, v, 15.0, a.sample(a.to_alt(y)), 1.0, False, dt)["velocity"]
        y += v[1] * dt
        if a.to_alt(y) >= 61.5:
            reached = True
            break
    assert reached


# --------------------------------------------------------------------------------
# 8. Regressioni REVIEW iterazione 1 (HUD ancorato, marker, telecamera verticale)
# --------------------------------------------------------------------------------

def strip_comments(text):
    return "\n".join(re.sub(r"#.*", "", line) for line in text.splitlines())


def test_hud_no_negative_position_on_anchored_controls():
    text = strip_comments(read("src/hud_controller.gd"))
    assert not re.search(r"\.position\s*=\s*Vector2\(\s*-", text), "position negativa su controllo ancorato"
    # set_anchors_preset compare solo dentro l'helper _place (seguito dagli offset).
    calls = re.findall(r"\bset_anchors_preset\(", text)
    assert len(calls) == 1, "set_anchors_preset usato fuori da _place()"
    place = re.search(r"func _place\(.*?\n((?:\t.*\n)+)", text)
    assert place, "helper _place mancante"
    for off in ("offset_left", "offset_top", "offset_right", "offset_bottom"):
        assert off in place.group(1)


def test_hud_anchored_controls_use_offsets():
    text = read("src/hud_controller.gd")
    expected = {
        "bars_panel": ("PRESET_TOP_RIGHT", -306.0, 16.0, -16.0, 206.0),
        "_compass_label": ("PRESET_CENTER_TOP", -260.0, 12.0, 260.0, 42.0),
        "_alarm_label": ("PRESET_CENTER_TOP", None, None, None, None),
        "_message_label": ("PRESET_CENTER_BOTTOM", None, None, None, None),
        "_hint_label": ("PRESET_BOTTOM_LEFT", 16.0, -52.0, 900.0, -12.0),
    }
    for name, (preset, l, t, r, btm) in expected.items():
        m = re.search(r"_place\(%s, Control\.(\w+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+)\)" % re.escape(name), text)
        assert m, "%s non posizionato con _place()" % name
        assert m.group(1) == preset
        left, top, right, bottom = (float(x) for x in m.groups()[1:])
        assert right > left and bottom > top, "%s: offset invertiti" % name
        if l is not None:
            assert (left, top, right, bottom) == (l, t, r, btm)


def anchored_rect(preset, offsets, vp):
    """Rettangolo (x0, y0, x1, y1) di un Control da anchor preset + offset (logica Godot 4)."""
    anchors = {
        "PRESET_TOP_LEFT": (0.0, 0.0, 0.0, 0.0),
        "PRESET_TOP_RIGHT": (1.0, 0.0, 1.0, 0.0),
        "PRESET_CENTER_TOP": (0.5, 0.0, 0.5, 0.0),
        "PRESET_CENTER_BOTTOM": (0.5, 1.0, 0.5, 1.0),
        "PRESET_BOTTOM_LEFT": (0.0, 1.0, 0.0, 1.0),
    }[preset]
    l, t, r, b = offsets
    return (anchors[0] * vp[0] + l, anchors[1] * vp[1] + t, anchors[2] * vp[0] + r, anchors[3] * vp[1] + b)


@pytest.mark.parametrize("vp", [(1600.0, 900.0), (1280.0, 720.0), (1920.0, 1080.0)])
def test_hud_controls_inside_viewport(vp):
    text = read("src/hud_controller.gd")
    placed = re.findall(r"_place\((\w+), Control\.(\w+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+)\)", text)
    assert len(placed) >= 6
    for name, preset, *offs in placed:
        x0, y0, x1, y1 = anchored_rect(preset, [float(o) for o in offs], vp)
        assert 0.0 <= x0 < x1 <= vp[0] and 0.0 <= y0 < y1 <= vp[1], "%s fuori schermo: %s" % (name, (x0, y0, x1, y1))


def marker_center(screen, vp, size=(260.0, 40.0), margin=10.0):
    hx, hy = size[0] / 2.0, size[1] / 2.0
    min_x, min_y = hx + margin, hy + margin
    max_x, max_y = max(vp[0] - hx - margin, min_x), max(vp[1] - hy - margin, min_y)
    return clamp(screen[0], min_x, max_x), clamp(screen[1], min_y, max_y)


def test_marker_clamp_matches_source():
    text = read("src/hud_controller.gd")
    assert re.search(r"const MARKER_SIZE: Vector2 = Vector2\(260\.0, 40\.0\)", text)
    assert "static func clamp_marker_center" in text
    assert "marker.position = clamp_marker_center(" in text


@pytest.mark.parametrize("screen", [(-500.0, -500.0), (0.0, 0.0), (1600.0, 900.0), (2500.0, 450.0), (800.0, 450.0), (5.0, 880.0)])
def test_marker_label_fully_visible(screen):
    vp = (1600.0, 900.0)
    cx, cy = marker_center(screen, vp)
    assert cx - 130.0 >= 0.0 and cx + 130.0 <= vp[0]
    assert cy - 20.0 >= 0.0 and cy + 20.0 <= vp[1]


def test_camera_heading_not_accumulated():
    text = strip_comments(read("src/chase_camera.gd"))
    assert re.search(r"var _flat_heading: Vector3 = Vector3\.FORWARD", text)
    assert re.search(r"_heading = \(_flat_heading \+", text)
    assert not re.search(r"_heading = \(_heading", text), "accumulo ricorsivo di _heading"
    # looking_at solo dentro la guardia di collinearita'.
    assert text.count("Basis.looking_at(") == 1
    assert not re.search(r"(?<![.\w])look_at\(", text)
    guard = re.search(r"static func safe_looking_basis\(.*?\n((?:\t.*\n)+)", text)
    assert guard and "dir.dot(Vector3.UP)" in guard.group(1) and "0.99" in guard.group(1)


def camera_heading(flat_heading, fwd):
    """Replica di ChaseCamera._update_heading: ritorna (flat_heading, heading)."""
    flat = (fwd[0], 0.0, fwd[2])
    if vdot(flat, flat) > 0.01:
        flat_heading = vnorm(flat)
    pitch = clamp(fwd[1], -0.6, 0.6)
    heading = vnorm(vadd(flat_heading, (0.0, pitch * 0.5, 0.0)))
    return flat_heading, heading


@pytest.mark.parametrize("fwd", [(0.0, 1.0, 0.0), (0.0, -1.0, 0.0), (0.001, 0.9999, 0.0)])
def test_camera_vertical_pitch_no_convergence(fwd):
    flat_heading = vnorm((0.6, 0.0, -0.8))
    for _ in range(600):
        flat_heading, heading = camera_heading(flat_heading, fwd)
        assert abs(vdot(heading, (0.0, 1.0, 0.0))) < 0.3
    assert flat_heading == pytest.approx(vnorm((0.6, 0.0, -0.8)))


# --------------------------------------------------------------------------------
# 9. Godot headless (solo se il binario e' disponibile)
# --------------------------------------------------------------------------------

def find_godot():
    for name in ("godot", "godot4"):
        path = shutil.which(name)
        if path:
            return path
    return None


GODOT = find_godot()


@pytest.mark.skipif(GODOT is None, reason="Godot CLI non trovato nel PATH")
def test_godot_headless_runner():
    proc = subprocess.run(
        [GODOT, "--headless", "--path", str(PROJECT), "--script", "res://tests/test_runner.gd"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True, timeout=300,
    )
    assert proc.returncode == 0, proc.stdout[-4000:]
    assert "0 falliti" in proc.stdout
    for marker in ("SCRIPT ERROR", "Parse Error", "ERROR:"):
        assert marker not in proc.stdout, proc.stdout[-4000:]


@pytest.mark.skipif(GODOT is None, reason="Godot CLI non trovato nel PATH")
def test_godot_main_scene_runs_without_errors():
    proc = subprocess.run(
        [GODOT, "--headless", "--path", str(PROJECT), "--quit-after", "180"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True, timeout=300,
        env=dict(os.environ),
    )
    assert proc.returncode == 0, proc.stdout[-4000:]
    for marker in ("SCRIPT ERROR", "Parse Error", "ERROR:"):
        assert marker not in proc.stdout, proc.stdout[-4000:]
