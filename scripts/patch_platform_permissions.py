#!/usr/bin/env python3
"""Idempotently add local-network permissions to Flutter iOS/Android projects."""
from __future__ import annotations

import sys
import xml.etree.ElementTree as ET
from pathlib import Path

IOS_ENTRIES = """\t<key>NSLocalNetworkUsageDescription</key>
\t<string>Connects to the other phone on the same Wi-Fi network.</string>
\t<key>NSBonjourServices</key>
\t<array>
\t\t<string>_http._tcp</string>
\t</array>
"""

ANDROID_ENTRIES = """    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES"
        android:usesPermissionFlags="neverForLocation" />
"""


def patch_info_plist(path: Path) -> bool:
    if not path.exists():
        print(f"skip {path} (not found)")
        return False
    text = path.read_text(encoding="utf-8")
    if "NSLocalNetworkUsageDescription" in text:
        print(f"ok   {path} (permissions already present)")
        return False
    end = text.rfind("</dict>")
    if end == -1:
        raise ValueError(f"No </dict> found in {path}")
    path.write_text(text[:end] + IOS_ENTRIES + text[end:], encoding="utf-8")
    print(f"patch {path}")
    return True


def patch_android_manifest(path: Path) -> bool:
    if not path.exists():
        print(f"skip {path} (not found)")
        return False
    text = path.read_text(encoding="utf-8")
    if "android.permission.INTERNET" in text:
        print(f"ok   {path} (permissions already present)")
        return False
    import re

    match = re.search(r"<manifest\b[^>]*>", text)
    if match is None:
        raise ValueError(f"No <manifest> tag found in {path}")
    pos = match.end()
    path.write_text(
        text[:pos] + "\n" + ANDROID_ENTRIES + text[pos:],
        encoding="utf-8",
    )
    print(f"patch {path}")
    return True


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
    plist = root / "ios" / "Runner" / "Info.plist"
    manifest = root / "android" / "app" / "src" / "main" / "AndroidManifest.xml"

    patch_info_plist(plist)
    patch_android_manifest(manifest)

    # Validate well-formedness for any XML we touched or that already existed.
    for path in (plist, manifest):
        if path.exists():
            ET.parse(path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
