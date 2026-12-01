"""Inventory an actual, unencrypted Godot Windows candidate without running it."""

import argparse
import csv
import hashlib
import json
import mmap
import re
import struct
import subprocess
import sys
import zipfile
from collections import Counter, defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CLIENT = ROOT / "win/client"
MAGIC = b"GDPC"
KENNEY_ARCHIVE = "c3586341b5932c87eb43d75d915434f47daed168b17ed36a03e8ca9977c7443e"
KENNEY_LICENSE = "62c8356876481204fa4d40dc59183dfed777adf987d7f2a1390fffe8a699f3ff"
IMPORT_PATH = re.compile(r'^path(?:\.[^=]+)?="res://([^"]+)"', re.M)
LITERAL_REF = re.compile(r"""["']res://([^"'\r\n]+)["']""")
ASSET_EXTENSIONS = {
    ".blend", ".ctex", ".dae", ".escn", ".fbx", ".flac", ".glb", ".gltf",
    ".jpeg", ".jpg", ".mp3", ".obj", ".ogg", ".otf", ".png", ".res",
    ".svg", ".ttf", ".wav", ".webp", ".woff", ".woff2",
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def list_pack(data):
    # Godot v4 footer, header and entry layout for embedded/standalone packs.
    base, end = 0, len(data)
    if data[:4] != MAGIC:
        size, footer = struct.unpack_from("<Q4s", data, max(0, end - 12))
        if footer != MAGIC or size > end - 12:
            raise ValueError("Godot embedded pack footer missing. Supply an unsigned EXE or separate PCK.")
        end -= 12
        base = end - size
    magic, fmt, major, minor, patch, flags, content, directory = struct.unpack_from("<4s5I2Q", data, base)
    if magic != MAGIC or fmt not in {3, 4} or flags & ~2:
        raise ValueError("Expected an unencrypted, complete Godot PCK v3 or v4.")
    content += base
    directory += base
    if not base < content <= directory < end:
        raise ValueError("Invalid PCK content or directory offset.")
    count, = struct.unpack_from("<I", data, directory)
    cursor = directory + 4
    entries = {}
    for _ in range(count):
        name_size, = struct.unpack_from("<I", data, cursor)
        cursor += 4
        if cursor + name_size + 36 > end:
            raise ValueError("PCK directory entry extends past pack end.")
        path = data[cursor:cursor + name_size].rstrip(b"\x00").decode("utf-8").removeprefix("res://")
        cursor += name_size
        relative, size, expected_md5, file_flags = struct.unpack_from("<QQ16sI", data, cursor)
        cursor += 36
        start = content + relative
        if path in entries or file_flags or start + size > directory:
            raise ValueError(f"Invalid, protected or duplicate PCK entry: {path}")
        payload = data[start:start + size]
        if hashlib.md5(payload, usedforsecurity=False).digest() != expected_md5:
            raise ValueError(f"PCK entry checksum mismatch: {path}")
        entries[path] = {"bytes": size, "sha256": sha(payload), "start": start}
    return fmt, f"{major}.{minor}.{patch}", entries


def record_inputs(project):
    paths = (
        "win/client/export_presets.cfg", "win/client/project.godot", "win/client/mold/index",
        "win/mold/index", "win/assets/maps/map_20260731_121503.png", "win/assets/config/colors.json",
        "win/server/Cargo.toml", "win/server/Cargo.lock", "win/shared/protocol.schema.json",
    )
    hashes = {}
    for path in paths:
        relative = path.removeprefix("win/client/")
        source = project / relative if path.startswith("win/client/") else ROOT / path
        if source.is_file():
            hashes[path] = sha_file(source)
    return hashes


def read_text(data, entries, path):
    row = entries[path]
    return data[row["start"]:row["start"] + row["bytes"]].rstrip(b"\x00").decode("utf-8")


def collect_index(data, entries, redirects):
    keys_by_source = defaultdict(list)
    if "mold/index" not in entries:
        return keys_by_source, ["mold/index"]
    missing = []
    for line in read_text(data, entries, "mold/index").splitlines():
        parts = line.split("//", 1)[0].strip().split()
        if len(parts) != 2 or parts[0].startswith("#") or not parts[1].startswith("/"):
            continue
        key, relative = parts
        path = "mold" + relative
        keys_by_source[path].append(key)
        if path not in entries and not redirects.get(path):
            missing.append(f"{key} -> {path}")
    return keys_by_source, sorted(missing)


def read_kenney_archive(path):
    if path is None:
        return {}
    if sha_file(path) != KENNEY_ARCHIVE:
        raise ValueError("Kenney archive SHA-256 does not match the author-uploaded Survival Kit 2.0 archive.")
    with zipfile.ZipFile(path) as archive:
        evidence = archive.read("License.txt")
        if sha(evidence) != KENNEY_LICENSE:
            raise ValueError("License.txt checksum changed.")
        matches = {}
        for member in sorted(archive.namelist()):
            if member.endswith((".glb", ".png")):
                matches.setdefault(sha(archive.read(member)), member)
    return matches


def reference_art_by_hash():
    sources = defaultdict(list)
    for path in sorted((ROOT / "source").glob("*")):
        if path.is_file() and path.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}:
            sources[sha_file(path)].append(path.relative_to(ROOT).as_posix())
    return sources


