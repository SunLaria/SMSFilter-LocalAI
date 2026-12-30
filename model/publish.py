"""מפרסם את המודל: האפליקציות מורידות את ios/Shared/model.bin מהענף main.

    python model/export.py && python model/publish.py
"""
import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "ios" / "Shared" / "model.bin"
VERSION = BIN.with_name("version.json")


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, check=True, capture_output=True, encoding="utf-8").stdout.strip()


def main():
    if git("branch", "--show-current") != "main":
        raise SystemExit("מפרסמים רק מהענף main")
    version = {"sha256": hashlib.sha256(BIN.read_bytes()).hexdigest(), "date": datetime.now().strftime("%d/%m/%Y %H:%M")}
    VERSION.write_text(json.dumps(version), encoding="utf-8")
    files = [str(p.relative_to(ROOT)) for p in (BIN, VERSION, ROOT / "ios" / "Test" / "vectors.json")]
    git("add", *files)
    git("commit", "-m", "Publish model", "--", *files)
    git("push")
    print("המודל פורסם")


if __name__ == "__main__":
    main()
