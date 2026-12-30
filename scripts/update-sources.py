#!/usr/bin/env python3
"""Automate upstream Intel oneAPI + Dakota junction tracking, version bumping, and pin validation."""

from __future__ import annotations

import argparse
import fnmatch
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

DAKOTA_REPO = "projectbluefin/dakota"
DAKOTA_JUNCTIONS = (
    "elements/freedesktop-sdk.bst",
    "elements/gnome-build-meta.bst",
)
DAKOTA_PLUGIN_FILES = (
    "elements/plugins/buildstream-plugins.bst",
    "elements/plugins/buildstream-plugins-community.bst",
)
DAKOTA_PATCH_QUEUES = (
    "patches/freedesktop-sdk-dakota",
    "patches/gnome-build-meta",
)
KEEP_PATCH_GLOBS = ("01[0-9][0-9]-*",)

OPENVINO_REPO = "openvinotoolkit/openvino"
OPENVINO_STORAGE = "https://storage.openvinotoolkit.org"
NPU_DRIVER_REPO = "intel/linux-npu-driver"
LEVEL_ZERO_REPO = "oneapi-src/level-zero"

SYSEXT_EL = "sysext/intel-oneapi.bst"

_SHA256_RE = re.compile(r"^[0-9a-f]{64}$")

_GIT_SOURCE = re.compile(
    r"^(?P<indent>[ \t]*)- kind: (?:git_repo|git)[ \t]*\n"
    r"(?P<body>(?:(?P=indent)[ \t]+.*\n|[ \t]*\n)*)",
    re.MULTILINE,
)


def _github_headers() -> dict[str, str]:
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "dakota-intel-oneapi-updater",
    }
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def _http_get_text(url: str, headers: dict[str, str] | None = None) -> str:
    req = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8")


def _github_get_json(path: str) -> dict:
    return json.loads(_http_get_text(f"https://api.github.com/{path}", _github_headers()))


def _validate_sha256(digest: str, label: str) -> str:
    val = digest.strip().lower().removeprefix("sha256:")
    if not _SHA256_RE.match(val):
        raise RuntimeError(f"{label}: invalid SHA-256 digest '{digest}'")
    return val


def _reject_symlinks(base: Path, rel: str) -> Path:
    path = base
    for part in Path(rel).parts:
        path = path / part
        if path.is_symlink():
            raise RuntimeError(
                f"{rel}: upstream has a symbolic link at {path.relative_to(base)}"
            )
    return path


def _source_fields(text: str, label: str) -> tuple[re.Match[str], dict[str, str]]:
    match = _GIT_SOURCE.search(text)
    if not match:
        raise RuntimeError(f"{label}: no git source found")
    fields: dict[str, str] = {}
    for line in match.group("body").splitlines():
        key, sep, value = line.strip().partition(":")
        if sep and key in ("ref", "track", "url"):
            fields[key] = value.strip()
    if "ref" not in fields:
        raise RuntimeError(f"{label}: git source has no ref")
    return match, fields


def _update_junction_refs(upstream_root: Path, rel: str) -> None:
    up_path = _reject_symlinks(upstream_root, rel)
    our_path = ROOT / rel
    if not up_path.is_file():
        raise RuntimeError(f"{rel}: missing in upstream checkout")
    if not our_path.is_file():
        raise RuntimeError(f"{rel}: missing locally")

    up_text = up_path.read_text(encoding="utf-8")
    our_text = our_path.read_text(encoding="utf-8")
    _, up_fields = _source_fields(up_text, f"upstream {rel}")
    match, our_fields = _source_fields(our_text, rel)

    body = match.group("body")
    new_body = body
    for key in ("ref", "track"):
        new_val = up_fields.get(key)
        old_val = our_fields.get(key)
        if new_val is None or new_val == old_val:
            continue
        if old_val is None:
            print(f"WARN: {rel}: no local '{key}:' field to update", file=sys.stderr)
            continue
        new_body, count = re.subn(
            rf"^([ \t]*{key}:[ \t]*).*$",
            lambda m, v=new_val: f"{m.group(1)}{v}",
            new_body,
            count=1,
            flags=re.MULTILINE,
        )
        if count != 1:
            raise RuntimeError(f"{rel}: failed to update '{key}:'")
        print(f"{rel}: {key} {old_val} -> {new_val}")

    if new_body != body:
        updated = our_text[: match.start("body")] + new_body + our_text[match.end("body") :]
        our_path.write_text(updated, encoding="utf-8")


