"""Run the PixDog source regression gate from any Windows working directory."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


WIN = Path(__file__).resolve().parents[1]
CLIENT = WIN / "client"
GODOT = WIN / "tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe"
SCRIPT_FAILURE = re.compile(r"^SCRIPT ERROR:|^ERROR: Failed to load script", re.MULTILINE)


def run_check(name, command, cwd, env, timeout, check_script=False):
    start = time.monotonic()
    try:
        result = subprocess.run(
            [str(arg) for arg in command],
            cwd=cwd,
            env=env,
            text=True,
            encoding="utf-8",
            errors="replace",
            capture_output=True,
            timeout=timeout,
            check=False,
        )
        output = result.stdout + result.stderr
        exit_code = result.returncode
        failed = exit_code != 0 or (check_script and bool(SCRIPT_FAILURE.search(output)))
    except (OSError, subprocess.TimeoutExpired) as error:
        exit_code = None
        failed = True
        output = str(error)
    duration = round(time.monotonic() - start, 3)
    print(f"{'FAIL' if failed else 'PASS'} {name} ({duration:.2f}s)", flush=True)
    if failed:
        print(output.strip(), flush=True)
    return {
        "name": name,
        "passed": not failed,
        "exit_code": exit_code,
        "elapsed_seconds": duration,
        "diagnostics": output.strip() if failed else "",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=1, help="Repeat the complete gate this many times.")
    parser.add_argument("--godot", type=Path, default=GODOT, help="Path to the Windows Godot console executable.")
    parser.add_argument("--output", type=Path, help="Optional JSON report destination.")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be at least one")
    godot = args.godot.resolve()
    if not godot.is_file():
        parser.error(f"Godot executable not found: {godot}")
    scripts = sorted((CLIENT / "tests").glob("check_*.gd"))
    if not scripts:
        parser.error("No Godot regression scripts were found")

    env = {key: value for key, value in os.environ.items() if not key.upper().startswith("PIXELGAME_")}
    engine = [godot, "--headless", "--path", CLIENT]
    runs = []
    with tempfile.TemporaryDirectory(prefix="pixdog-quality-profile-") as profile:
        engine_env = {**env, "APPDATA": profile, "XDG_DATA_HOME": profile}
        imported = run_check("Godot resource import", [*engine, "--import"], WIN, engine_env, 180, check_script=True)
        if imported["passed"]:
            for index in range(args.runs):
                print(f"Run {index + 1}/{args.runs}", flush=True)
                checks = [
                    run_check("Python baseline contract", [sys.executable, WIN / "tests/check_step00.py"], WIN, env, 30),
                    run_check("Rust server suite", ["cargo", "test", "--manifest-path", WIN / "server/Cargo.toml"], WIN, env, 300),
                ]
                for script in scripts:
                    checks.append(run_check(
                        script.name, [*engine, "--script", f"res://tests/{script.name}"],
                        WIN, engine_env, 45, check_script=True,
                    ))
                runs.append(checks)

    count = sum(len(checks) for checks in runs)
    failures = sum(not check["passed"] for checks in runs for check in checks)
    passed = imported["passed"] and failures == 0
    print(f"{count - failures}/{count} checks passed in {len(runs)} run(s)", flush=True)
    if args.output:
        report = {"passed": passed, "import": imported, "runs": runs}
        args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
