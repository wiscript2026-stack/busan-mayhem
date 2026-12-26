"""Compare outcomes recorded by the running Godot and Unreal practice scenes."""
import argparse
from pathlib import Path
import re

TRAFFIC = ("car_slow", "car_light", "car_normal", "bus_normal", "boat_relative",
           "matched_speed", "opposing", "beside")
REQUIRED = {case + measure for case in TRAFFIC for measure in ("", "_push", "_down")}
REQUIRED.update(("beam_near", "shell_half", "meteor_half", "meteor_escape", "meteor_cover", "wave"))
BOOL_CASES = {"crowd_capacity", "door_arrival", "door_departure", "resident_chat", "local_story",
              "quest_hint", "panic_blocks_talk", "resident_restored"}
REQUIRED.update(BOOL_CASES | {"door_count", "shop_signs"})
REQUIRED.update(("travel_ground_cm","travel_air_cm","travel_ground_pitch","travel_air_pitch"))


def read_log(path):
    events = {}
    complete = False
    for line in path.read_text(encoding="utf-8-sig", errors="replace").splitlines():
        if line.endswith("BUSAN_PLAY done"):
            complete = True
        match = re.search(r"\bBUSAN_PLAY (\w+)=(-?\d+)$", line)
        if match:
            key, value = match.groups()
            if key in events or complete:
                raise ValueError(f"{path}: unexpected second or late result for {key}")
            events[key] = int(value)
    if not complete or events.keys() != REQUIRED:
        raise ValueError(f"{path}: incomplete or unexpected results {sorted(events.keys() ^ REQUIRED)}")
    failed = sorted(key for key in BOOL_CASES if events[key] != 1)
    if failed:
        raise ValueError(f"{path}: these interactions failed: {failed}")
    return events


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("unreal", type=Path)
    args = parser.parse_args()
    original, port = read_log(args.godot), read_log(args.unreal)
    different = [f"{key}: Godot {original[key]}, UE {port[key]}" for key in sorted(original) if original[key] != port[key]]
    if different:
        raise SystemExit("\n".join(different))
    print(f"Godot and UE agree on all {len(original)} gameplay measurements.")
