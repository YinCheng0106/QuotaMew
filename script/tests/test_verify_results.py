"""Synthetic xcresult structures, never contact a provider."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify_results import EXPECTED_SKIPS, failure_lines, verify


class ResultGateTests(unittest.TestCase):
    def test_failure_summary_is_bounded_and_drops_untrusted_text(self):
        failure = dict(testIdentifierString="CodexMultiMethodTransportTests/testTransport()",
                       failureText='failed: caught error: "fixtureDisconnected"')
        private = dict(failure, failureText="private-sentinel /private/path")
        invalid = dict(failure, testIdentifierString="test\n::warning::private-sentinel")
        lines = failure_lines({"testFailures": [failure, private, invalid] * 100})
        self.assertLessEqual(len(lines), 32)
        self.assertIn("CodexMultiMethodTransportTests/testTransport() fixtureDisconnected", lines)
        self.assertIn("CodexMultiMethodTransportTests/testTransport() unclassified", lines)
        self.assertNotIn("private", " ".join(lines))
        self.assertNotIn("::", " ".join(lines))

    def test_explicit_skips_do_not_count_as_passes(self):
        def case(name, result):
            return dict(nodeType="Test Case", nodeIdentifier=name, result=result)

        def plan(children):
            return dict(testNodes=[dict(name="QuotaMew", nodeType="Test Plan", result="Passed", children=children)])

        skips = [case(name, "Skipped") for name in EXPECTED_SKIPS]
        complete = skips + [case("mock", "Passed"), case("another", "Passed")]
        selection = dict(testPlan="QuotaMew", enabledTests=[
            dict(identifier="QuotaMewTests/" + node["nodeIdentifier"]) for node in complete
        ], disabledTests=[])
        inventory = dict(errors=[], values=[selection])
        self.assertEqual(verify(plan(complete), inventory), (2, 7))
        for invalid in ([], skips, complete[:-1], complete[1:], complete + [case("mock", "Passed")],
                        complete + [case("extra", "Skipped")], complete + [case("broken", "Failed")],
                        [dict(node, result="Passed") for node in complete]):
            with self.assertRaises(ValueError):
                verify(plan(invalid), inventory)
        selection["disabledTests"] = ["unexpected"]
        with self.assertRaises(ValueError):
            verify(plan(complete), inventory)