def _mirror_patch_queue(upstream_root: Path, rel: str) -> None:
    up_dir = _reject_symlinks(upstream_root, rel)
    if not up_dir.is_dir():
        raise RuntimeError(f"{rel}: patch queue directory missing upstream")
    our_dir = ROOT / rel
    our_dir.mkdir(parents=True, exist_ok=True)

    upstream_files: dict[str, bytes] = {}
    for entry in sorted(up_dir.iterdir()):
        if entry.is_symlink():
            raise RuntimeError(f"{rel}/{entry.name}: upstream symlink rejected")
        if entry.is_file():
            upstream_files[entry.name] = entry.read_bytes()

    for name, data in upstream_files.items():
        dst = our_dir / name
        if not dst.exists() or dst.read_bytes() != data:
            action = "update" if dst.exists() else "add"
            dst.write_bytes(data)
            print(f"{rel}/{name}: {action}")

    for existing in sorted(our_dir.iterdir()):
        if not existing.is_file() or existing.name in upstream_files:
            continue
        if any(fnmatch.fnmatch(existing.name, pat) for pat in KEEP_PATCH_GLOBS):
            print(f"{rel}/{existing.name}: keep (local patch)")
            continue
        existing.unlink()
        print(f"{rel}/{existing.name}: remove")


def follow_dakota() -> None:
    data = _github_get_json(
        f"repos/{DAKOTA_REPO}/actions/workflows/build.yml/runs"
        "?branch=testing&event=push&status=success&per_page=1"
    )
    runs = data.get("workflow_runs") or []
    if not runs:
        raise RuntimeError(f"No successful push build.yml run found for {DAKOTA_REPO}")
    head_sha = runs[0]["head_sha"]
    print(f"Following {DAKOTA_REPO} testing @ {head_sha}")

    with tempfile.TemporaryDirectory(prefix="dakota-upstream-") as tmp:
        tmp_path = Path(tmp)
        subprocess.run(["git", "init", "-q"], cwd=tmp_path, check=True)
        subprocess.run(
            ["git", "remote", "add", "origin", f"https://github.com/{DAKOTA_REPO}.git"],
            cwd=tmp_path,
            check=True,
        )
        subprocess.run(
            ["git", "fetch", "--depth=1", "origin", head_sha],
            cwd=tmp_path,
            check=True,
        )
        subprocess.run(["git", "checkout", "-q", "FETCH_HEAD"], cwd=tmp_path, check=True)

        for rel in DAKOTA_JUNCTIONS:
            _update_junction_refs(tmp_path, rel)

        for rel in DAKOTA_PLUGIN_FILES:
            up_file = _reject_symlinks(tmp_path, rel)
            if not up_file.is_file():
                raise RuntimeError(f"{rel}: missing in upstream checkout")
            our_file = ROOT / rel
            our_file.parent.mkdir(parents=True, exist_ok=True)
            content = up_file.read_bytes()
            if not our_file.exists() or our_file.read_bytes() != content:
                our_file.write_bytes(content)
                print(f"{rel}: updated verbatim")

        for rel in DAKOTA_PATCH_QUEUES:
            _mirror_patch_queue(tmp_path, rel)


def _walk_filetree(node: dict, path: str = "") -> list[str]:
    name = node.get("name", "")
    cur = f"{path}/{name}" if path else name
    out: list[str] = []
    if node.get("type") == "file" or "children" not in node:
        out.append(cur)
    for child in node.get("children", []):
        out.extend(_walk_filetree(child, cur))
    return out


def _resolve_openvino() -> tuple[str, str, str]:
    rel = _github_get_json(f"repos/{OPENVINO_REPO}/releases/latest")
    ov_ver = rel["tag_name"].strip()

    tree = json.loads(_http_get_text(f"{OPENVINO_STORAGE}/filetree.json"))
    all_files = _walk_filetree(tree)
    prefix = f"production/repositories/openvino/packages/{ov_ver}/linux/"
    chosen = None
    for distro in ("ubuntu26", "ubuntu24"):
        pat = re.compile(
            rf"^{re.escape(prefix)}openvino_toolkit_{distro}_{re.escape(ov_ver)}\.[^/]+_x86_64\.tgz$"
        )
        matches = sorted(p for p in all_files if pat.match(p))
        if matches:
            chosen = matches[-1]
            break
    if not chosen:
        raise RuntimeError(
            f"OpenVINO {ov_ver}: no ubuntu26/ubuntu24 x86_64 .tgz found under {prefix}"
        )

    rel_path = chosen.removeprefix("production/")
    sha_text = _http_get_text(f"{OPENVINO_STORAGE}/{rel_path}.sha256")
    sha256 = _validate_sha256(sha_text.strip().split()[0], f"OpenVINO {ov_ver}")
    return ov_ver, f"openvino_storage:{rel_path}", sha256


