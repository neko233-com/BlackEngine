"""Exercise a deterministic configuration across process restarts and retries."""
import argparse
import hashlib
import json
import sqlite3
import sys
from contextlib import closing
from dataclasses import asdict
from pathlib import Path

if __name__ == "__main__":
    # Resolve the installed siblings even with isolated Python (-I).
    sys.path.insert(0, str(Path(__file__).resolve().parent))
from game_config import identifier, ref, replay, require, shape, unique, validate
from local_runtime import Conflict, Event, Events, SQLiteSlots, Slots

SCHEMA = 2
LEGACY_SCHEMA = 1
RULESET = "exclusive-actions-v1"


def fingerprint(config, case):
    # Expectations are QA metadata, not simulation inputs.
    rules = {key: config[key] for key in ("schema", "resources", "events", "abilities")}
    rules.update(ruleset=RULESET, start=case["start"], steps=case["steps"])
    return hashlib.sha256(json.dumps(rules, sort_keys=True).encode()).hexdigest()


def restore(raw, revision, binding, limit):
    require(type(revision) is int, "invalid revision")
    if raw is None:
        require(revision == 0, "missing payload")
        return []
    require(isinstance(raw, str), "invalid payload")
    doc = json.loads(raw, object_pairs_hook=unique)
    require(isinstance(doc, dict) and type(doc.get("schema")) is int, "invalid schema")
    if doc["schema"] == LEGACY_SCHEMA:
        shape(doc, "schema binding ids", "legacy")
        require(isinstance(doc["ids"], list), "expected legacy ids")
        doc = dict(schema=SCHEMA, binding=doc["binding"],
                   commands=[dict(id=key, step=i) for i, key in enumerate(doc["ids"], 1)])
    require(doc["schema"] == SCHEMA, "unsupported save version")
    shape(doc, "schema binding commands", "checkpoint")
    require(doc["binding"] == binding, "configuration or route changed")
    commands = doc["commands"]
    require(isinstance(commands, list) and 0 < revision == len(commands) <= limit,
            "invalid checkpoint length")
    seen = set()
    for i, cmd in enumerate(commands, 1):
        shape(cmd, "id step", "command")
        identifier(cmd["id"], "command.id")
        require(type(cmd["step"]) is int and cmd["step"] == i and cmd["id"] not in seen,
                "invalid command history")
        seen.add(cmd["id"])
    return commands


def advance(store: Slots, events: Events, config, route, step=None, command_id=None):
    """Restore silently, commit one complete action, or report the current state on retry."""
    require(not events.dispatching, "defer commands until dispatch ends")
    validate(config)
    identifier(events.scope, "slot")
    reading = step is None and command_id is None
    if not reading:
        identifier(command_id, "command_id")
    ref(route, config["cases"], "route")
    case = config["cases"][route]
    limit = len(case["steps"])
    require(reading or (type(step) is int and 1 <= step <= limit), "step outside route")
    binding = fingerprint(config, case)
    slot = events.scope
    revision, raw = store.load(slot)
    commands = restore(raw, revision, binding, limit)
    prior = next((cmd for cmd in commands if cmd["id"] == command_id), None)
    if prior:
        require(prior["step"] == step, "command ID reused for different input")
    elif not reading:
        require(step == revision + 1, "expected the next step")
    end = revision if prior or reading else step
    run = replay(config, dict(case, steps=case["steps"][:end]))
    if run["result"] != "ok":
        require(not prior and run["step"] > revision, "invalid saved history")
        raise ValueError(run["result"])
    failures = []
    if not prior and not reading:
        row = run["trace"][-1]
        commands.append(dict(id=command_id, step=step))
        payload = json.dumps(dict(schema=SCHEMA, binding=binding, commands=commands))
        revision = store.commit(slot, revision, payload)
        if "event" in row:
            event = Event(slot, command_id + ":0", row["event"], row["target"], row["commit_ms"])
            failures = events.publish(event)
    return dict(slot=slot, revision=revision, duplicate=bool(prior), stock=run["final"],
                targets=[r["target"] for r in run["trace"] if "event" in r],
                observer_errors=failures)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config", type=Path)
    parser.add_argument("route")
    parser.add_argument("step", type=int, nargs="?")
    parser.add_argument("command_id", nargs="?")
    parser.add_argument("--db", type=Path, required=True)
    parser.add_argument("--slot", required=True)
    args = parser.parse_args()
    try:
        config = json.loads(args.config.read_text(encoding="utf-8-sig"), object_pairs_hook=unique)
        events = Events(args.slot)
        received = []
        unsubscribe = events.subscribe(lambda event: received.append(asdict(event)))
        with closing(sqlite3.connect(args.db)) as db:
            report = advance(SQLiteSlots(db), events, config, args.route, args.step, args.command_id)
        unsubscribe()
        print(json.dumps(dict(report, events=received), indent=2))
        return 0
    except (Conflict, OSError, sqlite3.Error, ValueError, RecursionError) as exc:
        print(f"checkpoint error ({type(exc).__name__}): {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
