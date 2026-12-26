#!/usr/bin/env python3
"""Bob 3D modeling helper for game-creator (stdlib-only, standalone-safe).

Wraps https://github.com/Bndrwe/bob CLI (`bob eval --json`) with:
- GLB 2.0 header / JSON chunk inspection (mesh/material/skin/animation names)
- Watertight + warning gates (bob exits 0 even when warnings exist)
- Safe preview handling (refuses --preview on clips() scripts by default)
- Project-local SHA256-verified install on native Linux x86-64 (never uses /tmp)

Exit codes: 0 ok, 1 modeling/GLB validation failed, 2 usage/input error, 3 bob missing/timeout.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

BOB_DIST_BASE = "https://raw.githubusercontent.com/bndrwe/bob/main/dist"


def is_inside(path: Path, parent: Path) -> bool:
    try:
        path.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def forbid_system_temp(path: Path) -> None:
    sys_tmp = Path(tempfile.gettempdir()).resolve()
    if is_inside(path.resolve(), sys_tmp) or path.resolve() == Path("/tmp"):
        raise ValueError(f"refusing system temp directory for model outputs: {path} (use a project directory)")


def inspect_glb(path: Path) -> dict:
    data = Path(path).read_bytes()
    if len(data) < 20:
        raise ValueError(f"GLB too small: {len(data)} bytes")
    magic, version, total_len = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        raise ValueError(f"not a GLB 2.0 file (magic={magic!r}, version={version})")
    if total_len != len(data):
        raise ValueError(f"GLB length field {total_len} != actual file bytes {len(data)}")
    chunk_len, chunk_type = struct.unpack_from("<I4s", data, 12)
    if chunk_type != b"JSON" or 20 + chunk_len > len(data):
        raise ValueError("GLB missing valid JSON chunk")
    doc = json.loads(data[20:20 + chunk_len].decode("utf-8"))
    meshes = doc.get("meshes") or []
    anims = doc.get("animations") or []
    return {
        "bytes": len(data),
        "version": version,
        "meshes": len(meshes),
        "mesh_names": [m.get("name", "") for m in meshes],
        "materials": [m.get("name", "") for m in (doc.get("materials") or [])],
        "skins": len(doc.get("skins") or []),
        "animations": [a.get("name", "") for a in anims],
    }


def validate_report(report: dict, require_watertight: bool = True,
                    allow_warnings: bool = False) -> list[str]:
    issues: list[str] = []
    if not isinstance(report, dict) or not report.get("ok", False):
        msg = report.get("error", "bob returned ok != true") if isinstance(report, dict) else "invalid report"
        return [f"bob error: {msg}"]
    for name, part in (report.get("parts") or {}).items():
        if require_watertight and not part.get("watertight", False):
            issues.append(f"part '{name}' not watertight (WT=NO)")
    warnings = report.get("warnings") or []
    if warnings and not allow_warnings:
        for w in warnings:
            issues.append(f"warning: {w}")
    return issues


def resolve_bob_cmd(explicit: str | None = None) -> list[str]:
    # explicit: CLI --bob-cmd value (None = auto search, "" = force not found for tests/diagnostics).
    raw = explicit if explicit is not None else os.environ.get("BOB_CMD")
    if raw is not None:
        raw = raw.strip()
        if not raw:
            return []
        if raw.startswith("["):
            val = json.loads(raw)
            if isinstance(val, list) and val and all(isinstance(x, str) for x in val):
                return list(val)
            return []
        return shlex.split(raw)
    cand = os.environ.get("BOB_BIN") or shutil.which("bob")
    if not cand:
        local = Path.home() / ".local" / "bin" / "bob"
        if local.is_file():
            cand = str(local)
    return [cand] if cand else []


def parse_json_stdout(stdout: str) -> dict:
    text = (stdout or "").strip()
    if not text:
        raise ValueError("empty stdout from bob")
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        i, j = text.find("{"), text.rfind("}")
        if i >= 0 and j > i:
            return json.loads(text[i:j + 1])
        raise


def run_cmd(argv: list[str], cwd: Path | None = None, timeout: int = 120) -> subprocess.CompletedProcess:
    return subprocess.run(argv, cwd=str(cwd) if cwd else None, capture_output=True,
                          encoding="utf-8", errors="replace", timeout=timeout, shell=False)


def wsl_wrap(argv: list[str], via_wsl: bool) -> list[str]:
    if not via_wsl:
        return argv
    # Convert Windows path-like arguments through wslpath inside WSL.
    out = ["wsl.exe", "-e"]
    # Find bob executable and args; convert path args.
    converted: list[str] = []
    for a in argv:
        p = Path(a)
        if re.match(r"^[A-Za-z]:[\\/]", a) or ("\\" in a and p.exists()):
            cp = run_cmd(["wsl.exe", "-e", "wslpath", "-u", str(p.resolve())], timeout=15)
            converted.append(cp.stdout.strip() if cp.returncode == 0 and cp.stdout.strip() else a)
        else:
            converted.append(a)
    # argv[0] is Windows bob.cmd on Windows; inside WSL use ~/.local/bin/bob when argv[0] is bob.cmd.
    if os.name == "nt" and argv and Path(argv[0]).name.lower() in ("bob.cmd", "bob.exe"):
        converted[0] = "$HOME/.local/bin/bob"
        return ["wsl.exe", "-e", "sh", "-c", 'exec "$HOME/.local/bin/bob" "$@"', "bob"] + converted[1:]
    return out + converted


def cmd_doctor(args: argparse.Namespace) -> int:
    cmd = resolve_bob_cmd(args.bob_cmd)
    if not cmd:
        print(json.dumps({
            "ok": False, "found": False,
            "hint": "Bob not found. On Linux run `install --dir .tools/bob`; on Windows with WSL2 run official tools/install.ps1; "
                    "if WSL2 service is unavailable (HCS_E_SERVICE_NOT_AVAILABLE) use an existing Linux cloud host or Docker container instead.",
        }, ensure_ascii=False))
        return 3
    try:
        p = run_cmd(wsl_wrap(cmd + ["version"], args.via_wsl), timeout=15)
    except (OSError, subprocess.TimeoutExpired) as e:
        print(json.dumps({"ok": False, "found": True, "error": str(e), "cmd": cmd}, ensure_ascii=False))
        return 3
    ver = (p.stdout or p.stderr).strip().splitlines()
    ok = p.returncode == 0 and bool(ver)
    print(json.dumps({"ok": ok, "found": True, "version": ver[0] if ver else "", "cmd": cmd}, ensure_ascii=False))
    return 0 if ok else 3


def cmd_install(args: argparse.Namespace) -> int:
    mach = platform.machine().lower()
    if not sys.platform.startswith("linux") or mach not in ("x86_64", "amd64"):
        print(json.dumps({
            "ok": False,
            "error": f"binary bob-linux-x86_64 requires native Linux x86-64; current platform={sys.platform}/{mach}. "
                     "On Windows use WSL2 or run this inside a Linux cloud host/container.",
        }, ensure_ascii=False))
        return 2
    target_dir = Path(args.dir).resolve()
    try:
        forbid_system_temp(target_dir)
    except ValueError as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
        return 2
    target_dir.mkdir(parents=True, exist_ok=True)
    try:
        with urllib.request.urlopen(f"{BOB_DIST_BASE}/bob-linux-x86_64", timeout=60) as r:
            blob = r.read()
        with urllib.request.urlopen(f"{BOB_DIST_BASE}/SHA256SUMS", timeout=30) as r:
            sums = r.read().decode("utf-8")
        expected = None
        for line in sums.splitlines():
            parts = line.strip().split()
            if len(parts) == 2 and parts[1].lstrip("*") == "bob-linux-x86_64":
                expected = parts[0].lower()
        if not expected:
            raise ValueError("bob-linux-x86_64 entry missing in SHA256SUMS")
        digest = hashlib.sha256(blob).hexdigest()
        if digest != expected:
            raise ValueError(f"SHA256 mismatch: got {digest}, expected {expected}")
        dst = target_dir / "bob"
        part = target_dir / "bob.download.part"
        part.write_bytes(blob)
        part.chmod(0o755)
        part.replace(dst)
        dst.chmod(0o755)
        p = run_cmd([str(dst), "version"], timeout=15)
        print(json.dumps({"ok": p.returncode == 0, "path": str(dst), "sha256": digest,
                          "version": (p.stdout or "").strip()}, ensure_ascii=False))
        return 0 if p.returncode == 0 else 3
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
        return 3


def build_one(pipe: Path, args: argparse.Namespace) -> tuple[int, dict]:
    if not pipe.is_file():
        return 2, {"ok": False, "error": f"pipe file not found: {pipe}"}
    src = pipe.read_text(encoding="utf-8")
    has_clips = bool(re.search(r"(?m)^\s*clips\s*\(", src))
    if args.preview and has_clips and not args.allow_clip_preview:
        return 2, {
            "ok": False,
            "error": "script uses clips(); --preview renders every frame of every clip into numbered PNGs. "
                     "Export GLB without --preview, or make a still copy without clips(...) and with clip assigned.",
        }
    out_glb: Path | None = None
    if args.out:
        out_glb = Path(args.out).resolve()
    elif args.out_dir:
        out_glb = (Path(args.out_dir).resolve() / f"{pipe.stem}.glb")
    else:
        out_glb = pipe.resolve().with_suffix(".glb")

    preview_path: Path | None = Path(args.preview).resolve() if args.preview else None
    for target in [out_glb] + ([preview_path] if preview_path else []):
        assert target is not None
        try:
            forbid_system_temp(target)
            target.parent.mkdir(parents=True, exist_ok=True)
        except ValueError as e:
            return 2, {"ok": False, "error": str(e)}

    use_scene = args.scene
    if use_scene is None:
        use_scene = ("bind(" not in src and "skeleton(" not in src)

    bob_cmd = resolve_bob_cmd(args.bob_cmd)
    if not bob_cmd:
        return 3, {"ok": False, "error": "bob executable not found (run doctor or pass --bob-cmd)"}

    argv = list(bob_cmd) + ["eval", "--json"]
    if use_scene:
        argv.append("--scene")
    if out_glb:
        argv += ["--out", str(out_glb)]
    if preview_path:
        if not args.full_preview:
            argv.append("--preview")
        argv += ["--render", str(preview_path)]
    for v in args.variant:
        argv += ["--variant", v]
    argv.append(pipe.resolve().name)
    argv = wsl_wrap(argv, args.via_wsl)

    try:
        cp = run_cmd(argv, cwd=pipe.resolve().parent, timeout=args.timeout)
    except subprocess.TimeoutExpired:
        return 3, {"ok": False, "error": f"bob timed out after {args.timeout}s"}
    except OSError as e:
        return 3, {"ok": False, "error": f"bob launch failed: {e}"}

    try:
        report = parse_json_stdout(cp.stdout)
    except Exception as e:
        return 1, {"ok": False, "error": f"cannot parse bob JSON: {e}",
                   "stdout_tail": cp.stdout[-600:], "stderr_tail": cp.stderr[-600:]}

    report_file = Path(args.report).resolve() if args.report and len(args._pipes_resolved) == 1 else (
        out_glb.with_suffix(".report.json") if out_glb else pipe.resolve().with_suffix(".report.json"))
    report_file.parent.mkdir(parents=True, exist_ok=True)
    report_file.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    issues = validate_report(report, require_watertight=not args.no_require_watertight,
                             allow_warnings=args.allow_warnings)
    if cp.returncode != 0 and report.get("ok", False):
        issues.append(f"bob exited {cp.returncode}")
    glb_info = None
    if report.get("ok") and out_glb:
        if not out_glb.is_file():
            issues.append(f"expected GLB not written: {out_glb}")
        else:
            try:
                glb_info = inspect_glb(out_glb)
                if glb_info["meshes"] == 0 and glb_info["skins"] == 0:
                    issues.append("GLB contains neither meshes nor skins")
            except Exception as e:
                issues.append(f"GLB inspection failed: {e}")
    if preview_path and report.get("ok") and not preview_path.is_file():
        # --preview on a multi-frame script can write suffixed files instead.
        siblings = list(preview_path.parent.glob(f"{preview_path.stem}_*.png"))
        if not siblings:
            issues.append(f"preview PNG not written: {preview_path}")

    summary = {
        "ok": not issues,
        "pipe": str(pipe.resolve()),
        "glb": str(out_glb) if out_glb else "",
        "preview": (str(preview_path) if preview_path and preview_path.is_file() else next(
            (str(p) for p in sorted(preview_path.parent.glob(preview_path.stem + "_*.png"))), ""
        ) if preview_path else ""),
        "report_file": str(report_file),
        "issues": issues,
        "warnings": report.get("warnings") or [],
        "log": report.get("log") or [],
        "elapsed_ms": report.get("elapsed_ms"),
        "glb_info": glb_info,
    }
    return (0 if not issues else 1), summary


def cmd_build(args: argparse.Namespace) -> int:
    pipes = [Path(p).resolve() for p in args.pipes]
    if (args.preview or args.out or args.report) and len(pipes) > 1:
        print(json.dumps({"ok": False, "error": "--out/--preview/--report require a single .pipe input; use --out-dir for batch"},
                         ensure_ascii=False))
        return 2
    args._pipes_resolved = pipes
    results = []
    codes = []
    for p in pipes:
        code, summary = build_one(p, args)
        codes.append(code)
        results.append(summary)
    out = results[0] if len(results) == 1 else {"ok": all(c == 0 for c in codes), "results": results}
    print(json.dumps(out, ensure_ascii=False, indent=2))
    if all(c == 0 for c in codes):
        return 0
    return 2 if all(c == 2 for c in codes) else (3 if all(c == 3 for c in codes) else 1)


def cmd_inspect_glb(args: argparse.Namespace) -> int:
    try:
        info = inspect_glb(Path(args.glb))
        print(json.dumps({"ok": True, **info}, ensure_ascii=False, indent=2))
        return 0
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
        return 1


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Bob 3D modeling CLI wrapper (game-creator)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--bob-cmd", default=None,
                        help="Override bob command (space-separated string or JSON string list; env BOB_CMD). Empty string forces not-found.")
    common.add_argument("--via-wsl", action="store_true",
                        help="Explicitly run through wsl.exe (only when WSL2 is already working; default off)")

    p_doc = sub.add_parser("doctor", parents=[common], help="Check bob availability and version")
    p_doc.set_defaults(func=cmd_doctor)

    p_ins = sub.add_parser("install", parents=[common], help="Download SHA256-verified bob binary on native Linux x86-64")
    p_ins.add_argument("--dir", required=True, help="Project-local bin directory (e.g. .tools/bob), never /tmp")
    p_ins.set_defaults(func=cmd_install)

    p_b = sub.add_parser("build", parents=[common], help="Run bob eval --json and verify report + GLB")
    p_b.add_argument("pipes", nargs="+", help="One or more .pipe files")
    p_b.add_argument("--out", default="", help="Output .glb path (single input only)")
    p_b.add_argument("--out-dir", default="", help="Output directory for multiple .pipe inputs")
    p_b.add_argument("--preview", default="", help="Output preview PNG path (static scripts only by default)")
    p_b.add_argument("--full-preview", action="store_true", help="Full-quality render instead of 400px 8spp --preview")
    p_b.add_argument("--report", default="", help="Report JSON output path (single input only)")
    p_b.add_argument("--scene", action="store_true", default=None,
                    help="Force --scene export (default auto: --scene for static scripts, off for skeleton/bind scripts)")
    p_b.add_argument("--variant", action="append", default=[], help="Bob --variant overrides (repeatable)")
    p_b.add_argument("--no-require-watertight", action="store_true", help="Do not fail on open/non-watertight parts")
    p_b.add_argument("--allow-warnings", action="store_true", help="Allow bob warnings (default treats warnings as modeling errors)")
    p_b.add_argument("--allow-clip-preview", action="store_true", help="Allow --preview on clips() scripts (writes numbered frame sequence)")
    p_b.add_argument("--timeout", type=int, default=180, help="Per-pipe timeout in seconds (default 180)")
    p_b.set_defaults(func=cmd_build)

    p_g = sub.add_parser("inspect-glb", help="Inspect GLB meshes, materials, skins and animation names")
    p_g.add_argument("glb", help="Path to .glb file")
    p_g.set_defaults(func=cmd_inspect_glb)

    args = ap.parse_args(argv)
    try:
        return int(args.func(args))
    except (ValueError, OSError, json.JSONDecodeError) as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