def rights_evidence(path, source_sha, archive):
    if source_sha in archive:
        return "Kenney", "CC0-1.0", "verified_upstream_source", archive[source_sha]
    if path.endswith("activity_models.blend"):
        return "", "", "development_scene_pending_exclusion", "win/docs/16-NEON-VOXEL-ART.md"
    if path.startswith("mold/player/tripo_convert_c81009c9-3b01-461d-8413-8087608d5c1b"):
        return "Tripo3D export / project owner per source record", "", "generation_and_input_rights_pending", "win/mold/SOURCES.md"
    if path.startswith("mold/skins/"):
        return "", "", "model_texture_and_source_rights_pending", "win/docs/16-NEON-VOXEL-ART.md"
    if path.startswith("mold/player/"):
        return "", "", "legacy_fallback_rights_pending", "win/client/mold/index"
    if re.fullmatch(r"presentation/(blue|red|yellow)_soldier_.*\.res", path):
        return "", "", "animation_base_and_derivative_rights_pending", "win/client/presentation/voxel_character_art.gd"
    if path.startswith("mold/activity/"):
        return "", "", "local_authoring_and_inputs_pending", "win/mold/index"
    if path.startswith("ui/home/covers/") or path in {"ui/home/hero.png", "ui/home/lobby_bg.png"}:
        return "", "", "artwork_and_promotion_rights_pending", "win/client/ui/home_lobby.gd"
    if path.startswith("mold/market/"):
        return "", "", "artwork_and_model_rights_pending", "win/client/presentation/market_plaza.gd"
    if path.startswith(("ui/", "presentation/", "audio/")):
        return "", "", "local_authoring_and_inputs_pending", "client source or resource at this path"
    return "", "", "source_and_rights_pending", ""


