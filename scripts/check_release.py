#!/usr/bin/env python3
"""Local release checks. Does not sign, upload, or replace Apple's validation."""
import argparse
import json
from pathlib import Path
import plistlib
import re
import struct
import subprocess

ROOT = Path(__file__).resolve().parent.parent


def require(condition, message):
    if not condition:
        raise SystemExit("FAIL: " + message)


def png_info(path):
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n", f"Not PNG: {path.name}")
    width, height = struct.unpack(">II", data[16:24])
    return width, height, data[25]


def check(archive=None):
    metadata = json.loads((ROOT / "release/metadata.en-US.json").read_text())
    for field, limit in {"name": 30, "subtitle": 30, "promotionalText": 170, "keywords": 100, "description": 4000}.items():
        require(0 < len(metadata[field]) <= limit, f"{field} must be 1–{limit} characters")
    require(metadata["price"] == "Free" and not metadata["inAppPurchases"] and not metadata["subscriptions"], "Unexpected pricing change")
    manifests = {}
    for target in ("Tempo", "TempoActivity"):
        manifest = plistlib.loads((ROOT / target / "PrivacyInfo.xcprivacy").read_bytes())
        require(manifest["NSPrivacyTracking"] is False, f"Unexpected tracking in {target}")
        require(not manifest["NSPrivacyTrackingDomains"], f"Unexpected tracking domains in {target}")
        for item in manifest["NSPrivacyCollectedDataTypes"]:
            require(item["NSPrivacyCollectedDataTypeTracking"] is False, "Unexpected tracked data type")
        manifests[target] = manifest
    reasons = {r["NSPrivacyAccessedAPIType"]: r["NSPrivacyAccessedAPITypeReasons"] for r in manifests["Tempo"]["NSPrivacyAccessedAPITypes"]}
    require(reasons == {"NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"], "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1"]}, "Required-reason API inventory changed; review it")
    icon = ROOT / "Tempo/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    require(png_info(icon) == (1024, 1024, 2), "App icon must be an opaque 1024 × 1024 RGB PNG")
    print("PASS: listing limits, pricing, source manifests, and app icon")

    for family, dimensions in [("iphone", (1320, 2868)), ("ipad", (2064, 2752))]:
        images = sorted((ROOT / "release/screenshots" / family).glob("*.png"))
        if not images:
            print(f"PENDING: {family} screenshot export")
        else:
            require(len(images) == 5, f"Expected five {family} screenshots")
            for path in images:
                require(png_info(path)[:2] == dimensions, f"Incorrect screenshot dimensions: {path.name}")
            print(f"PASS: five {family} screenshots at {dimensions[0]} × {dimensions[1]}")

    if archive:
        app = archive / "Products/Applications/Tempo.app"
        require(app.exists(), "Archive has no Tempo.app")
        for name, bundle in [("Tempo", app), ("TempoActivity", app / "PlugIns/TempoActivity.appex")]:
            info = plistlib.loads((bundle / "Info.plist").read_bytes())
            require(info["CFBundleDisplayName"] == ("CueFit" if name == "Tempo" else "CueFit workout"), f"Display name mismatch in {name}")
            require(info["CFBundleIdentifier"] == ("com.yograo.tempo" if name == "Tempo" else "com.yograo.tempo.activity"), f"Existing installation identity changed in {name}")
            require(info["CFBundleShortVersionString"] == metadata["version"], f"Version mismatch in {name}")
            require(info["CFBundleVersion"] == metadata["build"], f"Build mismatch in {name}")
            require(info.get("ITSAppUsesNonExemptEncryption") is False, f"Export declaration missing in {name}")
            require(info.get("MinimumOSVersion") == "17.0", f"Unexpected deployment target in {name}")
            bundled = plistlib.loads((bundle / "PrivacyInfo.xcprivacy").read_bytes())
            require(bundled == manifests[name], f"Manifest not bundled correctly in {name}")
            executable = bundle / info["CFBundleExecutable"]
            strings = subprocess.check_output(["strings", "-a", str(executable)], text=True)
            for marker in ["-ui-testing", "-app-store-fixture", "-inactivity-reminder-fast", "-corrupt-history-fixture", "FeatureRequestUITestSender", "PreviewChallengeActivitySender"]:
                require(marker not in strings, f"Debug fixture marker in Release executable: {marker}")
        app_info = plistlib.loads((app / "Info.plist").read_bytes())
        require("audio" not in app_info.get("UIBackgroundModes", []), "Unexpected background audio mode")
        require(not app_info.get("NSAppTransportSecurity", {}).get("NSAllowsArbitraryLoads", False), "Unexpected ATS bypass")
        print("PASS: Release archive versions, bundled manifests, export flags, and fixture exclusion")
        print("NOTE: this local archive check is not App Store validation or distribution signing")
    for field in ("supportURL", "privacyPolicyURL"):
        if not metadata.get(field):
            print(f"PENDING: published HTTPS {field}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path)
    check(parser.parse_args().archive)
