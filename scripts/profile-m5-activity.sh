#!/bin/bash
# Synthetic, opt-in Release measurement. Never launch the production entry point.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
project_root="$(cd "$(dirname "$0")/.." && pwd)"
profile_root="$(mktemp -d /private/tmp/quotamew-profile.XXXXXXXX)"
trap 'python3 -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$profile_root"' EXIT
cd "$project_root"
python3 - "$profile_root/overlay.json" <<'PY'
from pathlib import Path
import json, sys
Path(sys.argv[1]).write_text(json.dumps({"version": 0, "roots": [{
    "type": "file", "name": str(Path("QuotaMew/App/QuotaMewApp.swift").resolve()),
    "external-contents": str(Path("scripts/fixtures/M5NativeResourceHarness.swift").resolve())
}]}))
PY
xcodebuild -project QuotaMew.xcodeproj -scheme QuotaMew -destination "platform=macOS,arch=arm64" \
    -configuration Release -derivedDataPath "$profile_root/build" CLANG_ENABLE_CODE_COVERAGE=NO CODE_SIGNING_ALLOWED=NO \
    PRODUCT_BUNDLE_IDENTIFIER=dev.quotapulse.m5.resource-harness \
    "OTHER_SWIFT_FLAGS=\$(inherited) -vfsoverlay $profile_root/overlay.json" build -quiet
app="$profile_root/build/Build/Products/Release/QuotaMew.app"
executable="$app/Contents/MacOS/QuotaMew"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = dev.quotapulse.m5.resource-harness
/usr/bin/strings "$executable" | grep -F -- '--m5-resource-report' >/dev/null
python3 - "$executable" "$profile_root/report" "${1:-}" "${2:-.}" <<'PY'
import pathlib, re, subprocess, sys, tempfile, time
executable, report, template, directory = sys.argv[1:]
command = [executable, "--m5-resource-report", report]
if template == "leaks":
    command.append("--inspect-after-teardown")
elif template:
    if template not in ("Allocations", "Time Profiler", "Activity Monitor"):
        raise SystemExit("Unsupported profile template")
    target = pathlib.Path(directory).resolve() / (template.replace(" ", "-") + ".trace")
    if target.exists():
        raise SystemExit("Refusing to overwrite trace")
    command.append("--profile-attach")
start = time.monotonic_ns()
with subprocess.Popen(command, cwd=pathlib.Path(report).parent) as child:
    try:
        if template:
            ready = pathlib.Path(report + ".ready")
            for _ in range(1800 if template == "leaks" else 100):
                if ready.exists() or child.poll() is not None:
                    break
                time.sleep(.05)
            if not ready.is_file() or ready.read_text() != str(child.pid) or child.poll() is not None:
                raise SystemExit("Isolated profile target not confirmed")
            # Never ask LaunchServices to resolve an installed app by product name.
            if template == "leaks":
                with tempfile.TemporaryFile() as output:
                    status = subprocess.run(["/usr/bin/leaks", "--noContent", "--quiet", str(child.pid)],
                                            stdout=output, stderr=subprocess.STDOUT, timeout=30).returncode
                    output.seek(0)
                    summary = re.search(rb"(\d+) leaks? for ([\d,]+) total leaked bytes", output.read(8192))
                pathlib.Path(report + ".done").touch(exist_ok=False)
                if child.wait(timeout=10) or not summary or status not in (0, 1):
                    raise SystemExit("Leak inspection unavailable")
                print("phase=leaks count=%d bytes=%d" % (int(summary[1]), int(summary[2].replace(b",", b""))))
                if status or int(summary[1]):
                    raise SystemExit("Leak inspection found unresolved allocations")
            else:
                subprocess.run(["xcrun", "xctrace", "record", "--template", template, "--output", str(target),
                                "--time-limit", "24s", "--attach", str(child.pid)], timeout=90, check=True)
        if child.wait(timeout=60):
            raise SystemExit("Measurement process failed")
    finally:
        if child.poll() is None:
            child.kill()
result = pathlib.Path(report).read_text()
print(result)
print("wall_ms=", (time.monotonic_ns() - start) // 1_000_000)
if not result.endswith("result=PASS"):
    raise SystemExit("Resource acceptance failed")
PY
