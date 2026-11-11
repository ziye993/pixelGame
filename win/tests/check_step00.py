"""Step 00 checker. Stdlib only.

Succeeds only when the real schemas, the legal envelope, and the baseline
all pass, and when the illegal fixtures and a sourceless section fail.
Chinese markers are written as unicode escapes so a lost encoding cannot
turn every heading into question marks and still pass.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROTOCOL = ROOT / "win" / "shared" / "protocol.schema.json"
CONFIG = ROOT / "win" / "shared" / "config.schema.json"
BASELINE = ROOT / "win" / "baseline" / "rules.txt"
COMPAT = ROOT / "win" / "shared" / "COMPATIBILITY.txt"
FIXTURES = ROOT / "win" / "tests" / "fixtures"

SOURCE = "\u6765\u6e90:"
UNKNOWN = "\u672a\u77e5:"
REQUIRED_SECTIONS = [
    "\u51fa\u751f",
    "\u79fb\u52a8",
    "\u78b0\u649e",
    "\u6b66\u5668",
    "\u4f24\u5bb3",
    "\u6b7b\u4ea1",
    "\u6389\u843d",
    "\u80cc\u5305",
    "\u5546\u5e97",
    "\u5408\u6210",
    "\u518d\u751f",
    "Bot",
    "\u5730\u56fe",
]

REQUIRED_DIRS = [
    "win/client",
    "win/server",
    "win/shared",
    "win/tests",
    "win/tools",
    "win/infra",
    "win/assets",
    "win/baseline",
    "win/records",
]


def fail(errors: list[str], message: str) -> None:
    errors.append(message)


def load_json(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))


def is_integer(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def validate(instance: object, schema: dict, errors: list[str], path: str = "$") -> None:
    if "const" in schema and instance != schema["const"]:
        fail(errors, f"{path} must be {schema['const']!r}, got {instance!r}")
        return
    expected = schema.get("type")
    if expected == "object":
        if not isinstance(instance, dict):
            fail(errors, f"{path} must be an object")
            return
        for key in schema.get("required", []):
            if key not in instance:
                fail(errors, f"{path}.{key} is required")
        properties = schema.get("properties", {})
        additional = schema.get("additionalProperties", True)
        for key, value in instance.items():
            if key in properties:
                validate(value, properties[key], errors, f"{path}.{key}")
            elif additional is False:
                fail(errors, f"{path}.{key} is not allowed")
        return
    if expected == "array":
        if not isinstance(instance, list):
            fail(errors, f"{path} must be an array")
            return
        item_schema = schema.get("items")
        if isinstance(item_schema, dict):
            for index, item in enumerate(instance):
                validate(item, item_schema, errors, f"{path}[{index}]")
        return
    if expected == "string":
        if not isinstance(instance, str):
            fail(errors, f"{path} must be a string")
            return
        pattern = schema.get("pattern")
        if pattern and re.fullmatch(pattern, instance) is None:
            fail(errors, f"{path} does not match {pattern}")
        return
    if expected == "integer":
        if not is_integer(instance):
            fail(errors, f"{path} must be an integer")
            return
        if "minimum" in schema and instance < schema["minimum"]:
            fail(errors, f"{path} must be >= {schema['minimum']}")
        if "maximum" in schema and instance > schema["maximum"]:
            fail(errors, f"{path} must be <= {schema['maximum']}")
        return
    if expected == "number":
        if isinstance(instance, bool) or not isinstance(instance, (int, float)):
            fail(errors, f"{path} must be a number")
        return
    if expected == "boolean":
        if not isinstance(instance, bool):
            fail(errors, f"{path} must be a boolean")
        return
    if "enum" in schema and instance not in schema["enum"]:
        fail(errors, f"{path} value {instance!r} is outside the enum")


def section_errors(text: str) -> list[str]:
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    errors: list[str] = []
    matches = list(re.finditer(r"^## (.+)$", text, flags=re.M))
    found = {match.group(1).strip(): match.start() for match in matches}
    spans: list[tuple[str, str]] = []
    for index, match in enumerate(matches):
        title = match.group(1).strip()
        end = matches[index + 1].start() if index + 1 < len(matches) else len(text)
        spans.append((title, text[match.end() : end]))
    for title in REQUIRED_SECTIONS:
        if title not in found:
            fail(errors, f"baseline missing section {title}")
    for title, body in spans:
        if title not in REQUIRED_SECTIONS:
            continue
        sourced = any(line.startswith(SOURCE) or line.startswith(UNKNOWN) for line in body.splitlines())
        if not sourced:
            fail(errors, f"section {title} has neither source nor unknown mark")
    return errors


def walk_forbidden_keys(value: object, forbidden: set[str], path: str = "$") -> list[str]:
    errors: list[str] = []
    if isinstance(value, dict):
        for key, child in value.items():
            if key in forbidden:
                fail(errors, f"{path}.{key} is present; config schema must not carry a second number authority")
            errors.extend(walk_forbidden_keys(child, forbidden, f"{path}.{key}"))
    elif isinstance(value, list):
        for index, child in enumerate(value):
            errors.extend(walk_forbidden_keys(child, forbidden, f"{path}[{index}]"))
    return errors


def expect_invalid(instance: object, schema: dict, label: str, errors: list[str]) -> None:
    local: list[str] = []
    validate(instance, schema, local)
    if not local:
        fail(errors, f"{label} was accepted")


def main() -> int:
    errors: list[str] = []
    for relative in REQUIRED_DIRS:
        if not (ROOT / relative).is_dir():
            fail(errors, f"missing directory {relative}")

    protocol = load_json(PROTOCOL)
    config = load_json(CONFIG)
    if not isinstance(protocol, dict) or not isinstance(config, dict):
        fail(errors, "schema root must be an object")
        print("\n".join(errors))
        return 1

    if protocol.get("protocolVersion") != 1:
        fail(errors, "protocol schema protocolVersion is not 1")
    if config.get("configSchemaVersion") != 1:
        fail(errors, "config schema configSchemaVersion is not 1")
    authority = config.get("x-numberAuthority")
    if not isinstance(authority, str) or "assets/config/server.json" not in authority:
        fail(errors, "config schema does not name the old number authority")
    errors.extend(walk_forbidden_keys(config, {"default"}))

    envelope_schema = {
        key: protocol[key]
        for key in ("type", "additionalProperties", "required", "properties")
        if key in protocol
    }
    ok_errors: list[str] = []
    validate(load_json(FIXTURES / "ok-envelope.json"), envelope_schema, ok_errors)
    errors.extend(ok_errors)

    expect_invalid(load_json(FIXTURES / "bad-version.json"), envelope_schema, "bad-version", errors)
    expect_invalid(load_json(FIXTURES / "bad-player-id.json"), envelope_schema, "bad-player-id", errors)
    expect_invalid(load_json(FIXTURES / "bad-event-seq.json"), envelope_schema, "bad-event-seq", errors)

    sourceless = "## \u51fa\u751f\n\u6ca1\u6709\u51fa\u5904\u3002\n"
    if not section_errors(sourceless):
        fail(errors, "sourceless baseline section was accepted")

    baseline = BASELINE.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\r", "\n")
    if "\u6b65\u9aa4 00" not in baseline.splitlines()[0]:
        fail(errors, "baseline file is not UTF-8 Chinese; encoding was lost")
    if SOURCE not in baseline or UNKNOWN not in baseline:
        fail(errors, "baseline file has no real source or unknown marks")
    errors.extend(section_errors(baseline))

    compat = COMPAT.read_text(encoding="utf-8")
    if "version_mismatch" not in compat or "\u517c\u5bb9" not in compat:
        fail(errors, "compatibility note is missing or not UTF-8 Chinese")

    if errors:
        print("FAIL")
        print("\n".join(errors))
        return 1
    print("PASS")
    print("legal envelope accepted")
    print("version mismatch, short playerId, and eventSeq 0 rejected")
    print("sourceless baseline section rejected")
    print("baseline sections have a source or an unknown mark")
    print("config schema has version 1 and no default numbers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
