"""Isolated files and synthetic signatures. No real identity or live provider."""
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import release_manifest as r
import package_dmg
import check_builds


def metadata():
    return dict(CFBundleShortVersionString="0.3.0", CFBundleVersion="7", CFBundleIdentifier=r.BUNDLE_ID,
                LSMinimumSystemVersion="14.0", CFBundleName="QuotaMew", CFBundleDisplayName="QuotaMew",
                CFBundlePackageType="APPL", CFBundleExecutable="QuotaMew", LSUIElement=True)


def candidate(tag="v0.3.0-beta.2", build=7):
    return r.candidate(tag, "preview" if "-" in tag else "stable", f"QuotaMew-{tag}.dmg",
                       dict(metadata(), CFBundleVersion=str(build)), r.signing_facts("developer-id", 0, 0))


class DistributionTests(unittest.TestCase):
    def test_channel_upgrade_and_precedence(self):
        order = ["v0.3.0-alpha", "v0.3.0-alpha.1", "v0.3.0-alpha.x", "v0.3.0-beta.2",
                 "v0.3.0-beta.10", "v0.3.0-rc.1", "v0.3.0", "v0.10.0", "v1.0.0"]
        self.assertEqual(sorted(reversed(order), key=r.version_key), order)
        data = candidate()
        origin = (r.LAST_TAG, r.LAST_BUILD, "14")
        self.assertEqual(r.upgrade_status(data, *origin), "preview-disabled")
        self.assertEqual(r.upgrade_status(data, *origin, True), "eligible-for-review")
        self.assertEqual(r.upgrade_status(candidate("v0.3.0"), *origin), "eligible-for-review")
        self.assertEqual(r.upgrade_status(data, "v0.3.0", 8, "15", True), "not-newer")
        self.assertEqual(r.upgrade_status(data, r.LAST_TAG, 6, "13.6.7", True), "incompatible-os")
        data["signing"] = r.signing_facts("apple-development", 65, 65)
        self.assertEqual(r.upgrade_status(data, *origin, True), "distribution-gate-closed")
        for args in [(r.LAST_TAG, 7, "14"), ("0.3.0", 6, "14"), (r.LAST_TAG, 6, "14x")]:
            with self.assertRaises(r.ManifestError):
                r.upgrade_status(data, *args, True)

    def test_historical_version_only_accepts_published_digest(self):
        historical = candidate(r.LAST_TAG, 6)
        r.validate_progression(historical, r.LAST_DIGEST)
        for data in [historical, candidate(r.LAST_TAG), candidate(build=6)]:
            with self.assertRaises(r.ManifestError):
                r.validate_progression(data, "a" * 64)
        r.validate_progression(candidate())

    def test_bundle_identity_and_ad_hoc_pair(self):
        r.validate_layout(metadata(), "Release")
        debug = dict(metadata(), CFBundleIdentifier="dev.quotapulse.development.app", CFBundleDisplayName="QuotaMew Debug")
        r.validate_layout(debug, "Debug")
        for bad in [debug, dict(metadata(), LSUIElement=1), dict(metadata(), CFBundleExecutable="other"),
                    dict(metadata(), LSMinimumSystemVersion="15.0")]:
            with self.assertRaises(r.ManifestError):
                r.validate_layout(bad, "Release")
        with patch.object(r, "inspect_bundle", side_effect=[debug, metadata()]):
            check_builds.check(None, None)
        with patch.object(r, "inspect_bundle", side_effect=[debug, dict(metadata(), CFBundleVersion="6")]):
            with self.assertRaises(r.ManifestError):
                check_builds.check(None, None)

    def test_invalid_helpers_and_architectures(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "QuotaMew.app"
            app.mkdir()
            with patch.object(r, "bundle_metadata", return_value=metadata()), \
                 patch.object(r, "binary_architectures", side_effect=[{b"arm64", b"x86_64"}, {b"arm64"}]):
                with self.assertRaises(r.ManifestError):
                    r.inspect_bundle(app, "Release")
            helper = app / "helper"
            for state in ["missing", "nonexecutable", "symlink"]:
                if state == "nonexecutable":
                    helper.write_text("FAKE_PRIVATE")
                if state == "symlink":
                    helper.unlink()
                    helper.symlink_to("/bin/sh")
                with self.assertRaises(r.ManifestError):
                    r.binary_architectures(helper)

    @patch.dict(os.environ, QUOTAMEW_EXPECTED_TEAM_ID="123456789A")
    @patch.object(r, "binary_architectures", return_value={b"arm64"})
    def test_signing_team_runtime_and_secure_timestamp(self, _architectures):
        output = (b"Authority=Developer ID Application: FAKE_PRIVATE\nTeamIdentifier=123456789A\n"
                  b"CodeDirectory v=20500 size=500 flags=0x10000(runtime)\nTimestamp=example\n")
        with patch.object(r, "checked", side_effect=[b"", output]) as checks:
            self.assertEqual(r.signing_team("app", "developer-id"), b"123456789A")
            self.assertIn('! (entitlement["com.apple.security.get-task-allow"] exists)', checks.call_args_list[0].args[0][3])
        with patch.object(r, "checked", return_value=b"Identifier=other\n"), self.assertRaises(r.ManifestError):
            r.signing_identifier(Path("ClaudeQuotaBridge"))
        with patch.dict(os.environ, QUOTAMEW_EXPECTED_TEAM_ID="999999999B"), \
             patch.object(r, "checked", side_effect=[b"", output]), self.assertRaises(r.ManifestError):
            r.signing_team("app", "developer-id")
        for key in [b"Timestamp", b"runtime", b"TeamIdentifier", b"Developer ID Application"]:
            with patch.object(r, "checked", side_effect=[b"", output.replace(key, b"")]):
                with self.assertRaises(r.ManifestError):
                    r.signing_team("app", "developer-id")

    @patch.dict(os.environ, QUOTAMEW_EXPECTED_TEAM_ID="123456789A")
    def test_signing_policy_applies_to_every_slice(self):
        good = (b"Identifier=dev.quotapulse.app\nAuthority=Developer ID Application: FAKE\n"
                b"TeamIdentifier=123456789A\nCodeDirectory flags=0x10000(runtime)\nTimestamp=example\n")
        for field in (b"TeamIdentifier", b"Timestamp", b"runtime", b"Identifier="):
            def inspect(args):
                if "--display" not in args:
                    return b""
                return good.replace(field, b"bad") if "x86_64" in args else good
            with self.subTest(field=field), patch.object(r, "checked", side_effect=inspect), \
                 patch.object(r, "binary_architectures", return_value={b"arm64", b"x86_64"}):
                with self.assertRaises(r.ManifestError):
                    app = Path("QuotaMew.app")
                    r.signing_identifier(app)
                    r.signing_team(app, "developer-id")

    def test_exact_artifact_verification_and_tampering(self):
        data = candidate()
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            dmg = folder / data["artifact"]["filename"]
            dmg.write_bytes(b"synthetic")
            sidecar = dmg.with_suffix(".dmg.sha256")
            sidecar.write_bytes(r.checksum_bytes(dmg))
            manifest = folder / r.MANIFEST_FILENAME
            manifest.write_bytes(r.serialize(data))
            r.verify_files(dmg, manifest, data)
            for changed in [b"{}", r.serialize(data) + b" ", b"x" * (r.MAX_BYTES + 1)]:
                manifest.write_bytes(changed)
                with self.assertRaises(r.ManifestError):
                    r.verify_files(dmg, manifest, data)
            manifest.write_bytes(r.serialize(data))
            dmg.write_bytes(b"modified")
            with self.assertRaises(r.ManifestError):
                r.verify_files(dmg, manifest, data)
            sidecar.unlink()
            sidecar.symlink_to(dmg)
            with self.assertRaises((r.ManifestError, OSError)):
                r.verify_files(dmg, manifest, data)

    def test_distinct_tags_cannot_reuse_a_reserved_build(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with patch.object(package_dmg, "validate_source", return_value=7), patch.object(r, "checked"), \
                 patch.object(package_dmg, "create_image", side_effect=lambda folder, image: image.write_bytes(b"new")):
                package_dmg.package(root, "0.3.0-beta.2")
                with self.assertRaisesRegex(r.ManifestError, "reserved"):
                    package_dmg.package(root, "0.3.0-rc.1")
            self.assertEqual(len(list((root / "dist").glob("*.dmg"))), 1)
            marker = root / "dist/.quotamew-build-7.sha256"
            self.assertIn("QuotaMew-v0.3.0-beta.2.dmg", marker.read_text())
            original = marker.read_bytes()
            (root / "dist/QuotaMew-v0.3.0-beta.2.dmg.sha256").write_bytes(b"changed")
            self.assertEqual(marker.read_bytes(), original)

    def test_reserved_higher_build_blocks_an_older_candidate(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "dist").mkdir()
            (root / "dist/.quotamew-build-8.sha256").touch()
            with patch.object(package_dmg, "validate_source", return_value=7), patch.object(r, "checked"), \
                 patch.object(package_dmg, "create_image", side_effect=lambda folder, image: image.write_bytes(b"new")):
                with self.assertRaisesRegex(r.ManifestError, "reserved"):
                    package_dmg.package(root, "0.3.0-beta.2")

    def test_packaging_does_not_overwrite_or_remove_existing_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            dist = root / "dist"
            dist.mkdir()
            version = "0.3.0-beta.2"
            for bad in ["../other", "1.0.0/../file", "-h", "0.3.0-rc.01", "1.2.3\n"]:
                with self.assertRaises(r.ManifestError):
                    package_dmg.package(root, bad)
            dmg = dist / f"QuotaMew-v{version}.dmg"
            dmg.write_text("keep")
            with self.assertRaises(r.ManifestError):
                package_dmg.package(root, version)
            self.assertEqual(dmg.read_text(), "keep")
            dmg.unlink()
            with patch.object(package_dmg, "validate_source", return_value=7), patch.object(r, "checked"), \
                 patch.object(package_dmg, "create_image", side_effect=OSError("simulated failure")):
                with self.assertRaises(OSError):
                    package_dmg.package(root, version)
            self.assertEqual(list(dist.iterdir()), [])

            def race(folder, image):
                self.assertEqual(os.readlink(folder / "Applications"), "/Applications")
                image.write_bytes(b"new")
                dmg.write_text("concurrent")

            with patch.object(package_dmg, "validate_source", return_value=7), patch.object(r, "checked"), \
                 patch.object(package_dmg, "create_image", side_effect=race), self.assertRaises(FileExistsError):
                package_dmg.package(root, version)
            self.assertEqual(dmg.read_text(), "concurrent")
            with self.assertRaises(r.ManifestError):
                package_dmg.package(root, version)
