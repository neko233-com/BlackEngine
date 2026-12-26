"""Check measured UI rectangles captured in one common screen coordinate system."""
import argparse
import json
import math
from itertools import combinations
from pathlib import Path


def fields(data, path, required, optional=()):
    if not isinstance(data, dict):
        raise ValueError(f"{path}: object expected")
    if set(required) - data.keys() or data.keys() - set(required) - set(optional):
        raise ValueError(f"{path}: expected {required}, optional {optional}")


def edges(values, path):
    if not isinstance(values, list) or len(values) != 4 or not all(
        type(v) in (int, float) and math.isfinite(v) for v in values
    ):
        raise ValueError(f"{path}: expected [x, y, width, height] in screen units")
    x, y, w, h = values
    if w <= 0 or h <= 0 or not (math.isfinite(x+w) and math.isfinite(y+h) and x+w > x and y+h > y):
        raise ValueError(f"{path}: invalid rectangle extent")
    return x, y, x+w, y+h


def intersect(a, b):
    x = max(a[0], b[0])
    y = max(a[1], b[1])
    w = min(a[2], b[2]) - x
    h = min(a[3], b[3]) - y
    return [x, y, w, h] if w > 0 and h > 0 else None


def overflow(a, bounds):
    amounts = (bounds[0]-a[0], bounds[1]-a[1], a[2]-bounds[2], a[3]-bounds[3])
    return {k: n for k, n in zip(("left", "top", "right", "bottom"), amounts) if n > 0}


def check(frame):
    fields(frame, "frame", ("safe", "items"), ("exclusions",))
    safe = edges(frame["safe"], "safe")
    if not isinstance(frame.get("exclusions", []), list):
        raise ValueError("exclusions: expected an array")
    exclude = [edges(r, f"exclusions[{i}]") for i, r in enumerate(frame.get("exclusions", []))]
    if not isinstance(frame["items"], list) or not frame["items"]:
        raise ValueError("items: expected a nonempty array")
    seen, hits, issues = set(), {}, []
    for i, item in enumerate(frame["items"]):
        fields(item, f"items[{i}]", ("id", "box"), ("ink", "hit", "clip"))
        key = item["id"]
        if not isinstance(key, str) or not key.strip() or key in seen:
            raise ValueError(f"items[{i}]: expected unique, nonempty string id")
        seen.add(key)
        rects = {k: edges(v, f"{key}.{k}") for k, v in item.items() if k != "id"}
        if "hit" in rects:
            hits[key] = rects["hit"]
        bounds = {"safe": safe}
        if "clip" in rects:
            bounds["clip"] = rects.pop("clip")
        for name, rect in rects.items():
            limits = dict(bounds)
            if name == "ink":
                limits["box"] = rects["box"]
            for region, bound in limits.items():
                excess = overflow(rect, bound)
                if excess:
                    issues.append(dict(id=key, part=name, outside=region, excess=excess))
            for index, obstacle in enumerate(exclude):
                area = intersect(rect, obstacle)
                if area:
                    issues.append(dict(id=key, part=name, exclusion=index, overlap=area))
    for a, b in combinations(hits, 2):
        area = intersect(hits[a], hits[b])
        if area:
            issues.append(dict(id=a, part="hit", conflicts_with=b, overlap=area))
    return dict(items=len(seen), targets=len(hits), passed=not issues, issues=issues)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("frames", type=Path, nargs="+")
    args = cli.parse_args()
    reports = []
    status = 0
    for path in args.frames:
        try:
            report = check(json.loads(path.read_text(encoding="utf-8-sig")))
            status = max(status, int(not report["passed"]))
        except (ValueError, OSError, OverflowError, RecursionError) as exc:
            report = dict(passed=False, error=str(exc))
            status = 2
        reports.append(dict(file=str(path), **report))
    print(json.dumps(reports, indent=2))
    return status


if __name__ == "__main__":
    raise SystemExit(main())