def collect_assets(data, entries, verified_archive, project):
    redirects = {}
    missing = []
    for path in sorted(entries):
        if not path.endswith((".import", ".remap")):
            continue
        source = path.rsplit(".", 1)[0]
        targets = IMPORT_PATH.findall(read_text(data, entries, path))
        redirects[source] = [target for target in targets if target in entries]
        missing.extend(f"{path} -> {target}" for target in targets if target not in entries)
        if not targets and source not in entries:
            missing.append(f"{path} -> [no data path]")
    model_keys, missing_models = collect_index(data, entries, redirects)
    source_paths = {path for path in redirects if Path(path).suffix.lower() in ASSET_EXTENSIONS}
    source_paths.update(path for path in entries if not path.startswith(".godot/")
                        and Path(path).suffix.lower() in ASSET_EXTENSIONS | {".gdshader"})
    generated = (
        "audio/temporary_audio.gd", "audio/firearm_synthesis.gd", "default_bus_layout.tres", "presentation/arena_terrain.gd",
        "presentation/voxel_terrain.gdshader", "presentation/voxel_water.gdshader",
        "presentation/market_plaza.gd", "presentation/minecraft_style_models.gd",
        "presentation/voxel_character_art.gd", "presentation/voxel_creature_art.gd",
        "presentation/voxel_weapon_art.gd", "presentation/voxel_paint.gd",
    )
    source_paths.update(path for path in generated if path in redirects or path in entries)
    references = reference_art_by_hash()
    rows = []
    for source in sorted(source_paths):
        paths = redirects.get(source, [source])
        working_copy = project / source
        source_sha = sha_file(working_copy) if working_copy.is_file() else ""
        author, license_id, status, evidence = rights_evidence(source, source_sha, verified_archive)
        rows.append({
            "source": f"win/client/{source}",
            "mold_keys": "|".join(sorted(model_keys[source])),
            "working_source_sha256": source_sha,
            "identical_reference_files": "|".join(references[source_sha]),
            "pack_paths": "|".join(paths),
            "pack_payload_sha256": "|".join(entries[path]["sha256"] for path in paths),
            "author": author,
            "license": license_id,
            "evidence_status": status,
            "evidence": evidence,
        })
    return rows, sorted(missing), missing_models


def check_literal_refs(project, entries):
    refs = defaultdict(set)
    for source in project.rglob("*"):
        path = source.relative_to(project)
        if path.parts[0] in {".godot", "build", "mold", "tests"}:
            continue
        if source.suffix not in {".gd", ".gdshader", ".godot", ".tscn", ".tres"}:
            continue
        for ref in LITERAL_REF.findall(source.read_text(encoding="utf-8-sig")):
            if Path(ref).suffix and not any(char in ref for char in "%*"):
                refs[ref].add(path.as_posix())
    unresolved = {
        path: sorted(refs[path]) for path in sorted(refs)
        if not any(path + suffix in entries for suffix in ("", ".import", ".remap"))
    }
    return len(refs), unresolved


def project_inputs(project):
    excluded = {".godot", "build"}
    files = (path for path in project.rglob("*")
             if not (set(path.relative_to(project).parts) & excluded) and path.is_file())
    return {path.relative_to(project).as_posix(): sha_file(path) for path in sorted(files)}


def checkout_reference():
    def git(*args):
        return subprocess.run(
            ["git", *args], check=True, cwd=ROOT, capture_output=True,
            text=True, encoding="utf-8",
        ).stdout.strip()
    return {
        "checkout_head": git("rev-parse", "HEAD"),
        "checkout_has_uncommitted_changes": bool(git("status", "--porcelain", "--untracked-files=normal")),
    }


def unpack_scene(scene):
    if scene.startswith(b"RSRC"):
        return scene[4:]
    if not scene.startswith(b"RSCC"):
        raise ValueError("Unknown binary scene format.")
    mode, block_size, total_size = struct.unpack_from("<3I", scene, 4)
    if mode != 2 or block_size == 0:
        raise ValueError("Unknown compressed scene format.")
    from compression import zstd
    count = total_size // block_size + 1
    sizes = struct.unpack_from(f"<{count}I", scene, 16)
    start = 16 + 4 * count
    blocks = []
    for size in sizes:
        blocks.append(zstd.decompress(scene[start:start + size]))
        start += size
    raw = b"".join(blocks)
    if len(raw) != total_size:
        raise ValueError("Compressed scene length mismatch.")
    return raw


def only_scene_node_ids(left, right):
    left, right = unpack_scene(left), unpack_scene(right)
    # PackedScene's bundled dictionary stores node_ids as a packed int32 array.
    marker = b"node_ids\x00\x20\x00\x00\x00"
    if marker not in left or len(left) != len(right):
        return False
    offset = left.rindex(marker) + len(marker)
    count, = struct.unpack_from("<I", left, offset)
    end = offset + 4 + count * 4
    return end <= len(left) and left[:offset + 4] == right[:offset + 4] and left[end:] == right[end:]


