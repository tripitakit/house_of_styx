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
    "src/weather_system.gd": ("WeatherSystem", "RefCounted"),
    "src/procedural_audio.gd": ("ProceduralAudio", "Node"),
    "src/radar_minimap.gd": ("RadarMinimap", "Control"),
    "src/pilot_animator.gd": ("PilotAnimator", "RefCounted"),
    "src/ecosystem_model.gd": ("EcosystemModel", "RefCounted"),
    "src/floating_organism.gd": ("FloatingOrganism", "Node3D"),
    "src/flight_effects.gd": ("FlightEffects", "Node3D"),
    "src/visor_overlay.gd": ("VisorOverlay", "Control"),
    "src/flight_instruments.gd": ("FlightInstruments", "Control"),
    "src/pause_menu.gd": ("PauseMenu", "Control"),
    "src/cockpit_dashboard.gd": ("CockpitDashboard", "Control"),
    "tests/test_runner.gd": (None, "SceneTree"),
}

REQUIRED_FILES = [
    "project.godot",
    "data/venus_atmosphere.json",
    "shaders/venus_cloud_layer.gdshader",
    "shaders/visor_effects.gdshader",
    "scenes/main.tscn",
] + list(SPEC_SCRIPTS.keys())

INPUT_ACTIONS = [
    "pitch_up", "pitch_down", "roll_left", "roll_right",
    "thrust", "toggle_balloon", "dock_or_launch", "restart",
    "cycle_target", "pause",
]

HABITAT_IDS = {
    "relais_daquillon": ("Relais D'Aquillon", 52.0, "frontier_aerostat"),
    "causapscal_profondeurs": ("Causapscal-des-Profondeurs", 46.0, "bio_trawler"),
    "poste_saint_laurent": ("Poste Saint-Laurent", 56.0, "colony_relay"),
    "causapscal_vents": ("Causapscal-des-Vents", 61.5, "colony_aerostat"),
    "tour_daquillon_est": ("Tour D'Aquillon-Est", 58.4, "frontier_aerostat"),
    "bastion_saint_exupery": ("Bastion Saint-Exupery", 59.4, "colony_aerostat"),
    "citadelle_boreale": ("Citadelle Boreale", 60.5, "colony_aerostat"),
    "belvedere_zenith": ("Belvedere Zenith", 62.2, "colony_relay"),
    "observatoire_montreal": ("Observatoire Montreal", 62.8, "colony_relay"),
    "plateforme_gaspe": ("Plateforme Gaspe", 54.4, "colony_relay"),
    "fleche_val_dor": ("Fleche Val-d'Or", 58.6, "colony_spire"),
    "catamaran_lac_st_jean": ("Catamaran Lac-Saint-Jean", 60.2, "colony_catamaran"),
    "observatoire_charlevoix": ("Observatoire Charlevoix", 62.4, "colony_observatory"),
    "aiguille_saguenay": ("Aiguille du Saguenay", 59.8, "colony_spire"),
    "catamaran_rimouski": ("Catamaran Rimouski", 61.0, "colony_catamaran"),
    "observatoire_tadoussac": ("Observatoire Tadoussac", 62.6, "colony_observatory"),
    "tour_magog": ("Tour de Magog", 58.9, "colony_spire"),
    "catamaran_ungava": ("Catamaran Ungava", 61.8, "colony_catamaran"),
}
HABITAT_POS = {
    "relais_daquillon": [0.0, 0.0], "causapscal_profondeurs": [320.0, -240.0],
    "poste_saint_laurent": [-360.0, -280.0], "causapscal_vents": [120.0, -620.0],
    "tour_daquillon_est": [1180.0, 260.0], "bastion_saint_exupery": [-1120.0, 220.0],
    "citadelle_boreale": [960.0, -980.0], "belvedere_zenith": [-180.0, -1420.0],
    "observatoire_montreal": [-820.0, -1120.0], "plateforme_gaspe": [760.0, 820.0],
    "fleche_val_dor": [2150.0, -720.0], "catamaran_lac_st_jean": [-2250.0, -580.0],
    "observatoire_charlevoix": [1650.0, -1850.0], "aiguille_saguenay": [-1550.0, -2100.0],
    "catamaran_rimouski": [2480.0, 1280.0], "observatoire_tadoussac": [-1880.0, 1620.0],
    "tour_magog": [640.0, 1980.0], "catamaran_ungava": [-2680.0, 320.0],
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


def func_body(text, name):
    """Corpo di `func name(` fino alla funzione successiva (commenti inclusi)."""
    start = text.index("func %s(" % name)
    nxt = text.find("\nfunc ", start + 1)
    return text[start: nxt if nxt != -1 else len(text)]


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
        self.balloon_stored_o2 = 0.0
        self.status = "ALIVE"

    def deploy_balloon(self):
        c = self.c
        if self.status != "ALIVE" or self.balloon_stored_o2 > 0.0 or self.oxygen < c["BALLOON_MIN_O2"]:
            return False
        self.oxygen = clamp(self.oxygen - c["BALLOON_O2_COST"], 0.0, 100.0)
        self.balloon_stored_o2 = c["BALLOON_O2_COST"]
        return True

    def retract_balloon(self):
        returned = self.balloon_stored_o2
        self.balloon_stored_o2 = 0.0
        self.oxygen = clamp(self.oxygen + returned, 0.0, 100.0)
        return returned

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
        if balloon and c["BALLOON_GAS_RATE"] > 0.0 and self.balloon_gas > 0.0:
            self.balloon_gas = clamp(self.balloon_gas - c["BALLOON_GAS_RATE"] * dt, 0.0, 100.0)
        self.acid_wear = clamp(self.acid_wear + clamp(atmo["acid_intensity"], 0, 1) * c["ACID_WEAR_RATE"] * dt, 0.0, 100.0)
        if self.suit_heat >= 100.0:
            self.status = "OVERHEAT"
        elif self.oxygen <= 0.0:
            self.status = "HYPOXIA"
        return self.status

    @staticmethod
    def profile_rate(profile, key):
        if key not in profile:
            return 1.0
        v = profile[key]
        if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v):
            return 0.0
        return max(float(v), 0.0)

    def refuel(self, dt, mult=1.0, profile=None):
        if dt <= 0.0:
            return
        profile = profile or {}
        k = dt * max(mult, 0.0)
        c = self.c
        pr = lambda key: Suit.profile_rate(profile, key)
        self.energy = clamp(self.energy + c["REFUEL_RATE"] * k * pr("energy"), 0.0, 100.0)
        self.oxygen = clamp(self.oxygen + c["REFUEL_RATE"] * k * pr("oxygen"), 0.0, 100.0)
        self.balloon_gas = clamp(self.balloon_gas + c["REFUEL_RATE"] * k * pr("balloon_gas"), 0.0, 100.0)
        self.suit_heat = clamp(self.suit_heat - c["RECOVERY_RATE"] * k * pr("cooling"), 0.0, 100.0)
        self.acid_wear = clamp(self.acid_wear - c["RECOVERY_RATE"] * k * pr("acid_repair"), 0.0, 100.0)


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


def vcross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def compute_buoyancy(c, alt, rho):
    rk = clamp(rho, c["BALLOON_DENSITY_MIN"], c["BALLOON_DENSITY_MAX"])
    b = c["VENUS_GRAVITY"] + c["BALLOON_LIFT_GAIN"] * (c["BALLOON_EQUILIBRIUM_ALT_KM"] - alt) * rk
    return clamp(b, 0.0, c["BALLOON_MAX_BUOYANCY"])


def lift_drag_coeffs(c, aoa):
    """Replica di FlightPhysics.lift_drag_coeffs: ritorna (CL, CD)."""
    if aoa != aoa or math.isinf(aoa):
        aoa = 0.0
    if abs(aoa) <= c["STALL_AOA_RAD"]:
        cl = clamp(c["CL_ZERO"] + c["CL_SLOPE"] * aoa, -c["CL_MAX"], c["CL_MAX"])
        return cl, c["CD_ZERO"] + c["INDUCED_DRAG_K"] * cl * cl
    excess = clamp((abs(aoa) - c["STALL_AOA_RAD"]) / c["STALL_BLEND_RAD"], 0.0, 1.0)
    s = excess * excess * (3.0 - 2.0 * excess)
    sign = 1.0 if aoa > 0.0 else -1.0
    cl_edge = clamp(c["CL_ZERO"] + c["CL_SLOPE"] * sign * c["STALL_AOA_RAD"], -c["CL_MAX"], c["CL_MAX"])
    cl_post = 0.55 * math.sin(2.0 * clamp(aoa, -math.pi * 0.5, math.pi * 0.5))
    cl = cl_edge + (cl_post - cl_edge) * s
    return cl, c["CD_ZERO"] + c["INDUCED_DRAG_K"] * cl_edge * cl_edge + c["STALL_DRAG_EXTRA"] * s


def physics_step(c, v, pitch_deg, atmo, thrust_in, balloon, dt, flow=(0.0, 0.0, 0.0)):
    """Replica di FlightPhysics.compute_step senza turbolenza (flow = extra_wind)."""
    h = clamp(dt, 0.0, c["MAX_DT"])
    rho = max(atmo["density_kg_m3"], 0.0)
    alt = atmo["alt_km"]
    throttle = clamp(thrust_in, 0.0, 1.0)
    stalled = rho < c["RAREFACTION_DENSITY_THRESHOLD"]
    dfac = clamp(rho / c["REF_DENSITY_KG_M3"], c["DENSITY_FACTOR_MIN"], c["DENSITY_FACTOR_MAX"])
    fwd, up = pitched_axes(pitch_deg)
    right = (1.0, 0.0, 0.0)
    wind = (atmo["wind_speed_ms"] * c["WIND_DRIFT_SCALE"] + flow[0], 0.0, flow[2])
    v_air = vsub(v, wind)
    airspeed = vlen(v_air)
    v_fwd, v_up, v_side = vdot(v_air, fwd), vdot(v_air, up), vdot(v_air, right)
    aoa = math.atan2(-v_up, max(v_fwd, 0.5)) if airspeed > 0.5 else 0.0
    cl, cd = lift_drag_coeffs(c, aoa)
    stalled_aoa = (not stalled) and airspeed > 1.0 and (
        abs(aoa) > c["STALL_AOA_RAD"] or (v_fwd < c["STALL_MIN_FORWARD_SPEED"] and airspeed > 2.0))
    q_m = 0.5 * rho * airspeed * airspeed * c["WING_AREA_OVER_MASS"]
    lift = clamp(q_m * cl, -c["MAX_LIFT_ACCEL"], c["MAX_LIFT_ACCEL"])
    if stalled:
        r = rho / c["RAREFACTION_DENSITY_THRESHOLD"]
        lift *= r * r
    tf = clamp(rho / c["THRUST_DENSITY_REF"], c["THRUST_FACTOR_MIN"], c["THRUST_FACTOR_MAX"])
    thrust = c["THRUST_MAX_ACCEL"] * throttle * tf
    buoy = compute_buoyancy(c, alt, rho) if balloon else 0.0
    res = {"velocity": v, "lift_force": lift, "thrust_force": thrust, "buoyancy_force": buoy,
           "is_stalled_rarefaction": stalled, "airspeed": airspeed,
           "aoa_deg": math.degrees(aoa), "is_stalled_aoa": stalled_aoa}
    if h <= 0.0:
        return res
    lift_dir = vcross(right, v_air)
    lift_dir = vnorm(lift_dir) if vdot(lift_dir, lift_dir) > 0.0001 else up
    aero = vadd(vmul(lift_dir, lift), vmul(fwd, thrust))
    if stalled:
        ms = c["STALL_SUPPORT_RATIO"] * c["VENUS_GRAVITY"]
        if aero[1] > ms:
            aero = (aero[0], ms, aero[2])
    drag = vmul(v_air, -c["BASE_LINEAR_DRAG"])
    if airspeed > 0.001:
        drag = vsub(drag, vmul(v_air, q_m * cd / airspeed))
    side = vmul(right, -(v_side * c["SIDE_DRAG_COEFF"] * rho * c["WING_AREA_OVER_MASS"] * max(airspeed, 2.0)))
    acc = vadd(vadd(vadd(aero, drag), side), (0.0, buoy - c["VENUS_GRAVITY"], 0.0))
    if balloon:
        acc = vsub(acc, vmul(v_air, c["BALLOON_DRAG"]))
    acc = vadd(acc, vmul((flow[0], 0.0, flow[2]), c["FLOW_DRAG_COUPLE"] * dfac))
    if not stalled:
        conv = clamp(dfac, c["CONVECTIVE_DENSITY_MIN"], c["CONVECTIVE_DENSITY_MAX"])
        acc = (acc[0], acc[1] + flow[1] * c["CONVECTIVE_COUPLE"] * conv, acc[2])
    nv = vadd(v, vmul(acc, h))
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
        "ProceduralAudio": "Node",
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


def test_cloud_shader_3d_relief():
    text = read("shaders/venus_cloud_layer.gdshader")
    for u in ("relief_height", "billow_scale", "sun_dir", "deck_seed"):
        assert re.search(r"uniform (float|vec3) %s\b" % u, text), u
    assert re.search(r"uniform float relief_height = 0\.0;", text), "rilievo spento di default (retrocompatibile)"
    assert "float cloud_relief(vec2 p)" in text
    relief = text[text.index("float cloud_relief(vec2 p)"):]
    relief = relief[:relief.index("\n}") + 2]
    assert "fbm(p)" in relief and "pow(1.0 - abs(2.0 * fbm(p * 1.65 + 7.3) - 1.0), 1.4)" in relief
    vertex = text[text.index("void vertex()"):text.index("void fragment()")]
    assert "VERTEX.y +=" in vertex and "relief_height" in vertex
    assert "crest_factor =" in vertex and "slope_light =" in vertex and "sun_dir.xz" in vertex
    assert "world_pos =" in vertex
    frag = text[text.index("void fragment()"):]
    assert "crest_factor" in frag and "slope_light" in frag and "shadow_color" in frag
    assert "far_fade" in frag and "close_fade" in frag
    assert "varying float crest_factor;" in text and "varying float slope_light;" in text
    assert "sampler2D" not in text and "texture(" not in text, "nuvole 100% procedurali"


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
    assert re.search(r"enum\s+Status\s*\{\s*ALIVE\s*,\s*OVERHEAT\s*,\s*HYPOXIA\s*,\s*IMPACT\s*\}", read("src/suit_systems.gd"))


def test_player_states_and_signals():
    text = read("src/player_controller.gd")
    assert re.search(r"enum\s+FlightState\s*\{\s*DOCKED\s*,\s*FLYING\s*,\s*DEAD\s*\}", text)
    for sig in ("telemetry_updated", "died", "docked", "launched"):
        assert re.search(r"^signal\s+%s\b" % sig, text, re.M), "segnale %s mancante" % sig
    for name in ("dock_at", "launch", "respawn"):
        assert re.search(r"^func\s+%s\(" % name, text, re.M)


def test_hud_alarms_present():
    text = read("src/hud_controller.gd")
    for alarm in ("RAREFACTION STALL", "OVERHEATING", "ACID RAIN", "BALLOON ACTIVE", "DOCKED"):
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
    for hid, pos in HABITAT_POS.items():
        assert habitats[hid]["pos_xz"] == pos, hid
    assert len(data["habitats"]) == 18
    high = [h for h in data["habitats"] if h["alt_km"] >= 58.0]
    assert len(high) == 14 and max(h["alt_km"] for h in data["habitats"]) == 62.8
    # Gli 8 habitat nuovi (alta quota 58.6-62.6 km) distano >= 500 m da tutti gli altri.
    new_ids = [i for i in HABITAT_IDS if i in ("fleche_val_dor", "catamaran_lac_st_jean", "observatoire_charlevoix", "aiguille_saguenay",
                                               "catamaran_rimouski", "observatoire_tadoussac", "tour_magog", "catamaran_ungava")]
    assert len(new_ids) == 8
    for hid in new_ids:
        assert 58.6 <= habitats[hid]["alt_km"] <= 62.6
        for other in data["habitats"]:
            if other["id"] != hid:
                assert math.dist(habitats[hid]["pos_xz"], other["pos_xz"]) >= 500.0, (hid, other["id"])
    styles = [h["style"] for h in data["habitats"]]
    assert (styles.count("colony_spire"), styles.count("colony_catamaran"), styles.count("colony_observatory")) == (3, 3, 2)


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
    t = run_suit(suit, atmo, 60.0)
    assert suit.status == "OVERHEAT"
    assert suit.suit_heat == 100.0
    assert 18.0 <= t <= 26.0, "a 42 km morte in ~18-26 s (t=%.1f)" % t
    assert suit.energy > 0.0, "deve morire anche con raffreddamento attivo"


