"""Plan one orientation and one safe pane per window. Coordinates are viewport-local."""
import argparse
import json
import math
from pathlib import Path


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"duplicate key {key}")
        obj[key] = value
    return obj


def fields(obj, required, optional=()):
    if not isinstance(obj, dict) or not set(required) <= obj.keys() <= set(required) | set(optional):
        raise ValueError(f"expected object with {required}, optional {optional}")


def vector(value, count, name):
    if not isinstance(value, list) or len(value) != count or any(
        type(v) not in (int, float) or not math.isfinite(v) or v < 0 for v in value
    ):
        raise ValueError(f"{name} requires {count} nonnegative finite numbers")
    return value


def size(value, name):
    width, height = vector(value, 2, name)
    if not width or not height or not math.isfinite(width * height):
        raise ValueError(f"{name} must have positive width and height and finite area")
    return width, height


def intersection(a, b, snap=False):
    x, y = max(a[0], b[0]), max(a[1], b[1])
    right, bottom = min(a[2], b[2]), min(a[3], b[3])
    if snap:
        x, y = math.ceil(x), math.ceil(y)
        right, bottom = math.floor(right), math.floor(bottom)
    w, h = right - x, bottom - y
    return [x, y, w, h] if w > 0 and h > 0 else None


def panes(case, width, height, safe, snap):
    segments = case.get("segments", [[0, 0, width, height]])
    if not isinstance(segments, list) or not segments:
        raise ValueError("segments must be a nonempty array if supplied")
    seen = []
    for i, item in enumerate(segments):
        x, y, w, h = vector(item, 4, f"segments[{i}]")
        bounds = x, y, x+w, y+h
        if not (x < x+w <= width and y < y+h <= height):
            raise ValueError(f"segments[{i}] must have positive extent inside viewport")
        if any(intersection(bounds, other) for other in seen):
            raise ValueError(f"segments[{i}] overlaps an earlier segment")
        seen.append(bounds)
        rect = intersection(bounds, safe, snap)
        if rect:
            yield rect


def plan(case, orientation, minimum, snap):
    fields(case, ("id", "viewport"), ("segments", "insets", "expect"))
    name = case["id"]
    if not isinstance(name, str) or not name.strip():
        raise ValueError("id must be a nonempty string")
    if "expect" in case and case["expect"] not in ("play", "gate"):
        raise ValueError("expect must be play or gate")
    width, height = size(case["viewport"], "viewport")
    l, t, r, b = vector(case.get("insets", [0]*4), 4, "insets")
    if width-r <= l or height-b <= t:
        raise ValueError("insets leave no safe area")
    safe = l, t, width-r, height-b

    def fits_direction(w, h):
        return w >= h if orientation == "landscape" else h >= w

    # Rank AFTER clipping; a large panel under a system bar can lose to a smaller one.
    usable = sorted(panes(case, width, height, safe, snap), key=lambda p: (-p[2]*p[3], p[1], p[0]))
    rect = None
    if not fits_direction(width, height):
        reason = "orientation"
    else:
        rect = next((p for p in usable if fits_direction(p[2], p[3])
                     and p[2] >= minimum[0] and p[3] >= minimum[1]), None)
        reason = "ok" if rect else "segments" if len(case.get("segments", [])) > 1 else "size"
    mode = "play" if rect else "gate"
    result = dict(id=name, mode=mode, reason=reason, rect=rect, usable=usable,
                  notice=usable[0] if usable and not rect else None)
    if "expect" in case:
        result.update(expect=case["expect"], matched=case["expect"] == mode)
    return result


def batch(data):
    fields(data, ("orientation", "minimum", "cases"), ("snap",))
    snap = data.get("snap", True)
    if type(snap) is not bool:
        raise ValueError("snap must be a boolean")
    if data["orientation"] not in ("landscape", "portrait"):
        raise ValueError("choose a single orientation: landscape or portrait")
    minimum = size(data["minimum"], "minimum")
    if not isinstance(data["cases"], list) or not data["cases"]:
        raise ValueError("cases must be a nonempty array")
    results, seen = [], set()
    for i, case in enumerate(data["cases"]):
        try:
            row = plan(case, data["orientation"], minimum, snap)
            if row["id"] in seen:
                raise ValueError(f"duplicate id {row['id']}")
        except ValueError as exc:
            raise ValueError(f"cases[{i}]: {exc}") from exc
        seen.add(row["id"])
        results.append(row)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+")
    reports, status = [], 0
    for path in parser.parse_args().files:
        try:
            rows = batch(json.loads(path.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_object))
            reports.append(dict(file=str(path), results=rows))
            if any(not row.get("matched", True) for row in rows):
                status = max(status, 1)
        except (ValueError, OSError, RecursionError, OverflowError) as exc:
            reports.append(dict(file=str(path), error=str(exc)))
            status = 2
    print(json.dumps(reports, indent=2))
    return status


if __name__ == "__main__":
    raise SystemExit(main())