def compare_pack(data, entries, comparison):
    if sys.version_info < (3, 14):
        raise ValueError("--compare-to requires Python 3.14+ for standard-library Zstandard support.")
    with comparison.open("rb") as binary, mmap.mmap(binary.fileno(), 0, access=mmap.ACCESS_READ) as other:
        _, _, other_entries = list_pack(other)
        added = sorted(other_entries.keys() - entries.keys())
        removed = sorted(entries.keys() - other_entries.keys())
        node_ids_only, changed = [], []
        for path in sorted(entries.keys() & other_entries.keys()):
            left, right = entries[path], other_entries[path]
            if left["sha256"] == right["sha256"]:
                continue
            if path.endswith(".scn") and only_scene_node_ids(
                data[left["start"]:left["start"] + left["bytes"]],
                other[right["start"]:right["start"] + right["bytes"]],
            ):
                node_ids_only.append(path)
            else:
                changed.append(path)
        return {
            "comparison_candidate": comparison.name,
            "comparison_sha256": sha(other),
            "comparison_entries": len(other_entries),
            "added_in_comparison": added,
            "removed_in_comparison": removed,
            "scene_node_ids_only": node_ids_only,
            "other_payload_changes": changed,
        }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--project", type=Path, default=CLIENT, help="Godot source project to use for asset hashes and path checks.")
    parser.add_argument("--record-project-inputs", action="store_true", help="Record all source files in the supplied frozen project.")
    parser.add_argument("--compare-to", type=Path, help="Optional second PCK/EXE for peer path/hash comparison.")
    parser.add_argument("--kenney-zip", type=Path, help="Optional exact upstream archive to verify source hashes against.")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    verified_archive = read_kenney_archive(args.kenney_zip)
    with args.candidate.open("rb") as binary, mmap.mmap(binary.fileno(), 0, access=mmap.ACCESS_READ) as data:
        fmt, engine, entries = list_pack(data)
        art, missing, missing_models = collect_assets(data, entries, verified_archive, args.project)
        literal_count, missing_literal = check_literal_refs(args.project, entries)
        inventory = {
            "candidate_file": args.candidate.name,
            "candidate_bytes": len(data),
            "candidate_sha256": sha(data),
            "pck_format": fmt,
            "pck_engine_version": engine,
            **checkout_reference(),
            "working_tree_inputs_sha256": record_inputs(args.project),
            "entries": [
                {"path": path, "bytes": row["bytes"], "sha256": row["sha256"]}
                for path, row in sorted(entries.items())
            ],
            "missing_pack_redirects": missing,
            "missing_model_keys": missing_models,
            "runtime_literal_reference_count": literal_count,
            "unresolved_current_project_literal_refs": missing_literal,
            "pack_asset_evidence_counts": dict(sorted(Counter(row["evidence_status"] for row in art).items())),
            "kenney_archive_verified": bool(verified_archive),
        }
        if args.compare_to:
            inventory["comparison"] = compare_pack(data, entries, args.compare_to)
        if args.record_project_inputs:
            inventory["project_input_files_sha256"] = project_inputs(args.project)
    with (args.output / "pack-inventory.json").open("w", encoding="utf-8", newline="\n") as output:
        json.dump(inventory, output, indent=2, ensure_ascii=False)
        output.write("\n")
    with (args.output / "asset-rights.csv").open("w", encoding="utf-8-sig", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=list(art[0]))
        writer.writeheader()
        writer.writerows(art)
    print(f"PCK entries={len(entries)} asset rows={len(art)} missing redirects={len(missing)} missing model keys={len(missing_models)} unresolved current project literals={len(missing_literal)}")
    print(f"Candidate SHA-256 {inventory['candidate_sha256']}")
    if args.compare_to:
        summary = inventory["comparison"]
        print(f"Comparison added={len(summary['added_in_comparison'])} removed={len(summary['removed_in_comparison'])} scene node IDs only={len(summary['scene_node_ids_only'])} other changes={len(summary['other_payload_changes'])}")
    return 1 if missing or missing_models else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, struct.error, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