def _resolve_npu_driver() -> tuple[str, str, str, str | None]:
    rel = _github_get_json(f"repos/{NPU_DRIVER_REPO}/releases/latest")
    npu_tag = rel["tag_name"].strip()
    body = rel.get("body") or ""
    assets = rel.get("assets") or []

    chosen = None
    for distro in ("ubuntu2604", "ubuntu2404"):
        matches = [
            a for a in assets
            if a.get("name", "").startswith("linux-npu-driver-")
            and a.get("name", "").endswith(f"-{distro}.tar.gz")
        ]
        if matches:
            chosen = matches[0]
            break
    if not chosen:
        raise RuntimeError(f"Intel NPU driver {npu_tag}: no ubuntu2604/ubuntu2404 tar.gz asset")

    digest = chosen.get("digest") or ""
    sha256 = _validate_sha256(digest, f"Intel NPU driver {npu_tag}")
    url = f"github_files:{NPU_DRIVER_REPO}/releases/download/{npu_tag}/{chosen['name']}"

    ze_match = re.search(r"oneapi-src/level-zero/releases/tag/(v[0-9.]+)", body)
    ze_tag_hint = ze_match.group(1) if ze_match else None
    return npu_tag, url, sha256, ze_tag_hint


def _resolve_level_zero(tag_hint: str | None) -> tuple[str, str, str]:
    if tag_hint:
        rel = _github_get_json(f"repos/{LEVEL_ZERO_REPO}/releases/tags/{tag_hint}")
    else:
        rel = _github_get_json(f"repos/{LEVEL_ZERO_REPO}/releases/latest")
    ze_tag = rel["tag_name"].strip()
    assets = rel.get("assets") or []

    chosen = None
    for distro in ("u26.04", "u24.04"):
        matches = [
            a for a in assets
            if a.get("name", "").startswith("libze1_")
            and a.get("name", "").endswith(f"+{distro}_amd64.deb")
        ]
        if matches:
            chosen = matches[0]
            break
    if not chosen:
        raise RuntimeError(f"Level Zero {ze_tag}: no libze1 u26.04/u24.04 amd64 .deb asset")

    digest = chosen.get("digest") or ""
    sha256 = _validate_sha256(digest, f"Level Zero {ze_tag}")
    url = f"github_files:{LEVEL_ZERO_REPO}/releases/download/{ze_tag}/{chosen['name']}"
    return ze_tag, url, sha256


def _replace_source_pin(text: str, url_prefix: str, new_url: str, new_ref: str, label: str) -> str:
    pattern = re.compile(
        rf"(^  url: )({re.escape(url_prefix)}[^\n]+)(\n  ref: )([0-9a-f]{{64}})",
        re.MULTILINE,
    )
    match = pattern.search(text)
    if not match:
        raise RuntimeError(f"{label}: could not locate url/ref block for prefix '{url_prefix}'")
    if len(pattern.findall(text)) != 1:
        raise RuntimeError(f"{label}: ambiguous multiple matches for prefix '{url_prefix}'")

    old_url, old_ref = match.group(2), match.group(4)
    if old_url == new_url and old_ref == new_ref:
        print(f"{label}: up to date ({new_ref[:12]})")
        return text

    print(f"{label}: {old_url} ({old_ref[:12]}) -> {new_url} ({new_ref[:12]})")
    return pattern.sub(rf"\g<1>{new_url}\g<3>{new_ref}", text, count=1)


def track_oneapi() -> None:
    sysext_path = ROOT / "elements" / SYSEXT_EL
    text = sysext_path.read_text(encoding="utf-8")

    ov_ver, ov_url, ov_sha = _resolve_openvino()
    npu_tag, npu_url, npu_sha, ze_hint = _resolve_npu_driver()
    ze_tag, ze_url, ze_sha = _resolve_level_zero(ze_hint)

    text = _replace_source_pin(
        text, "openvino_storage:repositories/openvino/packages/", ov_url, ov_sha,
        f"OpenVINO ({ov_ver})",
    )
    text = _replace_source_pin(
        text, f"github_files:{NPU_DRIVER_REPO}/releases/download/", npu_url, npu_sha,
        f"Intel NPU driver ({npu_tag})",
    )
    text = _replace_source_pin(
        text, f"github_files:{LEVEL_ZERO_REPO}/releases/download/", ze_url, ze_sha,
        f"Level Zero ({ze_tag})",
    )
    sysext_path.write_text(text, encoding="utf-8")


def _parse_oneapi_versions(sysext_text: str) -> dict[str, tuple[str, str]]:
    out: dict[str, tuple[str, str]] = {}
    specs = (
        ("openvino", r"openvino_storage:repositories/openvino/packages/([^/]+)/", "OpenVINO"),
        ("npu", rf"github_files:{re.escape(NPU_DRIVER_REPO)}/releases/download/([^/]+)/", "NPU"),
        ("level_zero", rf"github_files:{re.escape(LEVEL_ZERO_REPO)}/releases/download/([^/]+)/", "Level Zero"),
    )
    for key, url_re, label in specs:
        m = re.search(
            rf"^  url: {url_re}[^\n]*\n  ref: ([0-9a-f]{{64}})$",
            sysext_text,
            re.MULTILINE,
        )
        if not m:
            raise ValueError(f"Missing or invalid {label} url/ref pin in elements/{SYSEXT_EL}")
        out[key] = (m.group(1), m.group(2))
    return out


