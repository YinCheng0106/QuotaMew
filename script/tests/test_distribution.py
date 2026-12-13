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
    def test_preview_policy_is_scoped_and_independent_of_upgrade_opt_in(self):
        data = candidate()
        data["signing"] = r.unsigned_facts()
        origin = ("v0.3.0-beta.1", 6, "14")
        self.assertEqual(r.upgrade_status(data, *origin, True), "distribution-gate-closed")
        self.assertEqual(r.upgrade_status(data, *origin, False, True), "preview-disabled")
        self.assertEqual(r.upgrade_status(data, *origin, True, True), "eligible-for-review")
        with self.assertRaises(r.ManifestError):
            r.upgrade_status(dict(data, build=8), *origin, True, True)
        for other in [candidate("v0.3.0"), candidate("v0.3.0-rc.1"), candidate("v0.3.0-beta.1", 6)]:
            other["signing"] = r.unsigned_facts()
            with self.assertRaises(r.ManifestError):
                r.upgrade_status(other, *origin, True, True)
            with self.assertRaises(r.ManifestError):
                package_dmg.package(Path("unused"), other["version"], adhoc_preview=True)
        for kind, status in [("apple-development", 65), ("developer-id", 0)]:
            data["signing"] = r.signing_facts(kind, status, status)
            self.assertEqual(r.upgrade_status(data, *origin, True, True), "distribution-gate-closed")

    def test_preview_requires_positive_ad_hoc_evidence_on_both_executables(self):
        good = (b"Signature=adhoc\nTeamIdentifier=not set\n"
                b"CodeDirectory v=20500 size=512 flags=0x10002(adhoc,runtime) hashes=1\n")
        with patch.object(r, "checked", return_value=b""), patch.object(r, "signing_outputs", return_value=[good]):
            r.verify_adhoc(Path("app"))
        for bad in [b"", good.replace(b"adhoc", b"unknown"), good.replace(b"runtime", b""),
                    good.replace(b"not set", b"123456789A"), good + b"Authority=Apple Development: FAKE\n",
                    good + b"Authority=Developer ID Application: FAKE\n", good.replace(b"10002", b"10000")]:
            with patch.object(r, "checked", return_value=b""), patch.object(r, "signing_outputs", return_value=[good, bad]), \
                 self.assertRaises(r.ManifestError):
                r.verify_adhoc(Path("helper"))
        with patch.object(r, "checked", side_effect=r.ManifestError("debug entitlement")), self.assertRaises(r.ManifestError):
            r.verify_adhoc(Path("helper"))

    def test_preview_image_requires_strict_pair_and_absent_tickets(self):
        from contextlib import nullcontext
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "volume"
            root.mkdir()
            dmg = root.parent / "QuotaMew-v0.3.0-beta.2.dmg"
            dmg.write_bytes(b"image")
            app = root / "QuotaMew.app"
            app.mkdir()
            (root / "Applications").symlink_to("/Applications")
            args = ("v0.3.0-beta.2", "preview", dmg)
            with patch.object(r, "mounted_dmg", return_value=nullcontext(root)), \
                 patch.object(r, "read_artifact", return_value=r.LAST_DIGEST), \
                 patch.object(r, "check_preview_payload"), \
                 patch.object(r, "bundle_metadata", return_value=metadata()), \
                 patch.object(r, "binary_architectures", return_value={b"arm64"}), \
                 patch.object(r, "signing_identifier"), patch.object(r, "checked", return_value=b""), \
                 patch.object(r, "verify_adhoc") as verify, patch.object(r, "run_tool") as tool:
                with self.assertRaisesRegex(r.ManifestError, "Missing signing authority"):
                    r.inspect_dmg(*args)
                with patch.object(r, "inspect_signing", return_value=r.signing_facts("apple-development", 65, 65)), \
                     self.assertRaisesRegex(r.ManifestError, "Developer ID required"):
                    r.inspect_dmg(*args)
                with patch.object(r, "binary_architectures", return_value={b"x86_64"}), \
                     self.assertRaisesRegex(r.ManifestError, "arm64"):
                    r.inspect_dmg(*args, adhoc_preview=True)
                tool.side_effect = [(65, b""), (65, b"")]
                data = r.inspect_dmg(*args, adhoc_preview=True)
                self.assertEqual(data["signing"], dict(type="unsigned", codesignVerified=False, notarized=False, stapled=False))
                self.assertEqual([call.args[0] for call in verify.call_args_list], [app, app / "Contents/Helpers/ClaudeQuotaBridge"])
                for statuses in [(0, 65), (65, 0), (1, 65), (65, 69)]:
                    tool.side_effect = [(s, b"") for s in statuses]
                    with self.assertRaises(r.ManifestError):
                        r.inspect_dmg(*args, adhoc_preview=True)
                verify.side_effect = [None, r.ManifestError("invalid helper")]
                with self.assertRaisesRegex(r.ManifestError, "invalid helper"):
                    r.inspect_dmg(*args, adhoc_preview=True)

    def test_preview_rejects_private_paths_coverage_and_extra_files(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "QuotaMew.app"
            folder = app / "Contents/MacOS"
            folder.mkdir(parents=True)
            binary = folder / "QuotaMew"
            for marker in (b"/Users/FAKE", b"__llvm_prf", b"/private/tmp/FAKE"):
                binary.write_bytes(marker)
                with self.assertRaisesRegex(r.ManifestError, "Private path"):
                    r.check_preview_payload(app)
            binary.write_bytes(b"clean")
            with self.assertRaisesRegex(r.ManifestError, "Incomplete"):
                r.check_preview_payload(app)
            (folder / "usage-v1.json").write_bytes(b"{}")
            with self.assertRaisesRegex(r.ManifestError, "Unexpected Preview file"):
                r.check_preview_payload(app)

    def test_preview_rejection_leaves_build_unreserved(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with patch.object(package_dmg, "validate_source", return_value=7), patch.object(r, "checked"), \
                 patch.object(package_dmg, "create_image", side_effect=lambda folder, image: image.write_bytes(b"test")), \
                 patch.object(r, "inspect_dmg", side_effect=r.ManifestError("wrong signature")), \
                 self.assertRaisesRegex(r.ManifestError, "wrong signature"):
                package_dmg.package(root, "0.3.0-beta.2", adhoc_preview=True)
            self.assertEqual(list((root / "dist").iterdir()), [])

    def test_strict_packaging_requires_developer_id_and_staple(self):
        for tag, channel in [("v0.3.0", "stable"), ("v0.3.0-beta.3", "preview")]:
            with patch.object(r, "inspect_bundle", return_value=dict(metadata(), CFBundleVersion="8")) as inspect, \
                 patch.object(r, "checked", side_effect=r.ManifestError("no staple")), \
                 self.assertRaisesRegex(r.ManifestError, "no staple"):
                package_dmg.validate_source(Path("app"), tag, channel, f"QuotaMew-{tag}.dmg")
            inspect.assert_called_once_with(Path("app"), "Release", "developer-id")

    def test_current_source_build_cannot_be_repackaged(self):
        for tag, channel, adhoc in [("v0.3.0-beta.2", "preview", True), ("v0.3.0", "stable", False)]:
            with patch.object(r, "inspect_bundle", return_value=metadata()), \
                 self.assertRaisesRegex(r.ManifestError, "must advance"):
                package_dmg.validate_source(Path("app"), tag, channel, f"QuotaMew-{tag}.dmg", adhoc)

    def test_channel_upgrade_and_precedence(self):
        order = ["v0.3.0-alpha", "v0.3.0-alpha.1", "v0.3.0-alpha.x", "v0.3.0-beta.2",
                 "v0.3.0-beta.10", "v0.3.0-rc.1", "v0.3.0", "v0.10.0", "v1.0.0"]
        self.assertEqual(sorted(reversed(order), key=r.version_key), order)
        data = candidate()
        origin = ("v0.3.0-beta.1", 6, "14")
        self.assertEqual(r.upgrade_status(data, *origin), "preview-disabled")
        self.assertEqual(r.upgrade_status(data, *origin, True), "eligible-for-review")
        self.assertEqual(r.upgrade_status(candidate("v0.3.0"), *origin), "eligible-for-review")
        self.assertEqual(r.upgrade_status(data, "v0.3.0", 8, "15", True), "not-newer")
        self.assertEqual(r.upgrade_status(data, "v0.3.0-beta.1", 6, "13.6.7", True), "incompatible-os")
        data["signing"] = r.signing_facts("apple-development", 65, 65)
        self.assertEqual(r.upgrade_status(data, *origin, True), "distribution-gate-closed")
        for args in [("v0.3.0-beta.1", 7, "14"), ("0.3.0", 6, "14"), ("v0.3.0-beta.1", 6, "14x")]:
            with self.assertRaises(r.ManifestError):
                r.upgrade_status(data, *args, True)

    def test_historical_version_only_accepts_published_digest(self):
        old_digest = "93ed9d7e5bce679eea8930110a49ddbd5d786095ba23c87ee194bdf67fd2b924"
        historical = candidate("v0.3.0-beta.1", 6)
        r.validate_progression(historical, old_digest)
        r.validate_progression(candidate(), r.LAST_DIGEST)
        for data in [historical, candidate(), candidate(build=6), candidate(build=8),
                     candidate("v0.3.0-beta.3", 7), candidate("v0.3.0", 7)]:
            for digest in [None, "a" * 64, old_digest, r.LAST_DIGEST]:
                if (data == historical and digest == old_digest) or (data == candidate() and digest == r.LAST_DIGEST):
                    continue
                with self.subTest(tag=data["tag"], build=data["build"], digest=digest), self.assertRaises(r.ManifestError):
                    r.validate_progression(data, digest)
        r.validate_progression(candidate("v0.3.0-beta.3", 8))
        r.validate_progression(candidate("v0.3.0", 8))

    def test_only_beta_one_can_skip_embedded_helper_verification(self):
        from contextlib import nullcontext
        with tempfile.TemporaryDirectory() as directory, \
             patch.object(r, "mounted_dmg", side_effect=lambda _: nullcontext(Path(directory))), \
             patch.object(r, "packaged_app", return_value=Path("app")), \
             patch.object(r, "bundle_metadata") as info, patch.object(r, "read_artifact") as read, \
             patch.object(r, "inspect_signing", return_value=r.signing_facts("apple-development", 65, 65)), \
             patch.object(r, "inspect_bundle") as inspect:
            for tag, build, digest in [r.BETA_1, ("v0.3.0-beta.3", 8, "a" * 64)]:
                dmg = Path(directory) / f"QuotaMew-{tag}.dmg"
                dmg.touch()
                info.return_value = dict(metadata(), CFBundleVersion=str(build))
                read.return_value = digest
                if build == 6:
                    self.assertEqual(r.inspect_dmg(tag, "preview", dmg)["signing"]["type"], "apple-development")
                    inspect.assert_not_called()
                else:
                    with self.assertRaisesRegex(r.ManifestError, "Developer ID required"):
                        r.inspect_dmg(tag, "preview", dmg)
                    with patch.object(r, "inspect_signing", return_value=r.signing_facts("developer-id", 0, 0)):
                        r.inspect_dmg(tag, "preview", dmg)
                    inspect.assert_called_once_with(Path("app"), "Release", "developer-id")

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
