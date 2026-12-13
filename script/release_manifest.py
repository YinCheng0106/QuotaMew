#!/usr/bin/env python3
"""Inspect a candidate DMG and emit the website's release manifest v1.

No credentials, network client, source build settings, or raw tool diagnostics
are used. See docs/RELEASE_MANIFEST.md for the intentionally strict policy.
"""

import argparse
import hashlib
import stat
from contextlib import contextmanager
import json
import os
from pathlib import Path
import plistlib
import re
import signal
import shutil
import subprocess
import sys
import tempfile
import time
from xml.parsers.expat import ExpatError

MANIFEST_FILENAME = "quotamew-release-manifest.json"
BUNDLE_ID = "dev.quotapulse.app"
HELPER_ID = "dev.quotapulse.claude-bridge"
MAX_SAFE_INTEGER = 2**53 - 1
MAX_BYTES = 65536
TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?", re.ASCII)
ROOT_FIELDS = ("schemaVersion", "tag", "version", "build", "channel", "minimumMacOS", "bundleID", "artifact", "signing")
SIGNING_FIELDS = ("type", "codesignVerified", "notarized", "stapled")


class ManifestError(Exception):
    """A sanitized failure; never include tool output or filesystem paths."""


def require(condition, reason):
    if not condition:
        raise ManifestError(reason)


def identity(tag, channel, filename):
    require(isinstance(tag, str) and len(tag) <= 128, "Invalid tag")
    match = TAG.fullmatch(tag)
    require(match is not None, "Invalid QuotaMew SemVer tag")
    suffix = match[4]
    require(not suffix or all(not (p.isdigit() and len(p) > 1 and p[0] == "0") for p in suffix.split(".")), "Numeric prerelease has leading zeros")
    require(channel in ("stable", "preview"), "Unsupported channel")
    require(channel == ("preview" if suffix else "stable"), "Tag/channel mismatch")
    require(filename == f"QuotaMew-{tag}.dmg", "DMG filename/tag mismatch")
    return tag[1:], ".".join(match.group(i) for i in (1, 2, 3))


