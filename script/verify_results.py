"""Check xcresulttool's JSON test tree without printing provider data or test failures."""
import json
import re
import sys

EXPECTED_SKIPS = frozenset({
    "ActivityModelLiveTests/testLiveProductionActivityModelWhenExplicitlyEnabled()",
    "ActivityServiceLiveTests/testLiveProductionActivityServiceWhenExplicitlyEnabled()",
    "ActivityWindowLiveTests/testLiveProductionWindowWhenExplicitlyEnabled()",
    "CodexMultiMethodTransportTests/testBoundedSyntheticReconnectResourcesWhenExplicitlyEnabled()",
    "CodexProviderTests/testLiveCodexProviderWhenExplicitlyEnabled()",
    "CodexTokenActivitySourceTests/testLiveCodexActivityAdapterWhenExplicitlyEnabled()",
    "NotificationServiceTests/testLiveDevelopmentNotificationWhenExplicitlyEnabled()",
})


def failure_lines(summary):
    """Only accept XCTest identifiers and known error cases. Never print failureText."""
    lines = []
    for item in summary["testFailures"][:32]:
        name = item.get("testIdentifierString", "")
        if not re.fullmatch(r"[A-Za-z_]\w{0,90}Tests/test\w{1,160}\(\)", name, re.ASCII):
            continue
        error = re.fullmatch(
            r'failed: caught error: "(fixtureRuntimeMissing|fixtureScriptMissing|fixtureDirectory|'
            r'fixtureLaunchFailed|fixtureDisconnected|fixtureNotStarted|fixtureEventTimeout|'
            r'deadline|pipe|noRequest)"', item.get("failureText", ""))
        category = "assertion" if item.get("failureText", "").startswith("XCTAssert") else "unclassified"
        lines.append(name + " " + (error[1] if error else category))
    return lines


def verify(tree, inventory):
    if inventory["errors"] or len(inventory["values"]) != 1:
        raise ValueError
    selection = inventory["values"][0]
    if selection["testPlan"] != "QuotaMew" or selection["disabledTests"]:
        raise ValueError
    entries = [entry["identifier"] for entry in selection["enabledTests"]]
    if len(set(entries)) != len(entries):
        raise ValueError
    plans = tree["testNodes"]
    if len(plans) != 1 or plans[0]["result"] != "Passed" or plans[0]["nodeType"] != "Test Plan" \
            or plans[0]["name"] != selection["testPlan"]:
        raise ValueError
    pending = list(plans)
    cases = {}
    while pending:
        node = pending.pop()
        if node["nodeType"] != "Test Case":
            pending.extend(node.get("children", []))
            continue
        key = node["nodeIdentifier"]
        if key in cases or node["result"] not in ("Passed", "Skipped"):
            raise ValueError
        cases[key] = node["result"]
    skipped = {key for key, result in cases.items() if result == "Skipped"}
    if skipped != EXPECTED_SKIPS or len(cases) <= len(skipped) \
            or set(entries) != {"QuotaMewTests/" + key for key in cases}:
        raise ValueError
    return len(cases) - len(skipped), len(skipped)


if __name__ == "__main__":
    try:
        maximum = 16 * 1024 * 1024
        data = sys.stdin.buffer.read(maximum + 1)
        if sys.argv[1:] == ["--failures"]:
            if len(data) > maximum:
                raise ValueError
            lines = failure_lines(json.loads(data))
            if not lines:
                sys.exit("No safe test identifiers available.")
            for line in lines:
                print("Failed:", line)
            sys.exit(0)
        if len(sys.argv) != 2:
            raise ValueError
        with open(sys.argv[1], "rb") as source:
            inventory = source.read(maximum + 1)
        if max(len(data), len(inventory)) > maximum:
            raise ValueError
        passed, skipped = verify(json.loads(data), json.loads(inventory))
    except (KeyError, TypeError, ValueError, AttributeError, RecursionError, OSError):
        sys.exit("Failed, duplicate, invalid or unexpected test results. Inspect the local xcresult.")
    print(f"Passed {passed}, expected skips {skipped}, total {passed + skipped}")
