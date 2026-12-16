"""Rebuild one piece of the baked isle kit (docs/design/isle-kit/spec-isle-kit-bake.md).

    python tools/isle_kit.py span --variant a --seed 11 [--weathered 0.6] [--near 2500] [--far 900] [--tex 1024] [--ivy-near 2500] [--ivy-far 300]

1. Godot builds the code kit's piece as isle_ruin does and writes its stone
   (scratch/isle_kit/<id>/), its ivy as leaf cards and its hulls
   (assets/models/isle_kit/): tools/isle_kit/export.tscn.
2. Blender cuts the stone down and bakes its colour and faces into maps:
   art/blender/isle_kit/isle_kit_bake.py (through tools/blender.py).
3. Godot imports the new files.

<id> is aqueduct_<piece>_<variant> (gothic_<piece>_<variant> for the wedge's gothic pieces). The game loads it with scripts/isle_kit.gd;
see it beside the code piece with tools/harness/isle_kit_compare.gd.
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# The rest of the gothic kit (loop isle-sets, lane pieces-bake): gothic_<piece>_<variant>.
SETS = ["wall", "rose_gable", "stairs", "grand_stair", "turret", "vault", "floor"]
# The gorge's spans (scripts/ruin_kit_span.gd PIECES), ids span_<piece>_<variant>.
SPAN = [f"col{n}{s}{t}" for t in ("", "_tilt") for s in ("", "_snap", "_snapt") for n in (25, 35, 50)] + [
    "bridge", "bridge_broken", "bridge_brokent", "seat", "stub", "lintel"]
# --- lane gorge-piers (loop isle-sets): scripts/ruin_kit_gorge_pier.gd PIECES, ids gorge_<piece>_<variant>.
GORGE = ["pier_footing", "pier_shaft", "pier_cap", "pier_top", "abutment12", "abutment25"]
# --- lane gorge-arcade: the gorge's arcade bays (scripts/ruin_kit_gorge_arcade.gd PIECES); the id is <piece>_<variant>.
ARCADE = [f"arcade_{t}{s}" for t in ("low", "mid", "top") for s in ("", "_r", "_broken", "_broken_r", "_end")]
# --- end lane gorge-arcade
# --- lane gorge-wall: the gorge curtain wall (scripts/ruin_kit_gorge_wall.gd PIECES), ids gwall_<piece>_<variant> ---
GWALL = ["plain", "plain_t", "plain_r", "plain_rt", "plain_rf", "plain_f", "portal", "window", "window_t", "river",
         "edge", "edge_t", "edge_r", "edge_rt", "edge_rf", "edge_f"]
# --- end lane gorge-wall ---
# lane cathedral-pieces: the ridge's cathedral (scripts/ruin_kit_cathedral.gd PIECES), ids cath_<piece>_<variant>.
CATH = ["bay", "bay_broken", "bay_fallen", "tower_base", "tower_stage", "tower_belfry", "tower_crown"]


def run(cmd):
    print("$ " + " ".join(cmd), flush=True)
    code = subprocess.call(cmd, cwd=ROOT)
    if code != 0:
        sys.exit(f"isle_kit: step failed ({code}): {' '.join(cmd)}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("piece", choices=["span", "two_tier", "broken", "span_r", "two_tier_r", "broken_r", "stump", "head", "pier_ext", "stump_pier",
                                      "arch", "lancet_wall", "buttress", "pier", "fallen_pier"] + SETS + SPAN + GORGE + ARCADE + GWALL + CATH,
                   help="*_r: the right pier only (a run's later pieces); pier_ext: a length of pier shaft stacked under a pier where the land falls away (scripts/isle_kit.gd extensions); stump_pier: a broken span's stump, seated on the land (the broken pieces are baked without it); arch, lancet_wall, buttress, pier, fallen_pier: the wedge's gothic pieces (RuinKit.piece), ids gothic_<piece>_<variant>")
    p.add_argument("--variant", default="a")
    p.add_argument("--seed", type=int, default=11)
    p.add_argument("--weathered", type=float, default=0.6)
    p.add_argument("--near", type=int, default=2500, help="the near stone's triangles")
    p.add_argument("--far", type=int, default=900, help="the far stone's triangles")
    p.add_argument("--tex", type=int, default=1024, help="the maps' size")
    p.add_argument("--ivy-near", type=int, default=2500, help="the near ivy's triangles")
    p.add_argument("--ivy-far", type=int, default=300, help="the far ivy's triangles")
    a = p.parse_args()
    py = sys.executable
    gothic = a.piece in ("arch", "lancet_wall", "buttress", "pier", "fallen_pier") or a.piece in SETS
    pid = f"{'gorge' if a.piece in GORGE else 'span' if a.piece in SPAN else 'gothic' if gothic else 'aqueduct'}_{a.piece}_{a.variant}"
    if a.piece in ARCADE: pid = f"{a.piece}_{a.variant}"  # lane gorge-arcade
    if a.piece in GWALL: pid = f"gwall_{a.piece}_{a.variant}"  # lane gorge-wall
    run([py, "tools/godot.py", "tools/isle_kit/export.tscn", "--",
         f"--piece={a.piece}", f"--variant={a.variant}", f"--seed={a.seed}", f"--weathered={a.weathered}",
         f"--ivy-near={a.ivy_near}", f"--ivy-far={a.ivy_far}"])
    run([py, "tools/blender.py", "run", "art/blender/isle_kit/isle_kit_bake.py", "--",
         "--id", pid, "--near", str(a.near), "--far", str(a.far), "--tex", str(a.tex)])
    run([py, "tools/godot.py", "--import"])
    info = json.loads((ROOT / "assets" / "models" / "isle_kit" / f"{pid}.bake.json").read_text())
    code, coarse, ivy = info["code_near"], info["code_coarse"], info["ivy_cards"]
    print(f"ISLE_KIT {pid}: near stone {info['near_tris']} + ivy {ivy['near']} = {info['near_tris'] + ivy['near']} "
          f"(code {code['stone']} + {code['ivy']} = {code['stone'] + code['ivy']}); "
          f"far stone {info['far_tris']} + ivy {ivy['far']} = {info['far_tris'] + ivy['far']} "
          f"(code coarse {coarse['stone']} + {coarse['ivy']} = {coarse['stone'] + coarse['ivy']})")


if __name__ == "__main__":
    main()