def test_overheat_43_5km_32_to_50s(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    t = run_suit(suit, a.sample(43.5), 120.0)
    assert suit.status == "OVERHEAT"
    assert 32.0 <= t <= 50.0, "a 43.5 km morte in ~32-50 s (t=%.1f)" % t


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
    assert suit.balloon_gas == 100.0, "pallone a circuito chiuso: nessuna perdita"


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


def test_balloon_closed_loop_constants(suit_c):
    assert suit_c["BALLOON_GAS_RATE"] == 0.0
    assert suit_c["BALLOON_O2_COST"] == 15.0 and suit_c["BALLOON_MIN_O2"] == 16.0
    text = read("src/suit_systems.gd")
    assert "var balloon_stored_o2: float = 0.0" in text
    assert "balloon_stored_o2 = 0.0" in func_body(text, "reset")
    assert "func deploy_balloon() -> bool" in text and "func retract_balloon() -> float" in text
    can = func_body(text, "can_deploy_balloon")
    assert "balloon_stored_o2 > 0.0" in can and "BALLOON_MIN_O2" in can


def test_balloon_closed_loop_o2(suit_c):
    """30 s di pallone aperto: gas e O2 nel pallone invariati; al ritiro O2 restituito."""
    calm = {"temp_c": 20.0, "acid_intensity": 0.0}
    suit = Suit(suit_c)
    assert suit.deploy_balloon()
    assert suit.oxygen == 85.0 and suit.balloon_stored_o2 == 15.0
    assert not suit.deploy_balloon()
    before = suit.oxygen
    run_suit(suit, calm, 30.0, balloon=True)
    assert suit.balloon_gas == 100.0 and suit.balloon_stored_o2 == 15.0
    breathed = before - suit.oxygen
    assert breathed == pytest.approx(suit_c["OXYGEN_RATE"] * 30.0, abs=0.05)
    mid = suit.oxygen
    assert suit.retract_balloon() == 15.0
    assert suit.oxygen == pytest.approx(mid + 15.0) and suit.balloon_stored_o2 == 0.0
    low = Suit(suit_c)
    low.oxygen = 15.9
    assert not low.deploy_balloon() and low.oxygen == 15.9
    low.oxygen = 16.0
    assert low.deploy_balloon() and low.oxygen == pytest.approx(1.0)


def test_player_balloon_wiring():
    text = read("src/player_controller.gd")
    toggle = func_body(text, "_toggle_balloon")
    assert "suit.retract_balloon()" in toggle and "suit.deploy_balloon()" in toggle
    assert "O2 recovered" in toggle and "O2 transferred" in toggle and "not enough O2" in toggle
    dock = func_body(text, "dock_at")
    assert "suit.retract_balloon()" in dock
    assert dock.index("suit.retract_balloon()") < dock.index("balloon_active = false")
    assert "balloon_gas <= 0.0" not in func_body(text, "_process_flying"), "niente ritiro automatico"
    assert '"balloon_stored_o2": suit.balloon_stored_o2' in text


# --------------------------------------------------------------------------------
# 6. Criterio: risorse e rifornimento
# --------------------------------------------------------------------------------

def test_resources_drain_in_flight(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    suit.step(1.0, a.sample(55.0), 1.0, False, False)
    assert suit.energy < 100.0 and suit.oxygen < 100.0
    assert 100.0 - suit.oxygen == pytest.approx(0.15)


def test_hypoxia(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    t = run_suit(suit, a.sample(55.0), 900.0, dt=0.1)
    assert suit.status == "HYPOXIA"
    assert suit.oxygen == 0.0
    assert t == pytest.approx(100.0 / 0.15, rel=0.02)
    assert t > 600.0, "autonomia O2 > 10 minuti"


def test_relaxed_balance_constants(suit_c):
    expect = {"HEAT_GAIN_PER_C": 0.14, "LETHAL_HEAT_BASE": 0.45, "LETHAL_HEAT_GAIN_PER_C": 0.08,
              "PASSIVE_COOLING": 0.7, "ACTIVE_COOLING_MAX": 3.1, "IDLE_ENERGY_RATE": 0.02,
              "THRUST_ENERGY_RATE": 0.24, "COOLING_ENERGY_RATE": 0.14, "OXYGEN_RATE": 0.15,
              "OXYGEN_HEAT_MULTIPLIER": 1.25, "HEAT_THRESHOLD_C": 80.0, "LETHAL_TEMP_C": 117.0}
    for k, v in expect.items():
        assert suit_c[k] == v, k


def test_energy_autonomy_full_thrust(data, atmo_c, suit_c):
    a = Atmosphere(data, atmo_c)
    suit = Suit(suit_c)
    t = 0.0
    while suit.energy > 0.0 and t < 1000.0:
        suit.step(0.5, a.sample(55.0), 1.0, False, False)
        t += 0.5
    assert t > 350.0, "autonomia energia a spinta piena %.0f s" % t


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


@pytest.mark.parametrize("pitch", [10.0, 12.0, 14.0])
def test_all_habitats_reachable(data, atmo_c, phys_c, pitch):
    """Con cabrata dolce e motore al massimo il pilota sale da 52 km fino all'habitat piu' alto."""
    a = Atmosphere(data, atmo_c)
    top = max(h["alt_km"] for h in data["habitats"])
    assert top == 62.8
    y = a.to_world_y(52.0)
    v = (0.0, 0.0, -30.0)
    dt = 1.0 / 60.0
    reached = False
    vys = []
    for _ in range(int(180.0 / dt)):
        v = physics_step(phys_c, v, pitch, a.sample(a.to_alt(y)), 1.0, False, dt)["velocity"]
        y += v[1] * dt
        vys.append(v[1])
        if a.to_alt(y) >= top:
            reached = True
            break
    assert reached
    assert len(vys) * dt < 60.0, "habitat piu' alto entro 60 s"
    assert max(vys) < 12.0, "salita da razzo"
    assert vys[-1] < max(vys) - 0.5, "il rateo deve calare salendo verso 61.5 km"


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
        "cockpit_dashboard": ("PRESET_TOP_RIGHT", -336.0, 16.0, -16.0, 500.0),
        "radar_minimap": ("PRESET_BOTTOM_RIGHT", -196.0, -196.0, -16.0, -16.0),
        "_compass_label": ("PRESET_CENTER_TOP", -260.0, 12.0, 260.0, 42.0),
        "_target_label": ("PRESET_CENTER_TOP", -260.0, 44.0, 260.0, 66.0),
        "_alarm_label": ("PRESET_CENTER_TOP", -300.0, 72.0, 300.0, 240.0),
        "_message_label": ("PRESET_CENTER_BOTTOM", -300.0, -120.0, 300.0, -80.0),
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
        "PRESET_BOTTOM_RIGHT": (1.0, 1.0, 1.0, 1.0),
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


def marker_center(screen, vp, size=(180.0, 30.0), margin=10.0):
    hx, hy = size[0] / 2.0, size[1] / 2.0
    min_x, min_y = hx + margin, hy + margin
    max_x, max_y = max(vp[0] - hx - margin, min_x), max(vp[1] - hy - margin, min_y)
    return clamp(screen[0], min_x, max_x), clamp(screen[1], min_y, max_y)


def test_marker_clamp_matches_source():
    text = read("src/hud_controller.gd")
    assert re.search(r"const MARKER_SIZE: Vector2 = Vector2\(180\.0, 30\.0\)", text)
    assert "static func clamp_marker_center" in text
    assert "marker.position = clamp_marker_center(" in text


@pytest.mark.parametrize("screen", [(-500.0, -500.0), (0.0, 0.0), (1600.0, 900.0), (2500.0, 450.0), (800.0, 450.0), (5.0, 880.0)])
def test_marker_label_fully_visible(screen):
    vp = (1600.0, 900.0)
    cx, cy = marker_center(screen, vp)
    assert cx - 90.0 >= 0.0 and cx + 90.0 <= vp[0]
    assert cy - 15.0 >= 0.0 and cy + 15.0 <= vp[1]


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
# 9. Estensione: meteo, correnti, audio procedurale, radar, restyling steampunk
# --------------------------------------------------------------------------------

@pytest.fixture(scope="module")
def weather_c():
    return gd_constants("src/weather_system.gd")


def weather_cells(data):
    return [dict(c, pos_xz=tuple(c["pos_xz"])) for c in data["weather_cells"]]


def cell_center(c, atmo_c):
    return (c["pos_xz"][0], (c["alt_km"] - atmo_c["ALTITUDE_MIN_KM"]) * atmo_c["WORLD_Y_PER_KM"], c["pos_xz"][1])


def deep_storm(wc, alt):
    span = wc["DEEP_LIGHTNING_MAX_ALT_KM"] - wc["DEEP_STORM_FLOOR_ALT_KM"]
    return wc["DEEP_STORM_BASE"] * clamp((wc["DEEP_LIGHTNING_MAX_ALT_KM"] - alt) / span, 0.0, 1.0)


def sample_flow(wc, cells, pos, alt, t=0.0):
    """Replica di WeatherSystem.sample_flow."""
    vertical = 0.0
    sx = sz = 0.0
    storm = deep_storm(wc, alt)
    in_vortex = in_storm = False
    kind = ""
    best = 0.0
    for i, c in enumerate(cells):
        dx, dz2 = pos[0] - c["pos_xz"][0], pos[2] - c["pos_xz"][1]
        r = math.hypot(dx, dz2)
        half = c["height_km"] * 0.5
        dz = abs(alt - c["alt_km"])
        if r >= c["radius_m"] or dz >= half:
            continue
        rr = clamp(r / c["radius_m"], 0.0, 1.0)
        wr = math.cos(math.pi * 0.5 * rr) ** 2
        wv = math.cos(math.pi * 0.5 * dz / half) ** 2
        pulse = 1.0 + wc["PULSE_AMPLITUDE"] * math.sin(t * wc["PULSE_SPEED"] + i * 1.7)
        vertical += c["vertical_ms"] * wr * wv * pulse
        if r > 0.0001:
            mag = c["swirl_ms"] * math.sin(math.pi * rr) * wv
            sx += -dz2 / r * mag
            sz += dx / r * mag
        weight = wr * wv
        if c["kind"] == "storm_vortex":
            in_vortex = in_storm = True
            storm = max(storm, clamp(0.45 + 0.55 * weight + c["lightning_rate"] * 0.3, 0.0, 1.0))
        elif c["lightning_rate"] > 0.3:
            in_storm = True
        if weight > best or not kind:
            best = weight
            kind = c["kind"]
    vertical = clamp(vertical, -wc["MAX_VERTICAL_FLOW_MS"], wc["MAX_VERTICAL_FLOW_MS"])
    sl = math.hypot(sx, sz)
    if sl > wc["MAX_SWIRL_MS"]:
        sx, sz = sx / sl * wc["MAX_SWIRL_MS"], sz / sl * wc["MAX_SWIRL_MS"]
        sl = wc["MAX_SWIRL_MS"]
    storm = clamp(storm, 0.0, 1.0)
    return {"wind_delta": (sx, vertical, sz), "updraft_ms": vertical, "swirl_ms": sl,
            "storm_intensity": storm, "in_storm": in_storm or storm >= 0.5, "in_vortex": in_vortex,
            "active_cell_kind": kind}


def lightning_rate(wc, cells, pos, alt, storm):
    rate = wc["BASE_LIGHTNING_RATE"] * storm
    for c in cells:
        if c["lightning_rate"] <= 0.0:
            continue
        reach = c["radius_m"] * wc["LIGHTNING_REACH_FACTOR"]
        dist = math.hypot(pos[0] - c["pos_xz"][0], pos[2] - c["pos_xz"][1])
        dz = abs(alt - c["alt_km"])
        if dist < reach and dz < c["height_km"]:
            rate += c["lightning_rate"] * wc["LIGHTNING_CELL_RATE_SCALE"] * (1.0 - dist / reach) * (1.0 - dz / c["height_km"])
    if alt > wc["CALM_ALT_KM"] and storm <= 0.0:
        return 0.0
    return rate


def strike_threshold(wc, i):
    """Replica di WeatherSystem.strike_threshold."""
    n = float(max(i, 0))
    u = (n * 0.61803398875 + 0.5 * (0.5 + 0.5 * math.sin(n * 2.17 + 0.7))) % 1.0
    return wc["STRIKE_THRESHOLD_MIN"] + wc["STRIKE_THRESHOLD_SPAN"] * u


def strike_times(wc, cells, pos, alt, seconds, dt=1.0 / 60.0):
    accum, times, t = 0.5, [], 0.0
    for _ in range(int(seconds / dt)):
        t += dt
        storm = sample_flow(wc, cells, pos, alt, t)["storm_intensity"]
        rate = lightning_rate(wc, cells, pos, alt, storm)
        if rate > 0.0:
            accum += rate * dt
        th = strike_threshold(wc, len(times))
        if accum >= th:
            accum = (accum - th) % th
            times.append(t)
    return times


def count_strikes(wc, cells, pos, alt, seconds, dt=1.0 / 60.0):
    return len(strike_times(wc, cells, pos, alt, seconds, dt))


def test_weather_cells_schema(data):
    cells = data["weather_cells"]
    assert len(cells) == 13
    keys = {"id", "kind", "pos_xz", "alt_km", "radius_m", "height_km", "vertical_ms", "swirl_ms", "lightning_rate"}
    for c in cells:
        assert keys <= set(c), "campi mancanti in %s" % c.get("id")
        assert c["kind"] in ("storm_vortex", "updraft", "downdraft")
        assert len(c["pos_xz"]) == 2 and c["radius_m"] > 0 and c["height_km"] > 0
    storms = [c for c in cells if c["kind"] == "storm_vortex"]
    ups = [c for c in cells if c["kind"] == "updraft"]
    downs = [c for c in cells if c["kind"] == "downdraft"]
    assert len(storms) >= 2 and len(ups) >= 2 and len(downs) >= 1
    for c in storms:
        assert 45.0 <= c["alt_km"] <= 48.5 and c["swirl_ms"] >= 10.0 and c["lightning_rate"] > 0.3
    assert any(c["vertical_ms"] > 0 for c in storms) and any(c["vertical_ms"] < 0 for c in storms)
    for c in ups:
        assert 48.0 <= c["alt_km"] <= 56.0 and c["vertical_ms"] >= 8.0
    for c in downs:
        assert 47.0 <= c["alt_km"] <= 51.0 and c["vertical_ms"] <= -8.0
    # Le sezioni esistenti restano intatte.
    assert len(data["layers"]) == 7 and len(data["habitats"]) == 18 and "constants" in data


def test_weather_cells_do_not_swallow_habitat_pads(data):
    for c in data["weather_cells"]:
        for h in data["habitats"]:
            d = math.hypot(c["pos_xz"][0] - h["pos_xz"][0], c["pos_xz"][1] - h["pos_xz"][1])
            inside_alt = abs(h["alt_km"] - c["alt_km"]) < c["height_km"] * 0.5
            assert not (inside_alt and d < c["radius_m"] + 20.0), "%s copre il pad di %s" % (c["id"], h["id"])


def test_weather_spec_constants(weather_c, phys_c):
    assert weather_c["MAX_VERTICAL_FLOW_MS"] == 18.0
    assert weather_c["MAX_SWIRL_MS"] == 22.0
    assert weather_c["DEEP_LIGHTNING_MAX_ALT_KM"] == 53.0
    assert weather_c["FLASH_DECAY_RATE"] == 3.2
    assert phys_c["CONVECTIVE_COUPLE"] == 0.75


def test_weather_default_cells_match_json(data):
    text = read("src/weather_system.gd")
    for c in data["weather_cells"]:
        assert '"id": "%s"' % c["id"] in text, "DEFAULT_CELLS non allineate al JSON (%s)" % c["id"]


def test_flow_updraft_downdraft_vortex(data, atmo_c, weather_c):
    cells = weather_cells(data)
    by_kind = {}
    for c in cells:
        by_kind.setdefault(c["kind"], []).append(c)
    for c in by_kind["updraft"]:
        f = sample_flow(weather_c, cells, cell_center(c, atmo_c), c["alt_km"])
        assert f["updraft_ms"] > 5.0 and f["active_cell_kind"] == "updraft"
    for c in by_kind["downdraft"]:
        f = sample_flow(weather_c, cells, cell_center(c, atmo_c), c["alt_km"])
        assert f["updraft_ms"] < -5.0
    for c in by_kind["storm_vortex"]:
        cx, cy, cz = cell_center(c, atmo_c)
        f = sample_flow(weather_c, cells, (cx + c["radius_m"] * 0.5, cy, cz), c["alt_km"])
        assert f["swirl_ms"] > 5.0 and f["in_vortex"] and f["in_storm"]
        eye = sample_flow(weather_c, cells, (cx, cy, cz), c["alt_km"])
        assert all(not math.isnan(x) for x in eye["wind_delta"])
        assert eye["swirl_ms"] == 0.0


def test_flow_zero_outside_cells(data, weather_c):
    f = sample_flow(weather_c, weather_cells(data), (5000.0, 1000.0, 5000.0), 65.0)
    assert f["wind_delta"] == (0.0, 0.0, 0.0) and not f["in_storm"] and f["active_cell_kind"] == ""


def test_lightning_deeps_vs_calm(data, atmo_c, weather_c):
    cells = weather_cells(data)
    vortex = next(c for c in cells if c["id"] == "styx_maelstrom")
    cx, cy, cz = cell_center(vortex, atmo_c)
    times = strike_times(weather_c, cells, (cx + 40.0, cy, cz), 46.0, 90.0)
    assert 4 <= len(times) <= 18, "fulmini in 90 s: %d" % len(times)
    gaps = [b - a for a, b in zip(times, times[1:])]
    assert max(gaps) - min(gaps) > 1.5, "intervalli irregolari: %s" % gaps
    assert count_strikes(weather_c, cells, (0.0, 1000.0, -100.0), 65.0, 60.0) == 0
    assert deep_storm(weather_c, 60.0) == 0.0 and deep_storm(weather_c, 45.0) > 0.4


def test_weather_lightning_guards_in_source():
    text = read("src/weather_system.gd")
    body = func_body(text, "step_lightning")
    assert "is_nan(dt)" in body and "dt <= 0.0" in body
    assert "DEFAULT_CELLS" in text and "randf" not in text and "randi" not in text, "fulmini non deterministici"


def test_extra_wind_zero_is_baseline(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    for alt in (46.0, 52.0, 60.0, 66.0):
        r0 = physics_step(phys_c, (3.0, -1.0, -30.0), 10.0, a.sample(alt), 0.7, False, 0.05)
        r1 = physics_step(phys_c, (3.0, -1.0, -30.0), 10.0, a.sample(alt), 0.7, False, 0.05, (0.0, 0.0, 0.0))
        assert r0["velocity"] == r1["velocity"]
    sig = re.search(r"func compute_step\((.*?)\)\s*->", read("src/flight_physics.gd"), re.S).group(1)
    assert re.search(r"extra_wind: Vector3 = Vector3\.ZERO,\s*wing_integrity_ratio: float = 1\.0\s*$", sig.strip()), "extra_wind e wing_integrity_ratio opzionali in coda"


def test_extra_wind_updraft_downdraft(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    atmo = a.sample(50.0)
    out = {}
    for label, flow in (("none", (0.0, 0.0, 0.0)), ("up", (0.0, 10.0, 0.0)), ("down", (0.0, -10.0, 0.0))):
        v = (0.0, 0.0, -30.0)
        for _ in range(30):
            v = physics_step(phys_c, v, 0.0, atmo, 0.5, False, 1.0 / 30.0, flow)["velocity"]
        out[label] = v[1]
    assert out["up"] > out["none"] + 3.0
    assert out["down"] < out["none"] - 3.0


def test_extra_wind_keeps_rarefaction_stall(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    v = (0.0, 0.0, -50.0)
    for _ in range(60):
        r = physics_step(phys_c, v, 35.0, a.sample(66.0), 1.0, False, 1.0 / 60.0, (0.0, 15.0, 0.0))
        assert r["is_stalled_rarefaction"] and r["velocity"][1] < v[1]
        v = r["velocity"]


def test_procedural_audio_source():
    text = read("src/procedural_audio.gd")
    c = gd_constants("src/procedural_audio.gd")
    assert c["MIX_RATE"] == 22050.0 and c["BUFFER_LENGTH_S"] == 0.12
    assert c["ENGINE_FREQ_MIN"] == 420.0 and c["ENGINE_FREQ_MAX"] == 1200.0
    assert c["ENGINE_JET_FREQ_MIN"] == 240.0 and c["ENGINE_JET_FREQ_MAX"] == 720.0 and c["ENGINE_WHINE2_MAX_HZ"] == 1950.0
    assert c["ENGINE_MAX_AMP"] <= 0.16 and c["ENGINE_SMOOTH_RATE"] == 6.5
    assert c["ALARM_FREQ_MIN"] == 440.0 and c["ALARM_FREQ_MAX"] == 560.0
    assert c["ALARM_PULSE_HZ"] == 1.2 and c["ALARM_DUTY"] == 0.28 and c["ALARM_MAX_AMP"] <= 0.10
    assert c["THUNDER_FREQ_MIN"] == 24.0 and c["THUNDER_FREQ_MAX"] == 58.0
    assert c["THUNDER_DISTANCE_REF_M"] == 250.0
    assert "AudioStreamGenerator.new()" in text
    for sig in ("func update_from_telemetry(data: Dictionary) -> void",
                "func trigger_thunder(intensity: float = 1.0, distance_m: float = 120.0) -> void",
                "func synthesize_buffer(frame_count: int"):
        assert sig in text
    proc = func_body(text, "_process")
    assert "playback == null" in proc and "get_frames_available()" in proc and "frames <= 0" in proc
    assert "clampf(v, -1.0, 1.0)" in text and "is_nan(v)" in text
    assert re.search(r"(?m)^var enabled: bool = true", text) and re.search(r"(?m)^var master_volume: float = 0\.35", text)


def test_thunder_attenuation():
    att = lambda i, d: i / (1.0 + max(d, 0.0) / 250.0)
    assert att(1.0, 0.0) == 1.0 and att(1.0, 250.0) == 0.5 and att(0.8, 750.0) == pytest.approx(0.2)
    assert "intensity / (1.0 + maxf(distance_m, 0.0) / THUNDER_DISTANCE_REF_M)" in read("src/procedural_audio.gd")


def test_no_audio_or_binary_files_added():
    exts = {".wav", ".ogg", ".mp3", ".flac", ".opus"}
    for p in PROJECT.rglob("*"):
        if ".godot" in p.parts:
            continue
        assert p.suffix.lower() not in exts, p


def radar_project(player_xz, heading_deg, target_xz, range_m=1400.0, radius_px=78.0):
    dx, dz = target_xz[0] - player_xz[0], target_xz[1] - player_xz[1]
    dist = math.hypot(dx, dz)
    if range_m <= 0.0 or radius_px <= 0.0:
        return (0.0, 0.0), False, dist
    h = math.radians(heading_deg)
    fwd = (math.sin(h), -math.cos(h))
    right = (math.cos(h), math.sin(h))
    k = radius_px / range_m
    off = ((dx * right[0] + dz * right[1]) * k, -(dx * fwd[0] + dz * fwd[1]) * k)
    clamped = dist > range_m
    if clamped:
        n = math.hypot(*off)
        off = (off[0] / n * radius_px, off[1] / n * radius_px)
    return off, clamped, dist


def test_radar_constants_and_place():
    c = gd_constants("src/radar_minimap.gd")
    assert c["RADAR_RANGE_M"] == 1400.0 and c["RADAR_RADIUS_PX"] == 78.0
    assert "const RADAR_SIZE: Vector2 = Vector2(180.0, 180.0)" in read("src/radar_minimap.gd")
    hud = read("src/hud_controller.gd")
    assert "_place(radar_minimap, Control.PRESET_BOTTOM_RIGHT, -196.0, -196.0, -16.0, -16.0)" in hud
    assert 'radar_minimap.name = "RadarMinimap"' in hud


def test_radar_projection_heading_up():
    off, clamped, _ = radar_project((0.0, 0.0), 0.0, (0.0, -700.0))
    assert off == pytest.approx((0.0, -39.0)) and not clamped
    off, _, _ = radar_project((0.0, 0.0), 0.0, (300.0, 0.0))
    assert off[0] > 0.0 and abs(off[1]) < 1e-9
    off, clamped, dist = radar_project((0.0, 0.0), 0.0, (0.0, 2800.0))
    assert clamped and math.hypot(*off) == pytest.approx(78.0) and dist == 2800.0
    off, _, _ = radar_project((100.0, 50.0), 90.0, (500.0, 50.0))
    assert off[1] < 0.0 and abs(off[0]) < 1e-9
    text = read("src/radar_minimap.gd")
    assert "var fwd := Vector2(sin(h), -cos(h))" in text and "var right := Vector2(cos(h), sin(h))" in text


@pytest.mark.parametrize("vp", [(1280.0, 720.0), (1600.0, 900.0), (1920.0, 1080.0)])
def test_radar_inside_viewport(vp):
    x0, y0, x1, y1 = anchored_rect("PRESET_BOTTOM_RIGHT", (-196.0, -196.0, -16.0, -16.0), vp)
    assert 0.0 <= x0 < x1 <= vp[0] and 0.0 <= y0 < y1 <= vp[1]
    assert x1 - x0 >= 180.0 and y1 - y0 >= 180.0


def test_hud_weather_alarms():
    text = read("src/hud_controller.gd")
    for alarm in ("ELECTRIC STORM", "VORTEX", "UPDRAFT", "DOWNDRAFT"):
        assert alarm in text


def test_player_weather_integration():
    text = read("src/player_controller.gd")
    assert "signal lightning_struck(intensity: float, distance_m: float)" in text
    assert re.search(r"func setup\(model: AtmosphereModelScript, weather_system: WeatherSystemScript = null\) -> void", text)
    assert "physics.compute_step(velocity, global_transform.basis, last_atmo, thrust_ratio, balloon_active, delta, extra_wind, suit.wing_health_ratio())" in text
    for key in ("updraft_ms", "swirl_ms", "storm_intensity", "in_storm", "in_vortex", "flash_intensity"):
        assert '"%s":' % key in text


def test_main_wires_weather_audio():
    text = read("src/main.gd")
    for needle in ("WeatherSystemScript.new()", '"setup", atmosphere, weather', '"lightning_struck"',
                   '"trigger_lightning"', '"trigger_thunder"', '"setup_weather"', "weather.cells",
                   '"update_from_telemetry", data'):
        assert needle in text, needle


def test_visuals_lightning_and_cells():
    text = read("src/atmosphere_visuals.gd")
    assert "func trigger_lightning(strike_pos: Vector3, strike_end: Vector3, intensity: float = 1.0) -> void" in text
    assert "OmniLight3D.new()" in text and "func setup_weather(cells: Array) -> void" in text
    assert "emission_enabled = true" in text


def test_steampunk_pilot_source():
    text = read("src/player_controller.gd")
    m = re.search(r"const FLATPACK_SIZE: Vector3 = Vector3\(([-0-9.]+), ([-0-9.]+), ([-0-9.]+)\)", text)
    assert m
    w, h, l = (float(x) for x in m.groups())
    assert h <= 0.28 and w >= 0.7 and l >= 0.85
    assert 'engine.name = "FlatpackEngine"' in text and 'visor.name = "SilverVisor"' in text
    metallic = float(re.search(r"_visor_material\.metallic = ([0-9.]+)", text).group(1))
    roughness = float(re.search(r"_visor_material\.roughness = ([0-9.]+)", text).group(1))
    assert metallic >= 0.9 and roughness <= 0.12
    assert "const VISOR_SILVER: Color = Color(0.86, 0.90, 0.95)" in text
    wing = func_body(text, "_build_wing")
    segs = re.search(r"var segments := \[(.*?)\n\t\]", wing, re.S).group(1)
    assert segs.count("[") >= 3, "almeno 3 sezioni alari"
    assert "_brass_mat()" in wing and "Primaries" in wing and "PrismMesh" in wing
    assert float(re.search(r"func _brass_mat\(\).*?_mat\(BRASS_COLOR, [0-9.]+, ([0-9.]+)\)", text, re.S).group(1)) >= 0.6


def test_new_habitat_styles_source():
    text = read("src/habitat_station.gd")
    build = func_body(text, "_build")
    for style, color, fn in (("colony_spire", "Color(0.55, 0.95, 0.85)", "_build_colony_spire()"),
                             ("colony_catamaran", "Color(1.0, 0.82, 0.45)", "_build_colony_catamaran()"),
                             ("colony_observatory", "Color(0.75, 0.72, 1.0)", "_build_colony_observatory()")):
        arm = build[build.index('"%s":' % style):]
        assert "beacon_color = %s" % color in arm[:120] and fn in arm[:160], style
    hull = func_body(text, "_build_hull")
    for k in ('"colony_spire":', '"colony_catamaran":', '"colony_observatory":',
              "_cylinder_shape(14.0, 10.0), Vector3(-28.0, 34.0, 0.0)", "_cylinder_shape(5.5, 28.0), Vector3(-28.0, 15.0, 0.0)",
              "_box_shape(Vector3(10.0, 4.0, 10.0)), Vector3(-28.0, 2.0, 0.0)",
              "for z in [-17.0, 17.0]:", "_capsule_shape(10.5, 62.0), Vector3(-30.0, 26.0, z), r90",
              "_box_shape(Vector3(16.0, 5.0, 12.0)), Vector3(-28.0, 3.0, 0.0)",
              "_sphere_shape(12.5), Vector3(-30.0, 24.0, 0.0)", "_cylinder_shape(7.5, 16.0), Vector3(-30.0, 9.0, 0.0)"):
        assert k in hull, k
    # Ogni stile nuovo: ottone, elementi rotanti o eliche, passerella verso il pad.
    spire = func_body(text, "_build_colony_spire")
    assert spire.count("_add_propeller(") == 1 and "for i in range(3):" in spire and "-2.4" in spire, "3 eliche controrotanti"
    assert "for i in range(4):" in spire and "Color(0.12, 0.14, 0.45)" in spire, "4 ali solari blu-indaco"
    assert "Vector3(24.0, 10.0, 24.0)" in spire
    cat = func_body(text, "_build_colony_catamaran")
    assert "for z in [-17.0, 17.0]:" in cat and "Vector3(32.0, 11.0, 11.0)" in cat and "for x in [-44.0, -30.0, -16.0]:" in cat
    assert "_add_portholes(gondola, Vector2(16.0, 12.0)" in cat and "_add_propeller(" in cat
    obs = func_body(text, "_build_colony_observatory")
    assert obs.count("_add_spinner(") == 2 and "_glass_mat()" in obs and "_sphere(12.0)" in obs and "GyroRingOuter" in obs
    for name in ("_build_colony_spire", "_build_colony_catamaran", "_build_colony_observatory"):
        body = func_body(text, name)
        assert body.count("_brass_mat()") >= 3 and "_iron_mat()" in body and "_copper_mat()" in body, name
        assert "Vector3(-12.0, -0.2, 0.0)" in body or "Vector3(-15.0, -0.2, 0.0)" in body or "Vector3(-16.25, -0.2, 0.0)" in body, "passerella " + name
    for style in ("colony_spire", "colony_catamaran", "colony_observatory"):
        assert style in text.split("class_name")[1].split("signal")[0], "stile documentato"


def test_new_habitat_hulls_clear_of_approach():
    """Le forme nuove stanno sopra y = 11 oppure fuori dal cilindro d'approccio (r 10.5)."""
    for style in ("colony_spire", "colony_catamaran", "colony_observatory"):
        for kind, dims, pos, rotz in HULL_SHAPES[style]:
            if kind == "sphere":
                half = (dims[0], dims[0], dims[0])
            elif kind == "box":
                half = (dims[0] / 2, dims[1] / 2, dims[2] / 2)
            elif kind == "cylinder":
                half = (dims[0], dims[1] / 2, dims[0])
            else:
                half = (dims[1] / 2, dims[0], dims[0]) if rotz else (dims[0], dims[1] / 2, dims[0])
            x_clear = pos[0] + half[0] < -10.5 or pos[0] - half[0] > 10.5
            z_clear = pos[2] + half[2] < -10.5 or pos[2] - half[2] > 10.5
            above = pos[1] - half[1] >= 11.0
            assert x_clear or z_clear or above, (style, kind, pos)


def test_steampunk_habitat_source():
    text = read("src/habitat_station.gd")
    for helper in ("func _brass_mat()", "func _copper_mat()", "func _iron_mat()", "func _glass_mat()"):
        assert helper in text
    for const in ("const PAD_RADIUS: float = 10.0", "const DOCK_HEIGHT: float = 1.4"):
        assert const in text
    styles_with_spinners = 0
    for style in ("_build_frontier_aerostat", "_build_bio_trawler", "_build_colony_relay", "_build_colony_aerostat",
                  "_build_colony_spire", "_build_colony_catamaran", "_build_colony_observatory"):
        body = func_body(text, style)
        assert body.count("_brass_mat()") >= 3, "%s senza ottone" % style
        if "_add_propeller(" in body or "_add_spinner(" in body:
            styles_with_spinners += 1
    assert styles_with_spinners >= 3
    bio = func_body(text, "_build_bio_trawler")
    assert "_translucent(" in bio, "bio_trawler deve restare organico/traslucido"


# --------------------------------------------------------------------------------
# 10. Postura eretta sul pad e animazioni di salto / atterraggio (PilotAnimator)
# --------------------------------------------------------------------------------

POSE_KEYS = ("body_pitch", "body_y_offset", "helmet_pitch", "leg_bend", "leg_spread",
             "arm_pitch", "wing_fold", "wing_flare")
POSE_STANDING, POSE_LAUNCHING, POSE_FLYING, POSE_LANDING = 0, 1, 2, 3


def _gd_key_table(text, const_name):
    """Legge una tabella `const NAME: Dictionary = { "canale": [[p, v], ...], ... }`."""
    start = text.index("const %s: Dictionary = {" % const_name)
    end = text.index("\n}", start)
    table = {}
    for name, arr in re.findall(r'"(\w+)":\s*(\[\[.*?\]\]),', text[start:end]):
        table[name] = json.loads(arr)
    return table


@pytest.fixture(scope="module")
def anim():
    text = read("src/pilot_animator.gd")
    c = gd_constants("src/pilot_animator.gd")
    c["STANDING_BODY_PITCH"] = math.pi * 0.5
    c["launch"] = _gd_key_table(text, "LAUNCH_KEYS")
    c["landing"] = _gd_key_table(text, "LANDING_KEYS")
    return c


def sample_curve(keys, p):
    q = 1.0 if p != p else clamp(p, 0.0, 1.0)
    if q <= keys[0][0]:
        return float(keys[0][1])
    for (pa, va), (pb, vb) in zip(keys, keys[1:]):
        if q <= pb:
            t = 1.0 if pb - pa <= 1e-6 else (q - pa) / (pb - pa)
            s = t * t * (3.0 - 2.0 * t)
            return va + (vb - va) * s
    return float(keys[-1][1])


def evaluate_pose(c, pose, p, t_idle=0.0):
    """Replica di PilotAnimator.evaluate_pose()."""
    q = 1.0 if p != p else clamp(p, 0.0, 1.0)
    out = {"pose": pose, "progress": q}
    if pose == POSE_LAUNCHING:
        for k, keys in c["launch"].items():
            out[k] = sample_curve(keys, q)
    elif pose == POSE_LANDING:
        for k, keys in c["landing"].items():
            out[k] = sample_curve(keys, q)
    elif pose == POSE_FLYING:
        for k in POSE_KEYS:
            out[k] = 0.0
    else:
        out.update({
            "body_pitch": c["STANDING_BODY_PITCH"],
            "body_y_offset": c["STANDING_BODY_Y"] + math.sin(t_idle * c["BREATH_SPEED"]) * c["BREATH_AMPLITUDE_M"],
            "leg_bend": c["STANDING_LEG_BEND"], "leg_spread": c["STANDING_LEG_SPREAD"],
            "arm_pitch": 0.0, "wing_fold": 1.0, "wing_flare": 0.0,
        })
    out["helmet_pitch"] = -out["body_pitch"]
    return out


def pose_range(c, pose, key, p0, p1, n=200):
    vals = [evaluate_pose(c, pose, p0 + (p1 - p0) * i / n)[key] for i in range(n + 1)]
    return min(vals), max(vals)


def test_pilot_animator_source():
    text = read("src/pilot_animator.gd")
    assert re.search(r"enum\s+Pose\s*\{\s*STANDING\s*,\s*LAUNCHING\s*,\s*FLYING\s*,\s*LANDING\s*\}", text)
    for needle in ("const LAUNCH_DURATION_S: float = 0.65", "const LANDING_DURATION_S: float = 0.60",
                   "const STANDING_BODY_PITCH: float = PI * 0.5", "const STANDING_BODY_Y: float = 0.75",
                   "const CROUCH_DIP_M: float = 0.30", "const LEAP_BOOST_M: float = 0.45",
                   "var pose: int = Pose.STANDING", "var progress: float = 1.0", "var idle_time: float = 0.0"):
        assert needle in text, needle
    for sig in ("func reset_standing() -> void", "func start_launch() -> void", "func start_landing() -> void",
                "func set_flying() -> void", "func step(dt: float) -> Dictionary",
                "static func evaluate_pose(pose_value: int, p: float, t_idle: float = 0.0) -> Dictionary"):
        assert sig in text, sig
    step = func_body(text, "step")
    assert "is_nan(dt)" in step and "is_inf(dt)" in step and "dt > 0.0" in step


def test_pilot_animator_tables_cover_all_channels(anim):
    for table in ("launch", "landing"):
        keys = anim[table]
        assert set(keys) == set(POSE_KEYS) - {"helmet_pitch"}, table
        for name, pts in keys.items():
            ps = [pt[0] for pt in pts]
            assert ps[0] == 0.0 and ps[-1] == 1.0 and ps == sorted(ps), (table, name)


def test_standing_pose_upright(anim):
    s = evaluate_pose(anim, POSE_STANDING, 1.0, 0.0)
    assert s["body_pitch"] == pytest.approx(math.pi / 2)
    assert s["helmet_pitch"] == pytest.approx(-math.pi / 2)
    assert s["body_y_offset"] == pytest.approx(0.75)
    assert (s["leg_bend"], s["leg_spread"], s["wing_fold"], s["wing_flare"]) == pytest.approx((0.05, 0.10, 1.0, 0.0))
    breath = [evaluate_pose(anim, POSE_STANDING, 1.0, t * 0.05)["body_y_offset"] for t in range(200)]
    assert min(breath) >= 0.75 - 0.0251 and max(breath) <= 0.75 + 0.0251 and max(breath) - min(breath) > 0.04


def test_standing_boots_rest_on_pad(anim):
    """Con il busto a +90 gradi il fondo dello stivale (z prono) scende a -DOCK_HEIGHT."""
    pc = gd_constants("src/player_controller.gd")
    dock_h = gd_constants("src/habitat_station.gd")["DOCK_HEIGHT"]
    sole_z = pc["HIP_Z"] + pc["THIGH_LENGTH"] + pc["SHIN_LENGTH"] + 0.17 + 0.18
    sole_y = anim["STANDING_BODY_Y"] - sole_z  # rotazione +90 attorno a X: z -> -y
    assert -dock_h - 0.05 <= sole_y <= -dock_h + 0.2, sole_y


def test_launch_phases(anim):
    sy = anim["STANDING_BODY_Y"]
    lo, _ = pose_range(anim, POSE_LAUNCHING, "body_y_offset", 0.0, 0.28)
    _, bend = pose_range(anim, POSE_LAUNCHING, "leg_bend", 0.0, 0.28)
    assert bend >= 0.55 and lo < sy - 0.18
    assert lo == pytest.approx(sy - anim["CROUCH_DIP_M"], abs=0.01)
    assert evaluate_pose(anim, POSE_LAUNCHING, 0.28)["body_pitch"] == pytest.approx(1.15, abs=0.01)
    assert evaluate_pose(anim, POSE_LAUNCHING, 0.28)["arm_pitch"] < 0.0
    _, peak = pose_range(anim, POSE_LAUNCHING, "body_y_offset", 0.28, 0.62)
    assert peak >= sy + 0.15
    assert peak == pytest.approx(sy + anim["LEAP_BOOST_M"], abs=0.01)
    mid = evaluate_pose(anim, POSE_LAUNCHING, 0.62)
    assert mid["body_pitch"] == pytest.approx(0.25, abs=0.01) and mid["wing_fold"] <= 0.06
    end = evaluate_pose(anim, POSE_LAUNCHING, 1.0)
    for k in POSE_KEYS:
        assert end[k] == pytest.approx(0.0, abs=1e-9), k


def test_landing_phases(anim):
    sy = anim["STANDING_BODY_Y"]
    _, flare = pose_range(anim, POSE_LANDING, "wing_flare", 0.0, 0.42)
    assert flare >= 0.65
    p42 = evaluate_pose(anim, POSE_LANDING, 0.42)
    assert p42["body_pitch"] == pytest.approx(math.pi / 2, abs=0.01)
    assert p42["helmet_pitch"] == pytest.approx(-math.pi / 2, abs=0.01)
    assert p42["body_y_offset"] == pytest.approx(sy + 0.25, abs=0.01)
    assert p42["leg_bend"] > evaluate_pose(anim, POSE_LANDING, 0.0)["leg_bend"]
    lo, _ = pose_range(anim, POSE_LANDING, "body_y_offset", 0.42, 0.72)
    _, bend = pose_range(anim, POSE_LANDING, "leg_bend", 0.42, 0.72)
    assert lo < sy - 0.18 and bend >= 0.60
    p72 = evaluate_pose(anim, POSE_LANDING, 0.72)
    assert p72["wing_flare"] == pytest.approx(0.0, abs=1e-9) and p72["wing_fold"] == pytest.approx(0.8, abs=0.01)
    stand = evaluate_pose(anim, POSE_STANDING, 1.0, 0.0)
    end = evaluate_pose(anim, POSE_LANDING, 1.0)
    for k in POSE_KEYS:
        assert end[k] == pytest.approx(stand[k], abs=1e-9), k


def test_pose_continuity_and_visor_forward(anim):
    """Curve senza scatti e visiera argentata sempre orizzontale (casco = -busto)."""
    stand = evaluate_pose(anim, POSE_STANDING, 1.0, 0.0)
    fly = evaluate_pose(anim, POSE_FLYING, 1.0)
    for pose, start, finish in ((POSE_LAUNCHING, stand, fly), (POSE_LANDING, fly, stand)):
        first = evaluate_pose(anim, pose, 0.0)
        for k in POSE_KEYS:
            assert first[k] == pytest.approx(start[k], abs=1e-9), (pose, k)
        prev = first
        for i in range(1, 401):
            cur = evaluate_pose(anim, pose, i / 400.0)
            assert cur["helmet_pitch"] + cur["body_pitch"] == pytest.approx(0.0, abs=1e-12)
            for k in POSE_KEYS:
                assert abs(cur[k] - prev[k]) < 0.035, (pose, k, i)
            prev = cur
        last = evaluate_pose(anim, pose, 1.0)
        for k in POSE_KEYS:
            assert last[k] == pytest.approx(finish[k], abs=1e-9), (pose, k)


def test_pose_clamping(anim):
    for pose in (POSE_STANDING, POSE_LAUNCHING, POSE_FLYING, POSE_LANDING):
        assert evaluate_pose(anim, pose, -5.0) == evaluate_pose(anim, pose, 0.0)
        assert evaluate_pose(anim, pose, 9.0) == evaluate_pose(anim, pose, 1.0)
        nan_pose = evaluate_pose(anim, pose, float("nan"))
        assert all(math.isfinite(nan_pose[k]) for k in POSE_KEYS)
    for table in ("launch", "landing"):
        assert all(0.0 <= v <= 1.1 for _, v in anim[table]["leg_bend"])


def test_player_rig_source():
    text = read("src/player_controller.gd")
    assert 'const PilotAnimatorScript := preload("res://src/pilot_animator.gd")' in text
    assert "var animator: PilotAnimatorScript = PilotAnimatorScript.new()" in text
    assert "var last_pose: Dictionary = {}" in text
    assert "func dock_at(station: Node3D, instant: bool = false) -> void:" in text
    for name in ('"BodyRig"', '"Leg" + suffix', '"Knee" + suffix', '"ArmRight" if side > 0.0 else "ArmLeft"'):
        assert name in text, name
    dock = func_body(text, "dock_at")
    assert "animator.reset_standing()" in dock and "animator.start_landing()" in dock
    assert "_apply_pose(last_pose)" in dock and "animator.step(0.0)" in dock
    launch = func_body(text, "launch")
    assert "state = FlightState.FLYING" in launch and "animator.start_launch()" in launch
    assert "dock_at(station, true)" in func_body(text, "respawn")
    assert "last_pose = animator.step(delta)" in func_body(text, "_physics_process")
    assert '"pose_state": animator.pose' in text and '"pose_progress": animator.progress' in text
    for build in ("_build_suit", "_build_helmet", "_build_wing", "_build_flatpack_engine"):
        assert "_body_pivot.add_child(" in func_body(text, build), build
    assert "_visual_root.add_child(_balloon_root)" in func_body(text, "_build_balloon")
    apply_pose = func_body(text, "_apply_pose")
    assert "_body_pivot.rotation = Vector3(body_pitch, 0.0, 0.0)" in apply_pose
    assert '"helmet_pitch"' in apply_pose


def test_main_spawns_standing():
    assert 'player.call("dock_at", spawn, true)' in read("src/main.gd")


# --------------------------------------------------------------------------------
# 11. Fisica di volo verosimile: polare con AoA, stallo, salita, planata, picchiata
# --------------------------------------------------------------------------------

def fly_fixed(data, atmo_c, c, alt, pitch, throttle, seconds, v0=(0.0, 0.0, -30.0)):
    """Assetto fisso a quota fissa: ritorna (v, airspeed, vy_min dopo 1 s, stallo AoA visto)."""
    a = Atmosphere(data, atmo_c)
    atmo = a.sample(alt)
    v, dt = v0, 1.0 / 60.0
    vy_min, stalled_seen = float("inf"), False
    for i in range(int(seconds / dt)):
        r = physics_step(c, v, pitch, atmo, throttle, False, dt)
        v = r["velocity"]
        stalled_seen = stalled_seen or r["is_stalled_aoa"]
        if i >= 60:
            vy_min = min(vy_min, v[1])
    wind = (atmo["wind_speed_ms"] * c["WIND_DRIFT_SCALE"], 0.0, 0.0)
    return v, vlen(vsub(v, wind)), vy_min, stalled_seen


def test_flight_physics_source():
    text = read("src/flight_physics.gd")
    code = strip_comments(text)
    assert "ALIGN_RATE" not in code and "LIFT_COEFF" not in code, "rimuovere il vecchio allineamento speed-preserving"
    assert "static func lift_drag_coeffs(aoa_rad: float) -> Vector2" in text
    body = func_body(text, "compute_step")
    assert "right.cross(v_air)" in body, "portanza perpendicolare a v_air"
    assert '"aoa_deg"' in body and '"is_stalled_aoa"' in body
    assert "atan2(-v_up, maxf(v_fwd, 0.5))" in body


def test_flight_aero_constants(phys_c):
    c = phys_c
    assert c["WING_AREA_OVER_MASS"] == 0.036
    assert (c["CL_ZERO"], c["CL_SLOPE"], c["CL_MAX"]) == (0.38, 3.2, 1.45)
    assert c["STALL_AOA_RAD"] == 0.34 and c["STALL_BLEND_RAD"] == 0.45
    assert c["INDUCED_DRAG_K"] == 0.072 and c["STALL_DRAG_EXTRA"] == 0.42
    assert c["SIDE_DRAG_COEFF"] == 0.45 and c["MAX_LIFT_ACCEL"] == 16.0 and c["BASE_LINEAR_DRAG"] == 0.015
    assert c["THRUST_MAX_ACCEL"] == 4.5 and c["THRUST_DENSITY_REF"] == 0.45 and c["THRUST_FACTOR_MAX"] == 1.15
    # Spinta strettamente sub-gravitazionale: niente decollo/salita verticale da razzo.
    assert c["THRUST_MAX_ACCEL"] * c["THRUST_FACTOR_MAX"] == pytest.approx(5.175)
    assert c["THRUST_MAX_ACCEL"] * c["THRUST_FACTOR_MAX"] < c["VENUS_GRAVITY"]
    # A 61.5 km (rho ~0.392) la spinta sale di circa +31% rispetto alla vecchia taratura (4.2 / 0.55).
    new_t = c["THRUST_MAX_ACCEL"] * clamp(0.392 / c["THRUST_DENSITY_REF"], c["THRUST_FACTOR_MIN"], c["THRUST_FACTOR_MAX"])
    old_t = 4.2 * clamp(0.392 / 0.55, c["THRUST_FACTOR_MIN"], c["THRUST_FACTOR_MAX"])
    assert new_t == pytest.approx(3.92, abs=0.01) and new_t / old_t == pytest.approx(1.31, abs=0.01)
    # A 66 km (rho 0.185) il motore resta sotto meta' gravita'.
    assert c["THRUST_MAX_ACCEL"] * (0.185 / c["THRUST_DENSITY_REF"]) == pytest.approx(1.85, abs=0.01)
    assert c["THRUST_MAX_ACCEL"] * (0.185 / c["THRUST_DENSITY_REF"]) < c["VENUS_GRAVITY"] * 0.5


def test_polar_continuity_and_stall(phys_c):
    c = phys_c
    cl0, cd0 = lift_drag_coeffs(c, 0.0)
    assert cl0 == pytest.approx(c["CL_ZERO"])
    assert cd0 == pytest.approx(c["CD_ZERO"] + c["INDUCED_DRAG_K"] * cl0 * cl0)
    prev = lift_drag_coeffs(c, -math.pi)
    for i in range(1, 4001):
        a = -math.pi + 2.0 * math.pi * i / 4000.0
        cur = lift_drag_coeffs(c, a)
        assert all(math.isfinite(x) for x in cur)
        assert abs(cur[0] - prev[0]) < 0.03 and abs(cur[1] - prev[1]) < 0.03, a
        assert cur[1] >= c["CD_ZERO"] - 1e-9 and abs(cur[0]) <= c["CL_MAX"] + 1e-9
        prev = cur
    edge = lift_drag_coeffs(c, c["STALL_AOA_RAD"])
    deep = lift_drag_coeffs(c, c["STALL_AOA_RAD"] + 0.6)
    assert deep[0] < edge[0] * 0.75 and deep[1] > edge[1] + 0.3
    assert lift_drag_coeffs(c, float("nan")) == lift_drag_coeffs(c, 0.0)


def test_level_flight_lift_about_g(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    r = physics_step(phys_c, (0.0, 0.0, -30.0), 0.0, a.sample(52.0), 0.0, False, 0.016)
    assert abs(r["lift_force"] - phys_c["VENUS_GRAVITY"]) < 1.5
    assert abs(r["aoa_deg"]) < 0.01 and not r["is_stalled_aoa"]


def test_lift_adds_no_energy(phys_c):
    """Senza motore: dE/dt = v . a_aero <= 0 per ogni assetto (portanza perpendicolare a v_air)."""
    g = phys_c["VENUS_GRAVITY"]
    h = 0.01
    for rho in (0.45, 1.35, 2.73):
        atmo = {"density_kg_m3": rho, "alt_km": 52.0, "wind_speed_ms": 0.0}
        for pitch in (-60.0, -10.0, 0.0, 8.0, 25.0, 60.0):
            for v in ((0.0, 0.0, -30.0), (4.0, -6.0, -22.0), (-3.0, 9.0, -15.0), (0.0, -20.0, -5.0), (12.0, 0.0, 0.0)):
                nv = physics_step(phys_c, v, pitch, atmo, 0.0, False, h)["velocity"]
                acc = vadd(vmul(vsub(nv, v), 1.0 / h), (0.0, g, 0.0))
                assert vdot(v, acc) <= 1e-6, (rho, pitch, v)
    # Lungo il flusso agisce solo la resistenza: la portanza non ha componente lungo v_air.
    for rho in (0.45, 1.35, 2.73):
        atmo = {"density_kg_m3": rho, "alt_km": 52.0, "wind_speed_ms": 0.0}
        for pitch in (-30.0, -6.0, -3.0, 0.0, 4.0, 12.0, 40.0):
            for v in ((0.0, 0.0, -30.0), (0.0, 2.0, -30.0), (0.0, -6.0, -22.0), (0.0, 9.0, -15.0), (0.0, -20.0, -5.0)):
                r = physics_step(phys_c, v, pitch, atmo, 0.0, False, h)
                acc = vadd(vmul(vsub(r["velocity"], v), 1.0 / h), (0.0, g, 0.0))
                speed = vlen(v)
                cd = lift_drag_coeffs(phys_c, math.radians(r["aoa_deg"]))[1]
                drag = 0.5 * rho * speed * speed * phys_c["WING_AREA_OVER_MASS"] * cd + phys_c["BASE_LINEAR_DRAG"] * speed
                assert vdot(acc, vmul(v, 1.0 / speed)) == pytest.approx(-drag, abs=1e-6), (rho, pitch, v)


def test_zero_airspeed_fallback(phys_c):
    r = physics_step(phys_c, (0.0, 0.0, 0.0), 30.0, {"density_kg_m3": 1.3, "alt_km": 52.0, "wind_speed_ms": 0.0}, 1.0, False, 0.016)
    assert all(math.isfinite(x) for x in r["velocity"])
    assert r["aoa_deg"] == 0.0 and not r["is_stalled_aoa"]


def test_realistic_climb_at_52km(data, atmo_c, phys_c):
    v, _, _, _ = fly_fixed(data, atmo_c, phys_c, 52.0, 12.0, 1.0, 15.0)
    assert 1.5 <= v[1] <= 11.0, v
    v20, _, _, _ = fly_fixed(data, atmo_c, phys_c, 52.0, 20.0, 1.0, 30.0)
    assert v20[1] < 12.0


@pytest.mark.parametrize("pitch", [50.0, 60.0])
def test_steep_climb_stalls_and_sinks(data, atmo_c, phys_c, pitch):
    _, airspeed, vy_min, stalled_seen = fly_fixed(data, atmo_c, phys_c, 52.0, pitch, 1.0, 12.0)
    assert stalled_seen, "stallo aerodinamico atteso"
    assert vy_min < 0.0, "vy deve diventare negativa entro 12 s"
    assert airspeed < 30.0


def test_engine_off_glide(data, atmo_c, phys_c):
    v, airspeed, _, stalled_seen = fly_fixed(data, atmo_c, phys_c, 52.0, -4.0, 0.0, 60.0)
    assert -7.0 <= v[1] <= -1.2, v
    assert airspeed / abs(v[1]) >= 4.0
    assert not stalled_seen


def test_dive_terminal_speed_depends_on_density(data, atmo_c, phys_c):
    a = Atmosphere(data, atmo_c)
    assert a.sample(45.0)["density_kg_m3"] == pytest.approx(2.73)
    assert a.sample(60.0)["density_kg_m3"] == pytest.approx(0.47)
    _, s45, _, _ = fly_fixed(data, atmo_c, phys_c, 45.0, -60.0, 0.0, 60.0)
    _, s60, _, _ = fly_fixed(data, atmo_c, phys_c, 60.0, -60.0, 0.0, 60.0)
    assert s45 > 30.0, "la picchiata accelera oltre la crociera"
    assert s60 - s45 >= 12.0, (s45, s60)


def test_player_stall_recovery_and_telemetry():
    c = gd_constants("src/player_controller.gd")
    assert c["LAUNCH_SPEED"] == 22.0 and c["LAUNCH_LIFT"] == 3.5
    text = read("src/player_controller.gd")
    assert re.search(r"@export var pitch_rate: float = 1\.15", text)
    body = func_body(text, "_process_flying")
    assert '"is_stalled_aoa"' in body and "not balloon_active" in body
    assert "STALL_RECOVERY_PITCH_RATE" in body and "STALL_RECOVERY_NOSE_Y" in body
    assert c["STALL_RECOVERY_PITCH_RATE"] == 0.55 and c["STALL_RECOVERY_NOSE_Y"] == -0.15
    tele = func_body(text, "_emit_telemetry")
    assert '"aoa_deg"' in tele and '"is_stalled_aoa"' in tele


def test_hud_aoa_and_stall_alarm_source():
    text = read("src/hud_controller.gd")
    alarms = func_body(text, "_update_alarms")
    assert "AERODYNAMIC STALL - lower the nose" in alarms
    assert re.search(r"elif state == STATE_FLYING and bool\(data\.get\(\"is_stalled_aoa\", false\)\)", alarms)
    # L'angolo d'attacco ora e' sul cruscotto grafico (barra AoA con soglia di stallo).
    dash = read("src/cockpit_dashboard.gd")
    assert 'aoa_deg = _num(data.get("aoa_deg", 0.0), 0.0)' in dash
    assert "FlightInstrumentsScript.STALL_AOA_DEG" in func_body(dash, "_draw_vario_aoa")


# --------------------------------------------------------------------------------
# 12. Ecosistema di Venere: wild floaters (singoli e branchi) e mandrie di trawlers
# --------------------------------------------------------------------------------

@pytest.fixture(scope="module")
def eco_c():
    return gd_constants("src/ecosystem_model.gd")


def eco_wind(layers, alt, c):
    """Replica di EcosystemModel.sample_wind_speed_ms."""
    pts = sorted((l["alt_km"], l["wind_speed_ms"]) for l in layers
                 if isinstance(l, dict) and isinstance(l.get("alt_km"), (int, float)) and isinstance(l.get("wind_speed_ms"), (int, float)))
    if not pts or not math.isfinite(alt):
        return c["DEFAULT_WIND_SPEED_MS"]
    if alt <= pts[0][0]:
        return pts[0][1]
    if alt >= pts[-1][0]:
        return pts[-1][1]
    for (a0, w0), (a1, w1) in zip(pts, pts[1:]):
        if alt <= a1:
            return w0 if a1 <= a0 else w0 + (w1 - w0) * (alt - a0) / (a1 - a0)
    return pts[-1][1]


def eco_drift_vx(kind, wind, c):
    if not math.isfinite(wind):
        wind = c["DEFAULT_WIND_SPEED_MS"]
    k = c["WIND_COUPLING_TRAWLER"] if kind == "trawler" else c["WIND_COUPLING_FLOATER"]
    return max(wind, 0.0) * c["WIND_DRIFT_SCALE"] * k


# Replica di EcosystemModel.DEFAULT_LAYERS (vento per quota se "layers" manca).
DEFAULT_LAYERS = [{"alt_km": a, "wind_speed_ms": w} for a, w in
                  ((40.0, 45.0), (45.0, 55.0), (50.0, 65.0), (55.0, 75.0), (60.0, 90.0), (65.0, 100.0), (70.0, 108.0))]


def eco_organisms(data, c):
    """Replica di EcosystemModel._load: lista piatta di organismi normalizzati."""
    eco = data["ecosystem"]
    layers = data.get("layers") or DEFAULT_LAYERS
    out = []
    gi = 0

    def make(src, kind, gid, mi, gi, center, offset, radius, name, oid):
        r = clamp(radius, c["MIN_RADIUS_M"], c["MAX_RADIUS_M"])
        gp = gi * c["GROUP_PHASE_STEP"]
        ratio = c["TRAWLER_DOME_RATIO"] if kind == "trawler" else c["DOME_HEIGHT_RATIO"]
        wind = eco_wind(layers, src["alt_km"], c)
        return {"id": oid, "name": name, "kind": kind, "group_id": gid, "radius_m": r,
                "wind_speed_ms": wind, "wind_vx": eco_drift_vx(kind, wind, c),
                "base_center": center, "member_offset": offset,
                "drift_radius_m": clamp(src["drift_radius_m"], 0.0, c["MAX_DRIFT_RADIUS_M"]),
                "drift_speed_ms": clamp(src["drift_speed_ms"], 0.0, c["MAX_DRIFT_SPEED_MS"]),
                "group_phase": gp,
                "bob_amp": clamp(r * c["BOB_AMP_RATIO"], c["BOB_AMP_MIN"], c["BOB_AMP_MAX"]),
                "bob_speed": c["BOB_SPEED_BASE"] + c["BOB_SPEED_STEP"] * (mi % 3),
                "bob_phase": mi * c["MEMBER_BOB_PHASE_STEP"] + gp * 0.5,
                "crown_top_y": r * ratio}

    def wy(alt):
        return (alt - c["ALTITUDE_MIN_KM"]) * c["WORLD_Y_PER_KM"]

    for s in eco["solo_floaters"]:
        center = (s["pos_xz"][0], wy(s["alt_km"]), s["pos_xz"][1])
        out.append(make(s, "wild_floater", "", 0, gi, center, (0.0, 0.0, 0.0), s["radius_m"], s["name"], s["id"]))
        gi += 1
    for key, kind in (("floater_flocks", "wild_floater"), ("trawler_groups", "trawler")):
        for g in eco[key]:
            center = (g["center_xz"][0], wy(g["alt_km"]), g["center_xz"][1])
            for mi, m in enumerate(g["members"]):
                out.append(make(g, kind, g["id"], mi, gi, center, tuple(m["offset"]), m["radius_m"],
                                "%s %d" % (g["name"], mi + 1), "%s_%d" % (g["id"], mi)))
            gi += 1
    return out


def eco_kin(c, o):
    R, spd = max(o["drift_radius_m"], 0.0), max(o["drift_speed_ms"], 0.0)
    w = spd / R if R > 0.01 else 0.0
    vx = o["wind_vx"]
    gust = min(R * 0.25, vx * c["WIND_GUST_RATIO"] / w) if w > 0.0001 else 0.0
    return w, vx, gust, R * c["DRIFT_Z_MEANDER"]


def eco_position(c, o, t):
    if not math.isfinite(t):
        t = 0.0
    w, vx, gust, rz = eco_kin(c, o)
    a = t * w + o["group_phase"]
    bob = math.sin(t * o["bob_speed"] + o["bob_phase"]) * o["bob_amp"]
    drift = (t * vx + math.sin(a) * gust, bob, math.cos(a) * rz)
    return vadd(vadd(o["base_center"], o["member_offset"]), drift)


def eco_velocity(c, o, t):
    if not math.isfinite(t):
        t = 0.0
    w, vx, gust, rz = eco_kin(c, o)
    a = t * w + o["group_phase"]
    bs = o["bob_speed"]
    return (vx + math.cos(a) * w * gust, math.cos(t * bs + o["bob_phase"]) * bs * o["bob_amp"], -math.sin(a) * w * rz)


def eco_wrap_shift(c, x):
    if not math.isfinite(x):
        x = 0.0
    return math.floor((x - c["CORRIDOR_X_MIN"]) / c["CORRIDOR_SPAN_M"]) * c["CORRIDOR_SPAN_M"]


def eco_wrapped(c, o, t):
    p = eco_position(c, o, t)
    return (p[0] - eco_wrap_shift(c, p[0] - o["member_offset"][0]), p[1], p[2])


def test_ecosystem_json_schema(data):
    eco = data["ecosystem"]
    assert set(eco) >= {"solo_floaters", "floater_flocks", "trawler_groups"}
    for key in ("layers", "habitats", "weather_cells", "constants"):
        assert key in data, key
    ids = set()
    for s in eco["solo_floaters"]:
        assert set(s) >= {"id", "name", "alt_km", "pos_xz", "radius_m", "drift_radius_m", "drift_speed_ms"}
        assert 48.0 <= s["alt_km"] <= 61.5 and len(s["pos_xz"]) == 2
        ids.add(s["id"])
    for g in eco["floater_flocks"]:
        assert 48.0 <= g["alt_km"] <= 59.0
    for g in eco["trawler_groups"]:
        assert 45.6 <= g["alt_km"] <= 48.5 or 50.5 <= g["alt_km"] <= 52.5, g["id"]
    for g in eco["floater_flocks"] + eco["trawler_groups"]:
        assert set(g) >= {"id", "name", "alt_km", "center_xz", "drift_radius_m", "drift_speed_ms", "members"}
        for m in g["members"]:
            assert len(m["offset"]) == 3 and m["radius_m"] > 0.0
        ids.add(g["id"])
    assert len(ids) == len(eco["solo_floaters"]) + len(eco["floater_flocks"]) + len(eco["trawler_groups"]), "id duplicati"


def test_ecosystem_composition(data):
    eco = data["ecosystem"]
    solo = [s["radius_m"] for s in eco["solo_floaters"]]
    assert len(solo) >= 3 and min(solo) <= 6.0 and max(solo) >= 20.0
    assert len(eco["floater_flocks"]) >= 2
    for g in eco["floater_flocks"]:
        r = [m["radius_m"] for m in g["members"]]
        assert len(r) >= 4 and min(r) <= 6.0 and max(r) >= 15.0, g["id"]
    assert len(eco["trawler_groups"]) >= 2
    for g in eco["trawler_groups"]:
        r = [m["radius_m"] for m in g["members"]]
        assert len(r) >= 3 and min(r) >= 10.0, g["id"]


def test_ecosystem_clear_of_habitat_pads(data, atmo_c, eco_c):
    orgs = eco_organisms(data, eco_c)
    pads = [(h["pos_xz"][0], (h["alt_km"] - atmo_c["ALTITUDE_MIN_KM"]) * atmo_c["WORLD_Y_PER_KM"], h["pos_xz"][1])
            for h in data["habitats"]]
    for o in orgs:
        center = vadd(o["base_center"], o["member_offset"])
        for pad in pads:
            assert math.dist(center, pad) >= 35.0, o["id"]
            # Piu' giri del corridoio del vento (0..1200 s).
            worst = min(math.dist(eco_wrapped(eco_c, o, i * 1.0), pad) for i in range(1201)) - o["radius_m"]
            assert worst >= 35.0, (o["id"], worst)


def test_ecosystem_organisms_do_not_collide(data, eco_c):
    orgs = eco_organisms(data, eco_c)
    for i in range(0, 2401):  # 0..1200 s
        t = i * 0.5
        pos = [eco_wrapped(eco_c, o, t) for o in orgs]
        for a in range(len(orgs)):
            for b in range(a + 1, len(orgs)):
                gap = math.dist(pos[a], pos[b]) - orgs[a]["radius_m"] - orgs[b]["radius_m"]
                assert gap > 2.0, (orgs[a]["id"], orgs[b]["id"], t)


def test_ecosystem_model_constants(eco_c):
    c = eco_c
    assert (c["MIN_RADIUS_M"], c["MAX_RADIUS_M"]) == (4.0, 30.0)
    assert (c["DOME_HEIGHT_RATIO"], c["TRAWLER_DOME_RATIO"]) == (0.52, 0.58)
    assert c["CROWN_DOCK_HEIGHT"] == gd_constants("src/habitat_station.gd")["DOCK_HEIGHT"] == 1.4
    assert (c["WORLD_Y_PER_KM"], c["ALTITUDE_MIN_KM"]) == (40.0, 40.0)
    assert "DRIFT_X_STRETCH" not in c and "DRIFT_Z_SQUASH" not in c, "vecchia ellisse chiusa rimossa"
    assert c["WIND_DRIFT_SCALE"] == gd_constants("src/flight_physics.gd")["WIND_DRIFT_SCALE"] == 0.12
    assert (c["WIND_COUPLING_FLOATER"], c["WIND_COUPLING_TRAWLER"]) == (0.90, 0.65)
    assert (c["DEFAULT_WIND_SPEED_MS"], c["WIND_GUST_RATIO"], c["DRIFT_Z_MEANDER"]) == (65.0, 0.14, 0.20)
    assert (c["CORRIDOR_X_MIN"], c["CORRIDOR_X_MAX"], c["CORRIDOR_SPAN_M"]) == (-3200.0, 3200.0, 6400.0)
    assert c["CORRIDOR_X_MAX"] - c["CORRIDOR_X_MIN"] == c["CORRIDOR_SPAN_M"]


def test_ecosystem_source_contract():
    text = read("src/ecosystem_model.gd")
    for sig in ("func load_from_dict(data: Dictionary) -> void",
                'func load_from_file(path: String = "res://data/venus_atmosphere.json") -> Error',
                "static func crown_top_y(kind: String, radius_m: float) -> float",
                "static func refuel_profile_for_kind(kind: String) -> Dictionary",
                "static func compute_position(spec: Dictionary, time_s: float) -> Vector3",
                "static func compute_velocity(spec: Dictionary, time_s: float) -> Vector3",
                "static func sample_wind_speed_ms(layers: Array, alt_km: float) -> float",
                "static func wind_drift_vx(kind: String, wind_speed_ms: float) -> float",
                "static func corridor_wrap_shift(x: float) -> float",
                "static func compute_wrapped_position(spec: Dictionary, time_s: float) -> Vector3"):
        assert sig in text, sig
    assert '"wind_speed_ms": wind' in text and '"wind_vx": wind_drift_vx(kind, wind)' in text
    assert 'data.get("layers", [])' in func_body(text, "load_from_dict")
    assert "DEFAULT_ECOSYSTEM" in text and "randf" not in text and "randi" not in text
    assert re.search(r'const PROFILE_WILD_FLOATER: Dictionary = \{"energy": 0\.0, "oxygen": 0\.6, "balloon_gas": 0\.45, "cooling": 0\.5, "acid_repair": 0\.0, "wing_repair": 0\.0\}', text)
    assert re.search(r'const PROFILE_TRAWLER: Dictionary = \{"energy": 0\.65, "oxygen": 0\.85, "balloon_gas": 0\.85, "cooling": 0\.8, "acid_repair": 0\.6, "wing_repair": 0\.0\}', text)


def test_ecosystem_drift_continuous_and_cohesive(data, eco_c):
    orgs = eco_organisms(data, eco_c)
    dt = 0.05
    for o in orgs:
        prev = eco_position(eco_c, o, 0.0)
        vmax = o["wind_vx"] * (1.0 + eco_c["WIND_GUST_RATIO"]) + o["drift_speed_ms"] + 1.0
        for i in range(1, 2400):
            t = i * dt
            p = eco_position(eco_c, o, t)
            assert math.dist(p, prev) <= vmax * dt, o["id"]
            prev = p
        for t in (3.0, 47.0, 311.0):
            fd = vmul(vsub(eco_position(eco_c, o, t + 1e-4), eco_position(eco_c, o, t - 1e-4)), 1.0 / 2e-4)
            assert math.dist(fd, eco_velocity(eco_c, o, t)) < 1e-4
        for bad in (float("nan"), float("inf"), float("-inf")):
            assert all(math.isfinite(x) for x in eco_position(eco_c, o, bad))
    groups = {}
    for o in orgs:
        if o["group_id"]:
            groups.setdefault(o["group_id"], []).append(o)
    assert len(groups) >= 4
    for gid, members in groups.items():
        def mean_d(t):
            ps = [eco_wrapped(eco_c, m, t) for m in members]
            d = [math.dist(ps[i], ps[j]) for i in range(len(ps)) for j in range(i + 1, len(ps))]
            return sum(d) / len(d)
        d0 = mean_d(0.0)
        assert max(abs(mean_d(t * 5.0) - d0) for t in range(121)) < 3.0, gid
        # Ricircolo all'unisono: stesso shift per tutti i membri.
        for i in range(601):
            shifts = {round(eco_position(eco_c, m, float(i))[0] - eco_wrapped(eco_c, m, float(i))[0], 6) for m in members}
            assert len(shifts) == 1, (gid, i)


def test_crown_geometry(data, eco_c):
    for o in eco_organisms(data, eco_c):
        ratio = eco_c["TRAWLER_DOME_RATIO"] if o["kind"] == "trawler" else eco_c["DOME_HEIGHT_RATIO"]
        assert o["crown_top_y"] == pytest.approx(o["radius_m"] * ratio)
    text = read("src/floating_organism.gd")
    dock = func_body(text, "get_dock_position")
    assert "crown_top_y + EcosystemModelScript.CROWN_DOCK_HEIGHT" in dock
    crown = func_body(text, "_build_crown_dock")
    assert 'body.name = "CrownBody"' in crown and 'dock_area.name = "DockArea"' in crown
    assert "clampf(radius_m * 0.72, 3.0, 18.0)" in crown
    assert "maxf(radius_m * 0.85, DOCK_ZONE_MIN_RADIUS)" in crown
    assert "dock_area.monitoring = true" in crown and "dock_area.monitorable = false" in crown
    c = gd_constants("src/floating_organism.gd")
    assert (c["DOCK_ZONE_BELOW"], c["DOCK_ZONE_ABOVE"], c["DOCK_ZONE_MIN_RADIUS"]) == (1.0, 9.0, 6.5)
    dome = func_body(text, "_add_dome")
    assert "dome.height = crown_top_y" in dome and "dome.is_hemisphere = true" in dome, "calotta con sommita' a crown_top_y"
    assert '"CrownRing"' in text and "_build_trawler" in text and "_build_wild_floater" in text
    for sig in ("signal pilot_entered_pad(station: Node3D, body: Node3D)",
                "signal pilot_exited_pad(station: Node3D, body: Node3D)",
                "func configure(spec: Dictionary, weather_system: WeatherSystemScript = null) -> void",
                "func get_dock_position() -> Vector3", "func get_beacon_position() -> Vector3",
                "func get_refuel_profile() -> Dictionary", "func get_drift_velocity() -> Vector3",
                "var is_safe_respawn: bool = false"):
        assert sig in text, sig


@pytest.mark.parametrize("kind,expect", [
    ("wild_floater", {"energy": 0.0, "oxygen": 0.6, "balloon_gas": 0.45, "cooling": 0.5, "acid_repair": 0.0, "wing_repair": 0.0}),
    ("trawler", {"energy": 0.65, "oxygen": 0.85, "balloon_gas": 0.85, "cooling": 0.8, "acid_repair": 0.6, "wing_repair": 0.0}),
])
def test_refuel_profiles_on_suit(suit_c, kind, expect):
    base, prof = Suit(suit_c), Suit(suit_c)
    for s in (base, prof):
        s.energy, s.oxygen, s.balloon_gas, s.suit_heat, s.acid_wear = 20.0, 30.0, 10.0, 60.0, 50.0
    base.refuel(0.5)
    prof.refuel(0.5, 1.0, expect)
    assert prof.energy - 20.0 == pytest.approx((base.energy - 20.0) * expect["energy"])
    assert prof.oxygen - 30.0 == pytest.approx((base.oxygen - 30.0) * expect["oxygen"])
    assert prof.balloon_gas - 10.0 == pytest.approx((base.balloon_gas - 10.0) * expect["balloon_gas"])
    assert 60.0 - prof.suit_heat == pytest.approx((60.0 - base.suit_heat) * expect["cooling"])
    assert 50.0 - prof.acid_wear == pytest.approx((50.0 - base.acid_wear) * expect["acid_repair"])
    if kind == "wild_floater":
        assert prof.energy == 20.0 and prof.oxygen > 30.0 and prof.balloon_gas > 10.0 and prof.suit_heat < 60.0
    else:
        assert prof.energy > 20.0 and prof.acid_wear < 50.0


def test_refuel_profile_empty_is_baseline(suit_c):
    a, b = Suit(suit_c), Suit(suit_c)
    for s in (a, b):
        s.energy, s.oxygen, s.balloon_gas, s.suit_heat, s.acid_wear = 20.0, 30.0, 10.0, 60.0, 50.0
    a.refuel(0.7)
    b.refuel(0.7, 1.0, {})
    assert (a.energy, a.oxygen, a.balloon_gas, a.suit_heat, a.acid_wear) == (b.energy, b.oxygen, b.balloon_gas, b.suit_heat, b.acid_wear)
    text = read("src/suit_systems.gd")
    assert "func refuel(dt: float, rate_multiplier: float = 1.0, profile: Dictionary = {}) -> void" in text
    for key in ("energy", "oxygen", "balloon_gas", "cooling", "acid_repair"):
        assert '_profile_rate(profile, "%s")' % key in func_body(text, "refuel")


def test_player_organism_docking_source():
    text = read("src/player_controller.gd")
    docked = func_body(text, "_process_docked")
    assert 'has_method("get_refuel_profile")' in docked and "suit.refuel(delta, 1.0, prof)" in docked
    dock = func_body(text, "dock_at")
    assert "is_safe_respawn_station(station)" in dock and "last_station = station" in dock
    safe = func_body(text, "is_safe_respawn_station")
    assert 'station.get("is_safe_respawn")' in safe and "safe == null or bool(safe)" in safe
    launch = func_body(text, "launch")
    assert 'has_method("get_drift_velocity")' in launch
    assert re.search(r"velocity \+= Vector3\(\(drift as Vector3\)\.x, 0\.0, \(drift as Vector3\)\.z\)", launch)
    tele = func_body(text, "_emit_telemetry")
    assert '"docked_kind"' in tele and '"pad_zone_kind"' in tele
    kind = func_body(text, "station_kind")
    assert 'station.get("organism_kind")' in kind and "KIND_HABITAT" in kind


def test_radar_and_hud_organisms_source():
    radar = read("src/radar_minimap.gd")
    sig = re.search(r"func update_radar\((.*?)\)\s*->", radar, re.S).group(1)
    assert re.search(r"organisms: Array = \[\],\s*selected_target: Node3D = null\s*$", sig.strip()), \
        "organisms e poi selected_target devono essere gli ultimi parametri opzionali"
    assert "var last_organism_blips: Array = []" in radar
    body = func_body(radar, "update_radar")
    for key in ('"kind"', '"offset"', '"clamped"', '"radius_m"', '"delta_glyph"', '"color"'):
        assert key in body, key
    draw = func_body(radar, "_draw")
    assert draw.index("last_organism_blips") < draw.index("for b in last_blips"), "organismi disegnati prima degli habitat"
    hud = read("src/hud_controller.gd")
    assert "func setup(player_node: Node3D, camera_node: Camera3D, station_nodes: Array, cells: Array = [], organism_nodes: Array = []) -> void" in hud
    assert "organisms, get_selected_target())" in func_body(hud, "_update_radar")
    alarms = func_body(hud, "_update_alarms")
    assert '"PERCHED ON %s (O2 + gas | no energy) [SPACE/F to jump]"' in alarms
    assert '"DOCKED ON TRAWLER %s (resupply) [SPACE/F to jump]"' in alarms
    assert '"DOCKED - %s (resupply) [SPACE/F to take off]"' in alarms


def test_main_spawns_ecosystem():
    text = read("src/main.gd")
    assert "EcosystemModelScript.new()" in text and "load_from_file(DATA_PATH)" in text
    body = func_body(text, "_spawn_ecosystem")
    assert 'ecosystem_root.name = "Ecosystem"' in body and "FloatingOrganismScript.new()" in body
    assert '"pilot_entered_pad", Callable(player, "on_pad_entered")' in body
    assert '"pilot_exited_pad", Callable(player, "on_pad_exited")' in body
    assert 'hud.call("setup", player, chase_camera, stations, weather.cells, organisms)' in text
    assert 'org.call("configure", spec, weather)' in body


def test_ecosystem_wind_drift_replica(data, eco_c):
    orgs = {o["id"]: o for o in eco_organisms(data, eco_c)}
    for o in orgs.values():
        vxs = [eco_velocity(eco_c, o, i * 0.5)[0] for i in range(1200)]
        assert min(vxs) > 0.0, o["id"]
        if o["kind"] == "trawler":
            assert 4.3 <= o["wind_vx"] <= 5.6, (o["id"], o["wind_vx"])
        else:
            assert 6.7 <= o["wind_vx"] <= 10.0, (o["id"], o["wind_vx"])
    assert orgs["floater_solitaire_haut"]["wind_vx"] > orgs["flock_soufre_profond_0"]["wind_vx"] + 1.0
    assert orgs["floater_jeune_errant"]["wind_vx"] > orgs["herd_st_laurent_temperate_0"]["wind_vx"] + 1.5
    for t in (3.0, 47.0, 311.0):
        for o in orgs.values():
            fd = vmul(vsub(eco_position(eco_c, o, t + 1e-4), eco_position(eco_c, o, t - 1e-4)), 1.0 / 2e-4)
            assert math.dist(fd, eco_velocity(eco_c, o, t)) < 1e-4


@pytest.mark.parametrize("alt,expected", [(30.0, 45.0), (52.5, 70.0), (57.5, 82.5), (80.0, 108.0), (float("nan"), 65.0)])
def test_ecosystem_wind_sampling_replica(data, eco_c, alt, expected):
    assert eco_wind(data["layers"], alt, eco_c) == pytest.approx(expected)
    assert eco_wind([], 52.0, eco_c) == 65.0


@pytest.mark.parametrize("x,shift", [(0.0, 0.0), (3199.0, 0.0), (3201.0, 6400.0), (-3200.0, 0.0), (-3201.0, -6400.0), (9700.0, 12800.0)])
def test_corridor_wrap_replica(eco_c, x, shift):
    assert eco_wrap_shift(eco_c, x) == shift
    assert eco_c["CORRIDOR_X_MIN"] <= x - shift < eco_c["CORRIDOR_X_MAX"]


def test_ecosystem_wind_source():
    text = read("src/ecosystem_model.gd")
    assert "maxf(_finite(wind_speed_ms, DEFAULT_WIND_SPEED_MS), 0.0) * WIND_DRIFT_SCALE * coupling" in text
    assert "floor((_finite(x, 0.0) - CORRIDOR_X_MIN) / CORRIDOR_SPAN_M) * CORRIDOR_SPAN_M" in text
    kin = func_body(text, "_kinematics")
    assert "minf(radius * 0.25, (wind_vx * WIND_GUST_RATIO) / omega) if omega > 0.0001 else 0.0" in kin
    assert '"rz": radius * DRIFT_Z_MEANDER' in kin
    pos = func_body(text, "compute_position")
    assert 'var dx: float = t * k["wind_vx"] + sin(a) * k["rx_gust"]' in pos
    vel = func_body(text, "compute_velocity")
    assert 'k["wind_vx"] + cos(a) * w * k["rx_gust"]' in vel
    wrap = func_body(text, "compute_wrapped_position")
    assert 'pos.x - _vec(spec, "member_offset").x' in wrap and "corridor_wrap_shift(group_x)" in wrap


def wind_trail_angles(c, x, z):
    x = 0.0 if not math.isfinite(x) else x
    z = 0.0 if not math.isfinite(z) else z
    m = c["TENTACLE_TRAIL_MAX"]
    return clamp(z * c["TENTACLE_TRAIL_SCALE"], -m, m), clamp(-x * c["TENTACLE_TRAIL_SCALE"], -m, m)


def test_organism_wind_trail_and_weather_source():
    c = gd_constants("src/floating_organism.gd")
    assert (c["TENTACLE_SWAY"], c["TENTACLE_TRAIL_SCALE"], c["TENTACLE_TRAIL_MAX"]) == (0.14, 0.048, 0.58)
    assert (c["WEATHER_HORIZ_RESPONSE"], c["WEATHER_VERT_RESPONSE"]) == (1.1, 1.0)
    assert (c["WEATHER_MAX_HORIZ_M"], c["WEATHER_MAX_VERT_M"], c["WEATHER_FOLLOW_RATE"]) == (12.0, 10.0, 0.9)
    rx, rz = wind_trail_angles(c, 8.0, 0.0)
    assert rz < -0.25 and rx == 0.0
    # Floater e trawler reali: scia di ~13-25 gradi (trawler piu' lento 4.66 m/s -> 12.8 gradi).
    for vx in (4.66, 8.91):
        assert 12.5 <= math.degrees(-wind_trail_angles(c, vx, 0.0)[1]) <= 25.0, vx
    assert wind_trail_angles(c, 1e6, -1e6) == (-0.58, -0.58)
    assert wind_trail_angles(c, float("nan"), float("inf")) == (0.0, 0.0)
    text = read("src/floating_organism.gd")
    for sig in ("static func wind_trail_angles(drift_xz: Vector2) -> Vector2", "func set_pilot_docked(docked: bool) -> void",
                "var has_docked_pilot: bool = false", "var _wrap_shift_x: float = 0.0",
                'const WeatherSystemScript := preload("res://src/weather_system.gd")'):
        assert sig in text, sig
    mot = func_body(text, "_update_motion") + func_body(text, "_follow_weather")
    for k in ("if not has_docked_pilot:", "EcosystemModelScript.corridor_wrap_shift(raw_pos.x - _member_offset.x)",
              "_weather.sample_flow(base_pos + _weather_offset, alt_km, _time)", "WEATHER_MAX_HORIZ_M",
              "clampf(delta * WEATHER_FOLLOW_RATE, 0.0, 1.0)", "_weather_vel = (_weather_offset - old) / delta"):
        assert k in mot, k
    proc = func_body(text, "_animate_secondary")
    assert "wind_trail_angles(flat)" in proc and "0.8 + flat.length() * 0.12" in proc
    assert "trail.y + cos(ph * 0.7) * TENTACLE_SWAY" in proc
    assert "_animate_secondary()" in func_body(text, "_process")
    assert "_weather_vel" in func_body(text, "get_drift_velocity")


def test_player_relative_dock_speed_source():
    text = read("src/player_controller.gd")
    assert "static func relative_approach_speed(pilot_vel: Vector3, station: Node3D) -> float" in text
    rel = func_body(text, "relative_approach_speed")
    assert 'has_method("get_drift_velocity")' in rel and "(v - (drift as Vector3)).length()" in rel
    assert "relative_approach_speed(pre_slide_vel, pad_zone_station) < DOCK_MAX_SPEED" in func_body(text, "_process_flying")
    assert "relative_approach_speed(velocity, station) < DOCK_MAX_SPEED" in func_body(text, "on_pad_entered")
    assert "velocity.length() < DOCK_MAX_SPEED" not in text
    assert "_set_station_pilot_docked(station, true)" in func_body(text, "dock_at")
    assert "_set_station_pilot_docked(station, false)" in func_body(text, "launch")
    for fn in ("_die", "respawn"):
        assert "_set_station_pilot_docked(current_station, false)" in func_body(text, fn), fn
    # Esempio della SPEC: pilota a 20 m/s e floater a 8 m/s su +X -> 12 m/s < 18.
    assert math.dist((20.0, 0.0, 0.0), (8.0, 0.0, 0.0)) == 12.0 < gd_constants("src/player_controller.gd")["DOCK_MAX_SPEED"]


# --- Quadranti della tuta e collisioni strutturali -----------------------------------

def suit_gauge_layout(c):
    r = c["SUIT_DIAL_RADIUS"]
    centers = [(c["SUIT_COL_LEFT_X"], c["SUIT_ROW1_Y"]), (c["SUIT_COL_RIGHT_X"], c["SUIT_ROW1_Y"]),
               (c["SUIT_COL_LEFT_X"], c["SUIT_ROW2_Y"]), (c["SUIT_COL_RIGHT_X"], c["SUIT_ROW2_Y"])]
    outer = r + c["SUIT_DIAL_BEZEL"]
    return [(x - outer, y - outer, x + outer, y + outer) for x, y in centers]


def _rect_overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def test_suit_gauges_layout():
    c = gd_constants("src/cockpit_dashboard.gd")
    assert (c["SUIT_DIAL_RADIUS"], c["SUIT_ROW1_Y"], c["SUIT_ROW2_Y"]) == (28.0, 339.0, 410.0)
    assert (c["SUIT_COL_LEFT_X"], c["SUIT_COL_RIGHT_X"]) == (84.0, 236.0)
    text = read("src/cockpit_dashboard.gd")
    assert "const BALLOON_PLAQUE_RECT: Rect2 = Rect2(18.0, 452.0, 284.0, 20.0)" in text
    assert "const SUIT_PANEL_RECT: Rect2 = Rect2(10.0, 302.0, 300.0, 174.0)" in text
    plaque = (18.0, 452.0, 302.0, 472.0)
    panel = (10.0, 302.0, 310.0, 476.0)
    rects = suit_gauge_layout(c)
    for r in rects:
        assert r[0] >= panel[0] and r[1] >= panel[1] and r[2] <= panel[2] and r[3] <= panel[3], r
        assert r[1] > 302.0 and not _rect_overlap(r, plaque), r
    for i in range(4):
        for j in range(i + 1, 4):
            assert not _rect_overlap(rects[i], rects[j]), (i, j)
    assert plaque[3] <= 484.0 and panel[3] <= 484.0


def balloon_status(oxygen, stored):
    if stored == stored and stored > 0.0:
        return "BALLOON: ACTIVE +%.0f%% O2" % stored
    if oxygen == oxygen and oxygen >= 16.0:
        return "BALLOON: READY"
    return "BALLOON: LOW O2"


@pytest.mark.parametrize("oxy,stored,text", [(60.0, 15.0, "BALLOON: ACTIVE +15% O2"), (60.0, 0.0, "BALLOON: READY"),
                                             (16.0, 0.0, "BALLOON: READY"), (15.9, 0.0, "BALLOON: LOW O2"),
                                             (float("nan"), float("nan"), "BALLOON: LOW O2")])
def test_balloon_status_text_replica(oxy, stored, text):
    assert balloon_status(oxy, stored) == text


def test_suit_gauge_specs_source():
    body = func_body(read("src/cockpit_dashboard.gd"), "suit_gauge_specs")
    assert "clampf((oxygen + balloon_stored_o2) / 100.0, oxy_ratio, 1.0) if balloon_stored_o2 > 0.0 else 0.0" in body
    assert '"tick_ratio": 0.16' in body and '"tick_ratio": 0.50' in body
    assert "ALERT_RED if energy <= 10.0 else (AMBER if energy < 25.0 else ENERGY_BLUE)" in body
    assert "ALERT_RED if oxygen < 20.0 else OXYGEN_GREEN" in body
    assert "ALERT_RED if suit_heat > 75.0 else (AMBER if suit_heat > 50.0 else OK_GREEN)" in body
    assert "ALERT_RED if acid_wear > 75.0 else ACID_YELLOW" in body
    dial = func_body(read("src/cockpit_dashboard.gd"), "_draw_suit_dial")
    assert "BALLOON_GOLD" in dial and "GAUGE_SWEEP_DEG" in dial and "Color.WHITE" in dial


def rebound(c, pv, ov, n, bio):
    pv = pv if all(math.isfinite(x) for x in pv) else (0.0, 0.0, 0.0)
    ov = ov if all(math.isfinite(x) for x in ov) else (0.0, 0.0, 0.0)
    ln = math.sqrt(sum(x * x for x in n)) if all(math.isfinite(x) for x in n) else 0.0
    n = tuple(x / ln for x in n) if ln > 1e-3 else (0.0, 1.0, 0.0)
    rel = vsub(pv, ov)
    vn = sum(a * b for a, b in zip(rel, n))
    closing = max(-vn, 0.0)
    if closing <= 0.0:
        return pv, 0.0, 0.0
    tang = vsub(rel, vmul(n, vn))
    e = c["RESTITUTION_BIO"] if bio else c["RESTITUTION_RIGID"]
    out = vadd(vmul(tang, c["TANGENT_RETENTION"]), vmul(n, max(closing * e, c["IMPACT_MIN_PUSH_MS"])))
    return vadd(ov, out), closing, closing * (c["IMPACT_BIO_MULT"] if bio else 1.0)


def test_collision_rebound_replica():
    c = gd_constants("src/player_controller.gd")
    assert (c["IMPACT_COOLDOWN_S"], c["RESTITUTION_RIGID"], c["RESTITUTION_BIO"]) == (0.45, 0.35, 0.52)
    assert (c["TANGENT_RETENTION"], c["IMPACT_MIN_PUSH_MS"], c["IMPACT_BIO_MULT"]) == (0.72, 3.5, 0.65)
    v, cl, eff = rebound(c, (0.0, 0.0, -20.0), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), False)
    assert cl == 20.0 and eff == 20.0 and v[2] == pytest.approx(7.0)
    v, cl, eff = rebound(c, (0.0, 0.0, -20.0), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), True)
    assert eff == pytest.approx(13.0) and v[2] == pytest.approx(10.4)
    v, cl, eff = rebound(c, (10.0, 0.0, -2.0), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), False)
    assert v == pytest.approx((7.2, 0.0, 3.5))
    v, cl, eff = rebound(c, (8.0, 0.0, 0.0), (8.0, 0.0, 0.0), (-1.0, 0.0, 0.0), True)
    assert cl == 0.0 and v == (8.0, 0.0, 0.0)
    v, cl, eff = rebound(c, (float("nan"),) * 3, (float("inf"),) * 3, (float("nan"),) * 3, True)
    assert all(math.isfinite(x) for x in v) and math.isfinite(eff)
    text = read("src/player_controller.gd")
    assert "static func compute_collision_rebound(pilot_vel: Vector3, obstacle_vel: Vector3, normal: Vector3, is_biological: bool) -> Dictionary" in text
    assert "signal collided(impact_speed: float, severity: float, obstacle_name: String)" in text


def apply_impact(c, suit, speed):
    if suit["status"] != "ALIVE" or speed != speed or speed < c["IMPACT_SAFE_SPEED_MS"]:
        return {"damaged": False, "severity": 0.0, "lethal": False}
    if speed >= c["IMPACT_LETHAL_SPEED_MS"]:
        suit["acid_wear"], suit["status"] = 100.0, "IMPACT"
        return {"damaged": True, "severity": 1.0, "lethal": True}
    sev = clamp((speed - 6.0) / 32.0, 0.0, 1.0)
    lerp = lambda a, b, t: a + (b - a) * t
    suit["acid_wear"] = min(suit["acid_wear"] + lerp(c["IMPACT_WEAR_MIN"], c["IMPACT_WEAR_MAX"], sev), 100.0)
    suit["oxygen"] = max(suit["oxygen"] - lerp(c["IMPACT_O2_LOSS_MIN"], c["IMPACT_O2_LOSS_MAX"], sev), 0.0)
    suit["energy"] = max(suit["energy"] - lerp(c["IMPACT_ENERGY_LOSS_MIN"], c["IMPACT_ENERGY_LOSS_MAX"], sev), 0.0)
    if suit["oxygen"] <= 0.0:
        suit["status"] = "HYPOXIA"
    elif suit["acid_wear"] >= 100.0 and sev >= 0.65:
        suit["status"] = "IMPACT"
    return {"damaged": True, "severity": sev, "lethal": suit["status"] != "ALIVE"}


def test_suit_apply_impact_replica():
    c = gd_constants("src/suit_systems.gd")
    assert (c["IMPACT_SAFE_SPEED_MS"], c["IMPACT_LETHAL_SPEED_MS"]) == (6.0, 38.0)
    assert (c["IMPACT_WEAR_MIN"], c["IMPACT_WEAR_MAX"]) == (8.0, 55.0)
    assert (c["IMPACT_O2_LOSS_MIN"], c["IMPACT_O2_LOSS_MAX"]) == (3.0, 22.0)
    assert (c["IMPACT_ENERGY_LOSS_MIN"], c["IMPACT_ENERGY_LOSS_MAX"]) == (2.0, 15.0)
    fresh = lambda: {"energy": 100.0, "oxygen": 100.0, "acid_wear": 0.0, "status": "ALIVE"}
    s1 = fresh()
    assert not apply_impact(c, s1, 5.9)["damaged"] and s1 == fresh()
    s2 = fresh()
    r = apply_impact(c, s2, 20.0)
    assert r["damaged"] and not r["lethal"] and s2["status"] == "ALIVE"
    assert s2["acid_wear"] > 20.0 and s2["oxygen"] < 100.0 and s2["energy"] < 100.0
    s3 = fresh()
    assert apply_impact(c, s3, 38.0)["lethal"] and s3["status"] == "IMPACT"
    s4 = fresh()
    assert not apply_impact(c, s4, 40.0 * 0.65)["lethal"], "membrana: 40 m/s di chiusura non letali"
    text = read("src/suit_systems.gd")
    assert "func apply_impact(effective_speed_ms: float, wing_hit: bool = false) -> Dictionary" in text
    assert '"IMPACT"' in func_body(text, "status_name")
    assert "Status.IMPACT" in func_body(text, "kill")


def test_impact_audio_hud_main_source():
    a = gd_constants("src/procedural_audio.gd")
    assert (a["IMPACT_DURATION_S"], a["IMPACT_MAX_AMP"]) == (0.22, 0.28)
    assert (a["IMPACT_FREQ_START_HZ"], a["IMPACT_FREQ_END_HZ"]) == (90.0, 42.0) and a["IMPACT_NOISE_CUTOFF_HZ"] <= 300.0
    text = read("src/procedural_audio.gd")
    assert "func trigger_impact(severity: float) -> void" in text and "func is_impact_active() -> bool" in text
    trig = func_body(text, "trigger_impact")
    assert "is_nan(severity) or severity <= 0.0" in trig and "clampf(severity, 0.15, 1.0)" in trig
    assert "impact_envelope(_impact_age) * IMPACT_MAX_AMP * _impact_level" in func_body(text, "synthesize_buffer")
    hud = read("src/hud_controller.gd")
    assert '"IMPACT": "STRUCTURAL IMPACT\\nViolent collision: pressure suit failure."' in hud
    main = read("src/main.gd")
    assert 'player.connect("collided", _on_player_collided)' in main
    assert 'audio.call("trigger_impact", severity)' in func_body(main, "_on_player_collided")


def test_player_collision_flow_source():
    text = read("src/player_controller.gd")
    fly = func_body(text, "_process_flying")
    i_pre, i_slide = fly.index("var pre_slide_vel := velocity"), fly.index("move_and_slide()")
    i_dock, i_col = fly.index("dock_at(pad_zone_station)"), fly.index("_resolve_collisions(pre_slide_vel)")
    assert i_pre < i_slide < i_dock < i_col, "attracco morbido prima degli urti"
    assert "return" in fly[i_dock:i_col]
    res = func_body(text, "_resolve_collisions")
    for k in ("get_slide_collision_count()", "compute_collision_rebound(pre_slide_vel, obstacle_vel, col.get_normal(), bio)",
              "_impact_cooldown > 0.0 or eff < CONTACT_FEEDBACK_SPEED_MS", "eff < SuitSystemsScript.IMPACT_SAFE_SPEED_MS",
              "_impact_cooldown = IMPACT_COOLDOWN_S * CONTACT_COOLDOWN_RATIO",
              "collided.emit(eff, CONTACT_FEEDBACK_SEVERITY, obstacle)", "suit.apply_impact(eff, best_wing_hit)",
              "_impact_cooldown = IMPACT_COOLDOWN_S", "collided.emit(", "hud_message.emit("):
        assert k in res, k
    assert "_impact_cooldown = LAUNCH_IMPACT_COOLDOWN_S" in func_body(text, "launch")
    assert gd_constants("src/player_controller.gd")["LAUNCH_IMPACT_COOLDOWN_S"] == 0.25


# Forme di HullBody degli habitat (replica della SPEC): (tipo, dimensioni, posizione, ruotata su Z).
HULL_SHAPES = {
    "frontier_aerostat": [("capsule", (13.0, 52.0), (-24.0, 26.0, 0.0), True), ("box", (18.0, 5.0, 8.0), (-22.0, 2.0, 0.0), False),
                          ("cylinder", (1.6, 4.5), (-18.0, 16.0, -17.5), True), ("cylinder", (1.6, 4.5), (-18.0, 16.0, 17.5), True),
                          ("box", (6.5, 8.5, 4.0), (5.0, 28.0, 0.0), False)],
    "bio_trawler": [("sphere", (15.0,), (-22.0, 22.0, 0.0), False), ("sphere", (10.5,), (-36.0, 18.0, 14.0), False),
                    ("sphere", (11.5,), (-34.0, 20.0, -15.0), False), ("sphere", (8.0,), (-8.0, 24.0, -10.0), False),
                    ("capsule", (5.8, 20.0), (-22.0, 4.0, 0.0), True)],
    "colony_relay": [("cylinder", (7.5, 11.0), (-26.0, 10.5, 0.0), False), ("sphere", (9.5,), (-26.0, 20.5, 0.0), False)],
    "colony_aerostat": [("capsule", (18.0, 74.0), (-34.0, 30.0, 0.0), True), ("cylinder", (14.5, 10.5), (-34.0, 4.5, 0.0), False),
                        ("cylinder", (2.0, 6.5), (2.0, 24.0, -10.0), True), ("cylinder", (2.0, 6.5), (2.0, 24.0, 10.0), True),
                        ("cylinder", (1.8, 12.0), (-34.0, 52.0, 0.0), False)],
    "colony_spire": [("cylinder", (14.0, 10.0), (-28.0, 34.0, 0.0), False), ("cylinder", (5.5, 28.0), (-28.0, 15.0, 0.0), False),
                     ("box", (10.0, 4.0, 10.0), (-28.0, 2.0, 0.0), False)],
    "colony_catamaran": [("capsule", (10.5, 62.0), (-30.0, 26.0, -17.0), True), ("capsule", (10.5, 62.0), (-30.0, 26.0, 17.0), True),
                         ("box", (16.0, 5.0, 12.0), (-28.0, 3.0, 0.0), False)],
    "colony_observatory": [("sphere", (12.5,), (-30.0, 24.0, 0.0), False), ("cylinder", (7.5, 16.0), (-30.0, 9.0, 0.0), False)],
}


def _inside(kind, dims, local):
    x, y, z = local
    if kind == "sphere":
        return x * x + y * y + z * z <= dims[0] ** 2
    if kind == "box":
        return abs(x) <= dims[0] / 2 and abs(y) <= dims[1] / 2 and abs(z) <= dims[2] / 2
    if kind == "cylinder":
        return x * x + z * z <= dims[0] ** 2 and abs(y) <= dims[1] / 2
    seg = max(dims[1] / 2 - dims[0], 0.0)
    return x * x + (y - clamp(y, -seg, seg)) ** 2 + z * z <= dims[0] ** 2


@pytest.mark.parametrize("style", sorted(HULL_SHAPES))
def test_habitat_hull_keeps_pad_clear(style):
    shapes = HULL_SHAPES[style] + [("box", (8.4, 3.6, 2.2), (0.0, 1.0, -12.2), False)]
    for iy in range(12):
        y = -0.5 + 11.5 * iy / 11
        for ir in range(8):
            r = 10.5 * ir / 7
            for ia in range(32):
                a = 2 * math.pi * ia / 32
                p = (math.cos(a) * r, y, math.sin(a) * r)
                for kind, dims, pos, rotz in shapes:
                    d = vsub(p, pos)
                    if rotz:  # rotazione di 90 gradi su Z: asse locale Y lungo X del mondo
                        d = (d[1], -d[0], d[2])
                    assert not _inside(kind, dims, d), (style, kind, pos, p)


def test_hull_source_unscaled():
    hab = read("src/habitat_station.gd")
    hull = func_body(hab, "_build_hull")
    assert 'hull.name = "HullBody"' in hull and "StaticBody3D.new()" in hull
    for k in ("_capsule_shape(13.0, 52.0)", "_sphere_shape(15.0)", "_cylinder_shape(7.5, 11.0)", "_capsule_shape(18.0, 74.0)",
              "_box_shape(Vector3(8.4, 3.6, 2.2))", "Vector2(pos.x, pos.z).length() - reach > PAD_CLEAR_RADIUS"):
        assert k in hull, k
    org = read("src/floating_organism.gd")
    ohull = func_body(org, "_build_hull")
    assert 'hull.name = "HullBody"' in ohull and "crown_top_y - CROWN_BODY_THICKNESS - 0.05" in ohull
    for k in ("_cyl_shape(r * 0.92, band_h)", "_cyl_shape(r * 0.65, maxf(h * 0.85, 0.8))", "Vector3(0.0, -h * 0.60, 0.0)",
              "sp.radius = r * 0.36", "trawler_gondola_size(r)", "Vector3(0.0, -h * 1.15, 0.0)",
              "minf(r * 0.48, top_limit + h * 0.15 - 0.01)", "cap.height = r * 2.1", "Vector3(0.0, -h * 0.15, 0.0), Vector3(0.0, 0.0, PI * 0.5)"):
        assert k in ohull, k
    for k in ("_box_shape(Vector3(6.5, 8.5, 4.0)), Vector3(5.0, 28.0, 0.0)", "_cylinder_shape(1.8, 12.0), Vector3(-34.0, 52.0, 0.0)"):
        assert k in hull, k
    for body in (hull, func_body(hab, "_add_hull_shape"), ohull, func_body(org, "_add_hull_shape")):
        assert ".scale" not in body, "forme fisiche mai scalate"


# --- Ali da uccello: chiusura col beccheggio, pallone, catena 3D sulle giunzioni ------------

def wing_consts():
    text = read("src/player_controller.gd")
    def arr(name):
        m = re.search(r"const %s: Array = \[([^\]]*)\]" % name, text)
        return [float(x) for x in m.group(1).split(",")]
    return {k: arr(k) for k in ("WING_OPEN_SWEEPS", "WING_OPEN_ARCH", "WING_OPEN_TWIST", "WING_DIVE_SWEEPS",
                                 "WING_DIVE_ARCH", "WING_DIVE_TWIST", "WING_FOLD_SWEEPS", "WING_FOLD_ARCH", "WING_FOLD_TWIST")}


def smooth_mix(t, w):
    return t + (t * t * (3.0 - 2.0 * t) - t) * w


def pitch_closure(c, p):
    if not math.isfinite(p):
        return 0.0
    if p < 0.0:
        return smooth_mix(clamp(-p / abs(c["WING_PITCH_DIVE_FULL_DEG"]), 0.0, 1.0), 0.45)
    if p > c["WING_PITCH_OPEN_HIGH_DEG"]:
        span = max(c["WING_PITCH_CLIMB_FULL_DEG"] - c["WING_PITCH_OPEN_HIGH_DEG"], 1.0)
        return smooth_mix(clamp((p - c["WING_PITCH_OPEN_HIGH_DEG"]) / span, 0.0, 1.0), 0.5)
    return 0.0


def seg_rotations(w, side, fold, c, speed_k=0.0, wave=0.0):
    lerp = lambda a, b, t: a + (b - a) * t
    c, f, sk = clamp(c, 0.0, 1.0), clamp(fold, 0.0, 1.0), clamp(speed_k, 0.0, 1.0)
    out = []
    for i in range(3):
        sy_f = lerp(w["WING_OPEN_SWEEPS"][i], w["WING_DIVE_SWEEPS"][i], c) + 0.08 * sk * (1.0 - c) * (0.4 + 0.3 * i)
        jw = math.sin(wave - i * 0.45) * 0.05 * (0.5 + 0.5 * i) * (1.0 - max(c, f))
        sz_f = lerp(w["WING_OPEN_ARCH"][i], w["WING_DIVE_ARCH"][i], c) + jw
        sx_f = lerp(w["WING_OPEN_TWIST"][i], w["WING_DIVE_TWIST"][i], c)
        sy, sz, sx = lerp(sy_f, w["WING_FOLD_SWEEPS"][i], f), lerp(sz_f, w["WING_FOLD_ARCH"][i], f), lerp(sx_f, w["WING_FOLD_TWIST"][i], f)
        out.append((sx, -side * sy, side * sz))
    return out


def euler_yxz(r):
    """Basis Godot da Euler YXZ: R = Ry * Rx * Rz."""
    x, y, z = r
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]
    mul = lambda a, b: [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return mul(mul(ry, rx), rz)


def wing_chain(w, side, fold, c, spans=(1.35, 1.45, 1.25), wave=0.0):
    pos, pts = (0.0, 0.0, 0.0), []
    for i, rot in enumerate(seg_rotations(w, side, fold, c, 0.0, wave)):
        m = euler_yxz(rot)
        d = (side * spans[i] * 0.95, 0.0, 0.0)
        pos = vadd(pos, tuple(sum(m[r][k] * d[k] for k in range(3)) for r in range(3)))
        pts.append(pos)
    return pts


def test_wing_pose_constants():
    w = wing_consts()
    assert w["WING_OPEN_SWEEPS"] == [0.12, 0.26, 0.42] and w["WING_OPEN_ARCH"] == [0.14, 0.02, -0.07]
    assert w["WING_OPEN_TWIST"] == [0.04, 0.0, -0.04]
    assert w["WING_DIVE_SWEEPS"] == [1.10, 1.32, 1.48] and w["WING_DIVE_ARCH"] == [0.24, -0.08, -0.22]
    assert w["WING_DIVE_TWIST"] == [0.12, -0.06, -0.14]
    assert w["WING_FOLD_SWEEPS"] == [1.45, -1.32, 1.38] and w["WING_FOLD_ARCH"] == [0.20, 0.44, -0.32]
    assert w["WING_FOLD_TWIST"] == [0.35, 0.55, -0.20]
    c = gd_constants("src/player_controller.gd")
    assert (c["WING_PITCH_DIVE_FULL_DEG"], c["WING_PITCH_OPEN_HIGH_DEG"], c["WING_PITCH_CLIMB_FULL_DEG"]) == (-75.0, 45.0, 85.0)
    assert (c["BALLOON_WING_RETRACT_RATE"], c["PITCH_WING_CLOSURE_RATE"]) == (2.2, 5.0)


def test_pitch_wing_closure_replica():
    c = gd_constants("src/player_controller.gd")
    for p in (0.0, 20.0, 45.0):
        assert pitch_closure(c, p) == 0.0
    assert pitch_closure(c, -30.0) > 0.25 and pitch_closure(c, -60.0) > 0.75
    for p in (-75.0, -90.0, 85.0, 90.0):
        assert pitch_closure(c, p) == pytest.approx(1.0)
    assert pitch_closure(c, 65.0) == pytest.approx(0.5)
    for p in (float("nan"), float("inf"), float("-inf")):
        assert pitch_closure(c, p) == 0.0
    dive = [pitch_closure(c, -i * 0.5) for i in range(181)]
    climb = [pitch_closure(c, 45.0 + i * 0.25) for i in range(181)]
    for seq in (dive, climb):
        assert all(b >= a - 1e-12 for a, b in zip(seq, seq[1:])), "monotona"
        assert max(b - a for a, b in zip(seq, seq[1:])) < 0.02, "continua"
    body = func_body(read("src/player_controller.gd"), "pitch_wing_closure")
    assert "lerpf(t, t * t * (3.0 - 2.0 * t), 0.45)" in body and "lerpf(t, t * t * (3.0 - 2.0 * t), 0.5)" in body


def test_wing_segment_rotations_replica():
    w = wing_consts()
    r = seg_rotations(w, 1.0, 0.0, 0.0)
    l = seg_rotations(w, -1.0, 0.0, 0.0)
    assert l[0][1] == pytest.approx(0.12) and r[0][1] == pytest.approx(-0.12)
    for k in range(11):
        cc = k / 10.0
        for wave in (0.0, 1.7):
            rr, ll = seg_rotations(w, 1.0, 0.0, cc, 0.4, wave), seg_rotations(w, -1.0, 0.0, cc, 0.4, wave)
            for i in range(3):
                assert ll[i] == pytest.approx((rr[i][0], -rr[i][1], -rr[i][2]))
                assert -rr[i][1] > 0.0, "mai in avanti"
    folded = seg_rotations(w, 1.0, 1.0, 0.6, 1.0, 2.0)
    for i in range(3):
        assert folded[i] == pytest.approx((w["WING_FOLD_TWIST"][i], -w["WING_FOLD_SWEEPS"][i], w["WING_FOLD_ARCH"][i]))


@pytest.mark.parametrize("fold,closure", [(0.0, 0.0), (0.0, 0.85), (0.0, 1.0), (1.0, 0.0), (0.5, 0.5)])
def test_wing_chain_symmetric_and_backward(fold, closure):
    """Catena 3D: ala sinistra = specchio della destra; con la chiusura la punta va indietro."""
    w = wing_consts()
    right = wing_chain(w, 1.0, fold, closure, wave=0.8)
    left = wing_chain(w, -1.0, fold, closure, wave=0.8)
    for a, b in zip(left, right):
        assert a == pytest.approx((-b[0], b[1], b[2]), abs=1e-9)
    open_tip = wing_chain(w, 1.0, 0.0, 0.0)[-1]
    if closure > 0.5 and fold == 0.0:
        assert right[-1][2] > open_tip[2] + 1.0, "punta raccolta indietro"
    assert right[0][0] > 0.0, "la spalla resta verso l'esterno"


def test_wing_articulation_source():
    text = read("src/player_controller.gd")
    wing = func_body(text, "_build_wing")
    assert "_box(Vector3(0.04, 0.42, 0.34))" not in text and "winglet" not in wing, "spoiler verticali rimossi"
    tip_part = wing[wing.index('tip.name = "Primaries"'):]
    assert "_box(" not in tip_part and "_copper_mat()" not in tip_part
    for sig in ("static func pitch_wing_closure(pitch_deg: float) -> float",
                "static func compute_wing_segment_rotations(side: float, fold: float, pitch_closure: float,"):
        assert sig in text, sig
    assert "_wing_collider.disabled = (state != FlightState.FLYING) or balloon_active" in func_body(text, "_sync_wing_collider")
    assert func_body(text, "_toggle_balloon").count("_sync_wing_collider()") == 2
    vis = func_body(text, "_update_visuals")
    for k in ("move_toward(_balloon_retract, 1.0 if balloon_active else 0.0, delta * BALLOON_WING_RETRACT_RATE)",
              "pitch_wing_closure(get_attitude_deg().x) if not balloon_active else 0.0",
              "move_toward(_pitch_wing_closure, target_c, delta * PITCH_WING_CLOSURE_RATE)",
              "Vector3(-_roll_input * 0.14, 0.0, -(dihedral + flap))", "Vector3(_roll_input * 0.14, 0.0, dihedral + flap)"):
        assert k in vis, k
    assert "maxf(anim_fold, clampf(_balloon_retract, 0.0, 1.0))" in func_body(text, "_apply_pose")
    pose = func_body(text, "_apply_wing_pose")
    for k in ("pos += seg.basis * Vector3(side * float(spans[i]) * 0.95, 0.0, 0.0)", "tip.position = pos",
              "1.0 - maxf(fold, _pitch_wing_closure * 0.7)", "tip.rotation = Vector3(last_rot.x * 0.7, -side * tip_sy_delta, last_rot.z * 0.7)"):
        assert k in pose, k
    assert "Vector2(cos(angle), sin(angle))" not in pose, "vecchia piega piatta rimossa"
    for fn in ("respawn", "_die"):
        assert "_balloon_retract = 0.0" in func_body(text, fn) and "_pitch_wing_closure = 0.0" in func_body(text, fn), fn


# --- Arcipelago espanso, organismi opachi Styx, collisioni complete ------------------------

NEW_CELLS = {
    "colonne_thermique_est": ("updraft", [780.0, -360.0], 54.5, 220.0, 8.0, 11.0),
    "colonne_thermique_nord_ouest": ("updraft", [-680.0, -760.0], 55.5, 220.0, 8.0, 11.0),
    "vortex_meridional": ("storm_vortex", [-540.0, 680.0], 46.8, 160.0, 6.0, 7.0),
    "abime_oriental": ("downdraft", [1080.0, 640.0], 49.0, 220.0, 5.0, -10.0),
}
NEW_SOLOS = {"floater_titane_nord": (59.0, [420.0, -1080.0], 26.5), "floater_ombre_ouest": (55.4, [-980.0, -480.0], 21.0),
             "floater_derive_sud": (52.6, [-320.0, 560.0], 17.5), "floater_zephir_haut": (60.2, [-620.0, -1380.0], 14.0)}
NEW_GROUPS = {
    "flock_couronne_haute": (57.0, [640.0, -760.0], [18.0, 10.5, 5.5, 8.0]),
    "flock_ouest_vent": (53.6, [-1150.0, -140.0], [16.0, 9.0, 5.0, 11.5]),
    "flock_crepuscule_sud": (50.4, [220.0, 740.0], [20.0, 9.5, 5.8, 12.0]),
    "herd_colonie_nord": (52.2, [-720.0, -860.0], [16.0, 13.0, 12.0]),
    "herd_vents_est": (48.2, [1040.0, -480.0], [15.5, 12.5, 11.5]),
    "herd_australe": (51.6, [-960.0, 540.0], [15.0, 12.0, 11.5]),
}


NEW_CELLS_2 = {
    "colonne_thermique_extreme_est": ("updraft", [2040.0, -1120.0], 54.0, 240.0, 8.0, 11.5, 2.0, 0.0),
    "colonne_thermique_extreme_ouest": ("updraft", [-2060.0, -960.0], 55.0, 240.0, 8.0, 11.5, 2.0, 0.0),
    "maelstrom_sud_est": ("storm_vortex", [1260.0, 1780.0], 46.5, 180.0, 6.0, 6.5, 14.0, 0.40),
    "abime_sud_ouest": ("downdraft", [-1860.0, 1120.0], 49.0, 220.0, 5.0, -10.0, 4.0, 0.12),
}
NEW_HERDS = {
    "herd_tremblay_abysse": (45.6, [-1480.0, -1420.0], "dredge_brig"), "herd_marechal_fosse": (46.2, [1820.0, 1460.0], "bathyscaphe"),
    "herd_bouchard_derive": (47.0, [-2360.0, 1340.0], "siphonophore"), "herd_desrosiers_soufre": (45.8, [2320.0, -1380.0], "dredge_brig"),
    "herd_vaillancourt_styx": (46.8, [480.0, -2180.0], "bathyscaphe"),
}


def test_expanded_world_new_content(data):
    cells = {c["id"]: c for c in data["weather_cells"]}
    for cid, (kind, pos, alt, r, h, v, sw, lr) in NEW_CELLS_2.items():
        c = cells[cid]
        assert (c["kind"], c["pos_xz"], c["alt_km"], c["radius_m"], c["height_km"], c["vertical_ms"], c["swirl_ms"], c["lightning_rate"]) == (kind, pos, alt, r, h, v, sw, lr), cid
    eco = data["ecosystem"]
    herds = {g["id"]: g for g in eco["trawler_groups"]}
    for gid, (alt, center, variant) in NEW_HERDS.items():
        g = herds[gid]
        assert (g["alt_km"], g["center_xz"], g["variant"], len(g["members"])) == (alt, center, variant, 3), gid
    centers = [herds[g]["center_xz"] for g in NEW_HERDS]
    for i, a in enumerate(centers):
        for b in centers[i + 1:]:
            assert math.dist(a, b) > 700.0
    # Varianti ammesse: solo valori noti per tipo; i gruppi storici restano "standard" (campo assente).
    for g in eco["trawler_groups"]:
        assert g.get("variant", "standard") in ("standard", "bathyscaphe", "siphonophore", "dredge_brig"), g["id"]
    variants = [g.get("variant", "standard") for g in eco["trawler_groups"]]
    assert variants.count("dredge_brig") == 2 and variants.count("bathyscaphe") == 2 and variants.count("siphonophore") == 1
    for s in eco["solo_floaters"] + eco["floater_flocks"]:
        assert s.get("variant", "standard") in ("standard", "crowned", "lantern"), s["id"]
    assert any(s.get("variant") == "crowned" for s in eco["solo_floaters"]) and any(s.get("variant") == "lantern" for s in eco["solo_floaters"])
    assert 49.6 <= min(s["alt_km"] for s in eco["solo_floaters"]) and max(s["alt_km"] for s in eco["solo_floaters"]) <= 61.2
    for s in eco["solo_floaters"]:
        assert abs(s["pos_xz"][1]) <= 2500.0 and -3200.0 <= s["pos_xz"][0] < 3200.0, s["id"]


def test_expanded_world_clear_of_habitat_pads(data, eco_c):
    """Nessun organismo attraversa un pad lungo la deriva (replica del controllo del runner GD)."""
    habitats = data["habitats"]
    orgs = eco_organisms(data, eco_c)
    for o in orgs:
        for h in habitats:
            pad = (h["pos_xz"][0], (h["alt_km"] - eco_c["ALTITUDE_MIN_KM"]) * eco_c["WORLD_Y_PER_KM"], h["pos_xz"][1])
            for i in range(0, 601, 3):
                p = eco_wrapped(eco_c, o, i * 2.0)
                assert math.dist(p, pad) - o["radius_m"] >= 35.0, (o["id"], h["id"], i)


def test_expanded_visual_constants():
    cam = read("src/chase_camera.gd")
    assert "far = 8500.0" in func_body(cam, "_ready")
    c = gd_constants("src/atmosphere_visuals.gd")
    assert (c["CLOUD_PLANE_SIZE"], c["CLOUD_SNAP_STEP_M"], c["CLOUD_SUBDIVISIONS"]) == (5600.0, 87.5, 64)
    assert (c["BILLOW_SPAN_M"], c["BILLOW_CLUSTER_COUNT"], c["BILLOW_LOWER_COUNT"]) == (1800.0, 36, 22)
    # La nebbia delle nuvole sfuma entro il bordo della mesh (lato = 65 * 87.5 = 5687.5 m).
    assert c["CLOUD_PLANE_SIZE"] * 0.5 < c["CLOUD_SNAP_STEP_M"] * (c["CLOUD_SUBDIVISIONS"] + 1) * 0.5


def test_expanded_world_counts(data, eco_c):
    eco = data["ecosystem"]
    assert len(data["habitats"]) == 18 and len(data["weather_cells"]) == 13
    assert (len(eco["solo_floaters"]), len(eco["floater_flocks"]), len(eco["trawler_groups"])) == (15, 7, 10)
    assert sum(len(g["members"]) for g in eco["floater_flocks"]) == 29
    assert sum(len(g["members"]) for g in eco["trawler_groups"]) == 31
    orgs = eco_organisms(data, eco_c)
    assert len(orgs) == 75 == 44 + 15 + 8 + 8
    for o in orgs:
        x = o["base_center"][0] + o["member_offset"][0]
        z = o["base_center"][2] + o["member_offset"][2]
        assert eco_c["CORRIDOR_X_MIN"] <= x < eco_c["CORRIDOR_X_MAX"], o["id"]
        assert abs(z) <= 2600.0, o["id"]


def test_expanded_world_spec_values(data):
    cells = {c["id"]: c for c in data["weather_cells"]}
    for cid, (kind, pos, alt, r, h, v) in NEW_CELLS.items():
        c = cells[cid]
        assert (c["kind"], c["pos_xz"], c["alt_km"], c["radius_m"], c["height_km"], c["vertical_ms"]) == (kind, pos, alt, r, h, v), cid
    assert cells["vortex_meridional"]["swirl_ms"] == 14.5 and cells["vortex_meridional"]["lightning_rate"] == 0.42
    assert cells["abime_oriental"]["lightning_rate"] == 0.12
    solos = {s["id"]: s for s in data["ecosystem"]["solo_floaters"]}
    for sid, (alt, pos, r) in NEW_SOLOS.items():
        assert (solos[sid]["alt_km"], solos[sid]["pos_xz"], solos[sid]["radius_m"]) == (alt, pos, r), sid
    groups = {g["id"]: g for g in data["ecosystem"]["floater_flocks"] + data["ecosystem"]["trawler_groups"]}
    for gid, (alt, center, radii) in NEW_GROUPS.items():
        g = groups[gid]
        assert (g["alt_km"], g["center_xz"], [m["radius_m"] for m in g["members"]]) == (alt, center, radii), gid


def test_default_cells_and_layers_match_json(data):
    text = read("src/weather_system.gd")
    for c in data["weather_cells"]:
        frag = '"id": "%s", "kind": "%s", "pos_xz": [%.1f, %.1f], "alt_km": %.1f, "radius_m": %.1f, "height_km": %.1f, "vertical_ms": %.1f' % (
            c["id"], c["kind"], c["pos_xz"][0], c["pos_xz"][1], c["alt_km"], c["radius_m"], c["height_km"], c["vertical_ms"])
        assert frag in text, c["id"]
    eco = read("src/ecosystem_model.gd")
    for layer in data["layers"]:
        assert '{"alt_km": %.1f, "wind_speed_ms": %.1f}' % (layer["alt_km"], layer["wind_speed_ms"]) in eco
    assert [(l["alt_km"], l["wind_speed_ms"]) for l in DEFAULT_LAYERS] == [(l["alt_km"], l["wind_speed_ms"]) for l in data["layers"]]
    load = func_body(eco, "load_from_dict")
    assert "else DEFAULT_LAYERS" in load


def test_organism_variant_source():
    text = read("src/floating_organism.gd")
    eco = read("src/ecosystem_model.gd")
    assert 'var variant: String = "standard"' in text
    cfg = func_body(text, "configure")
    assert 'EcosystemModelScript.variant_for(organism_kind, str(spec.get("variant", EcosystemModelScript.VARIANT_STANDARD)))' in cfg
    ec = gd_constants("src/ecosystem_model.gd")
    assert 'const TRAWLER_VARIANTS: Array = ["standard", "bathyscaphe", "siphonophore", "dredge_brig"]' in eco
    assert 'const FLOATER_VARIANTS: Array = ["standard", "crowned", "lantern"]' in eco
    assert 'variant if variant in allowed else VARIANT_STANDARD' in func_body(eco, "variant_for")
    assert '"variant": variant_for(kind, str(src.get("variant", VARIANT_STANDARD)))' in func_body(eco, "_make")
    assert ec["CROWN_DOCK_HEIGHT"] == 1.4
    disp = func_body(text, "_build_trawler")
    for k in ('"bathyscaphe":', "_build_trawler_bathyscaphe()", '"siphonophore":', "_build_trawler_siphonophore()",
              '"dredge_brig":', "_build_trawler_dredge_brig()", "_build_trawler_standard()", "_build_trawler_crown()"):
        assert k in disp, k
    for name, rgb in (("TRAWLER_BATHY_SKIN", "0.16, 0.27, 0.34"), ("TRAWLER_SIPHON_SKIN", "0.32, 0.36, 0.20"),
                      ("TRAWLER_SIPHON_SAC", "0.58, 0.44, 0.22"), ("TRAWLER_BRIG_SKIN", "0.20, 0.32, 0.26")):
        assert "const %s: Color = Color(%s)" % (name, rgb) in text, name
    # Ogni modello: cupola a crown_top_y (tutti), corona/faro comuni, reti in _tentacles, niente trasparenze.
    for name, skin in (("_build_trawler_standard", "TRAWLER_SKIN"), ("_build_trawler_bathyscaphe", "TRAWLER_BATHY_SKIN"),
                       ("_build_trawler_siphonophore", "TRAWLER_SIPHON_SKIN"), ("_build_trawler_dredge_brig", "TRAWLER_BRIG_SKIN")):
        body = func_body(text, name)
        assert '_add_dome(%s, "Dome")' % skin in body, name
        assert "_add_trawl_nets(" in body, name
    crown = func_body(text, "_build_trawler_crown")
    assert '"CrownRing"' in crown and "_beacon_light = OmniLight3D.new()" in crown
    assert "_tentacles.append(pivot)" in func_body(text, "_add_trawl_nets")
    bathy = func_body(text, "_build_trawler_bathyscaphe")
    assert '"Bathysphere"' in bathy and "for i in range(6):" in bathy and "_add_rotor(" in bathy and "for side in [-1.0, 1.0]:" in bathy
    assert "_add_trawl_nets(brass, 4, 0.7, 0.5, 1.2, 2.0)" in bathy, "gabbie pesanti"
    siph = func_body(text, "_build_trawler_siphonophore")
    assert '"Chamber_%d"' in siph and '"SideFin_%d_%d"' in siph and "_sacs.append(cm)" in siph
    brig = func_body(text, "_build_trawler_dredge_brig")
    assert '"DeflectorSail"' in brig and '"Outrigger_%d"' in brig and "_add_strut(" in brig and "sail_x := -r * 1.05" in brig
    for name in ("_build_trawler_standard", "_build_trawler_bathyscaphe", "_build_trawler_siphonophore", "_build_trawler_dredge_brig",
                 "_add_floater_crowned", "_add_floater_lantern", "_add_trawl_nets", "_add_rotor", "_add_hull_band", "_add_strut"):
        assert "TRANSPARENCY_ALPHA" not in func_body(text, name) and "_translucent" not in func_body(text, name), name
    wild = func_body(text, "_build_wild_floater")
    assert '"crowned":' in wild and "_add_floater_crowned()" in wild and '"lantern":' in wild and "_add_floater_lantern(vein)" in wild
    crowned = func_body(text, "_add_floater_crowned")
    assert '"GoldCrest_%d"' in crowned and '"CrestSac_%d"' in crowned and "for i in range(8):" in crowned and "for i in range(6):" in crowned
    lantern = func_body(text, "_add_floater_lantern")
    assert '"RimLantern_%d"' in lantern and "for i in range(12):" in lantern
    proc = func_body(text, "_process")
    assert "for rotor in _rotors:" in proc and "rotor.rotate_object_local(Vector3.FORWARD, delta * BATHY_PROP_SPEED)" in proc


def organism_hull_tops(variant, r):
    """Replica delle sommita' (y locale) dei collider di FloatingOrganism._build_hull per un trawler."""
    h = r * 0.58
    top_limit = h - 1.0 - 0.05
    band_h = max(h * 1.05, 0.8)
    tops = [top_limit, -h * 0.60 + max(h * 0.85, 0.8) * 0.5]
    if variant == "bathyscaphe":
        tops.append(-h * 0.15 + min(r * 0.5, top_limit + h * 0.15 - 0.01))
        tops.append(-h * 1.1 - r * 0.3 + r * 0.3)
    elif variant == "siphonophore":
        for k in (0.36, 0.42, 0.42, 0.34):
            tops.append(-h * 0.4 + r * k)
    elif variant == "dredge_brig":
        hy = -h * 0.3
        tops.append(hy + min(r * 0.38, top_limit - hy - 0.01))
        tops += [hy + r * 0.1 + r * 0.34] * 2
    else:
        tops.append(-h * 0.25 + r * 0.36)
        tops.append(-h * 1.15 + max(r * 0.24, 1.8) * 0.5)
        tops.append(-h * 0.15 + min(r * 0.48, top_limit + h * 0.15 - 0.01))
    return tops, band_h, top_limit


@pytest.mark.parametrize("variant", ["standard", "bathyscaphe", "siphonophore", "dredge_brig"])
def test_trawler_variant_hull_below_crown_replica(variant):
    for i in range(0, 53):
        r = 4.0 + 0.5 * i
        tops, _band, top_limit = organism_hull_tops(variant, r)
        crown = r * 0.58
        assert max(tops) <= crown - 1.0 + 1e-9, (variant, r, max(tops), crown)
        assert max(tops) <= top_limit + 1e-9


def test_trawler_hull_shape_counts_source():
    text = read("src/floating_organism.gd")
    count = func_body(text, "trawler_hull_shape_count")
    for k in ('"bathyscaphe":', "return 4", '"siphonophore":', "return 6", '"dredge_brig":', "return 5", "2 + TRAWLER_LOBE_COUNT + 2"):
        assert k in count, k
    hull = func_body(text, "_build_hull")
    for k in ('"bathyscaphe":', '"siphonophore":', '"dredge_brig":', "siphonophore_chambers(r, h)", "bathysphere_center(r, h)",
              "brig_outrigger_center(r, h, side)", "cap_d.radius = minf(r * 0.38, top_limit - brig_hull_y(h) - 0.01)",
              "cap_b.radius = minf(r * 0.5, top_limit + h * 0.15 - 0.01)",
              "sp.radius = r * 0.36", "trawler_gondola_size(r)"):
        assert k in hull, k
    chambers = func_body(text, "siphonophore_chambers")
    assert "[0.36, 0.42, 0.42, 0.34]" in chambers and "(float(i) - 1.5) * r * 0.72, -h * 0.4" in chambers
    assert "Vector3(0.0, -h * 1.1 - r * 0.3, 0.0)" in func_body(text, "bathysphere_center")
    assert "Vector3(0.0, brig_hull_y(h) + r * 0.1, side * r * 1.25)" in func_body(text, "brig_outrigger_center")


def test_organism_variant_data_variants_replica(data):
    """Le varianti del JSON arrivano a ogni membro dei gruppi (stessa variante per tutto il gruppo)."""
    for g in data["ecosystem"]["trawler_groups"]:
        assert g.get("variant", "standard") in ("standard", "bathyscaphe", "siphonophore", "dredge_brig")
    allowed = {"trawler": {"standard", "bathyscaphe", "siphonophore", "dredge_brig"}, "wild_floater": {"standard", "crowned", "lantern"}}

    def variant_for(kind, v):
        return v if v in allowed[kind] else "standard"
    assert variant_for("trawler", "crowned") == "standard" and variant_for("wild_floater", "dredge_brig") == "standard"
    assert variant_for("trawler", "siphonophore") == "siphonophore" and variant_for("wild_floater", "lantern") == "lantern"
    assert variant_for("trawler", "") == "standard" and variant_for("wild_floater", "boh") == "standard"


def test_opaque_styx_organism_source():
    c = gd_constants("src/floating_organism.gd")
    text = read("src/floating_organism.gd")
    for name, rgb in (("FLOATER_SKIN", "0.72, 0.76, 0.30"), ("FLOATER_CORE", "0.38, 0.42, 0.20"), ("FLOATER_SAC", "0.86, 0.64, 0.24"),
                      ("FLOATER_VEIN", "0.55, 1.0, 0.45"), ("TRAWLER_SKIN", "0.24, 0.34, 0.27"), ("TRAWLER_LOBE", "0.32, 0.44, 0.33")):
        assert "const %s: Color = Color(%s)" % (name, rgb) in text, name
    assert "TRANSPARENCY_ALPHA" not in text and "_translucent" not in text, "nessun corpo trasparente"
    mat = func_body(text, "_opaque_organic")
    assert "func _opaque_organic(color: Color, roughness: float = 0.78, rim_strength: float = 0.35) -> StandardMaterial3D" in text
    for k in ("BaseMaterial3D.TRANSPARENCY_DISABLED", "BaseMaterial3D.CULL_DISABLED", "m.rim_enabled = true", "m.rim = rim_strength"):
        assert k in mat, k
    assert "_opaque_organic(color)" in func_body(text, "_add_dome")
    wild = func_body(text, "_build_wild_floater")
    for k in ("_add_bell(FLOATER_SKIN)", "clampi(6 + int(r / 10.0), 6, 8)", "cos(a) * r * 0.78, h * 0.05, sin(a) * r * 0.78",
              '"CoreSac"', "Vector3(0.0, -h * 0.625, 0.0)", "core.height = h * 0.95", '"Knee"', "_tentacle_knees.append(knee)"):
        assert k in wild, k
    trawl = func_body(text, "_build_trawler")
    for k in ('_add_dome(TRAWLER_SKIN, "Dome")', "bulge.radius = r * 0.62", "bulge.height = r * 1.1", "(float(i) - 1.0) * r * 0.55",
              "trawler_lobe_positions(r, h)", '"Gondola"', "_emissive(PORTHOLE_COLOR, PORTHOLE_ENERGY)", '"TailFin"',
              '"CopperTank_%d"', "_add_trawl_nets(brass, 6, 0.6, 0.7, 1.5, 0.5)", '"Cage"', '"CrownRing"'):
        assert k in trawl + text, k
    assert c["PORTHOLE_ENERGY"] == 2.2 and "const PORTHOLE_COLOR: Color = Color(1.0, 0.78, 0.36)" in text
    assert c["TRAWLER_LOBE_COUNT"] == 4
    motion = func_body(text, "_update_motion")
    assert "_sync_physics_bodies()" in motion
    sync = func_body(text, "_sync_physics_bodies")
    assert "force_update_transform()" in sync and "_crown_body" in sync and "_hull_body" in sync


@pytest.mark.parametrize("kind", ["wild_floater", "trawler"])
def test_organism_hull_below_crown_replica(eco_c, kind):
    """Ogni forma di HullBody resta sotto top_limit (corona libera) per r in [4, 30]."""
    crown_thick = gd_constants("src/floating_organism.gd")["CROWN_BODY_THICKNESS"]
    for r10 in range(40, 301, 5):
        r = r10 / 10.0
        h = r * (eco_c["TRAWLER_DOME_RATIO"] if kind == "trawler" else eco_c["DOME_HEIGHT_RATIO"])
        top_limit = h - crown_thick - 0.05
        tops = [top_limit, -h * 0.60 + max(h * 0.85, 0.8) / 2]
        if kind == "trawler":
            tops.append(-h * 0.25 + r * 0.36)
            tops.append(-h * 1.15 + max(r * 0.24, 1.8) / 2)
            tops.append(-h * 0.15 + min(r * 0.48, top_limit + h * 0.15 - 0.01))
        assert max(tops) <= top_limit + 1e-9, (kind, r, tops, top_limit)


def test_habitat_prepass_and_sync_source():
    text = read("src/habitat_station.gd")
    assert "BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS" in func_body(text, "_translucent")
    assert "_sync_physics_bodies()" in func_body(text, "_process")
    sync = func_body(text, "_sync_physics_bodies")
    assert "force_update_transform()" in sync and "_pad_body" in sync and "_hull_body" in sync
    assert "_pad_body = body" in func_body(text, "_build_pad")


def test_player_wing_collider_source():
    c = gd_constants("src/player_controller.gd")
    assert (c["CONTACT_FEEDBACK_SPEED_MS"], c["CONTACT_FEEDBACK_SEVERITY"], c["CONTACT_COOLDOWN_RATIO"]) == (2.5, 0.18, 0.75)
    assert (c["WING_COLLIDER_RADIUS"], c["WING_COLLIDER_HEIGHT"]) == (0.42, 5.4)
    assert gd_constants("src/suit_systems.gd")["IMPACT_SAFE_SPEED_MS"] == 6.0
    text = read("src/player_controller.gd")
    assert "const WING_COLLIDER_POS: Vector3 = Vector3(0.0, 0.25, 0.15)" in text
    col = func_body(text, "_build_collision")
    for k in ('_wing_collider.name = "WingCollider"', "CapsuleShape3D.new()", "_wing_collider.rotation = Vector3(0.0, 0.0, PI * 0.5)"):
        assert k in col, k
    assert ".scale" not in col
    assert "_wing_collider.disabled = (state != FlightState.FLYING) or balloon_active" in func_body(text, "_sync_wing_collider")
    for fn in ("dock_at", "launch", "_die", "respawn"):
        assert "_sync_wing_collider()" in func_body(text, fn), fn


def test_impact_shake_flash_wiring_source():
    cam = gd_constants("src/chase_camera.gd")
    assert (cam["IMPACT_SHAKE_MAX"], cam["IMPACT_SHAKE_DECAY"]) == (0.65, 6.5)
    text = read("src/chase_camera.gd")
    assert "func add_impact_shake(severity: float) -> void" in text
    assert "IMPACT_SHAKE_MAX * clampf(severity, 0.0, 1.0)" in func_body(text, "add_impact_shake")
    proc = func_body(text, "_process")
    assert "_impact_shake *= exp(-IMPACT_SHAKE_DECAY * delta)" in proc and "(_shake_strength + _impact_shake)" in proc
    visor = read("src/visor_overlay.gd")
    assert "func trigger_impact_flash(severity: float) -> void" in visor and "var _impact_flash: float = 0.0" in visor
    assert "_impact_flash" not in func_body(visor, "compute_visor_state"), "compute_visor_state invariato"
    main = func_body(read("src/main.gd"), "_on_player_collided")
    for k in ('audio.call("trigger_impact", severity)', 'chase_camera.call("add_impact_shake", severity)', 'call("trigger_impact_flash", severity)'):
        assert k in main, k


def test_impact_shake_decay_replica():
    cam = gd_constants("src/chase_camera.gd")
    shake = cam["IMPACT_SHAKE_MAX"] * min(max(1.0, 0.0), 1.0)
    for _ in range(60):
        shake *= math.exp(-cam["IMPACT_SHAKE_DECAY"] * (1.0 / 60.0))
    assert shake == pytest.approx(0.65 * math.exp(-6.5), rel=1e-9) and shake < 0.001


# --- Penne remiganti orientate verso il bordo d'uscita ---------------------------------

def primary_dir(c, side, f):
    """Apice (+Y locale) del PrismMesh con Euler YXZ (PI/2, 0, fa - side*PI/2)."""
    fa = side * (c["PRIMARY_FAN_BASE"] + f * c["PRIMARY_FAN_STEP"])
    rz = fa - side * math.pi / 2
    x, y = -math.sin(rz), math.cos(rz)  # Rz * UP
    return (x, 0.0, y)  # Rx(PI/2) porta la Y locale su +Z


def test_primary_feathers_orientation():
    c = gd_constants("src/player_controller.gd")
    assert (c["PRIMARY_FAN_BASE"], c["PRIMARY_FAN_STEP"], c["PRIMARY_COUNT"]) == (0.35, 0.16, 5)
    last = (math.cos(0.42), 0.0, math.sin(0.42))
    for side in (-1.0, 1.0):
        zs = []
        for f in range(5):
            d = primary_dir(c, side, f)
            assert math.copysign(1.0, d[0]) == side and abs(d[0]) > 0.5, (side, f, d)
            assert d[2] > 0.3 and abs(d[1]) < 0.01, (side, f, d)
            assert d[0] * side * last[0] + d[2] * last[2] > 0.6, (side, f, d)
            zs.append(d[2])
        assert zs == sorted(zs) and len(set(zs)) == 5
    for f in range(5):
        r, l = primary_dir(c, 1.0, f), primary_dir(c, -1.0, f)
        assert l == pytest.approx((-r[0], r[1], r[2]), abs=1e-4)
    text = read("src/player_controller.gd")
    assert "static func primary_feather_rotation(side: float, f: int) -> Vector3" in text
    assert "-fa - side * PI * 0.5" not in text
    assert "return Vector3(PI * 0.5, 0.0, fa - side * PI * 0.5)" in func_body(text, "primary_feather_rotation")
    wing = func_body(text, "_build_wing")
    assert "for f in range(PRIMARY_COUNT)" in wing and "primary_feather_rotation(side, f)" in wing
    assert '"Feather_%d" % f' in wing and "Vector3(0.14, 0.75 - f * 0.08, 0.025)" in wing


# --------------------------------------------------------------------------------
# 12b. Fase 1: effetti di volo, visore, strumenti, target, menu pausa
# --------------------------------------------------------------------------------

def trail_intensity(c, airspeed, roll_abs, density, flying):
    """Replica di FlightEffects.compute_trail_intensity."""
    if not flying:
        return 0.0
    for v in (airspeed, roll_abs, density):
        if math.isnan(v) or math.isinf(v):
            return 0.0
    speed_k = clamp((airspeed - c["TRAIL_SPEED_MIN_MS"]) / (c["TRAIL_SPEED_FULL_MS"] - c["TRAIL_SPEED_MIN_MS"]), 0.0, 1.0)
    turn_k = clamp(roll_abs, 0.0, 1.0) * c["TRAIL_TURN_WEIGHT"]
    return clamp((speed_k + turn_k) * clamp(density, 0.15, 1.4), 0.0, 1.0)


def test_phase1_input_keys():
    text = read("project.godot")
    for action, code in (("cycle_target", 4194306), ("pause", 4194305)):
        m = re.search(r"^%s=\{(.*?)^\}" % action, text, re.M | re.S)
        assert m and '"physical_keycode":%d' % code in m.group(1), "%s: tasto errato" % action
    main = read("src/main.gd")
    assert re.search(r'"cycle_target":\s*\[KEY_TAB\]', main)
    assert re.search(r'"pause":\s*\[KEY_ESCAPE\]', main)


def test_flight_effects_constants_and_structure():
    c = gd_constants("src/flight_effects.gd")
    assert c["TRAIL_MAX_POINTS"] == 28.0 and c["TRAIL_MIN_DIST_M"] == 0.45
    assert c["TRAIL_HALF_WIDTH_M"] == 0.14
    assert c["TRAIL_SPEED_MIN_MS"] == 24.0 and c["TRAIL_SPEED_FULL_MS"] == 52.0
    assert c["TRAIL_TURN_WEIGHT"] == 0.45 and c["PLUME_THRUST_MIN"] == 0.05
    text = read("src/flight_effects.gd")
    for sig in ("func configure(left_tip: Node3D, right_tip: Node3D, engine_node: Node3D) -> void",
                "func update_effects(delta: float, data: Dictionary) -> void",
                "func clear_trails() -> void",
                "static func compute_trail_intensity(airspeed: float, roll_abs: float, density_factor: float, flying: bool) -> float"):
        assert sig in text, sig
    assert "top_level = true" in text and "ImmediateMesh.new()" in text
    assert "PRIMITIVE_TRIANGLE_STRIP" in text
    assert "SHADOW_CASTING_SETTING_OFF" in text
    player = read("src/player_controller.gd")
    for fn in ("dock_at", "respawn"):
        assert "clear_trails()" in func_body(player, fn), "%s non pulisce le scie" % fn


def test_trail_intensity_replica():
    c = gd_constants("src/flight_effects.gd")
    assert trail_intensity(c, 70.0, 1.0, 1.0, False) == 0.0
    assert trail_intensity(c, 20.0, 0.0, 1.0, True) == 0.0
    slow = trail_intensity(c, 30.0, 0.0, 1.0, True)
    fast = trail_intensity(c, 45.0, 0.0, 1.0, True)
    turn = trail_intensity(c, 45.0, 0.8, 1.0, True)
    assert 0.0 < slow < fast < turn <= 1.0
    assert trail_intensity(c, 30.0, 0.0, 0.3, True) < slow
    assert trail_intensity(c, 500.0, 5.0, 5.0, True) == 1.0
    assert trail_intensity(c, 38.0, 0.0, 1.0, True) == pytest.approx(0.5)
    for bad in (float("nan"), float("inf"), float("-inf")):
        assert trail_intensity(c, bad, 0.5, 1.0, True) == 0.0
        assert trail_intensity(c, 40.0, bad, 1.0, True) == 0.0
        assert trail_intensity(c, 40.0, 0.5, bad, True) == 0.0


def visor_state(c, state=1, heat=0.0, acid=0.0, oxygen=100.0, flash=0.0, t=0.0):
    """Replica di VisorOverlay.compute_visor_state."""
    h = 0.0
    if heat > c["HEAT_START_PCT"]:
        h = clamp((heat - c["HEAT_START_PCT"]) / (c["HEAT_FULL_PCT"] - c["HEAT_START_PCT"]), 0.0, 1.0)
        h *= 0.85 + 0.15 * math.sin(t * c["HEAT_PULSE_SPEED"])
    a = 0.0
    if state == 1 and acid > c["ACID_START"]:
        a = clamp((acid - c["ACID_START"]) / c["ACID_SPAN"], 0.0, 1.0)
    hy = 0.0
    if state != 0 and oxygen < c["HYPOXIA_START_PCT"]:
        hy = clamp((c["HYPOXIA_START_PCT"] - oxygen) / c["HYPOXIA_START_PCT"], 0.0, 1.0)
    return {"heat": clamp(h, 0.0, 1.0), "acid": a, "hypoxia": hy, "flash": clamp(flash, 0.0, 1.0)}


def test_visor_constants_and_source():
    c = gd_constants("src/visor_overlay.gd")
    assert (c["HEAT_START_PCT"], c["HEAT_FULL_PCT"], c["HYPOXIA_START_PCT"], c["ACID_START"], c["ACID_SPAN"]) == \
        (50.0, 95.0, 20.0, 0.4, 0.55)
    assert c["HEAT_PULSE_SPEED"] == 6.0
    text = read("src/visor_overlay.gd")
    assert 'preload("res://shaders/visor_effects.gdshader")' in text
    assert "static func compute_visor_state(data: Dictionary, time_s: float) -> Dictionary" in text
    assert "0.85 + 0.15 * sin(t * HEAT_PULSE_SPEED)" in text
    assert text.count("MOUSE_FILTER_IGNORE") >= 2, "visore e ColorRect devono ignorare il mouse"


def test_visor_state_replica():
    c = gd_constants("src/visor_overlay.gd")
    calm = visor_state(c, heat=10.0, acid=0.2, oxygen=90.0)
    assert all(v == 0.0 for v in calm.values())
    assert visor_state(c, heat=50.0)["heat"] == 0.0
    h70, h95 = visor_state(c, heat=70.0)["heat"], visor_state(c, heat=95.0)["heat"]
    assert 0.0 < h70 < h95 <= 1.0
    assert visor_state(c, heat=95.0, t=math.pi / 12.0)["heat"] == pytest.approx(1.0)
    assert visor_state(c, state=1, acid=0.8)["acid"] == pytest.approx(0.4 / 0.55)
    assert visor_state(c, state=0, acid=0.8)["acid"] == 0.0
    assert visor_state(c, state=2, acid=0.8)["acid"] == 0.0
    assert visor_state(c, state=1, oxygen=10.0)["hypoxia"] == pytest.approx(0.5)
    assert visor_state(c, state=0, oxygen=10.0)["hypoxia"] == 0.0
    assert visor_state(c, state=1, oxygen=20.0)["hypoxia"] == 0.0
    assert visor_state(c, flash=7.0)["flash"] == 1.0
    for t in (0.0, 0.3, 1.7, 100.0):
        for v in visor_state(c, heat=200.0, acid=5.0, oxygen=-50.0, flash=0.5, t=t).values():
            assert 0.0 <= v <= 1.0


def test_visor_shader_static():
    text = read("shaders/visor_effects.gdshader")
    assert text.startswith("shader_type canvas_item;")
    for u in ("heat_intensity", "acid_intensity", "hypoxia_intensity", "flash_intensity"):
        assert re.search(r"uniform float %s\s*:\s*hint_range\(0\.0, 1\.0\)\s*=\s*0\.0;" % u, text), u
    assert re.search(r"uniform float time_s\b", text)
    assert "sampler2D" not in text and "texture(" not in text, "il visore deve essere procedurale"
    assert "void fragment()" in text and "COLOR" in text
    assert text.count("{") == text.count("}")


def test_flight_instruments_constants_and_source():
    c = gd_constants("src/flight_instruments.gd")
    assert c["OPTIMAL_CLIMB_MIN_DEG"] == 8.0 and c["OPTIMAL_CLIMB_MAX_DEG"] == 15.0
    assert c["STALL_AOA_DEG"] == 19.5 and c["VARIO_RANGE_MS"] == 15.0
    text = read("src/flight_instruments.gd")
    assert "const INSTRUMENT_SIZE: Vector2 = Vector2(200.0, 160.0)" in text
    assert "static func normalized_vario(vertical_speed_ms: float) -> float" in text
    assert "static func is_in_optimal_climb(pitch_deg_val: float, aoa_deg_val: float) -> bool" in text
    assert "func _draw()" in text
    body = func_body(text, "is_aoa_alarm")
    assert "is_stalled_aoa" in body and "STALL_AOA_DEG" in body


def test_vario_and_optimal_climb_replica():
    c = gd_constants("src/flight_instruments.gd")

    def vario(v):
        if math.isnan(v) or math.isinf(v):
            return 0.0
        return clamp(v / c["VARIO_RANGE_MS"], -1.0, 1.0)

    def optimal(p, a):
        return c["OPTIMAL_CLIMB_MIN_DEG"] <= p <= c["OPTIMAL_CLIMB_MAX_DEG"] and abs(a) < c["STALL_AOA_DEG"]

    assert vario(7.5) == 0.5 and vario(-30.0) == -1.0 and vario(99.0) == 1.0
    assert vario(float("nan")) == 0.0 and vario(float("inf")) == 0.0
    assert optimal(8.0, 5.0) and optimal(15.0, 19.4)
    assert not optimal(7.9, 5.0) and not optimal(15.1, 5.0) and not optimal(10.0, 19.5)
    assert not optimal(10.0, -20.0)


def test_pause_menu_source():
    text = read("src/pause_menu.gd")
    assert "signal resume_requested" in text
    for fn in ("setup_audio", "set_paused", "toggle_paused", "record_telemetry", "record_landing",
               "reset_stats", "format_stats"):
        assert "func %s(" % fn in text, fn
    init = func_body(text, "_init")
    assert "PROCESS_MODE_ALWAYS" in init and "visible = false" in init
    body = func_body(text, "set_paused")
    assert "if is_inside_tree():" in body and "get_tree().paused = paused" in body
    assert "format_stats()" in body and "MOUSE_FILTER_STOP" in body
    assert "volume_slider.min_value = 0.0" in text and "volume_slider.max_value = 1.0" in text
    assert "volume_slider.step = 0.05" in text
    assert '"set_master_volume"' in text and '"set_muted"' in text
    assert '"Audio: ON"' in text and '"Audio: MUTED"' in text
    for key in ("min_alt_km", "max_alt_km", "distance_flown_m", "flight_time_s", "landings_total",
                "landings_habitat", "landings_trawler", "landings_floater"):
        assert '"%s"' % key in func_body(text, "reset_stats"), key
    rec = func_body(text, "record_telemetry")
    assert "STATE_FLYING" in rec and "MAX_STEP_JUMP_M" in rec and "is_finite()" in rec


def test_pause_stats_replica():
    """Replica di record_telemetry: distanza solo in volo, salti di respawn esclusi."""
    jump = gd_constants("src/pause_menu.gd")["MAX_STEP_JUMP_M"]
    stats = {"min": float("inf"), "max": float("-inf"), "dist": 0.0, "time": 0.0}
    last = [None]

    def rec(state, alt, pos, dt):
        stats["min"] = min(stats["min"], alt)
        stats["max"] = max(stats["max"], alt)
        if state != 1:
            last[0] = None
            return
        stats["time"] += dt
        if last[0] is not None:
            step = vlen(vsub(pos, last[0]))
            if step < jump:
                stats["dist"] += step
        last[0] = pos

    rec(0, 52.0, (0.0, 0.0, 0.0), 0.5)
    rec(1, 52.1, (0.0, 0.0, 0.0), 0.5)
    rec(1, 52.3, (30.0, 0.0, 40.0), 0.5)
    rec(1, 51.0, (5000.0, 0.0, 0.0), 0.5)   # respawn: salto escluso
    rec(0, 51.0, (5000.0, 0.0, 0.0), 0.5)
    assert stats["dist"] == pytest.approx(50.0)
    assert stats["time"] == pytest.approx(1.5)
    assert (stats["min"], stats["max"]) == (51.0, 52.3)


def test_procedural_audio_volume_and_mute():
    text = read("src/procedural_audio.gd")
    vol = func_body(text, "set_master_volume")
    assert "is_nan(volume)" in vol and "clampf(volume, 0.0, 1.0)" in vol
    assert "enabled = not muted" in func_body(text, "set_muted")


def test_radar_selected_target():
    text = read("src/radar_minimap.gd")
    assert "var last_selected_blip: Dictionary = {}" in text
    body = func_body(text, "update_radar")
    for key in ('"offset"', '"clamped"', '"name"'):
        assert key in body, key
    assert "last_selected_blip" in func_body(text, "_draw")


def test_hud_phase1_wiring():
    text = read("src/hud_controller.gd")
    for decl in ("var nav_targets: Array = []", "var selected_target_index: int = -1",
                 "func get_selected_target() -> Node3D", "func cycle_target() -> Node3D",
                 "func _unhandled_input(event: InputEvent) -> void", "func setup_audio("):
        assert decl in text, decl
    assert "NAV_FLOATER_MIN_RADIUS_M: float = 15.0" in text
    inp = func_body(text, "_unhandled_input")
    assert '"pause"' in inp and '"cycle_target"' in inp
    build = func_body(text, "_build")
    assert "set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)" in build
    # Il visore e' il primo figlio (dietro i pannelli), il menu pausa l'ultimo.
    assert build.index("VisorOverlayScript.new()") < build.index("CockpitDashboardScript.new()")
    assert build.rindex("PauseMenuScript.new()") > build.index("CockpitDashboardScript.new()")
    assert "TAB target" in text and "ESC pause" in text
    on = func_body(text, "on_telemetry")
    for call in ("update_from_telemetry", "record_telemetry"):
        assert call in on, call


def test_player_phase1_telemetry_keys():
    text = read("src/player_controller.gd")
    for key in ('"pitch_deg"', '"roll_deg"', '"roll_input"', '"decon_active"'):
        assert key in text, key
    assert 'preload("res://src/flight_effects.gd")' in text
    assert "flight_effects.update_effects(" in text
    for node in ('"WingTipLeft"', '"WingTipRight"', '"PlumeOrigin"'):
        assert node in text, node
    decon = func_body(text, "is_decon_active")
    assert "acid_repair" in decon and "0.5" in decon


def test_main_phase1_wiring():
    text = read("src/main.gd")
    assert 'hud.call("setup_audio", audio)' in text
    assert 'player.connect("docked", _on_player_docked)' in text
    assert '"record_landing"' in func_body(text, "_on_player_docked")


def hud_rects(vp):
    text = read("src/hud_controller.gd")
    placed = re.findall(r"_place\((\w+), Control\.(\w+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+), ([-0-9.]+)\)", text)
    return {name: anchored_rect(preset, [float(o) for o in offs], vp) for name, preset, *offs in placed}


def rects_overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


@pytest.mark.parametrize("vp", [(1280.0, 720.0), (1600.0, 900.0), (1920.0, 1080.0)])
def test_hud_unified_layout_no_overlap(vp):
    r = hud_rects(vp)
    names = ["cockpit_dashboard", "radar_minimap", "_compass_label", "_target_label", "_alarm_label",
             "_message_label", "_hint_label"]
    for name in names:
        assert name in r, "%s non posizionato con _place()" % name
        x0, y0, x1, y1 = r[name]
        assert 0.0 <= x0 < x1 <= vp[0] and 0.0 <= y0 < y1 <= vp[1], "%s fuori schermo a %s" % (name, vp)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            assert not rects_overlap(r[a], r[b]), "%s e %s si sovrappongono a %s" % (a, b, vp)
    d = r["cockpit_dashboard"]
    assert (d[2] - d[0], d[3] - d[1]) == (320.0, 484.0), "CockpitDashboard deve essere 320x484"


def test_hud_without_legacy_panels():
    text = strip_comments(read("src/hud_controller.gd"))
    for legacy in ("TelemetryPanel", "BarsPanel", "telemetry_panel", "bars_panel", "flight_instruments",
                   "FlightInstrumentsScript", "_telemetry_label", "ProgressBar"):
        assert legacy not in text, legacy
    assert 'preload("res://src/cockpit_dashboard.gd")' in text
    assert 'cockpit_dashboard.name = "CockpitDashboard"' in text
    assert "cockpit_dashboard.update_from_telemetry(data)" in func_body(text, "on_telemetry")
    # flight_instruments.gd resta come libreria di helper per il cruscotto.
    dash = read("src/cockpit_dashboard.gd")
    for helper in ("clip_circle_halfplane(", "is_in_optimal_climb(", "normalized_vario("):
        assert "FlightInstrumentsScript." + helper in dash, helper


# --- Cruscotto grafico unificato -------------------------------------------------

DASH_BANDS = [("LETHAL_HEAT", 40.0, 44.0), ("DEEPS", 44.0, 49.0), ("TEMPERATE", 49.0, 59.0),
              ("HIGH_COLONY", 59.0, 63.8), ("RAREFACTION", 63.8, 70.0)]


def dash_zone(alt):
    """Replica di CockpitDashboard.zone_name_for_altitude."""
    a = 40.0 if alt != alt else alt
    for name, _lo, hi in DASH_BANDS:
        if a < hi:
            return name
    return DASH_BANDS[-1][0]


def dash_ratio(alt):
    if alt != alt:
        return 0.0
    return clamp((alt - 40.0) / 30.0, 0.0, 1.0)


def test_cockpit_dashboard_source():
    text = read("src/cockpit_dashboard.gd")
    c = gd_constants("src/cockpit_dashboard.gd")
    assert "const DASHBOARD_SIZE: Vector2 = Vector2(320.0, 484.0)" in text
    assert c["ALT_MIN_KM"] == 40.0 and c["ALT_MAX_KM"] == 70.0
    bands = re.findall(r'\{"name": "(\w+)", "min_km": ([\d.]+), "max_km": ([\d.]+), "color": Color\(', text)
    assert [(n, float(lo), float(hi)) for n, lo, hi in bands] == DASH_BANDS
    for sig in ("func update_from_telemetry(data: Dictionary) -> void",
                "static func altitude_to_ratio(alt_km_val: float) -> float",
                "static func zone_color_for_altitude(alt_km_val: float) -> Color",
                "static func gauge_ratio(value: float, min_val: float, max_val: float) -> float"):
        assert sig in text, sig
    for var in ("alt_km", "pitch_deg", "roll_deg", "vertical_speed", "aoa_deg", "is_stalled_aoa", "is_flying",
                "airspeed", "thrust", "temp_c", "wind_speed_ms", "acid_intensity", "pressure_bar", "energy",
                "oxygen", "balloon_stored_o2", "balloon_active", "suit_heat", "acid_wear"):
        assert re.search(r"(?m)^var %s: " % var, text), var
    assert "MOUSE_FILTER_IGNORE" in text
    draw = func_body(text, "_draw")
    for part in ("_draw_altimeter", "_draw_horizon", "_draw_vario_aoa", "_draw_gauges", "_draw_suit_gauges"):
        assert part in draw, part
    assert "func _draw_suit_bars" not in text and "func _draw_bar(" not in text, "vecchie barre rimosse"
    specs = func_body(text, "suit_gauge_specs")
    for label in ('"ENERGY"', '"OXYGEN"', '"SUIT HEAT"', '"ACID WEAR"'):
        assert label in specs, label
    status = func_body(text, "balloon_status_text")
    for label in ("BALLOON: ACTIVE", "BALLOON: READY", "BALLOON: LOW O2"):
        assert label in status, label
    flight = func_body(text, "flight_gauge_specs")
    for label in ('"AIR m/s"', '"TEMP °C"', '"WIND m/s"', '"THRUST %"', '"ACID %"'):
        assert label in flight, label
    gauges = func_body(text, "_draw_gauges")
    assert "flight_gauge_specs()" in gauges and '"P %.2f bar"' in gauges
    assert "THRUST %.0f%%" not in text and "ACID %.0f%%" not in text, "vecchie micro-barre rimosse"
    assert c["TEMP_WARN_C"] == 80.0 and c["TEMP_LETHAL_C"] == 117.0


@pytest.mark.parametrize("alt,zone", [(40.0, "LETHAL_HEAT"), (43.9, "LETHAL_HEAT"), (44.0, "DEEPS"), (48.9, "DEEPS"),
                                      (49.0, "TEMPERATE"), (52.0, "TEMPERATE"), (59.0, "HIGH_COLONY"),
                                      (63.79, "HIGH_COLONY"), (63.8, "RAREFACTION"), (70.0, "RAREFACTION"),
                                      (20.0, "LETHAL_HEAT"), (95.0, "RAREFACTION")])
def test_dashboard_zone_bands(alt, zone):
    assert dash_zone(alt) == zone
    r = dash_ratio(alt)
    assert 0.0 <= r <= 1.0


def test_dashboard_ratio_edge_cases():
    assert dash_ratio(40.0) == 0.0 and dash_ratio(70.0) == 1.0 and dash_ratio(55.0) == 0.5
    assert dash_ratio(float("nan")) == 0.0 and dash_zone(float("nan")) == "LETHAL_HEAT"
    # Bande contigue che coprono tutta la scala.
    for (_a, _lo, hi), (_b, lo2, _hi2) in zip(DASH_BANDS, DASH_BANDS[1:]):
        assert hi == lo2
    assert DASH_BANDS[0][1] == 40.0 and DASH_BANDS[-1][2] == 70.0


# --- Marker discreti ---------------------------------------------------------------

def marker_alpha(dist, behind, selected):
    """Replica di HudController.compute_marker_alpha."""
    if selected:
        return 0.65 if behind else 0.92
    if behind:
        return 0.22
    if not math.isfinite(dist):
        return 0.34
    return 0.55 + (0.34 - 0.55) * clamp((dist - 150.0) / 600.0, 0.0, 1.0)


def test_marker_alpha_replica():
    assert marker_alpha(100.0, False, True) >= 0.90
    assert marker_alpha(100.0, True, True) == 0.65
    assert marker_alpha(100.0, True, False) <= 0.25
    for d in (0.0, 150.0, 400.0, 750.0, 5000.0, float("nan"), float("inf")):
        a = marker_alpha(d, False, False)
        assert 0.34 <= a <= 0.55
    assert marker_alpha(750.0, False, False) == pytest.approx(0.34)
    assert marker_alpha(450.0, False, False) == pytest.approx(0.445)


def test_marker_discreet_source():
    text = read("src/hud_controller.gd")
    assert "static func compute_marker_alpha(distance_m: float, behind: bool, is_selected: bool) -> float" in text
    alpha = func_body(text, "compute_marker_alpha")
    for v in ("0.65", "0.92", "0.22", "lerpf(0.55, 0.34", "is_nan(distance_m)"):
        assert v in alpha, v
    c = gd_constants("src/hud_controller.gd")
    assert c["MARKER_FONT_SIZE"] == 11 and c["MARKER_SELECTED_FONT_SIZE"] == 12 and c["MARKER_OUTLINE_SIZE"] == 2
    assert "const MARKER_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)" in text
    place = func_body(text, "_place_world_marker")
    assert "marker.modulate.a = compute_marker_alpha(dist, behind, selected)" in place
    assert "radar_minimap.get_global_rect()" in place and "cockpit_dashboard.get_global_rect()" in place
    assert "behind and not selected" in place


# --- Audio: turbina elettrica e allarme discreto -------------------------------------

def alarm_env(phase, duty=0.28):
    if phase != phase or phase < 0.0 or phase >= duty:
        return 0.0
    return math.sin(math.pi * phase / duty) ** 2


def test_alarm_envelope_replica():
    c = gd_constants("src/procedural_audio.gd")
    duty = c["ALARM_DUTY"]
    assert alarm_env(0.0, duty) == 0.0
    assert alarm_env(duty / 2.0, duty) == pytest.approx(1.0)
    assert alarm_env(duty - 1e-4, duty) < 1e-3
    assert alarm_env(0.5, duty) == 0.0 and alarm_env(float("nan"), duty) == 0.0
    # Variazione tra campioni contigui piccola: nessuno scatto (22050 Hz, 1.2 Hz).
    step = c["ALARM_PULSE_HZ"] / c["MIX_RATE"]
    worst = max(abs(alarm_env(i * step, duty) - alarm_env((i + 1) * step, duty)) for i in range(int(1.0 / step)))
    assert worst < 0.002


def test_soft_alarm_and_engine_source():
    text = read("src/procedural_audio.gd")
    env = func_body(text, "alarm_envelope")
    assert "pow(sin(PI * phase / ALARM_DUTY), 2.0)" in env
    sample = func_body(text, "alarm_sample")
    assert "ALARM_MAX_AMP * env" in sample and "lerpf(ALARM_FREQ_MIN, ALARM_FREQ_MAX" in sample
    assert "tone * 1.6" not in text, "niente hard clipping dell'allarme"
    upd = func_body(text, "update_from_telemetry")
    assert "in_storm" not in upd and "overheat_warning" not in upd
    assert "ALARM_HEAT_PCT" in upd and "ALARM_OXYGEN_PCT" in upd and '"stalled"' in upd
    c = gd_constants("src/procedural_audio.gd")
    assert c["ALARM_HEAT_PCT"] == 65.0 and c["ALARM_OXYGEN_PCT"] == 18.0
    synth = func_body(text, "synthesize_buffer")
    assert "_engine_smooth += (engine_target - _engine_smooth) * engine_alpha" in synth
    assert "clampf(ENGINE_SMOOTH_RATE * dt, 0.0, 1.0)" in synth
    for k in ("ENGINE_MAX_AMP", "ENGINE_WHINE_Q", "ENGINE_WHINE2_Q", "ENGINE_JET_Q", "svf_bp_coeffs(", "_svf_step(noise"):
        assert k in synth, k
    assert "jet * 0.95 + wh1 * 0.90 + wh2 * 0.25 + sin(TAU * _engine_phase) * 0.06" in synth
    assert "minf(freq * 1.6, minf(ENGINE_WHINE2_MAX_HZ, rate * SVF_MAX_FC_RATIO))" in synth
    # Micro-turbina: nessuna fondamentale grave ne' modulazione lenta di pale.
    for old in ("_fifth_phase", "_prop_phase", "_fan_lp", "ENGINE_AIR_CUTOFF_HZ", "blades"):
        assert old not in text, old


def alarm_on(data):
    """Replica della condizione di allarme di ProceduralAudio.update_from_telemetry."""
    state = data.get("state", 1)
    if state in (0, 2):
        return False
    return data.get("suit_heat", 0.0) >= 65.0 or data.get("stalled", False) or data.get("oxygen", 100.0) < 18.0


def test_alarm_only_for_vital_emergencies():
    storm = {"state": 1, "in_storm": True, "suit_heat": 20.0, "oxygen": 80.0}
    assert not alarm_on(storm)
    assert alarm_on(dict(storm, suit_heat=65.0))
    assert alarm_on(dict(storm, oxygen=17.0))
    assert alarm_on(dict(storm, stalled=True))
    assert not alarm_on(dict(storm, suit_heat=64.9, oxygen=18.0))
    assert not alarm_on(dict(storm, state=0, suit_heat=90.0))


# --------------------------------------------------------------------------------
# 12c. Tuoni realistici, fascia di quiete e nuvole 3D irregolari
# --------------------------------------------------------------------------------

def test_lightning_rarer_constants(weather_c):
    assert weather_c["BASE_LIGHTNING_RATE"] == 0.08
    assert weather_c["LIGHTNING_CELL_RATE_SCALE"] == 0.35
    assert weather_c["NEAR_LIGHTNING_DIST_M"] == 220.0
    assert weather_c["STRIKE_THRESHOLD_MIN"] == 1.15 and weather_c["STRIKE_THRESHOLD_SPAN"] == 1.70
    # Invariati.
    assert weather_c["DEEP_LIGHTNING_MAX_ALT_KM"] == 53.0 and weather_c["FLASH_DECAY_RATE"] == 3.2
    assert weather_c["MAX_VERTICAL_FLOW_MS"] == 18.0 and weather_c["MAX_SWIRL_MS"] == 22.0


def test_strike_threshold_replica(weather_c):
    vals = [strike_threshold(weather_c, i) for i in range(64)]
    assert all(1.15 <= v <= 2.85 for v in vals)
    assert len({round(v, 3) for v in vals[:8]}) >= 5, "almeno 5 soglie distinte nei primi 8"
    assert strike_threshold(weather_c, -3) == strike_threshold(weather_c, 0)
    text = read("src/weather_system.gd")
    body = func_body(text, "strike_threshold")
    assert "0.61803398875" in body and "sin(n * 2.17 + 0.7)" in body
    assert "STRIKE_THRESHOLD_MIN + STRIKE_THRESHOLD_SPAN * u" in body


def test_near_far_strikes_source():
    text = read("src/weather_system.gd")
    step = func_body(text, "step_lightning")
    assert "strike_threshold(_strike_count)" in step
    assert 'result["is_near"] = distance < NEAR_LIGHTNING_DIST_M' in step
    assert '"is_near": false' in step
    c = gd_constants("src/weather_system.gd")
    assert c["NEAR_SPREAD_MIN_M"] == 55.0 and c["NEAR_SPREAD_MAX_M"] == 185.0
    assert c["FAR_SPREAD_MIN_M"] == 300.0 and c["FAR_SPREAD_MAX_M"] == 760.0
    # Geometria: vicini sempre < 220 m, lontani sempre >= 280 m (mid del fulmine).
    # top = +70..120 m, lunghezza 90..160 m -> mid tra -10 e +75 m in verticale.
    max_near = math.hypot(c["NEAR_SPREAD_MAX_M"], 75.0)
    assert max_near < 220.0
    assert c["FAR_SPREAD_MIN_M"] >= 280.0
    assert "LIGHTNING_CELL_RATE_SCALE" in func_body(text, "lightning_rate_at")


def near_factor(d):
    if d != d:
        return 0.0
    return clamp(1.0 - (max(d, 0.0) - 60.0) / 300.0, 0.0, 1.0)


def thunder_env(age, nf):
    """Replica di ProceduralAudio.thunder_envelope -> (crack, swell, total)."""
    nf = 0.0 if nf != nf else clamp(nf, 0.0, 1.0)
    dur = 6.2 + (4.2 - 6.2) * nf
    if age != age or age < 0.0 or age >= dur:
        return 0.0, 0.0, 0.0
    t_peak = 1.05 + (0.30 - 1.05) * nf
    crack = 0.0
    if nf > 0.15 and age < 0.24:
        crack = nf * math.sin(clamp(age / 0.015, 0.0, 1.0) * math.pi * 0.5) * math.exp(-age * 16.0)
    if age <= t_peak:
        swell = (age / t_peak) ** (1.65 + (1.25 - 1.65) * nf)
    else:
        after = age - t_peak
        swell = math.exp(-after * (0.65 + 0.30 * nf)) * (0.80 + 0.20 * math.cos(after * 3.2)) * clamp((dur - age) / 0.5, 0.0, 1.0)
    return crack, swell, clamp(max(crack, swell), 0.0, 1.0)


def test_thunder_constants_and_source():
    c = gd_constants("src/procedural_audio.gd")
    expect = {"THUNDER_FREQ_MIN": 24.0, "THUNDER_FREQ_MAX": 58.0, "THUNDER_NEAR_DIST_M": 220.0,
              "THUNDER_DISTANCE_REF_M": 250.0, "THUNDER_NEAR_DURATION_S": 4.2, "THUNDER_FAR_DURATION_S": 6.2,
              "THUNDER_CRACK_DURATION_S": 0.24, "THUNDER_FAR_CUTOFF_HZ": 62.0, "THUNDER_NEAR_CUTOFF_HZ": 165.0,
              "THUNDER_CRACK_LOW_HZ": 260.0, "THUNDER_CRACK_HIGH_HZ": 1800.0}
    for k, v in expect.items():
        assert c[k] == v, k
    text = read("src/procedural_audio.gd")
    assert "static func thunder_near_factor(distance_m: float) -> float" in text
    assert "static func thunder_envelope(age_s: float, near_factor: float) -> Dictionary" in text
    assert "func trigger_thunder(intensity: float = 1.0, distance_m: float = 120.0) -> void" in text
    trig = func_body(text, "trigger_thunder")
    for k in ("thunder_near_factor(distance_m)", "thunder_attenuation(", "_thunder_age = 0.0",
              "lerpf(THUNDER_FREQ_MIN, THUNDER_FREQ_MAX, _thunder_near)"):
        assert k in trig, k
    synth = func_body(text, "synthesize_buffer")
    assert "lerpf(THUNDER_FAR_CUTOFF_HZ, THUNDER_NEAR_CUTOFF_HZ, _thunder_near)" in synth
    assert "_thunder_lp2" in synth and "_crack_lp_hi - _crack_lp_lo" in synth
    assert "_thunder_freq * 0.67" in synth


def test_thunder_envelope_replica():
    # Lontano: niente schiocco, crescita graduale, climax a 1.05 s, coda di ~6 s.
    far = [thunder_env(t, 0.0) for t in (0.0, 0.10, 0.35, 1.05, 3.0, 6.0)]
    assert all(f[0] == 0.0 for f in far)
    assert far[0][1] == 0.0 and far[1][1] < far[2][1] < far[3][1]
    assert far[3][1] == pytest.approx(1.0) and 0.0 < far[4][1] < 1.0
    assert thunder_env(6.25, 0.0) == (0.0, 0.0, 0.0)
    # Vicino: schiocco > 0.5 nei primi 50 ms, climax a 0.30 s, finito a 4.2 s.
    assert max(thunder_env(t, 1.0)[0] for t in (0.005, 0.015, 0.03, 0.05)) > 0.5
    assert thunder_env(0.30, 1.0)[1] == pytest.approx(1.0)
    assert thunder_env(0.30, 1.0)[1] > thunder_env(0.30, 0.0)[1]
    assert thunder_env(4.25, 1.0) == (0.0, 0.0, 0.0)
    for nf in (0.0, 0.3, 0.7, 1.0):
        for i in range(70):
            cr, sw, tot = thunder_env(i * 0.1, nf)
            assert 0.0 <= tot <= 1.0 and cr >= 0.0 and sw >= 0.0
    assert near_factor(30.0) == 1.0 and near_factor(500.0) == 0.0 and near_factor(float("nan")) == 0.0
    assert near_factor(210.0) == pytest.approx(0.5)


def thunder_delay(d):
    if d != d:
        return 0.0
    return clamp(max(d - 40.0, 0.0) / 343.0, 0.0, 2.6)


def test_thunder_delay_replica_and_source():
    assert thunder_delay(0.0) == 0.0 and thunder_delay(40.0) == 0.0
    assert 0.0 < thunder_delay(100.0) < thunder_delay(219.0) < 0.55
    assert thunder_delay(600.0) > 1.5 and thunder_delay(5000.0) == 2.6
    text = read("src/main.gd")
    c = gd_constants("src/main.gd")
    assert c["MAX_THUNDER_DELAY_S"] == 2.6 and c["SPEED_OF_SOUND_MS"] == 343.0 and c["THUNDER_SYNC_DIST_M"] == 40.0
    body = func_body(text, "thunder_delay_for_distance")
    assert "clampf(maxf(distance_m - THUNDER_SYNC_DIST_M, 0.0) / SPEED_OF_SOUND_MS, 0.0, MAX_THUNDER_DELAY_S)" in body
    assert "thunder_delay_for_distance(distance_m)" in func_body(text, "_on_lightning_struck")


def calm_factor(alt):
    """Replica di AtmosphereVisuals.calm_band_factor."""
    if alt != alt or math.isinf(alt):
        return 0.0
    c = gd_constants("src/atmosphere_visuals.gd")
    lo0 = c["CALM_BAND_MIN_KM"] - c["CALM_RAMP_OUT_KM"]
    lo1 = c["CALM_BAND_MIN_KM"] + c["CALM_RAMP_IN_KM"]
    hi0 = c["CALM_BAND_MAX_KM"] - c["CALM_RAMP_IN_KM"]
    hi1 = c["CALM_BAND_MAX_KM"] + c["CALM_RAMP_OUT_KM"]
    if alt <= lo0 or alt >= hi1:
        return 0.0

    def s(x):
        x = clamp(x, 0.0, 1.0)
        return x * x * (3.0 - 2.0 * x)
    if alt < lo1:
        return s((alt - lo0) / (lo1 - lo0))
    if alt > hi0:
        return s((hi1 - alt) / (hi1 - hi0))
    return 1.0


@pytest.mark.parametrize("alt,expected", [(51.5, 1.0), (53.0, 1.0), (54.0, 1.0), (55.0, 1.0), (56.0, 1.0),
                                          (47.0, 0.0), (62.0, 0.0), (50.75, 0.5), (56.75, 0.5),
                                          (50.0, 0.0), (57.5, 0.0), (49.5, 0.0), (58.5, 0.0)])
def test_calm_band_factor_replica(alt, expected):
    assert calm_factor(alt) == pytest.approx(expected)


def test_calm_band_source():
    text = read("src/atmosphere_visuals.gd")
    c = gd_constants("src/atmosphere_visuals.gd")
    assert c["CALM_BAND_MIN_KM"] == 51.0 and c["CALM_BAND_MAX_KM"] == 56.5 and c["CALM_FOG_MULTIPLIER"] == 0.22
    assert c["CALM_RAMP_OUT_KM"] == 1.0 and c["CALM_RAMP_IN_KM"] == 0.5
    assert "static func calm_band_factor(alt_km: float) -> float" in text
    upd = func_body(text, "update_for_altitude")
    assert "lerpf(1.0, CALM_FOG_MULTIPLIER, calm)" in upd
    assert "CALM_SUN_BOOST * calm" in upd and c["CALM_SUN_BOOST"] == 0.35
    # Cielo del canyon: zenit verso CALM_SKY_TOP (55%), orizzonte verso CALM_SKY_HORIZON (50%).
    assert "const CALM_SKY_TOP: Color = Color(0.68, 0.78, 0.88)" in text
    assert "const CALM_SKY_HORIZON: Color = Color(0.96, 0.88, 0.68)" in text
    assert "const CALM_SUN_GOLD: Color = Color(1.0, 0.90, 0.68)" in text
    assert c["CALM_SKY_TOP_MIX"] == 0.55 and c["CALM_SKY_HORIZON_MIX"] == 0.5
    assert "CALM_SKY_TOP, CALM_SKY_TOP_MIX * calm" in upd and "CALM_SKY_HORIZON, CALM_SKY_HORIZON_MIX * calm" in upd
    assert "and calm < 0.75" in upd
    assert calm_factor(float("nan")) == 0.0 and calm_factor(float("inf")) == 0.0


def test_cloud_decks_two_oceans():
    text = read("src/atmosphere_visuals.gd")
    decks = re.findall(r'\{"alt_km": ([\d.]+),.*?"relief_m": ([\d.]+), "seed": ([\d.]+)\}', text)
    assert [(float(a), float(r), float(sd)) for a, r, sd in decks] == [
        (46.5, 52.0, 1.0), (50.2, 72.0, 2.0), (56.8, 65.0, 3.0), (64.5, 42.0, 4.0)]
    cov = [(float(a), float(b)) for a, b in re.findall(r'"coverage": ([\d.]+), "opacity": ([\d.]+)', text)]
    assert cov == [(0.88, 0.94), (0.92, 0.96), (0.84, 0.92), (0.48, 0.55)]
    # Nessuno strato dentro il canyon di quiete 51-56.5 km.
    assert all(not (51.0 <= float(a) <= 56.5) for a, _r, _s in decks)
    c = gd_constants("src/atmosphere_visuals.gd")
    assert c["CLOUD_PLANE_SIZE"] == 5600.0 and c["CLOUD_SUBDIVISIONS"] == 64 and c["CLOUD_SNAP_STEP_M"] == 87.5
    assert c["BILLOW_CLUSTER_COUNT"] == 36 and c["BILLOW_LOWER_COUNT"] == 22 and c["BILLOW_SPAN_M"] == 1800.0
    assert (c["BILLOW_LOWER_ALPHA"], c["BILLOW_UPPER_ALPHA"]) == (0.78, 0.72)
    assert (c["BILLOW_LOWER_EMISSION"], c["BILLOW_UPPER_EMISSION"], c["BILLOW_ROUGHNESS"]) == (0.18, 0.22, 0.95)
    assert "const BILLOW_LOWER_ALT_KM: Vector2 = Vector2(50.3, 50.8)" in text
    assert "const BILLOW_UPPER_ALT_KM: Vector2 = Vector2(56.2, 56.7)" in text
    # PlaneMesh: suddivisioni + 1 segmenti -> passo dei vertici = lato / 65 = 87.5 m (= snap).
    assert "const CLOUD_MESH_SIZE_M: float = CLOUD_SNAP_STEP_M * (CLOUD_SUBDIVISIONS + 1)" in text
    build = func_body(text, "_build_clouds")
    for k in ("plane.subdivide_width = CLOUD_SUBDIVISIONS", "plane.subdivide_depth = CLOUD_SUBDIVISIONS",
              '"relief_height"', '"deck_seed"', '"sun_dir"', "_build_billows()", "extra_cull_margin"):
        assert k in build, k
    proc = func_body(text, "_process")
    assert "snappedf(p.x, CLOUD_SNAP_STEP_M)" in proc and "snappedf(p.z, CLOUD_SNAP_STEP_M)" in proc
    assert "_update_billows(delta, p)" in proc
    bill = func_body(text, "_build_billows")
    for k in ('"CloudBillows"', "BILLOW_LOWER_ALT_KM if lower else BILLOW_UPPER_ALT_KM", "lerpf(band.x, band.y",
              "lerpf(35.0, 95.0", "SHADOW_CASTING_SETTING_OFF", "BILLOW_LOWER_COUNT",
              "BILLOW_LOWER_ALPHA, BILLOW_LOWER_EMISSION", "BILLOW_UPPER_ALPHA, BILLOW_UPPER_EMISSION"):
        assert k in bill, k
    mat = func_body(text, "_billow_material")
    for k in ("TRANSPARENCY_ALPHA", "SHADING_MODE_PER_PIXEL", "m.roughness = BILLOW_ROUGHNESS",
              "m.emission_enabled = true", "color.r * emission_k"):
        assert k in mat, k
    assert "SHADING_MODE_UNSHADED" not in mat
    assert "fposmod(" in func_body(text, "_update_billows")
    assert "var cloud_billows: Array[Node3D] = []" in text


def test_helmet_wind_constants_and_source():
    """Vento: corpo scuro + due sibili SVF legati ad airspeed, raffiche aperiodiche (niente sirena)."""
    text = read("src/procedural_audio.gd")
    c = gd_constants("src/procedural_audio.gd")
    assert (c["WIND_CUTOFF_MIN_HZ"], c["WIND_CUTOFF_MAX_HZ"], c["WIND_BODY_GAIN"]) == (110.0, 340.0, 0.34)
    assert (c["WIND_WHISTLE1_MIN_HZ"], c["WIND_WHISTLE1_MAX_HZ"], c["WIND_WHISTLE1_Q"]) == (1100.0, 2400.0, 7.5)
    assert (c["WIND_WHISTLE2_MIN_HZ"], c["WIND_WHISTLE2_MAX_HZ"], c["WIND_WHISTLE2_Q"]) == (1850.0, 3600.0, 10.0)
    assert c["WIND_WHISTLE_SPEED_REF_MS"] == 65.0 and c["WIND_WHISTLE_GAIN"] == 0.36
    assert c["WIND_WHISTLE1_Q"] < 12.0 and c["WIND_WHISTLE2_Q"] < 12.0
    body = func_body(text, "synthesize_buffer")
    assert "lerpf(WIND_CUTOFF_MIN_HZ, WIND_CUTOFF_MAX_HZ, wind_amt)" in body
    assert "_wind_lp2 * wind_amt * WIND_BODY_GAIN" in body
    assert "0.0 if docked else clampf(airspeed / WIND_WHISTLE_SPEED_REF_MS, 0.0, 1.0)" in body
    assert "pow(speed_norm, 1.35)" in body
    assert "_wind_gust_lp += gust_alpha * (noise - _wind_gust_lp)" in body
    assert "lerpf(WIND_WHISTLE1_MIN_HZ, WIND_WHISTLE1_MAX_HZ, speed_norm)" in body
    assert "lerpf(WIND_WHISTLE2_MIN_HZ, WIND_WHISTLE2_MAX_HZ, speed_norm)" in body
    assert "svf_bp_coeffs(wf1, WIND_WHISTLE1_Q, rate)" in body and "svf_bp_coeffs(wf2, WIND_WHISTLE2_Q, rate)" in body
    assert "_svf_step(noise, " in body
    assert "_whistle_lfo" not in text and "var _wind_gust_lp: float = 0.0" in text
    assert "WIND_MAX_GAIN" not in text and "wind_amt *= 0.25" in body


def svf_bp_coeffs(fc, q, rate):
    """Replica di ProceduralAudio.svf_bp_coeffs: (a1, a2, a3, k) del passa-banda ZDF."""
    sr = max(rate, 1000.0)
    fc = clamp(fc, 20.0, sr * 0.42)
    g = math.tan(math.pi * fc / sr)
    k = 1.0 / max(q, 0.5)
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    return a1, a2, g * a2, k


class SvfReplica:
    def __init__(self):
        self.ic1 = 0.0
        self.ic2 = 0.0

    def step(self, x, c):
        a1, a2, a3, k = c
        v3 = x - self.ic2
        v1 = a1 * self.ic1 + a2 * v3
        v2 = self.ic2 + a2 * self.ic1 + a3 * v3
        self.ic1 = 2.0 * v1 - self.ic1
        self.ic2 = 2.0 * v2 - self.ic2
        return k * v1


def test_svf_bandpass_coefficients_and_response():
    a1, a2, a3, k = svf_bp_coeffs(2000.0, 15.0, 22050.0)
    g = math.tan(math.pi * 2000.0 / 22050.0)
    assert k == pytest.approx(1.0 / 15.0)
    assert a1 == pytest.approx(1.0 / (1.0 + g * (g + k)))
    assert a2 == pytest.approx(g * a1) and a3 == pytest.approx(g * a2)
    for fc, q in ((1.0e9, 15.0), (-50.0, 15.0), (2000.0, 0.0), (2000.0, -3.0)):
        assert all(math.isfinite(v) for v in svf_bp_coeffs(fc, q, 22050.0))
    c = (a1, a2, a3, k)
    peaks = {}
    for f in (2000.0, 6000.0, 600.0):
        flt, peak = SvfReplica(), 0.0
        for i in range(8000):
            y = flt.step(math.sin(math.tau * f * i / 22050.0), c)
            if i > 4000:
                peak = max(peak, abs(y))
        peaks[f] = peak
    assert 0.85 < peaks[2000.0] < 1.15
    assert peaks[6000.0] < 0.15 and peaks[600.0] < 0.15


def test_svf_source_matches_replica():
    text = read("src/procedural_audio.gd")
    body = func_body(text, "svf_bp_coeffs")
    for k in ("tan(PI * fc / sr)", "1.0 / maxf(q, 0.5)", "clampf(fc_hz, 20.0, sr * SVF_MAX_FC_RATIO)", "Vector4(a1, a2, g * a2, k)"):
        assert k in body, k
    assert gd_constants("src/procedural_audio.gd")["SVF_MAX_FC_RATIO"] == 0.42


def helmet_wind_stats(c, airspeed, seconds=0.75, rate=22050.0, volume=0.35, wind_ms=80.0, turb=1.5):
    """Replica del ramo vento di synthesize_buffer: (rms, rapporto differenziale/rms)."""
    rnd = __import__("random").Random(7)
    amt = clamp(airspeed / 75.0 * 0.6 + wind_ms / 108.0 * 0.25 + turb * 0.1, 0.0, 1.0)
    cutoff = c["WIND_CUTOFF_MIN_HZ"] + (c["WIND_CUTOFF_MAX_HZ"] - c["WIND_CUTOFF_MIN_HZ"]) * amt
    alpha = clamp(2.0 * math.pi * cutoff / rate, 0.0, 1.0)
    dt = 1.0 / rate
    speed_norm = clamp(airspeed / c["WIND_WHISTLE_SPEED_REF_MS"], 0.0, 1.0)
    gust_rate = clamp(turb, 0.0, 3.0)
    gust_alpha = clamp(math.tau * (0.9 + 0.6 * gust_rate) * dt, 0.0, 1.0)
    whistle_amt = speed_norm ** 1.35 * min(1.0, 0.85 + 0.15 * gust_rate)
    f1, f2 = SvfReplica(), SvfReplica()
    lp = lp2 = gust_lp = 0.0
    out = []
    for _ in range(int(seconds * rate)):
        noise = rnd.uniform(-1.0, 1.0)
        lp += alpha * (noise - lp)
        lp2 += alpha * (lp - lp2)
        gust_lp += gust_alpha * (noise - gust_lp)
        s = lp2 * amt * c["WIND_BODY_GAIN"]
        if whistle_amt > 0.0001:
            g_mod = clamp(gust_lp * 18.0, -1.0, 1.0)
            wf1 = (c["WIND_WHISTLE1_MIN_HZ"] + (c["WIND_WHISTLE1_MAX_HZ"] - c["WIND_WHISTLE1_MIN_HZ"]) * speed_norm) * (1.0 + 0.05 * g_mod)
            wf2 = (c["WIND_WHISTLE2_MIN_HZ"] + (c["WIND_WHISTLE2_MAX_HZ"] - c["WIND_WHISTLE2_MIN_HZ"]) * speed_norm) * (1.0 - 0.04 * g_mod)
            bp1 = f1.step(noise, svf_bp_coeffs(wf1, c["WIND_WHISTLE1_Q"], rate))
            bp2 = f2.step(noise, svf_bp_coeffs(wf2, c["WIND_WHISTLE2_Q"], rate))
            wgain = c["WIND_WHISTLE_GAIN"] * whistle_amt * (0.85 + 0.25 * max(0.0, g_mod))
            s += (bp1 * 0.65 + bp2 * 0.45) * wgain
        out.append(clamp(s * volume * 2.0, -1.0, 1.0))
    out = out[len(out) // 3:]
    rms = math.sqrt(sum(v * v for v in out) / len(out))
    diff = math.sqrt(sum((out[i] - out[i - 1]) ** 2 for i in range(1, len(out))) / (len(out) - 1))
    return rms, diff / max(rms, 1e-6)


def test_helmet_wind_whistle_follows_airspeed_replica():
    c = gd_constants("src/procedural_audio.gd")
    slow, mid, fast = (helmet_wind_stats(c, v) for v in (5.0, 25.0, 70.0))
    assert fast[0] < 0.14 and fast[0] > 0.005
    assert fast[1] > 0.35, "sibilo risonante ad alta velocita'"
    assert slow[1] < 0.16, "da fermi niente fischio nonostante il vento zonale"
    assert fast[0] > mid[0] * 1.8, "il sibilo cresce con la velocita'"
    assert slow[1] < mid[1] < fast[1]


def test_engine_turbine_replica_pitch_rises_with_thrust():
    c = gd_constants("src/procedural_audio.gd")
    rate = 22050.0

    def zero_cross_hz(load):
        rnd = __import__("random").Random(3)
        jet, w1, w2 = SvfReplica(), SvfReplica(), SvfReplica()
        freq = c["ENGINE_FREQ_MIN"] + (c["ENGINE_FREQ_MAX"] - c["ENGINE_FREQ_MIN"]) * load
        jfreq = c["ENGINE_JET_FREQ_MIN"] + (c["ENGINE_JET_FREQ_MAX"] - c["ENGINE_JET_FREQ_MIN"]) * load
        cj = svf_bp_coeffs(jfreq, c["ENGINE_JET_Q"], rate)
        c1 = svf_bp_coeffs(freq, c["ENGINE_WHINE_Q"], rate)
        c2 = svf_bp_coeffs(min(freq * 1.6, min(c["ENGINE_WHINE2_MAX_HZ"], rate * c["SVF_MAX_FC_RATIO"])), c["ENGINE_WHINE2_Q"], rate)
        phase, prev, crossings, n = 0.0, 0.0, 0, 22050
        for _ in range(n):
            x = rnd.uniform(-1.0, 1.0)
            phase = (phase + freq / rate) % 1.0
            v = jet.step(x, cj) * 0.95 + w1.step(x, c1) * 0.90 + w2.step(x, c2) * 0.25 + math.sin(math.tau * phase) * 0.06
            if (v < 0.0) != (prev < 0.0):
                crossings += 1
            prev = v
        return crossings * 0.5 * rate / n

    low, high = zero_cross_hz(0.2), zero_cross_hz(1.0)
    assert high > low * 1.25


def test_cloud_shader_contrast():
    frag = read("shaders/venus_cloud_layer.gdshader")
    assert "slope_light = clamp(0.45 + slope * 2.8, 0.0, 1.0);" in frag
    assert "cloud_color.rgb * 1.22" in frag
    assert "0.65 + 0.7 * crest_factor" in frag
    assert "texture(" not in frag and "sampler2D" not in frag


def _rot(axis, ang):
    """Matrice di rotazione 3x3 (colonne = assi della Basis) attorno ad axis."""
    x, y, z = axis
    c, s_ = math.cos(ang), math.sin(ang)
    t = 1.0 - c
    return [[t * x * x + c, t * x * y - s_ * z, t * x * z + s_ * y],
            [t * x * y + s_ * z, t * y * y + c, t * y * z - s_ * x],
            [t * x * z - s_ * y, t * y * z + s_ * x, t * z * z + c]]


def _mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def upright_balloon_basis(pilot, fallback=(0.0, 0.0, -1.0)):
    """Replica di PlayerController.upright_balloon_basis: ritorna (x, y, z) della Basis."""
    fwd = (-pilot[0][2], -pilot[1][2], -pilot[2][2])
    flat = (fwd[0], 0.0, fwd[2])
    if flat[0] ** 2 + flat[2] ** 2 < 0.0001:
        flat = (fallback[0], 0.0, fallback[2])
    if flat[0] ** 2 + flat[2] ** 2 < 0.0001:
        flat = (0.0, 0.0, -1.0)
    n = math.hypot(flat[0], flat[2])
    f = (flat[0] / n, 0.0, flat[2] / n)
    z = (-f[0], 0.0, -f[2])
    y = (0.0, 1.0, 0.0)
    x = (y[1] * z[2] - y[2] * z[1], y[2] * z[0] - y[0] * z[2], y[0] * z[1] - y[1] * z[0])
    return x, y, z


@pytest.mark.parametrize("pitch", [0.0, 45.0, -45.0, 89.0, -89.0, 90.0, -90.0])
@pytest.mark.parametrize("roll", [0.0, 60.0, -60.0, 180.0])
def test_upright_balloon_basis_replica(pitch, roll):
    for yaw in (0.0, 37.0, -110.0, 180.0):
        pilot = _mul(_mul(_rot((0, 1, 0), math.radians(yaw)), _rot((1, 0, 0), math.radians(pitch))),
                     _rot((0, 0, -1), math.radians(roll)))
        x, y, z = upright_balloon_basis(pilot, (0.6, 0.0, -0.8))
        assert y == (0.0, 1.0, 0.0)
        for v in (x, y, z):
            assert all(c == c for c in v) and math.isclose(math.hypot(*v), 1.0, abs_tol=1e-9)
        assert abs(sum(a * b for a, b in zip(x, z))) < 1e-9 and abs(sum(a * b for a, b in zip(y, z))) < 1e-9
        assert abs(x[1]) < 1e-12 and abs(z[1]) < 1e-12


def test_upright_balloon_source():
    text = read("src/player_controller.gd")
    assert "const BALLOON_ANCHOR_LOCAL: Vector3 = Vector3(0.0, 0.35, 0.0)" in text
    assert "var _balloon_flat_heading: Vector3 = Vector3.FORWARD" in text
    assert "static func upright_balloon_basis(pilot_basis: Basis, fallback_flat: Vector3 = Vector3.FORWARD) -> Basis:" in text
    fn = func_body(text, "upright_balloon_basis")
    assert "Basis.looking_at(flat.normalized(), Vector3.UP)" in fn and "fallback_flat" in fn
    build = func_body(text, "_build_balloon")
    assert "_balloon_root.position = BALLOON_ANCHOR_LOCAL" in build and "_visual_root.add_child(_balloon_root)" in build
    assert "_update_balloon_pose()" in func_body(text, "_update_visuals")
    pose = func_body(text, "_update_balloon_pose")
    for k in ("upright_balloon_basis(pilot_basis, _balloon_flat_heading)", "Basis.from_scale(Vector3.ONE * maxf(_balloon_scale, 0.001))",
              "global_position + BALLOON_ANCHOR_LOCAL", "pilot_basis.inverse() * scaled", "_balloon_flat_heading = flat.normalized()"):
        assert k in pose, k


# --------------------------------------------------------------------------------
# 13. Godot headless (solo se il binario e' disponibile)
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


# --- Iterazione: motore 1-0 / \\ / Shift, correnti raddoppiate, quadranti integrati ---

def throttle_preset(keycode, physical=0, unicode=0):
    KEY_0, KEY_1, KEY_9, KEY_BACKSLASH = 48, 49, 57, 92
    KEY_KP_0, KEY_KP_1, KEY_KP_9 = 4194438, 4194439, 4194447
    if keycode == KEY_BACKSLASH or physical == KEY_BACKSLASH or unicode == 92:
        return 0.0
    for code in (keycode, physical):
        if KEY_1 <= code <= KEY_9:
            return (code - KEY_1 + 1) * 0.1
        if code in (KEY_0, KEY_KP_0):
            return 1.0
        if KEY_KP_1 <= code <= KEY_KP_9:
            return (code - KEY_KP_1 + 1) * 0.1
    return -1.0


def effective_thrust(preset, boost, can_thrust):
    if not can_thrust:
        return 0.0
    f = lambda v: 0.0 if (v != v or v in (float("inf"), float("-inf"))) else v
    return min(max(max(min(max(f(preset), 0.0), 1.0), min(max(f(boost), 0.0), 1.0)), 0.0), 1.0)


@pytest.mark.parametrize("key,want", [(49 + i, (i + 1) * 0.1) for i in range(9)] + [(48, 1.0), (4194438, 1.0), (4194441, 0.3), (92, 0.0), (65, -1.0)])
def test_throttle_preset_replica(key, want):
    assert throttle_preset(key) == pytest.approx(want)


def test_throttle_backslash_italian_layout():
    assert throttle_preset(0, 96, 92) == 0.0
    assert throttle_preset(0, 51) == pytest.approx(0.3)


@pytest.mark.parametrize("preset,boost,can,want", [(0.3, 1.0, True, 1.0), (0.3, 0.0, True, 0.3), (0.8, 1.0, False, 0.0),
                                                    (0.8, 0.0, False, 0.0), (float("nan"), float("inf"), True, 0.0), (2.0, -1.0, True, 1.0)])
def test_effective_thrust_replica(preset, boost, can, want):
    assert effective_thrust(preset, boost, can) == pytest.approx(want)


def test_throttle_source():
    text = read("src/player_controller.gd")
    assert re.search(r"(?m)^var throttle_preset: float = 0\.0", text)
    assert "static func throttle_preset_from_key(keycode: int, physical_keycode: int = 0, unicode: int = 0) -> float" in text
    assert "static func effective_thrust_ratio(preset: float, boost_action: float, can_thrust: bool) -> float" in text
    keyf = func_body(text, "throttle_preset_from_key")
    for part in ("KEY_BACKSLASH", "unicode == 92", "KEY_KP_0", "KEY_KP_1", "KEY_KP_9", "KEY_0", "KEY_1", "KEY_9"):
        assert part in keyf, part
    eff = func_body(text, "effective_thrust_ratio")
    assert "clampf(maxf(clampf(_finite(preset), 0.0, 1.0), clampf(_finite(boost_action), 0.0, 1.0)), 0.0, 1.0)" in eff
    fly = func_body(text, "_process_flying")
    assert 'thrust_ratio = effective_thrust_ratio(throttle_preset, Input.get_action_strength("thrust"), suit.can_use_thrust())' in fly
    unh = func_body(text, "_unhandled_input")
    assert "state != FlightState.FLYING" in unh and "get_tree().paused" in unh and "k.echo" in unh
    assert "set_input_as_handled()" in unh
    for fn in ("dock_at", "launch", "respawn", "_die"):
        assert "throttle_preset = 0.0" in func_body(text, fn), fn


def test_hint_mentions_throttle_keys():
    hud = read("src/hud_controller.gd")
    assert '1-0/\\\\ thrust (SHIFT 100%)' in hud and "TAB target" in hud and "ESC pause" in hud


DOUBLED = {"colonne_thermique_nord": 180.0, "colonne_thermique_ouest": 160.0, "chute_des_profondeurs": 200.0,
           "colonne_thermique_est": 220.0, "colonne_thermique_nord_ouest": 220.0, "abime_oriental": 220.0}
VORTICES = {"styx_maelstrom": 150.0, "aquillon_cyclone": 130.0, "vortex_meridional": 160.0}


def test_drafts_doubled_json_and_fallback(data):
    cells = {c["id"]: c for c in data["weather_cells"]}
    for cid, r in {**DOUBLED, **VORTICES}.items():
        assert cells[cid]["radius_m"] == r, cid
        assert (cells[cid]["kind"] == "storm_vortex") == (cid in VORTICES), cid
    text = read("src/weather_system.gd")
    for cid, r in {**DOUBLED, **VORTICES}.items():
        assert re.search(r'"id": "%s",[^\n]*"radius_m": %.1f,' % (cid, r), text), cid


def flight_gauge_layout(c):
    r = c["FLIGHT_DIAL_RADIUS"] + c["SUIT_DIAL_BEZEL"]
    centers = [(56.0, c["FLIGHT_ROW1_Y"]), (160.0, c["FLIGHT_ROW1_Y"]), (264.0, c["FLIGHT_ROW1_Y"]),
               (88.0, c["FLIGHT_ROW2_Y"]), (232.0, c["FLIGHT_ROW2_Y"])]
    return [(x - r, y - r, x + r, y + r) for x, y in centers]


def test_flight_gauges_layout():
    c = gd_constants("src/cockpit_dashboard.gd")
    text = read("src/cockpit_dashboard.gd")
    assert (c["FLIGHT_DIAL_RADIUS"], c["FLIGHT_ROW1_Y"], c["FLIGHT_ROW2_Y"]) == (27.0, 200.0, 266.0)
    assert "const FLIGHT_ROW1_XS: Array = [56.0, 160.0, 264.0]" in text
    assert "const FLIGHT_ROW2_XS: Array = [88.0, 232.0]" in text
    assert (c["PRESSURE_TEXT_X"], c["DIVIDER_TOP_Y"], c["DIVIDER_SUIT_Y"]) == (160.0, 166.0, 302.0)
    flight = flight_gauge_layout(c)
    suit = suit_gauge_layout(c)
    plaque = (18.0, 452.0, 302.0, 472.0)
    for r in flight:
        assert r[0] >= 0.0 and r[2] <= 320.0 and r[1] > 166.0 and r[3] < 302.0, r
    for r in suit:
        assert r[1] > 302.0 and not _rect_overlap(r, plaque), r
    allr = flight + suit
    for i in range(len(allr)):
        for j in range(i + 1, len(allr)):
            assert not _rect_overlap(allr[i], allr[j]), (i, j)
    pressure = (120.0, 258.0, 200.0, 272.0)
    assert not _rect_overlap(pressure, flight[3]) and not _rect_overlap(pressure, flight[4])


def test_dashboard_no_black_backgrounds():
    text = read("src/cockpit_dashboard.gd")
    for fn in ("_draw_suit_gauges", "_draw_suit_dial", "_draw_arc_gauge"):
        body = func_body(text, fn)
        assert "Color(0.035, 0.022, 0.01" not in body and "Color(0.05, 0.03, 0.01" not in body, fn
    suit = func_body(text, "_draw_suit_gauges")
    assert "SUIT_PANEL_RECT" not in suit, "nessun rettangolo di sotto-plancia disegnato"
    assert "Color(BRASS_DARK.r, BRASS_DARK.g, BRASS_DARK.b, 0.45)" in suit
    draw = func_body(text, "_draw")
    assert "DIVIDER_TOP_Y" in draw and "DIVIDER_SUIT_Y" in draw and "draw_rect(rect, PANEL_BG)" in draw
    specs = func_body(text, "flight_gauge_specs")
    assert '"zones": [[0.0, 0.7, AMBER.darkened(0.45)], [0.7, 1.0, AMBER]]' in specs
    assert '"zones": [[0.0, 0.25, OK_GREEN.darkened(0.45)], [0.25, 0.6, ACID_YELLOW], [0.6, 1.0, ALERT_RED]]' in specs
    assert "ALERT_RED if acid_intensity > 0.7 else (ACID_YELLOW if acid_intensity > 0.25 else TEXT)" in specs


# --- Iterazione: decollo verso l'esterno dalle piattaforme degli habitat ---

def test_dock_forward_source():
    hab = read("src/habitat_station.gd")
    assert "func get_dock_forward() -> Vector3:" in hab
    body = func_body(hab, "get_dock_forward")
    assert "global_transform.basis.x if is_inside_tree() else transform.basis.x" in body
    assert "out.y = 0.0" in body and "Vector3.RIGHT" in body
    ctrl = func_body(read("src/player_controller.gd"), "dock_at")
    assert 'station.has_method("get_dock_forward")' in ctrl and 'station.call("get_dock_forward")' in ctrl
    assert "(df as Vector3).is_finite()" in ctrl
    assert "look_at(dock_pos + dir, Vector3.UP)" in ctrl
    assert "Transform3D(Basis.looking_at(dir, Vector3.UP), dock_pos)" in ctrl
    assert "get_dock_forward" not in read("src/floating_organism.gd"), "gli organismi mantengono la rotta d'arrivo"


def test_tanks_moved_off_launch_lane():
    hab = read("src/habitat_station.gd")
    c = gd_constants("src/habitat_station.gd")
    hull = func_body(hab, "_build_hull")
    assert "_add_hull_shape(_box_shape(Vector3(8.4, 3.6, 2.2)), Vector3(0.0, 1.0, -(PAD_RADIUS + 2.2)))" in hull
    assert "PAD_RADIUS + 2.2, 1.0, 0.0" not in hab
    pad = func_body(hab, "_build_pad_details")
    assert "var tank_pos := Vector3(tx, 1.2, -(PAD_RADIUS + 2.2))" in pad and "var tx := -3.0 + k * 3.0" in pad
    assert "_box(Vector3(8.0, 2.6, 1.2)), _iron_mat(), Vector3(0.0, -0.4, -(PAD_RADIUS + 2.2))" in pad
    # Blocco serbatoi (8.4 x 3.6 x 2.2) fuori dal cerchio libero e fuori dal corridoio +X di decollo.
    z_near = c["PAD_RADIUS"] + 2.2 - 1.1
    assert z_near > c["PAD_CLEAR_RADIUS"]
    for tx in (-3.0, 0.0, 3.0):
        assert abs(-(c["PAD_RADIUS"] + 2.2)) > c["PAD_RADIUS"] and abs(tx) + 1.0 < c["PAD_RADIUS"]


def test_beacon_mast_off_chase_camera_line():
    hab = read("src/habitat_station.gd")
    assert "const BEACON_MAST_XZ: Vector2 = Vector2(-6.4, 6.4)" in hab
    beacon = func_body(hab, "_build_beacon")
    assert beacon.count("BEACON_MAST_XZ.x") == 3 and "-PAD_RADIUS + 1.0" not in beacon
    mx, mz = -6.4, 6.4
    # Camera di inseguimento 11 m dietro il pilota rivolto a +X: l'albero resta lontano dall'asse -X.
    assert abs(mz) > 3.0
    # Dentro il bordo del pad, lontano dal blocco serbatoi (z <= -11.1) e dal corridoio +X.
    assert math.hypot(mx, mz) < 10.0 and mz > 0.0 and mx < 0.0


# --- Iterazione: prima persona (tasto V) e visore del casco ---

def test_toggle_camera_input():
    proj = read("project.godot")
    block = proj[proj.index("toggle_camera={"):]
    block = block[:block.index("\n}\n")]
    assert '"physical_keycode":86' in block
    assert '"toggle_camera": [KEY_V]' in read("src/main.gd")


def test_first_person_player_source():
    text = read("src/player_controller.gd")
    assert "const FIRST_PERSON_EYE_LOCAL: Vector3 = Vector3(0.0, 0.04, -0.22)" in text
    assert re.search(r"(?m)^var is_first_person_active: bool = false", text)
    fp = func_body(text, "get_first_person_transform")
    assert "xform * FIRST_PERSON_EYE_LOCAL" in fp and "xform.basis.orthonormalized()" in fp and "is_finite()" in fp
    view = func_body(text, "set_first_person_view")
    assert "_helmet_root.visible = not enabled" in view and "is_first_person_active = enabled" in view


def test_chase_camera_first_person_source():
    text = read("src/chase_camera.gd")
    c = gd_constants("src/chase_camera.gd")
    assert "enum CameraMode { THIRD_PERSON, FIRST_PERSON }" in text
    assert "signal mode_changed(new_mode: int)" in text
    assert c["FIRST_PERSON_SHAKE_ANGLE"] == 0.014
    assert "@export var first_person_base_fov: float = 76.0" in text and "@export var first_person_max_fov: float = 98.0" in text
    assert "@export var base_fov: float = 68.0" in text and "@export var max_fov: float = 92.0" in text
    mode = func_body(text, "set_camera_mode")
    assert '"set_first_person_view"' in mode and "snap_to_target()" in mode and "mode_changed.emit(camera_mode)" in mode
    unh = func_body(text, "_unhandled_input")
    assert "get_tree().paused" in unh and '"toggle_camera"' in unh and "KEY_V" in unh and "set_input_as_handled()" in unh
    proc = func_body(text, "_process")
    assert "first_person_basis(fp.basis, FIRST_PERSON_SHAKE_ANGLE * (_shake_strength + _impact_shake), sx, sy)" in proc
    snap = func_body(text, "snap_to_target")
    assert "is_first_person()" in snap and "fp.origin" in snap
    assert '"set_first_person_view"' in func_body(text, "set_target")


def _rot(axis, a):
    c, s_ = math.cos(a), math.sin(a)
    if axis == "y":
        return [[c, 0, s_], [0, 1, 0], [-s_, 0, c]]
    return [[1, 0, 0], [0, c, -s_], [0, s_, c]]


def _mm(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def first_person_basis_replica(eye, amp, sx, sy):
    f = lambda v: 0.0 if (v != v or v in (float("inf"), float("-inf"))) else v
    a = f(amp)
    return _mm(_mm(eye, _rot("y", f(sx) * a)), _rot("x", f(sy) * a))


@pytest.mark.parametrize("eye_angles", [(0, 0), (math.pi / 2, 0), (-math.pi / 2, 0.4), (0.3, math.pi)])
@pytest.mark.parametrize("amp,sx,sy", [(0.0, 1.0, 1.0), (0.02, 1.5, -1.2), (float("nan"), 1.0, float("inf"))])
def test_first_person_basis_replica(eye_angles, amp, sx, sy):
    eye = _mm(_rot("x", eye_angles[0]), _rot("y", eye_angles[1]))
    b = first_person_basis_replica(eye, amp, sx, sy)
    cols = [[b[r][c] for r in range(3)] for c in range(3)]
    for i in range(3):
        assert math.isclose(sum(v * v for v in cols[i]), 1.0, abs_tol=1e-9)
        for j in range(i + 1, 3):
            assert abs(sum(cols[i][k] * cols[j][k] for k in range(3))) < 1e-9
    fwd_eye = [-eye[r][2] for r in range(3)]
    fwd = [-b[r][2] for r in range(3)]
    assert sum(x * y for x, y in zip(fwd, fwd_eye)) > 0.998


def sun_glint(pitch, alt):
    f = lambda v, d: d if (v != v or v in (float("inf"), float("-inf"))) else v
    p, a = f(pitch, 0.0), f(alt, 52.0)
    alt_k = min(max((a - 44.0) / 18.0, 0.2), 1.0)
    look_k = min(max(0.45 + math.sin(math.radians(min(max(p, -60.0), 75.0))) * 0.55, 0.15), 1.0)
    return min(max(alt_k * look_k, 0.0), 1.0)


@pytest.mark.parametrize("pitch", [-90.0, -30.0, 0.0, 30.0, 75.0, 90.0, float("nan")])
@pytest.mark.parametrize("alt", [40.0, 52.0, 62.0, 70.0, float("inf")])
def test_sun_glint_replica(pitch, alt):
    g = sun_glint(pitch, alt)
    assert 0.0 <= g <= 1.0
    assert sun_glint(pitch, alt) == g


def test_sun_glint_source_and_trend():
    body = func_body(read("src/visor_overlay.gd"), "compute_sun_glint")
    assert "clampf((a - 44.0) / 18.0, 0.2, 1.0)" in body
    assert "clampf(0.45 + sin(deg_to_rad(clampf(p, -60.0, 75.0))) * 0.55, 0.15, 1.0)" in body
    assert sun_glint(30.0, 62.0) > sun_glint(30.0, 46.0) and sun_glint(40.0, 55.0) > sun_glint(-40.0, 55.0)


def test_visor_overlay_first_person_source():
    text = read("src/visor_overlay.gd")
    for v in ("var first_person_mode: bool = false", "var helmet_pitch_rad: float = 0.0",
              "var helmet_roll_rad: float = 0.0", "var sun_glint: float = 0.5"):
        assert v in text, v
    apply = func_body(text, "_apply_state")
    for p in ('"helmet_visor", 1.0 if first_person_mode else 0.0', '"helmet_pitch_rad"', '"helmet_roll_rad"', '"sun_glint"'):
        assert p in apply, p
    assert "var active := _impact_flash > 0.0 or first_person_mode" in apply
    state = func_body(text, "compute_visor_state")
    for k in ('"heat_intensity"', '"acid_intensity"', '"hypoxia_intensity"', '"flash_intensity"'):
        assert k in state
    assert state.count('": ') == 4, "compute_visor_state: sempre 4 chiavi"


def test_helmet_visor_shader():
    sh = read("shaders/visor_effects.gdshader")
    assert "sampler2D" not in sh and "texture(" not in sh
    for u in ("heat_intensity", "acid_intensity", "hypoxia_intensity", "flash_intensity"):
        assert "uniform float %s : hint_range(0.0, 1.0) = 0.0;" % u in sh
    assert "uniform float time_s = 0.0;" in sh
    assert "uniform float helmet_visor : hint_range(0.0, 1.0) = 0.0;" in sh
    assert "uniform float helmet_pitch_rad = 0.0;" in sh and "uniform float helmet_roll_rad = 0.0;" in sh
    assert "uniform float sun_glint : hint_range(0.0, 1.0) = 0.0;" in sh
    assert "float r_visor = length(p * vec2(0.92, 1.05));" in sh
    assert sh.count("if (helmet_visor > 0.001)") == 2
    assert "cos(-helmet_roll_rad)" in sh and "clamp(helmet_pitch_rad, -1.2, 1.2) * 0.28" in sh
    # Cornice discreta (richiesta utente): solo negli angoli estremi, mai opaca.
    assert "float frame = smoothstep(1.06, 1.38, r_visor);" in sh
    assert "helmet_visor * frame * 0.5" in sh
    assert "helmet_visor * arc * glint * 0.22" in sh and "helmet_visor * low * 0.14" in sh


def frame_alpha(px, py):
    rv = math.hypot(px * 0.92, py * 1.05)
    t = min(max((rv - 1.06) / (1.38 - 1.06), 0.0), 1.0)
    return t * t * (3 - 2 * t) * 0.5


def test_helmet_frame_leaves_world_visible():
    # Centro, bordi laterali e alto/basso a meta' schermo: nessuna cornice.
    for px, py in [(0, 0), (1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0), (0.7, 0.7)]:
        assert frame_alpha(px, py) < 0.01, (px, py)
    # Angoli estremi: ombra parziale, mai piena.
    assert 0.2 < frame_alpha(1.0, 1.0) <= 0.5


def test_hud_camera_mode_wiring():
    hud = read("src/hud_controller.gd")
    setup = func_body(hud, "setup")
    assert '"mode_changed"' in setup and "_on_camera_mode_changed" in setup
    cb = func_body(hud, "_on_camera_mode_changed")
    assert "visor_overlay.set_first_person_mode(mode == 1)" in cb
    assert "SPACE/F dock/take off  V view  R respawn" in hud


# --- Iterazione: acido -50%, danni alle ali e riparazione solo sugli habitat ---

def test_acid_wear_halved(suit_c):
    assert suit_c["ACID_WEAR_RATE"] == 0.25
    # 100 s con acido pieno: 25% (meta' del vecchio 0.5 %/s).
    assert 100.0 * 1.0 * suit_c["ACID_WEAR_RATE"] == pytest.approx(25.0)
    assert 100.0 / suit_c["ACID_WEAR_RATE"] == pytest.approx(400.0)


def test_wing_constants(suit_c):
    assert (suit_c["WING_DAMAGE_MIN"], suit_c["WING_DAMAGE_MAX"]) == (12.0, 70.0)
    assert suit_c["WING_HIT_MULTIPLIER"] == 1.35 and suit_c["WING_REPAIR_RATE"] == 30.0
    p = gd_constants("src/player_controller.gd")
    assert p["BROKEN_WING_CONTROL_SCALE"] == 0.35
    assert (p["WING_DAMAGE_PRIMARIES_PCT"], p["WING_DAMAGE_OUTER_PCT"]) == (75.0, 40.0)
    assert gd_constants("src/flight_physics.gd")["BROKEN_WING_SIDE_DRAG_FACTOR"] == 0.25


def wing_impact(c, wing, speed, wing_hit=False):
    if speed != speed or speed < c["IMPACT_SAFE_SPEED_MS"]:
        return wing, 0.0
    if speed >= c["IMPACT_LETHAL_SPEED_MS"]:
        return 0.0, wing
    sev = min(max((speed - c["IMPACT_SAFE_SPEED_MS"]) / (c["IMPACT_LETHAL_SPEED_MS"] - c["IMPACT_SAFE_SPEED_MS"]), 0.0), 1.0)
    loss = (c["WING_DAMAGE_MIN"] + (c["WING_DAMAGE_MAX"] - c["WING_DAMAGE_MIN"]) * sev) * (c["WING_HIT_MULTIPLIER"] if wing_hit else 1.0)
    new = max(wing - loss, 0.0)
    return new, wing - new


@pytest.mark.parametrize("speed,hit,expect", [(5.9, False, 0.0), (6.0, False, 12.0), (22.0, False, 41.0),
                                              (22.0, True, 41.0 * 1.35), (38.0, False, 100.0), (float("nan"), False, 0.0)])
def test_wing_impact_replica(suit_c, speed, hit, expect):
    _, dmg = wing_impact(suit_c, 100.0, speed, hit)
    assert dmg == pytest.approx(expect)


def test_wing_impact_repeated_breaks(suit_c):
    w, n = 100.0, 0
    while w > 0.0:
        w, _ = wing_impact(suit_c, w, 20.0, True)
        n += 1
    assert w == 0.0 and n <= 4


def test_suit_wing_source():
    text = read("src/suit_systems.gd")
    assert re.search(r"(?m)^var wing_integrity: float = 100\.0", text)
    assert "wing_integrity = RESOURCE_MAX" in func_body(text, "reset")
    assert "return wing_integrity <= 0.0" in func_body(text, "is_wings_broken")
    assert "clampf(wing_integrity / RESOURCE_MAX, 0.0, 1.0)" in func_body(text, "wing_health_ratio")
    ref = func_body(text, "refuel")
    assert 'wing_integrity + WING_REPAIR_RATE * k * _profile_rate(profile, "wing_repair")' in ref
    imp = func_body(text, "apply_impact")
    assert "lerpf(WING_DAMAGE_MIN, WING_DAMAGE_MAX, sev) * (WING_HIT_MULTIPLIER if wing_hit else 1.0)" in imp
    assert '"wings_broken": true' in imp and "wing_integrity = 0.0" in imp


def test_habitat_profile_repairs_wings():
    text = read("src/ecosystem_model.gd")
    assert re.search(r'const PROFILE_HABITAT: Dictionary = \{[^\n]*"wing_repair": 1\.0\}', text)
    assert re.search(r'const PROFILE_TRAWLER: Dictionary = \{[^\n]*"wing_repair": 0\.0\}', text)
    assert re.search(r'const PROFILE_WILD_FLOATER: Dictionary = \{[^\n]*"wing_repair": 0\.0\}', text)


@pytest.mark.parametrize("kind,rate,start,dt,end", [("habitat", 1.0, 10.0, 1.0, 40.0), ("habitat", 1.0, 0.0, 5.0, 100.0),
                                                    ("trawler", 0.0, 20.0, 3.0, 20.0), ("wild_floater", 0.0, 20.0, 3.0, 20.0)])
def test_wing_repair_replica(suit_c, kind, rate, start, dt, end):
    w = min(max(start + suit_c["WING_REPAIR_RATE"] * dt * rate, 0.0), 100.0)
    assert w == pytest.approx(end)


def wing_lift_scale(r):
    if r != r or r in (float("inf"), float("-inf")):
        return 1.0
    return min(max(r, 0.0), 1.0)


@pytest.mark.parametrize("r,k", [(1.0, 1.0), (0.5, 0.5), (0.0, 0.0), (-2.0, 0.0), (3.0, 1.0), (float("nan"), 1.0), (float("inf"), 1.0)])
def test_wing_lift_scale_replica(r, k):
    assert wing_lift_scale(r) == k


def test_flight_physics_wing_source():
    text = read("src/flight_physics.gd")
    body = func_body(text, "compute_step")
    assert "var wing_k := wing_lift_scale(wing_integrity_ratio)" in body
    assert "lift *= wing_k" in body and "side_drag *= lerpf(BROKEN_WING_SIDE_DRAG_FACTOR, 1.0, wing_k)" in body
    assert "(not stalled) and wing_k > 0.0" in body and '"wing_lift_scale": wing_k' in body


def test_player_wing_damage_source():
    text = read("src/player_controller.gd")
    assert "or suit.is_wings_broken()" in func_body(text, "_sync_wing_collider")
    fly = func_body(text, "_process_flying")
    assert "BROKEN_WING_CONTROL_SCALE if suit.is_wings_broken() else 1.0" in fly
    assert "auto_level_rate * ctrl_scale" in fly
    col = func_body(text, "_resolve_collisions")
    assert "col.get_local_shape() == _wing_collider" in col
    assert col.index("suit.apply_impact(eff, best_wing_hit)") < col.index("_sync_wing_collider()")
    assert "WINGS BROKEN" in col
    vis = func_body(text, "_update_wing_damage_visuals")
    for part in ('"WingSegment_0"', '"WingSegment_1"', '"WingSegment_2"', '"Primaries"', "WING_DAMAGE_OUTER_PCT", "WING_DAMAGE_PRIMARIES_PCT"):
        assert part in vis, part
    assert "_update_wing_damage_visuals()" in func_body(text, "_update_visuals")
    assert "_update_wing_damage_visuals()" in func_body(text, "respawn")
    tele = func_body(text, "_emit_telemetry")
    assert '"wing_integrity": suit.wing_integrity' in tele and '"wings_broken": suit.is_wings_broken()' in tele
    assert "wings not repaired here, dock at a habitat" in func_body(text, "dock_at")


def test_wing_ui_source():
    fx = func_body(read("src/flight_effects.gd"), "update_effects")
    assert 'bool(data.get("wings_broken", false))' in fx and "last_trail_intensity = 0.0" in fx
    hud = func_body(read("src/hud_controller.gd"), "_update_alarms")
    assert "WINGS BROKEN - deploy balloon [B] & dock at habitat" in hud
    assert "WING DAMAGE (%.0f%%) - repair at habitat" in hud and "repair only at a habitat" in hud
    dash = read("src/cockpit_dashboard.gd")
    assert re.search(r"(?m)^var wing_integrity: float = 100\.0", dash)
    assert '"WINGS %.0f%%"' in func_body(dash, "_draw_gauges")
    assert "FLIGHT_ROW2_Y + 20.0" in func_body(dash, "_draw_gauges")


# --- Ottimizzazione FPS (SPEC #8): batching statico, materiali condivisi, luci, LOD, shader nuvole ---

def lod_level(dist, docked=False, has_target=True):
    """Replica di FloatingOrganism._compute_lod_level (0 vicino, 1 fascia media, 2 lontano)."""
    c = gd_constants("src/floating_organism.gd")
    if docked or not has_target:
        return 0
    if dist * dist > c["ANIM_FAR_RADIUS_M"] ** 2:
        return 2
    if dist * dist > c["ANIM_NEAR_RADIUS_M"] ** 2:
        return 1
    return 0


def test_perf_lod_constants():
    h = gd_constants("src/habitat_station.gd")
    assert (h["PHYSICS_ACTIVE_RADIUS_M"], h["ANIM_ACTIVE_RADIUS_M"]) == (280.0, 900.0)
    assert (h["LIGHT_FADE_BEGIN_M"], h["LIGHT_FADE_LENGTH_M"]) == (350.0, 200.0)
    o = gd_constants("src/floating_organism.gd")
    assert (o["PHYSICS_ACTIVE_RADIUS_M"], o["ANIM_NEAR_RADIUS_M"], o["ANIM_FAR_RADIUS_M"]) == (280.0, 450.0, 1100.0)
    assert o["ANIM_MID_INTERVAL_S"] == 0.066 and 1.0 / o["ANIM_MID_INTERVAL_S"] > 14.0
    assert (o["LIGHT_FADE_BEGIN_M"], o["LIGHT_FADE_LENGTH_M"]) == (180.0, 120.0)
    assert (o["DETAIL_FADE_END_M"], o["DETAIL_FADE_MARGIN_M"]) == (1500.0, 250.0)
    # Le luci sfumano dentro il raggio d'animazione; la dissolvenza dei cavi sta sotto far (8500 m).
    assert o["DETAIL_FADE_END_M"] < 8500.0 and o["ANIM_FAR_RADIUS_M"] < o["DETAIL_FADE_END_M"]
    assert o["LIGHT_FADE_BEGIN_M"] + o["LIGHT_FADE_LENGTH_M"] < o["ANIM_NEAR_RADIUS_M"]
    assert h["LIGHT_FADE_BEGIN_M"] + h["LIGHT_FADE_LENGTH_M"] < h["ANIM_ACTIVE_RADIUS_M"]


def test_perf_lod_level_replica():
    assert lod_level(0.0) == 0 and lod_level(449.9) == 0
    assert lod_level(450.1) == 1 and lod_level(1099.9) == 1
    assert lod_level(1100.1) == 2 and lod_level(8000.0) == 2
    assert lod_level(5000.0, docked=True) == 0, "pilota posato: tutto attivo"
    assert lod_level(5000.0, has_target=False) == 0, "senza lod_target: tutto attivo"


def test_perf_habitat_source():
    text = read("src/habitat_station.gd")
    for sig in ("var lod_target: Node3D = null", "var baked_part_count: int = 0",
                "var baked_metallic_part_count: int = 0", "var _physics_sleeping: bool = false",
                "static var _material_cache: Dictionary = {}"):
        assert sig in text, sig
    for helper in ("_mat", "_emissive", "_translucent", "_glass_mat"):
        assert "_material_cache" in func_body(text, helper), helper
    assert "_material_cache" not in func_body(text, "_make_emissive")
    # Il faro e' l'unico materiale non condiviso (emissione animata).
    beacon = func_body(text, "_build_beacon")
    assert "_beacon_material = _make_emissive(beacon_color, 3.0)" in beacon
    assert "_beacon_light.distance_fade_enabled = true" in beacon
    assert "_beacon_light.distance_fade_begin = LIGHT_FADE_BEGIN_M" in beacon
    assert "_beacon_light.distance_fade_length = LIGHT_FADE_LENGTH_M" in beacon
    build = func_body(text, "_build")
    assert build.index("_build_dock_area()") < build.index("_bake_static_meshes()")
    bake = func_body(text, "_bake_static_meshes") + func_body(text, "_bake_into") + func_body(text, "_is_bakeable")
    for k in ("baked_part_count = all_meshes.size()", "bm.metallic >= 0.6", "SurfaceTool.new()", "st.append_from(mi.mesh, surf, xf)",
              '"BakedMesh_%d"', "baked.material_override = mat", "mat == _beacon_material", "mi.free()", "_owning_spinner(mi)"):
        assert k in bake, k
    assert "TRANSPARENCY_DISABLED" in func_body(text, "_is_bakeable"), "i materiali trasparenti non si fondono"
    # Trasformazione relativa risalendo i genitori: valida anche fuori dall'albero.
    rel = func_body(text, "_relative_transform")
    assert "xf = (p as Node3D).transform * xf" in rel and "is_inside_tree" not in rel
    proc = func_body(text, "_process")
    assert "lod_target != null and is_instance_valid(lod_target)" in proc
    assert "_base_position.distance_squared_to(lod_target.global_position)" in proc
    assert proc.index("_sync_physics_bodies()") < proc.index("rotate_object_local")
    assert "collision_layer = 0 if sleeping else 1" in func_body(text, "_set_physics_sleeping")


def test_perf_organism_source():
    text = read("src/floating_organism.gd")
    for sig in ("var lod_target: Node3D = null", "var _knee_bends: Array[Vector2] = []",
                "static var _material_cache: Dictionary = {}"):
        assert sig in text, sig
    for helper in ("_mat", "_emissive", "_opaque_organic"):
        assert "_material_cache" in func_body(text, helper), helper
    assert "_knee_bends.append(bend)" in text and 'knee.set_meta("bend", bend)' in text
    assert "get_meta" not in func_body(text, "_animate_secondary"), "niente get_meta per frame"
    fade = func_body(text, "_fade_light")
    assert "distance_fade_enabled = true" in fade and "LIGHT_FADE_BEGIN_M" in fade and "LIGHT_FADE_LENGTH_M" in fade
    assert text.count("_fade_light(") == 4, "beacon, gondola e dive light"
    det = func_body(text, "_apply_detail_fade")
    assert "visibility_range_end = DETAIL_FADE_END_M" in det and "visibility_range_end_margin = DETAIL_FADE_MARGIN_M" in det
    assert "VISIBILITY_RANGE_FADE_SELF" in det and "_tentacles" in det
    build = func_body(text, "_build")
    assert build.index("_build_hull()") < build.index("_bake_anonymous_static_details()") < build.index("_apply_detail_fade()")
    bake = func_body(text, "_bake_anonymous_static_details")
    assert '"BakedDetails_%d"' in bake and "mi in _sacs" in bake and "st.append_from(mi.mesh, surf, xf)" in bake
    assert 'begins_with("@")' in func_body(text, "_is_anonymous") and 'begins_with("MeshInstance3D")' in func_body(text, "_is_anonymous")
    proc = func_body(text, "_process")
    assert "_compute_lod_level()" in proc and "LOD_FAR" in proc and "ANIM_MID_INTERVAL_S" in proc
    mot = func_body(text, "_update_motion")
    assert "LOD_FAR" in mot and "lerp(Vector3.ZERO, clampf(delta * WEATHER_FOLLOW_RATE, 0.0, 1.0))" in mot
    assert "position = base_pos + _weather_offset" in mot, "la deriva si aggiorna sempre"
    phys = func_body(text, "_sync_physics_bodies")
    assert "collision_layer = 1 if active else 0" in phys and "_physics_active()" in phys
    assert phys.index("if not active:") < phys.index("force_update_transform()")
    assert "has_docked_pilot" in func_body(text, "_compute_lod_level") and "has_docked_pilot" in func_body(text, "_physics_active")


def test_perf_main_wires_lod_target():
    text = read("src/main.gd")
    assert 'station.set("lod_target", player)' in text and 'org.set("lod_target", player)' in text
    ready = func_body(text, "_ready")
    assert ready.index("_spawn_ecosystem()") < ready.index('station.set("lod_target", player)')


def test_perf_cloud_shader_early_out_and_cheap_detail():
    text = read("shaders/venus_cloud_layer.gdshader")
    detail = text[text.index("float fbm_detail(vec2 p)"):]
    detail = detail[:detail.index("\n}") + 2]
    assert "i < 3" in detail, "dettaglio a 3 ottave"
    fbm = text[text.index("float fbm(vec2 p)"):]
    fbm = fbm[:fbm.index("\n}") + 2]
    assert "i < 5" in fbm, "fbm base a 5 ottave (vertex e forma)"
    frag = text[text.index("void fragment()"):]
    assert "fbm_detail(" in frag and "detail = fbm(" not in frag
    assert frag.index("far_fade * close_fade <= 0.001") < frag.index("fbm(p)"), "early-out prima dell'fBm"
    assert "ALPHA = 0.0;" in frag and "else {" in frag
    # Le ottave tolte non cambiano media e contrasto: 0.96875 (5 ottave) / 0.875 (3 ottave).
    assert abs(0.96875 / 0.875 - 1.1071) < 1e-3 and "return v * 1.1071;" in detail
    assert "texture(" not in text and "sampler2D" not in text
    vertex = text[text.index("void vertex()"):text.index("void fragment()")]
    assert "fbm_detail" not in vertex, "il rilievo usa l'fBm completo"


def test_perf_budget_documented_in_runner():
    runner = (PROJECT / "tests" / "test_runner.gd").read_text(encoding="utf-8")
    for name in ("_test_scene_performance_budget", "_test_habitat_lod", "_test_organism_lod", "_test_shared_materials_and_fade"):
        assert "func %s(" % name in runner, name
        assert '"%s"' % name.replace("_test_", "") in runner or name in runner
