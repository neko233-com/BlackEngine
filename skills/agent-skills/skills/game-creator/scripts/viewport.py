"""Check centered, uniformly scaled 2D content against viewport safe areas."""
import argparse
import json
import re
from fractions import Fraction


def numbers(text, separator, count):
    parts = text.split(separator)
    if len(parts) != count or any(not re.fullmatch(r"[0-9]{1,10}", p) for p in parts):
        raise argparse.ArgumentTypeError(f"expected {count} integers separated by {separator!r}")
    return tuple(map(int, parts))


def size(text):
    w, h = numbers(text.lower(), "x", 2)
    if not w or not h:
        raise argparse.ArgumentTypeError("width and height must be positive")
    return w, h


def viewport(text):
    dims, marker, border = text.partition("@")
    w, h = size(dims)
    l, t, r, b = numbers(border, ",", 4) if marker else (0, 0, 0, 0)
    if l + r >= w or t + b >= h:
        raise argparse.ArgumentTypeError("insets leave no safe area")
    return w, h, l, t, r, b


def rect(text):
    x, y, w, h = numbers(text, ",", 4)
    if not w or not h:
        raise argparse.ArgumentTypeError("protected area must have positive extent")
    return x, y, w, h


def check(design, view, mode, protected):
    dw, dh = design
    w, h, l, t, r, b = view
    sx, sy = Fraction(w, dw), Fraction(h, dh)
    scale = {"width": sx, "height": sy, "cover": max(sx, sy), "contain": min(sx, sy)}[mode]
    ox, oy = (w - dw * scale) / 2, (h - dh * scale) / 2
    left, top = (l - ox) / scale, (t - oy) / scale
    right, bottom = (w - r - ox) / scale, (h - b - oy) / scale
    if mode == "contain":
        left, top = max(0, left), max(0, top)
        right, bottom = min(dw, right), min(dh, bottom)
    visible = left < right and top < bottom
    failures = []
    for index, (x, y, rw, rh) in enumerate(protected, 1):
        edges = [key for key, outside in (
            ("left", x < left), ("top", y < top),
            ("right", x + rw > right), ("bottom", y + rh > bottom)
        ) if outside]
        if edges:
            visible_width = max(0, min(right, x + rw) - max(left, x))
            visible_height = max(0, min(bottom, y + rh) - max(top, y))
            ratio = visible_width * visible_height / (rw * rh)
            failures.append({"rect": index, "edges": edges,
                             "visibility": "partial" if ratio else "outside",
                             "safe_fraction": float(ratio)})
    return {
        "view": [w, h], "insets_ltrb": [l, t, r, b], "mode": mode,
        "scale": float(scale), "offset_xy": [float(ox), float(oy)],
        "safe_design_ltrb": list(map(float, (left, top, right, bottom))) if visible else None,
        "failures": failures, "passed": visible and not failures
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--design", required=True, type=size, metavar="WxH")
    parser.add_argument("--mode", required=True, choices=["contain", "cover", "width", "height"])
    parser.add_argument("--view", required=True, type=viewport, action="append", metavar="WxH[@L,T,R,B]")
    parser.add_argument("--protect", type=rect, action="append", default=[], metavar="X,Y,W,H")
    args = parser.parse_args()
    for x, y, w, h in args.protect:
        if x + w > args.design[0] or y + h > args.design[1]:
            parser.error("protected rectangle must fit within the original design")
    rows = [check(args.design, v, args.mode, args.protect) for v in args.view]
    print(json.dumps(rows, indent=2))
    return 0 if all(row["passed"] for row in rows) else 1


if __name__ == "__main__":
    raise SystemExit(main())