def print_versions() -> str:
    sysext_text = (ROOT / "elements" / SYSEXT_EL).read_text(encoding="utf-8")
    v = _parse_oneapi_versions(sysext_text)
    summary = (
        f"OpenVINO {v['openvino'][0]}, NPU {v['npu'][0]}, Level Zero {v['level_zero'][0]}"
    )
    print(summary)
    return summary


def _read_extension_version(sysext_text: str) -> str:
    match = re.search(r"^\s*extension-version:\s*'([^']+)'\s*$", sysext_text, re.MULTILINE)
    if not match:
        raise ValueError(f"Could not find extension-version in {SYSEXT_EL}")
    return match.group(1)


def bump_version() -> str:
    today = datetime.now(timezone.utc).strftime("%Y.%m.%d")
    base_tag = f"v{today}"
    res = subprocess.run(
        ["git", "tag", "-l", f"{base_tag}*"],
        cwd=ROOT,
        check=True,
        text=True,
        capture_output=True,
    )
    existing_tags = {line.strip() for line in res.stdout.splitlines() if line.strip()}
    version_file = ROOT / "VERSION"
    current_version = (
        version_file.read_text(encoding="utf-8").strip() if version_file.exists() else ""
    )

    if base_tag not in existing_tags and (existing_tags or current_version != base_tag):
        new_tag = base_tag
    else:
        n = 1
        while f"{base_tag}.{n}" in existing_tags or (
            not existing_tags and current_version == f"{base_tag}.{n}"
        ):
            n += 1
        new_tag = f"{base_tag}.{n}"

    ver_no_v = new_tag.removeprefix("v")
    version_file.write_text(f"{new_tag}\n", encoding="utf-8")

    sysext_path = ROOT / "elements" / SYSEXT_EL
    sysext_text = sysext_path.read_text(encoding="utf-8")
    updated, count = re.subn(
        r"^(\s*extension-version:\s*)'[^']+'(\s*)$",
        rf"\g<1>'{ver_no_v}'\g<2>",
        sysext_text,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise ValueError(f"Expected single extension-version field in {SYSEXT_EL}")
    sysext_path.write_text(updated, encoding="utf-8")
    print(new_tag)
    return new_tag


def check_pins() -> None:
    sysext_path = ROOT / "elements" / SYSEXT_EL
    if not sysext_path.is_file():
        raise SystemExit(f"MISSING sysext element: elements/{SYSEXT_EL}")

    sysext_text = sysext_path.read_text(encoding="utf-8")
    v = _parse_oneapi_versions(sysext_text)

    version_str = (ROOT / "VERSION").read_text(encoding="utf-8").strip().removeprefix("v")
    ext_ver = _read_extension_version(sysext_text)
    if version_str != ext_ver:
        raise SystemExit(
            f"VERSION MISMATCH: VERSION is '{version_str}', "
            f"but {SYSEXT_EL} extension-version is '{ext_ver}'"
        )
    print(
        f"Pins OK: OpenVINO={v['openvino'][0]}, NPU={v['npu'][0]}, "
        f"Level Zero={v['level_zero'][0]}, version={version_str}"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--follow-dakota",
        action="store_true",
        help="Sync Dakota junctions, plugin refs, and patch queues from latest green testing build",
    )
    parser.add_argument(
        "--track-oneapi",
        action="store_true",
        help="Track latest OpenVINO, Intel NPU driver, and verified Level Zero binaries",
    )
    parser.add_argument(
        "--bump-version",
        action="store_true",
        help="Bump VERSION and extension-version to next UTC CalVer tag",
    )
    parser.add_argument(
        "--check-pins",
        action="store_true",
        help="Offline check that upstream pins are valid SHA-256s and VERSION/extension-version match",
    )
    parser.add_argument(
        "--print-versions",
        action="store_true",
        help="Print compact pinned OpenVINO, NPU driver, and Level Zero version summary",
    )
    args = parser.parse_args(argv)

    if not any(
        (
            args.follow_dakota,
            args.track_oneapi,
            args.bump_version,
            args.check_pins,
            args.print_versions,
        )
    ):
        parser.error("Specify at least one action flag")

    if args.follow_dakota:
        follow_dakota()
    if args.track_oneapi:
        track_oneapi()
    if args.bump_version:
        bump_version()
    if args.check_pins:
        check_pins()
    if args.print_versions:
        print_versions()
    return 0


if __name__ == "__main__":
    sys.exit(main())