def validate_manifest(data):
    """Small explicit representation of the website v1 contract, not a copy."""
    require(type(data) is dict and set(data) == set(ROOT_FIELDS), "Manifest fields")
    require(type(data["schemaVersion"]) is int and data["schemaVersion"] == 1, "Unsupported schemaVersion")
    artifact, signing = data["artifact"], data["signing"]
    require(type(artifact) is dict and set(artifact) == {"filename"}, "Artifact fields")
    version, _ = identity(data["tag"], data["channel"], artifact["filename"])
    require(data["version"] == version, "Manifest tag/version mismatch")
    require(type(data["build"]) is int and 0 <= data["build"] <= MAX_SAFE_INTEGER, "Build must be a nonnegative safe integer")
    require(isinstance(data["minimumMacOS"], str) and re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", data["minimumMacOS"]), "Invalid minimumMacOS")
    require(data["bundleID"] == BUNDLE_ID, "Unexpected bundle ID")
    require(type(signing) is dict and set(signing) == set(SIGNING_FIELDS), "Signing fields")
    require(signing["type"] in ("unsigned", "apple-development", "developer-id"), "Unsupported signing type")
    require(all(type(signing[k]) is bool for k in SIGNING_FIELDS[1:]), "Signing boolean fields")
    require(not signing["stapled"] or signing["notarized"], "Stapling requires notarization")
    require(signing["type"] != "unsigned" or (not signing["codesignVerified"] and not signing["notarized"]), "Unsigned signing status")
    return data


def candidate(tag, channel, filename, metadata, signing):
    version, core = identity(tag, channel, filename)
    require(metadata.get("CFBundleShortVersionString") == core, "Bundle product version/release core mismatch")
    build = metadata.get("CFBundleVersion")
    require(isinstance(build, str) and re.fullmatch(r"0|[1-9][0-9]*", build), "Bundle build must be an integer string")
    # Bound before conversion, including on Python versions with integer limits.
    require(len(build) <= 16 and int(build) <= MAX_SAFE_INTEGER, "Bundle build exceeds safe integer")
    return validate_manifest({
        "schemaVersion": 1, "tag": tag, "version": version, "build": int(build),
        "channel": channel, "minimumMacOS": metadata.get("LSMinimumSystemVersion"),
        "bundleID": metadata.get("CFBundleIdentifier"),
        "artifact": {"filename": filename}, "signing": signing,
    })


def serialize(data):
    validate_manifest(data)
    ordered = {key: data[key] for key in ROOT_FIELDS}
    ordered["artifact"] = {"filename": data["artifact"]["filename"]}
    ordered["signing"] = {key: data["signing"][key] for key in SIGNING_FIELDS}
    raw = (json.dumps(ordered, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    require(len(raw) <= MAX_BYTES, "Manifest exceeds website size bound")
    return raw


# Permanent artifact identities. Advancing the baseline must not move signing exceptions.
BETA_1 = ("v0.3.0-beta.1", 6, "93ed9d7e5bce679eea8930110a49ddbd5d786095ba23c87ee194bdf67fd2b924")
BETA_2 = ("v0.3.0-beta.2", 7, "07fb255ae59aed2b3a9542180b8ace57441efdd8aa31c8033592a9a1071a28aa")
LAST_TAG, LAST_BUILD, LAST_DIGEST = BETA_2
MAX_DMG_BYTES = 512 * 1024 * 1024


def version_key(tag):
    """Same restricted SemVer grammar as the website, including numeric prereleases."""
    require(isinstance(tag, str), "Invalid tag")
    identity(tag, "preview" if "-" in tag else "stable", f"QuotaMew-{tag}.dmg")
    match = TAG.fullmatch(tag)
    suffix = match[4]
    parts = tuple((0, int(part)) if part.isdigit() else (1, part)
                  for part in suffix.split(".")) if suffix else ()
    return tuple(int(match[i]) for i in (1, 2, 3)), not suffix, parts


def validate_progression(data, digest=None):
    validate_manifest(data)
    if (data["tag"], data["build"], digest) in (BETA_1, BETA_2):
        return
    require(version_key(data["tag"]) > version_key(LAST_TAG) and data["build"] > LAST_BUILD,
            "Candidate must advance the published version and build")


def check_policy(tag, channel, adhoc_preview):
    if adhoc_preview:
        require(channel == "preview" and tag == BETA_2[0],
                "Ad hoc exception requires the approved beta.2 Preview")


def unsigned_facts():
    # Manifest v1 cannot attest an identity for a local integrity signature.
    return dict(type="unsigned", codesignVerified=False, notarized=False, stapled=False)


def upgrade_status(data, installed_tag, installed_build, macos, previews=False, adhoc_preview=False):
    """Offline comparison for an already inspected artifact. No fetching or installation."""
    validate_manifest(data)
    check_policy(data["tag"], data["channel"], adhoc_preview)
    if adhoc_preview:
        require(data["build"] == BETA_2[1], "Unexpected ad hoc Preview build")
    require(type(installed_build) is int and 0 < installed_build <= MAX_SAFE_INTEGER, "Invalid installed build")
    installed = version_key(installed_tag)
    require(isinstance(macos, str) and re.fullmatch(r"[0-9]{1,3}(?:\.[0-9]{1,3}){0,2}", macos), "Invalid OS")
    if data["channel"] == "preview" and not previews:
        return "preview-disabled"
    if version_key(data["tag"]) <= installed:
        return "not-newer"
    require(data["build"] > installed_build, "Non-increasing upgrade build")

    def os_key(value):
        require(re.fullmatch(r"[0-9]{1,3}(?:\.[0-9]{1,3}){0,2}", value), "Invalid OS")
        return tuple(int(p) for p in (value.split(".") + ["0", "0"])[:3])

    if os_key(macos) < os_key(data["minimumMacOS"]):
        return "incompatible-os"
    expected = unsigned_facts() if adhoc_preview else signing_facts("developer-id", 0, 0)
    if data["signing"] != expected:
        return "distribution-gate-closed"
    return "eligible-for-review"


def file_stamp(info):
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def read_artifact(path, digest=False):
    """Pin a regular file and reject short, redirected, growing or replaced input."""
    limit = MAX_DMG_BYTES if digest else MAX_BYTES
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as source:
        before = os.fstat(source.fileno())
        require(stat.S_ISREG(before.st_mode) and 0 < before.st_size <= limit, "Invalid artifact size or type")
        if digest:
            hasher = hashlib.sha256()
            remaining = before.st_size
            while remaining:
                chunk = source.read(min(remaining, 1024 * 1024))
                require(chunk, "Short artifact read")
                hasher.update(chunk)
                remaining -= len(chunk)
            result = hasher.hexdigest()
        else:
            result = source.read(limit + 1)
            require(len(result) == before.st_size, "Incomplete metadata")
        require(not source.read(1) and file_stamp(before) == file_stamp(os.fstat(source.fileno()))
                == file_stamp(path.lstat()), "Artifact changed during read")
        return result


def checksum_bytes(dmg):
    return f"{read_artifact(dmg, digest=True)}  {dmg.name}\n".encode("ascii")


def verify_files(dmg, manifest, data):
    require(manifest.name == MANIFEST_FILENAME, "Unexpected manifest filename")
    require(read_artifact(manifest) == serialize(data), "Manifest differs from inspected artifact")
    require(read_artifact(dmg.with_suffix(".dmg.sha256")) == checksum_bytes(dmg), "DMG checksum mismatch")


def validate_layout(metadata, configuration):
    require(configuration in ("Debug", "Release"), "Unknown configuration")
    debug = configuration == "Debug"
    expected = {"CFBundleIdentifier": "dev.quotapulse.development.app" if debug else BUNDLE_ID,
                "CFBundleDisplayName": "QuotaMew Debug" if debug else "QuotaMew",
                "CFBundleExecutable": "QuotaMew", "CFBundleName": "QuotaMew",
                "CFBundlePackageType": "APPL", "LSMinimumSystemVersion": "14.0"}
    require(metadata.get("LSUIElement") is True and all(metadata.get(k) == v for k, v in expected.items()),
            "Invalid menu bar bundle identity")


def binary_architectures(executable):
    require(not executable.parent.is_symlink() and not executable.is_symlink()
            and executable.is_file() and os.access(executable, os.X_OK), "Missing or unsafe executable")
    arches = set(checked(["/usr/bin/lipo", "-archs", str(executable)]).split())
    require(arches and arches <= {b"arm64", b"x86_64"}, "Unsupported architectures")
    for arch in sorted(arches):
        details = checked(["/usr/bin/xcrun", "vtool", "-arch", arch.decode(), "-show-build", str(executable)])
        require(re.findall(rb"(?m)^\s*platform\s+(\S+)", details) == [b"MACOS"]
                and re.findall(rb"(?m)^\s*minos\s+(\S+)", details) == [b"14.0"], "Unexpected Mach-O target")
    return arches


def signing_outputs(path):
    # codesign --display defaults to a single architecture even on a universal binary.
    path = Path(path)
    executable = path / "Contents/MacOS/QuotaMew" if path.name == "QuotaMew.app" else path
    for arch in sorted(binary_architectures(executable)):
        yield checked(["/usr/bin/codesign", "--display", "--verbose=4", "--architecture", arch.decode(), str(path)])


def signing_identifier(path):
    expected = HELPER_ID if path.name == "ClaudeQuotaBridge" else BUNDLE_ID
    for output in signing_outputs(path):
        identifier = re.findall(rb"(?m)^Identifier=(\S+)$", output)
        require(identifier == [expected.encode("ascii")], "Unexpected signing identifier")


def signing_team(path, kind):
    require(kind in ("developer-id", "apple-development"), "Unsupported signing identity")
    expected_team = os.environ.get("QUOTAMEW_EXPECTED_TEAM_ID", "")
    require(re.fullmatch(r"[A-Z0-9]{10}", expected_team), "Expected signing team required")
    developer_id = kind == "developer-id"
    requirement = "-R=anchor apple generic"
    if developer_id:
        requirement += ' and ! (entitlement["com.apple.security.get-task-allow"] exists)'
    checked(["/usr/bin/codesign", "--verify", "--strict", requirement, str(path)])
    authority = b"Developer ID Application: " if developer_id else b"Apple Development: "
    for output in signing_outputs(path):
        team = re.findall(rb"(?m)^TeamIdentifier=([A-Z0-9]{10})$", output)
        authorities = re.findall(rb"(?m)^Authority=(.+)$", output)
        require(team == [expected_team.encode("ascii")] and authorities and authorities[0].startswith(authority),
                "Missing or inconsistent signing evidence")
        if developer_id:
            require(re.search(rb"(?m)^CodeDirectory .*flags=0x[0-9a-fA-F]+\([^)]*\bruntime\b", output)
                    and re.search(rb"(?m)^Timestamp=.+$", output), "Missing hardened runtime or secure timestamp")
    return expected_team.encode("ascii")


def check_preview_payload(app):
    """The approved beta has no profiles, snapshots, plug-ins or additional resources."""
    expected = {"Info.plist", "PkgInfo", "MacOS/QuotaMew", "Helpers/ClaudeQuotaBridge",
                "_CodeSignature/CodeResources", "Resources/AppIcon.icns", "Resources/Assets.car",
                "Resources/en.lproj/Localizable.strings", "Resources/zh-Hant.lproj/Localizable.strings"}
    folders = {str(parent) for name in expected for parent in Path(name).parents}
    root = app / "Contents"
    require(all(item.name == "Contents" for item in app.iterdir()), "Unexpected app content")
    for item in root.rglob("*"):
        name = str(item.relative_to(root))
        require(not item.is_symlink(), "Unexpected Preview symlink")
        if item.is_dir():
            require(name in folders, "Unexpected Preview directory")
            continue
        require(name in expected and item.is_file() and 0 < item.stat().st_size <= 16 * 1024 * 1024,
                "Unexpected Preview file")
        expected.remove(name)
        with item.open("rb") as source:
            payload = source.read(16 * 1024 * 1024 + 1)
        require(len(payload) == item.stat().st_size and not any(marker in payload for marker in
                (b"/Users/", b"/private/tmp/", b"/var/folders/", b"__llvm_prf", b"__llvm_cov")),
                "Private path or coverage instrumentation in Preview")
    require(not expected, "Incomplete Preview payload")


def verify_adhoc(path):
    checked(["/usr/bin/codesign", "--verify", "--strict",
             '-R=! (entitlement["com.apple.security.get-task-allow"] exists)', str(path)])
    for output in signing_outputs(path):
        flags = re.findall(rb"(?m)^CodeDirectory .*flags=0x([0-9a-fA-F]+)\(([^)]*)\)", output)
        require(len(flags) == 1 and int(flags[0][0], 16) == 0x10002
                and set(flags[0][1].split(b",")) == {b"adhoc", b"runtime"}
                and re.findall(rb"(?m)^Signature=(.*)$", output) == [b"adhoc"]
                and re.findall(rb"(?m)^TeamIdentifier=(.*)$", output) == [b"not set"]
                and not re.search(rb"(?m)^Authority=", output), "Expected hardened ad hoc signature")


def inspect_bundle(app, configuration, signing_type=None):
    require(app.name == "QuotaMew.app" and app.is_dir() and not app.is_symlink(), "Unexpected app")
    metadata = bundle_metadata(app)
    validate_layout(metadata, configuration)
    main = app / "Contents/MacOS/QuotaMew"
    helper = app / "Contents/Helpers/ClaudeQuotaBridge"
    arches = binary_architectures(main)
    require(arches == binary_architectures(helper), "Helper architecture mismatch")
    checked(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)])
    checked(["/usr/bin/codesign", "--verify", "--strict", str(helper)])
    signing_identifier(helper)
    if configuration == "Release":
        signing_identifier(app)
    if signing_type == "adhoc-preview":
        require(configuration == "Release" and arches == {b"arm64"}, "Expected arm64 Preview")
        check_preview_payload(app)
        verify_adhoc(app)
        verify_adhoc(helper)
    elif signing_type:
        require(signing_team(app, signing_type) == signing_team(helper, signing_type), "Helper signing team mismatch")
    return metadata


def run_tool(args, timeout=30):
    """Bound combined output, time and child lifetime; never surface raw data."""
    with tempfile.TemporaryFile() as output:
        try:
            process = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=output, stderr=output, start_new_session=True, env={**os.environ, "LC_ALL": "C", "LANG": "C"})
        except OSError:
            raise ManifestError("Required Apple tool unavailable") from None
        try:
            deadline = time.monotonic() + timeout
            while process.poll() is None:
                require(time.monotonic() < deadline, "Apple tool timeout")
                require(os.fstat(output.fileno()).st_size <= MAX_BYTES, "Apple tool output exceeds bound")
                time.sleep(0.05)
            require(os.fstat(output.fileno()).st_size <= MAX_BYTES, "Apple tool output exceeds bound")
            output.seek(0)
            return process.returncode, output.read(MAX_BYTES)
        finally:
            # Also reap on SIGINT/SIGTERM and kill inherited-pipe descendants.
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()


