"""Validate, replay and tune a small engine-independent ability fixture (Python 3.9+)."""
import argparse
import json
import re
import sys
from pathlib import Path

CONFIG_SCHEMA = 1
MAX_INT32 = 2**31 - 1


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def shape(obj, keys, path):
    require(isinstance(obj, dict) and set(obj) == set(keys.split()),
            f"{path}: expected fields [{keys}]")


def identifier(value, path):
    require(isinstance(value, str) and re.fullmatch("[a-z][a-z_0-9]*", value),
            f"{path}: invalid ID {value!r}")


def integer(value, path, low=0):
    require(type(value) is int and low <= value <= MAX_INT32,
            f"{path}: expected integer in [{low}, {MAX_INT32}]")


def ref(value, table, path):
    identifier(value, path)
    require(value in table, f"{path}: unknown ID {value}")


def validate(data):
    shape(data, "schema resources events abilities cases", "root")
    require(type(data["schema"]) is int and data["schema"] == CONFIG_SCHEMA,
            f"expected schema {CONFIG_SCHEMA}")
    for name in ("resources", "abilities", "cases"):
        require(isinstance(data[name], dict) and data[name], f"{name}: expected nonempty object")
        for key in data[name]:
            identifier(key, name)
    resources = data["resources"]
    for key, row in resources.items():
        shape(row, "cap", key)
        integer(row["cap"], f"{key}.cap", 1)
    events = data["events"]
    require(isinstance(events, list), "events: expected array")
    for event in events:
        identifier(event, "events")
    require(len(set(events)) == len(events), "events: duplicate ID")
    for key, row in data["abilities"].items():
        shape(row, "resource cost commit_ms duration_ms cooldown_ms event", key)
        ref(row["resource"], resources, key)
        ref(row["event"], events, key)
        for field in ("cost", "commit_ms", "duration_ms", "cooldown_ms"):
            integer(row[field], f"{key}.{field}", int(field == "duration_ms"))
        require(row["commit_ms"] <= row["duration_ms"], f"{key}: commit after duration")
        require(row["cost"] <= resources[row["resource"]]["cap"], f"{key}: cost exceeds cap")
    for name, case in data["cases"].items():
        shape(case, "start steps expect", name)
        shape(case["expect"], "result step final events", name + ".expect")
        for field, stock in [("start", case["start"]), ("expect.final", case["expect"]["final"])]:
            shape(stock, " ".join(resources), f"{name}.{field}")
            for key, amount in stock.items():
                integer(amount, f"{name}.{field}.{key}")
                require(amount <= resources[key]["cap"], f"{name}.{field}: {key} exceeds cap")
        require(isinstance(case["expect"]["events"], list), f"{name}: expected events array")
        for event in case["expect"]["events"]:
            ref(event, events, name + ".expect.events")
        require(case["expect"]["result"] in ("ok", "insufficient", "busy", "cooldown", "used"),
                f"{name}: unknown expectation")
        require(isinstance(case["steps"], list) and case["steps"], f"{name}: empty steps")
        integer(case["expect"]["step"], name + ".expect.step", 1)
        require(case["expect"]["step"] <= len(case["steps"]), f"{name}: invalid expected step")
        last = 0
        for index, step in enumerate(case["steps"], 1):
            path = f"{name}.step{index}"
            require(isinstance(step, dict), f"{path}: expected object")
            if "gain" in step:
                shape(step, "at_ms gain amount", path)
                ref(step["gain"], resources, path)
                integer(step["amount"], path + ".amount", 1)
            else:
                shape(step, "at_ms use target", path)
                ref(step["use"], data["abilities"], path)
                identifier(step["target"], path)
            integer(step["at_ms"], path + ".at_ms", last)
            last = step["at_ms"]


def replay(data, case):
    """One actor, exclusive actions, single-use (ability, target) pairs."""
    stock = case["start"].copy()
    busy_until = 0
    ready = {}
    fired = set()
    trace = []
    result = "ok"
    for index, step in enumerate(case["steps"], 1):
        t = step["at_ms"]
        row = {"step": index, "at_ms": t}
        if t < busy_until:
            result = "busy"
        elif "gain" in step:
            key = step["gain"]
            total = stock[key] + step["amount"]
            stock[key] = min(total, data["resources"][key]["cap"])
            row.update(gain=key, overflow=total - stock[key])
        else:
            key = step["use"]
            ability = data["abilities"][key]
            pair = (key, step["target"])
            resource = ability["resource"]
            if pair in fired:
                result = "used"
            elif t < ready.get(key, 0):
                result = "cooldown"
            elif stock[resource] < ability["cost"]:
                result = "insufficient"
            else:
                stock[resource] -= ability["cost"]
                fired.add(pair)
                busy_until = t + ability["duration_ms"]
                commit = t + ability["commit_ms"]
                ready[key] = commit + ability["cooldown_ms"]
                row.update(event=ability["event"], target=pair[1], commit_ms=commit,
                           ready_ms=ready[key], free_ms=busy_until)
        trace.append(dict(row, stock=stock.copy(), result=result))
        if result != "ok":
            break
    actual = dict(result=result, step=len(trace), final=stock,
                  events=[row["event"] for row in trace if "event" in row])
    return dict(**actual, expect=case["expect"], passed=actual == case["expect"], trace=trace)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cmds = cli.add_subparsers(dest="command", required=True)
    for command in ("check", "simulate", "edit"):
        sub = cmds.add_parser(command)
        sub.add_argument("file", type=Path)
        if command == "edit":
            sub.add_argument("ability")
            for name in ("cost", "commit-ms", "duration-ms", "cooldown-ms"):
                sub.add_argument("--" + name, type=int)
            sub.add_argument("--out", required=True, type=Path)
    args = cli.parse_args()
    try:
        data = json.loads(args.file.read_text(encoding="utf-8-sig"), object_pairs_hook=unique)
        validate(data)
        if args.command == "edit":
            ref(args.ability, data["abilities"], "edit")
            edits = {k: getattr(args, k) for k in ("cost", "commit_ms", "duration_ms", "cooldown_ms")
                     if getattr(args, k) is not None}
            require(edits, "provide at least one edit")
            data["abilities"][args.ability].update(edits)
            validate(data)
            with args.out.open("x", encoding="utf-8") as output:
                json.dump(data, output, ensure_ascii=False, indent=2)
                output.write("\n")
        reports = {key: replay(data, case) for key, case in data["cases"].items()}
        if args.command == "check":
            for key, report in reports.items():
                print(key, "PASS" if report["passed"] else "FAIL", report["result"],
                      "at step", report["step"])
                for field, expected in report["expect"].items():
                    if report[field] != expected:
                        print(f"  {field}: {report[field]!r}, expected {expected!r}")
        else:
            print(json.dumps(reports, indent=2))
        return 0 if all(row["passed"] for row in reports.values()) else 1
    except (ValueError, OSError, RecursionError) as error:
        print(f"config error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
