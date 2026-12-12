"""Synthetic xcresult structures, never contact a provider."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify_results import EXPECTED_SKIPS, verify


class ResultGateTests(unittest.TestCase):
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
