"""Prepare one new local image without Finder, mounted scratch volumes or overwrite."""
import argparse
import fcntl
import os
from pathlib import Path
import re
import signal
import sys
import tempfile

import release_manifest as release


def validate_source(app, tag, channel, filename, adhoc_preview=False):
    release.check_policy(tag, channel, adhoc_preview)
    kind = "adhoc-preview" if adhoc_preview else "developer-id"
    metadata = release.inspect_bundle(app, "Release", kind)
    data = release.candidate(tag, channel, filename, metadata, release.unsigned_facts())
    release.validate_progression(data)
    if not adhoc_preview:
        release.checked(["/usr/bin/xcrun", "stapler", "validate", str(app)])
    return data["build"]


def create_image(folder, image):
    release.checked(["/usr/bin/hdiutil", "create", "-volname", "QuotaMew", "-format", "UDZO",
                     "-srcfolder", str(folder), str(image)])
    release.checked(["/usr/bin/hdiutil", "verify", "-nocache", str(image)])


def reserve_build(dist, build, record):
    # Serialize the high-water check and exclusive publication across local packagers.
    directory = os.open(dist, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(directory, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for name in os.listdir(directory):
            if name.startswith(".quotamew-build-") and name.endswith(".sha256"):
                match = re.fullmatch(r"\.quotamew-build-([0-9]{1,16})\.sha256", name)
                release.require(match and int(match[1]) < build, "Build already reserved or out of order")
        os.link(record, f".quotamew-build-{build}.sha256", dst_dir_fd=directory)
    finally:
        os.close(directory)


def package(root, version, adhoc_preview=False):
    tag = "v" + version
    channel = "preview" if "-" in version else "stable"
    filename = f"QuotaMew-{tag}.dmg"
    release.identity(tag, channel, filename)
    release.check_policy(tag, channel, adhoc_preview)
    app = root / "release" / tag / "QuotaMew.app"
    dist = root / "dist"
    release.require(not any(p.is_symlink() for p in [dist, app.parent, app.parent.parent, app]),
                    "Unsafe staging path")
    dmg = dist / filename
    checksum = dmg.with_suffix(".dmg.sha256")
    release.require(not any(os.path.lexists(p) for p in [dmg, checksum]), "Output already exists")
    build = validate_source(app, tag, channel, filename, adhoc_preview)
    dist.mkdir(mode=0o700, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dist, prefix=".quotamew-build-") as temporary:
        folder = Path(temporary) / "volume"
        folder.mkdir()
        copy = folder / "QuotaMew.app"
        release.checked(["/usr/bin/ditto", str(app), str(copy)])
        release.require(validate_source(copy, tag, channel, filename, adhoc_preview) == build, "Build changed while copying")
        (folder / "Applications").symlink_to("/Applications")
        image = Path(temporary) / filename
        create_image(folder, image)
        if adhoc_preview:
            inspected = release.inspect_dmg(tag, channel, image, adhoc_preview=True)
            release.require(inspected["build"] == build, "Packaged build mismatch")
        sidecar = Path(temporary) / checksum.name
        digest = release.checksum_bytes(image)
        sidecar.write_bytes(digest)
        record = Path(temporary) / "reservation"
        record.write_bytes(digest)
        # link(2) fails atomically on existing names, even for dangling symlinks.
        # A retained reservation consumes the build even on interruption.
        reserve_build(dist, build, record)
        os.link(sidecar, checksum)
        os.link(image, dmg)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--adhoc-preview", action="store_true", help="Only for the approved non-notarized beta.2 Preview")
    parser.add_argument("version", help="SemVer without v")
    args = parser.parse_args()
    try:
        package(Path(__file__).resolve().parents[1], args.version, args.adhoc_preview)
        print("Image and checksum prepared. Verify the final manifest before distribution.")
        return 0
    except (release.ManifestError, OSError) as error:
        print(str(error) if isinstance(error, release.ManifestError) else "Image preparation failed", file=sys.stderr)
        return 1


if __name__ == "__main__":
    signal.signal(signal.SIGINT, release.interrupted)
    signal.signal(signal.SIGTERM, release.interrupted)
    sys.exit(main())
