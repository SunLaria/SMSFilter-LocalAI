"""מעלה את ios/Shared/model.bin לריפו הציבורי, שממנו האפליקציה מתעדכנת.

    python model/export.py && python model/publish.py
"""
import base64
import json
import os
import subprocess
from pathlib import Path

BIN = Path(__file__).resolve().parents[1] / "ios" / "Shared" / "model.bin"

REPO = "SunLaria/sms-model-update"


def gh(*args, **kwargs):
    token = subprocess.check_output(["gh", "auth", "token", "-u", REPO.split("/")[0]], text=True).strip()
    return subprocess.run(["gh", *args], env={**os.environ, "GH_TOKEN": token},
                          capture_output=True, encoding="utf-8", **kwargs)


def main():
    path = f"repos/{REPO}/contents/model.bin"
    old = gh("api", path, "--jq", ".sha")
    body = {"message": "Update model", "content": base64.b64encode(BIN.read_bytes()).decode()}
    if old.returncode == 0:
        body["sha"] = old.stdout.strip()
    gh("api", "-X", "PUT", path, "--input", "-", input=json.dumps(body), check=True)
    print(f"המודל עלה: https://github.com/{REPO}")


if __name__ == "__main__":
    main()