def checked(args):
    status, output = run_tool(args)
    require(status == 0, "Apple artifact verification failed")
    return output


def signing_facts(signing_type, app_staple_status, dmg_staple_status):
    # stapler EX_DATAERR (65) means no usable ticket, NOT no notarization.
    require(app_staple_status in (0, 65) and dmg_staple_status in (0, 65), "Stapler evidence unavailable")
    if signing_type == "apple-development":
        require(app_staple_status == 65 and dmg_staple_status == 65, "Unexpected ticket for development signing")
        return {"type": signing_type, "codesignVerified": True, "notarized": False, "stapled": False}
    require(signing_type == "developer-id", "Unsupported signing evidence")
    # A DMG ticket alone cannot attest the independently installed app's ticket.
    require(app_staple_status == 0, "Developer ID app needs a valid staple; notarization unknown")
    return {"type": signing_type, "codesignVerified": True, "notarized": True, "stapled": True}


def inspect_signing(app, dmg):
    checked(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)])
    checked(["/usr/bin/codesign", "--verify", "--strict", "-R=anchor apple generic", str(app)])
    output = checked(["/usr/bin/codesign", "--display", "--verbose=4", str(app)])
    authorities = [line[len(b"Authority="):] for line in output.splitlines() if line.startswith(b"Authority=")]
    require(len(authorities) >= 2, "Missing signing authority evidence")
    if authorities[0].startswith(b"Apple Development: "):
        signing_type = "apple-development"
    elif authorities[0].startswith(b"Developer ID Application: "):
        signing_type = "developer-id"
    else:
        raise ManifestError("Unrecognized Apple signing authority")
    app_status, _ = run_tool(["/usr/bin/xcrun", "stapler", "validate", str(app)])
    dmg_status, _ = run_tool(["/usr/bin/xcrun", "stapler", "validate", str(dmg)])
    return signing_facts(signing_type, app_status, dmg_status)


