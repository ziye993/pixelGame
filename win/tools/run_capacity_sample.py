"""Run PixDog capacity telemetry against a disposable Windows loopback room."""

import argparse
import hashlib
import json
import math
import os
import platform
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
MAP = Path("win/assets/maps/map_20260731_121503.png")
COLORS = Path("win/assets/config/colors.json")
HOST = "127.0.0.1"
DEVTOOLS_PORT = 17660
DEVTOOLS_SESSION = ROOT / "win/run/server-session"


def free_loopback_port():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.bind((HOST, 0))
        port = probe.getsockname()[1]
    if port == DEVTOOLS_PORT:
        raise RuntimeError("The DevTools port is reserved; retry with a new loopback socket.")
    return port


def sha_file(path):
    with path.open("rb") as artifact:
        return hashlib.file_digest(artifact, "sha256").hexdigest()


def collect_fields(line):
    fields = {}
    for key, value in re.findall(r"(\w+)=([^\s]*)", line):
        if re.fullmatch(r"-?\d+", value):
            fields[key] = int(value)
        elif re.fullmatch(r"-?\d+\.\d+", value):
            fields[key] = float(value)
        else:
            fields[key] = value
    return fields


def telemetry(log, label):
    return [
        collect_fields(line) for line in log.splitlines()
        if line.startswith(label + " ")
    ]


def timing_telemetry(log):
    reports = []
    for line in log.splitlines():
        if not line.startswith("TICK_NS "):
            continue
        tick, separator, loop = line.partition(" LOOP_NS ")
        if not separator:
            continue
        fields = collect_fields(loop)
        reports.append({
            "tick_ns": collect_fields(tick),
            "loop_ns": {key: fields[key] for key in ("max", "p50", "p99")},
            "behind_ticks": fields["behind_ticks"],
            "behind_loops": fields["behind_loops"],
        })
    return reports


def wait_for_room(server, path, address):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        log = path.read_text(encoding="utf-8", errors="replace")
        if server.poll() is not None:
            raise RuntimeError(f"Isolated server stopped during startup with exit {server.returncode}.")
        if f"dev-server listening {address} world {MAP.stem} " in log and "BOTS off" in log:
            return
        time.sleep(0.05)
    raise RuntimeError("Isolated server startup did not announce the expected loopback room.")


