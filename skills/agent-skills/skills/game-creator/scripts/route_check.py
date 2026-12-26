"""Shortest guaranteed active time on an already state-expanded story graph."""
import argparse
import heapq
import json
import math
from pathlib import Path


def shortest(graph):
    nodes, start, ends = graph["nodes"], graph["start"], graph["ends"]
    if not isinstance(nodes, dict) or start not in nodes or not isinstance(ends, list) or not ends:
        raise ValueError("invalid graph or entry")
    ends = set(ends)
    if not ends <= nodes.keys():
        raise ValueError("unknown ending")
    reverse = {key: [] for key in nodes}
    for key, data in nodes.items():
        seconds, targets = data["active"], data["to"]
        if type(seconds) not in (int, float) or not math.isfinite(seconds) or seconds < 0:
            raise ValueError("invalid duration at " + key)
        if not isinstance(targets, list) or (key in ends) != (not targets):
            raise ValueError("invalid exits at " + key)
        for target in targets:
            reverse[target].append(key)
    live = set(ends)
    todo = list(live)
    while todo:
        for key in reverse[todo.pop()]:
            if key not in live:
                live.add(key)
                todo.append(key)
    if len(live) != len(nodes):
        raise ValueError("no exit from " + str(sorted(nodes.keys() - live)))
    best = {start: nodes[start]["active"]}
    queue = [(best[start], start)]
    parent = {}
    while queue:
        elapsed, key = heapq.heappop(queue)
        if elapsed != best[key]:
            continue
        for target in nodes[key]["to"]:
            cost = elapsed + nodes[target]["active"]
            if cost < best.get(target, math.inf):
                best[target] = cost
                parent[target] = key
                heapq.heappush(queue, (cost, target))
    if len(best) != len(nodes):
        raise ValueError("unreachable " + str(sorted(nodes.keys() - best.keys())))
    result = {}
    for end in sorted(ends):
        path = [end]
        while path[-1] in parent:
            path.append(parent[path[-1]])
        result[end] = {"seconds": best[end], "path": path[::-1]}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("graph", type=Path)
    parser.add_argument("--over", type=float)
    args = parser.parse_args()
    if args.over is not None and (not math.isfinite(args.over) or args.over < 0):
        parser.error("invalid threshold")
    try:
        report = shortest(json.loads(args.graph.read_text(encoding="utf-8")))
    except (ValueError, KeyError, TypeError, OSError, OverflowError) as error:
        parser.error(str(error))
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return int(args.over is not None and min(row["seconds"] for row in report.values()) <= args.over)


if __name__ == "__main__":
    raise SystemExit(main())