def bundle_metadata(app):
    path = app / "Contents" / "Info.plist"
    require(path.is_file() and not path.is_symlink() and not (app / "Contents").is_symlink() and path.stat().st_size <= MAX_BYTES, "Invalid or oversized bundle metadata")
    try:
        metadata = plistlib.loads(read_artifact(path))
    except (OSError, ValueError, OverflowError, TypeError, plistlib.InvalidFileException, ExpatError):
        raise ManifestError("Unreadable bundle metadata") from None
    require(type(metadata) is dict, "Invalid bundle metadata")
    keys = ("CFBundleShortVersionString", "CFBundleVersion", "CFBundleIdentifier", "LSMinimumSystemVersion",
            "CFBundleDisplayName", "CFBundleName", "CFBundlePackageType", "CFBundleExecutable", "LSUIElement")
    return {key: metadata[key] for key in keys if key in metadata}


def packaged_app(mount):
    app = mount / "QuotaMew.app"
    require(app.is_dir() and not app.is_symlink(), "Missing root QuotaMew.app")
    allowed = {"QuotaMew.app", "Applications", ".DS_Store", ".background", ".VolumeIcon.icns", ".fseventsd", ".Trashes", ".Spotlight-V100"}
    require(all(p.name in allowed for p in mount.iterdir()), "Unexpected DMG root layout")
    shortcut = mount / "Applications"
    require(shortcut.is_symlink() and os.readlink(shortcut) == "/Applications", "Invalid Applications shortcut")
    matches = []
    visited = 0
    for root, dirs, files in os.walk(mount, followlinks=False):
        visited += len(dirs) + len(files) + 1
        require(visited <= 10000, "DMG layout exceeds inspection bound")
        for name in dirs:
            if name == "QuotaMew.app":
                matches.append(Path(root) / name)
    require(matches == [app], "Ambiguous QuotaMew app layout")
    return app


