"""מעלה את ios/Shared/model.bin לריפו הציבורי, שממנו האפליקציה מתעדכנת.

    python model/export.py && python model/publish.py
"""
import base64
import hashlib
import json
import os
import subprocess
from datetime import datetime
from pathlib import Path

BIN = Path(__file__).resolve().parents[1] / "ios" / "Shared" / "model.bin"

REPO = "SunLaria/sms-model-update"


def gh(*args, **kwargs):
    token = subprocess.check_output(["gh", "auth", "token", "-u", REPO.split("/")[0]], text=True).strip()
    return subprocess.run(["gh", *args], env={**os.environ, "GH_TOKEN": token},
                          capture_output=True, encoding="utf-8", **kwargs)


def upload(name, content):
    path = f"repos/{REPO}/contents/{name}"
    old = gh("api", path, "--jq", ".sha")
    body = {"message": f"Update {name}", "content": base64.b64encode(content).decode()}
    if old.returncode == 0:
        body["sha"] = old.stdout.strip()
    gh("api", "-X", "PUT", path, "--input", "-", input=json.dumps(body), check=True)


def main():
    data = BIN.read_bytes()
    upload("model.bin", data)
    version = {"sha256": hashlib.sha256(data).hexdigest(), "date": datetime.now().strftime("%d/%m/%Y %H:%M")}
    upload("version.json", json.dumps(version).encode())
    print(f"המודל עלה: https://github.com/{REPO}")


if __name__ == "__main__":
    main()
