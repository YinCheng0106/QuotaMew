"""Compare two local Xcode products. Ad-hoc signature integrity is not distribution trust."""
from pathlib import Path
import argparse
import sys

import release_manifest as release


def check(debug, production):
    builds = [release.inspect_bundle(debug, "Debug"), release.inspect_bundle(production, "Release")]
    for field in ("CFBundleVersion", "CFBundleShortVersionString"):
        release.require(isinstance(builds[0].get(field), str) and builds[0][field]
                        and builds[0][field] == builds[1].get(field), "Build identity mismatch")
    metadata = builds[1]
    tag = "v" + metadata["CFBundleShortVersionString"]
    unsigned = dict(type="unsigned", codesignVerified=False, notarized=False, stapled=False)
    data = release.candidate(tag, "stable", f"QuotaMew-{tag}.dmg", metadata, unsigned)
    # CI compares source builds, which carry no prerelease suffix or DMG digest.
    # Packaging still requires strict progression even for this source pair.
    if (tag, data["build"]) != (release.LAST_TAG.split("-")[0], release.LAST_BUILD):
        release.validate_progression(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("debug", type=Path)
    parser.add_argument("release", type=Path)
    args = parser.parse_args()
    try:
        check(args.debug, args.release)
    except (OSError, release.ManifestError):
        sys.exit("Build identity, executable or signature integrity check failed")
    print("Debug and Release identities, deployment targets and embedded helper verified")