@contextmanager
def mounted_dmg(dmg):
    directory = tempfile.mkdtemp(prefix="quotamew-manifest-")
    mount = Path(directory) / "volume"
    try:
        mount.mkdir()
        attempted = False
        try:
            # hdiutil otherwise writes recentcksum xattrs onto the input DMG.
            checked(["/usr/bin/hdiutil", "verify", "-nocache", str(dmg)])
            attempted = True
            checked(["/usr/bin/hdiutil", "attach", "-readonly", "-noverify", "-nobrowse", "-noautoopen", "-mountpoint", str(mount), str(dmg)])
            require(os.path.ismount(mount), "DMG did not mount at expected location")
            yield mount
        finally:
            if attempted and os.path.ismount(mount):
                status, _ = run_tool(["/usr/bin/hdiutil", "detach", str(mount)])
                if status != 0:
                    status, _ = run_tool(["/usr/bin/hdiutil", "detach", "-force", str(mount)])
                # Never recursively remove a mount that failed to detach.
                require(status == 0 and not os.path.ismount(mount), "DMG cleanup failed; manual detach required")
    finally:
        if not os.path.ismount(mount):
            shutil.rmtree(directory)


def inspect_dmg(tag, channel, dmg, adhoc_preview=False):
    dmg = Path(dmg).absolute()
    identity(tag, channel, dmg.name)
    check_policy(tag, channel, adhoc_preview)
    require(dmg.is_file() and not dmg.is_symlink(), "Candidate DMG must be a regular file")
    before = dmg.lstat()
    digest = read_artifact(dmg, digest=True)
    with mounted_dmg(dmg) as mount:
        app = packaged_app(mount)
        metadata = bundle_metadata(app)
        # Reject identity errors before running further security tools.
        preliminary = candidate(tag, channel, dmg.name, metadata, unsigned_facts())
        validate_progression(preliminary, digest)
        artifact = (tag, preliminary["build"], digest)
        if adhoc_preview:
            require(artifact == BETA_2, "Expected published beta.2 artifact")
            inspect_bundle(app, "Release", "adhoc-preview")
            for path in (app, dmg):
                status, _ = run_tool(["/usr/bin/xcrun", "stapler", "validate", str(path)])
                require(status == 65, "Unexpected or unavailable Preview ticket evidence")
            data = preliminary
        else:
            data = candidate(tag, channel, dmg.name, metadata, inspect_signing(app, dmg))
            if artifact == BETA_1:
                # Only this historical image predates the embedded helper.
                require(data["signing"] == signing_facts("apple-development", 65, 65),
                        "Expected historical Apple Development signature")
            else:
                require(data["signing"]["type"] == "developer-id", "Developer ID required")
                inspect_bundle(app, "Release", "developer-id")
    require(file_stamp(before) == file_stamp(dmg.lstat()), "Candidate changed during inspection")
    return data


