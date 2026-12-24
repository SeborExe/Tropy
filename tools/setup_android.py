#!/usr/bin/env python3
"""Tworzy folder android/ (flutter create) i dodaje uprawnienia, nazwe oraz ikone.

Mozna uruchamiac wielokrotnie. Wymaga polecenia `flutter` w PATH.
"""
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "android/app/src/main/AndroidManifest.xml"
PERMISSIONS = ["INTERNET", "ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION"]


def patch(xml):
    for p in PERMISSIONS:
        line = f'<uses-permission android:name="android.permission.{p}"/>'
        if f"android.permission.{p}\"" not in xml:
            xml = xml.replace("    <application", f"    {line}\n    <application", 1)
    if "networkSecurityConfig" not in xml:
        xml = xml.replace("    <application\n", "    <application\n        android:networkSecurityConfig=\"@xml/network_security_config\"\n", 1)
    return xml.replace('android:label="tropy"', 'android:label="Tropy"')


def main():
    if not MANIFEST.exists():
        flutter = shutil.which("flutter")
        if not flutter:
            raise SystemExit("Nie znaleziono polecenia flutter. Zainstaluj Flutter SDK i dodaj go do PATH.")
        subprocess.run([flutter, "create", "--platforms=android", "--org", "app.tropy", "--project-name", "tropy", "."],
                       cwd=ROOT, check=True)
        shutil.copytree(ROOT / "tools/android_res", ROOT / "android/app/src/main/res", dirs_exist_ok=True)
    before = MANIFEST.read_text(encoding="utf-8")
    after = patch(before)
    if after != before:
        MANIFEST.write_text(after, encoding="utf-8")
    missing = [p for p in PERMISSIONS if f"android.permission.{p}\"" not in after]
    if missing:
        raise SystemExit(f"Brak uprawnien w manifescie: {missing}")
    print("Folder android/ gotowy")


if __name__ == "__main__":
    main()