def run_sample(args, output, bindings):
    start_flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    clients = args.clients
    stagger_ms = args.stagger_ms
    active_seconds = args.seconds
    ramp_seconds = math.ceil((clients - 1) * stagger_ms / 1000)
    total_seconds = active_seconds + ramp_seconds + 7
    server_log = output / "server.txt"
    client_log = output / "load.txt"
    started_utc = datetime.now(timezone.utc).isoformat()
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="pixdog-capacity-") as disposable:
        isolated = Path(disposable).resolve()
        # The server deletes its session directory on exit. Always give it a
        # new child inside a tool-owned temporary directory.
        save = isolated / "session"
        if save.exists() or not save.is_relative_to(isolated):
            raise RuntimeError("Could not establish an empty isolated session directory.")
        address = f"{HOST}:{free_loopback_port()}"
        binaries = {name: bindings[name].resolve(strict=True) for name in bindings}
        map_copy = isolated / MAP.name
        colors_copy = isolated / COLORS.name
        shutil.copyfile(ROOT / MAP, map_copy)
        shutil.copyfile(ROOT / COLORS, colors_copy)
        input_hashes = {
            MAP.as_posix(): sha_file(map_copy), COLORS.as_posix(): sha_file(colors_copy),
            **{path: sha_file(ROOT / path) for path in (
                "win/server/Cargo.lock", "win/server/src/bin/dev_server.rs",
                "win/server/src/bin/load_client.rs",
            )},
            **{name: sha_file(exe) for name, exe in sorted(binaries.items())},
        }
        server_args = [
            str(binaries["dev-server"]), "--bind", address, "--world", MAP.stem,
            "--map", str(map_copy), "--colors", str(colors_copy),
            "--slice-dir", str(save), "--seconds", str(total_seconds),
        ]
        runner_args = [
            str(binaries["load-client"]), "--addr", address, "--world", MAP.stem,
            "--clients", str(clients), "--mode", args.mode, "--seconds", str(active_seconds),
            "--stagger-ms", str(stagger_ms), "--spawn-layout", args.spawn_layout, "--metrics",
        ]
        with server_log.open("wb") as server_output:
            server_env = dict(os.environ)
            if args.distribution_metrics:
                server_env["PIXDOG_QA_DISTRIBUTION_STATS"] = "1"
            server = subprocess.Popen(
                server_args, cwd=isolated, stdin=subprocess.DEVNULL,
                stdout=server_output, stderr=subprocess.STDOUT, creationflags=start_flags, env=server_env,
            )
            try:
                wait_for_room(server, server_log, address)
                with client_log.open("wb") as client_output:
                    load = subprocess.run(
                        runner_args, cwd=isolated, stdin=subprocess.DEVNULL,
                        stdout=client_output, stderr=subprocess.STDOUT,
                        creationflags=start_flags, timeout=active_seconds + ramp_seconds + 20,
                    )
                server_exit = server.wait(timeout=15)
            finally:
                if server.poll() is None:
                    server.kill()
                    server.wait()
    load_text = client_log.read_text(encoding="utf-8", errors="replace")
    server_text = server_log.read_text(encoding="utf-8", errors="replace")
    server_text = server_text.replace(str(isolated), "[isolated-temp]").replace(str(ROOT), "[workspace]")
    server_log.write_text(server_text, encoding="utf-8")
    current = telemetry(load_text, "LOAD_METRICS")
    aoi = telemetry(load_text, "LOAD_AOI")
    summary = {
        "request": {"clients": clients, "mode": args.mode, "worker_seconds": active_seconds,
                    "stagger_ms": stagger_ms, "server_seconds": total_seconds, "world": MAP.stem,
                    "bind": address, "bots": False, "spawn_layout": args.spawn_layout,
                    "distribution_metrics": args.distribution_metrics},
        "host": {"platform": platform.platform(), "logical_cpus": os.cpu_count(),
                 "cpu": os.environ.get("PROCESSOR_IDENTIFIER", "")},
        "started_at_utc": started_utc,
        "wall_seconds": round(time.monotonic() - started, 3),
        "inputs_sha256": input_hashes,
        "exit_codes": {"load_client": load.returncode, "dev_server": server_exit},
        "load": telemetry(load_text, "LOAD"),
        "metrics": current,
        "workers": telemetry(load_text, "LOAD_WORKER"),
        "aoi": aoi,
        "timing": timing_telemetry(server_text),
        "distribution": telemetry(server_text, "DISTRIBUTION_NS"),
        "final_health": telemetry(server_text, "HEALTH"),
        "final_bodies_if_reported": telemetry(server_text, "SLICE_BODY"),
        "graceful_checkpoint": telemetry(server_text, "SLICE_SAVED"),
    }
    (output / "summary.json").write_text(
        json.dumps(summary, indent=2) + "\n", encoding="utf-8",
    )
    print("\n".join(line for line in load_text.splitlines() if line.startswith(("LOAD ", "LOAD_METRICS "))))
    if load.returncode or server_exit or len(current) != 1 or not summary["timing"] or not summary["graceful_checkpoint"]:
        return 1
    if args.distribution_metrics and not summary["distribution"]:
        return 1
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin-dir", type=Path, default=ROOT / "win/server/target/release")
    parser.add_argument("--output", type=Path, required=True, help="Create a new directory for logs and JSON.")
    parser.add_argument("--clients", type=int, default=12)
    parser.add_argument("--mode", choices=("move", "attack", "slow", "reconnect"), default="move")
    parser.add_argument("--seconds", type=int, default=10)
    parser.add_argument("--stagger-ms", type=int, default=30)
    parser.add_argument("--spawn-layout", choices=("row", "spread"), default="row")
    parser.add_argument("--distribution-metrics", action="store_true")
    args = parser.parse_args()
    if args.clients < 1 or args.seconds < 1 or args.stagger_ms < 0:
        parser.error("clients and seconds must be positive, stagger-ms must be nonnegative.")
    if args.mode == "reconnect" and args.spawn_layout == "spread":
        parser.error("The spread layout requires a spawning mode.")
    output = args.output.resolve()
    if output.is_relative_to(DEVTOOLS_SESSION.resolve()):
        parser.error("The DevTools session directory is reserved for normal development.")
    output.mkdir(parents=True, exist_ok=False)
    bindings = {name: args.bin_dir / f"{name}.exe" for name in ("dev-server", "load-client")}
    return run_sample(args, output, bindings)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