def atomic_write(output, raw):
    output = Path(output)
    require(output.name == MANIFEST_FILENAME, "Output must use website manifest filename")
    require(not output.is_symlink(), "Output cannot be a symlink")
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=output.parent, prefix=".quotamew-manifest-", delete=False) as target:
            temporary = Path(target.name)
            target.write(raw)
            target.flush()
            os.fsync(target.fileno())
        try:
            os.link(temporary, output)
        except FileExistsError:
            require(read_artifact(output) == raw, "Existing manifest differs. Use a new candidate directory")
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def interrupted(_signum, _frame):
    raise ManifestError("Artifact inspection interrupted")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--adhoc-preview", action="store_true", help="Only for the approved non-notarized beta.2 Preview")
    parser.add_argument("--tag", required=True)
    parser.add_argument("--channel", choices=("stable", "preview"), required=True)
    parser.add_argument("--dmg", type=Path, required=True)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--output", type=Path)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--verify", type=Path, metavar="MANIFEST")
    parser.add_argument("--upgrade-from", nargs=3, metavar=("TAG", "BUILD", "MACOS"))
    parser.add_argument("--allow-previews", action="store_true")
    args = parser.parse_args(argv)
    try:
        if args.output:
            require(args.output.name == MANIFEST_FILENAME, "Output must use website manifest filename")
        require(not args.upgrade_from or args.verify, "Upgrade checks require --verify")
        require(not args.allow_previews or args.upgrade_from, "Preview opt-in requires an upgrade check")
        stamp = file_stamp(args.dmg.lstat()) if args.verify else None
        data = inspect_dmg(args.tag, args.channel, args.dmg, args.adhoc_preview)
        raw = serialize(data)
        if args.verify:
            verify_files(args.dmg, args.verify, data)
            require(stamp == file_stamp(args.dmg.lstat()), "Artifact changed during verification")
            if args.upgrade_from:
                tag, build, macos = args.upgrade_from
                require(re.fullmatch(r"[1-9][0-9]{0,15}", build), "Invalid installed build")
                status = upgrade_status(data, tag, int(build), macos, args.allow_previews, args.adhoc_preview)
                print(status)
                return 0 if status == "eligible-for-review" else 2
            print("Manifest and checksum match the inspected artifact")
        elif args.dry_run:
            sys.stdout.buffer.write(raw)
        else:
            atomic_write(args.output, raw)
            print("Release manifest v1 verified and written")
        return 0
    except (ManifestError, OSError):
        # OSError messages can contain private paths; only our own errors are safe.
        error = sys.exc_info()[1]
        print(str(error) if isinstance(error, ManifestError) else "Manifest filesystem operation failed", file=sys.stderr)
        return 1


if __name__ == "__main__":
    signal.signal(signal.SIGINT, interrupted)
    signal.signal(signal.SIGTERM, interrupted)
    sys.exit(main())
