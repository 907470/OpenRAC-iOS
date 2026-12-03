#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the import Live Activity: `lib` (the app's Swift bridge, linked in) and `extension` (the .appex)."""
import argparse
import plistlib
import subprocess
from pathlib import Path

here = Path(__file__).resolve().parent / "liveactivity"
TARGET = "arm64-apple-ios17.0"


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["lib", "extension"])
    p.add_argument("--out", type=Path)
    p.add_argument("--app", type=Path)
    p.add_argument("--bundle-id", default="dev.openrac.launcher.ios")
    a = p.parse_args()
    sdk = run("xcrun", "--sdk", "iphoneos", "--show-sdk-path")
    swiftc = run("xcrun", "--sdk", "iphoneos", "-f", "swiftc")
    common = [swiftc, "-target", TARGET, "-sdk", sdk, "-O", "-parse-as-library"]
    if a.mode == "lib":
        a.out.mkdir(parents=True, exist_ok=True)
        subprocess.run([*common, "-module-name", "OpenRACActivityBridge", "-emit-library", "-static",
                        "-o", str(a.out / "libopenrac_activity.a"),
                        str(here / "ImportAttributes.swift"), str(here / "AppBridge.swift")], check=True)
        toolchain_swift = Path(swiftc).resolve().parents[1] / "lib/swift/iphoneos"
        (a.out / "link.txt").write_text(f"{sdk}/usr/lib/swift;{toolchain_swift}\n")
        return
    appex = a.app / "PlugIns/OpenRACActivity.appex"
    appex.mkdir(parents=True, exist_ok=True)
    subprocess.run([*common, "-module-name", "OpenRACActivity", "-application-extension",
                    "-Xlinker", "-e", "-Xlinker", "_NSExtensionMain",
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/Frameworks",
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../../Frameworks",
                    "-framework", "WidgetKit", "-framework", "SwiftUI", "-framework", "ActivityKit",
                    "-o", str(appex / "OpenRACActivity"),
                    str(here / "ImportAttributes.swift"), str(here / "Widget.swift")], check=True)
    (appex / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": a.bundle_id + ".activity", "CFBundleExecutable": "OpenRACActivity",
        "CFBundleName": "OpenRAC Activity", "CFBundlePackageType": "XPC!",
        "CFBundleInfoDictionaryVersion": "6.0", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
        "MinimumOSVersion": "17.0", "CFBundleSupportedPlatforms": ["iPhoneOS"],
        "NSExtension": {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"},
    }))


if __name__ == "__main__":
    main()
