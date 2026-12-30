"""מאמן על כל הנתונים ומייצא לאייפון: ios/Shared/model.bin ובדיקות התאמה ל-Swift.

    python model/export.py

פורמט model.bin (little endian): 'SMS1', מספר רצפים, סף, intercept,
ואז hash ממוין (uint64) לכל רצף, ואחריהם idf ו-weight (float32).
"""
import json
import struct

import numpy as np

from train import ROOT, anonymize, build, load_rows, read

FEATURES, THRESHOLD = 30000, 0.9
BIN = ROOT / "ios" / "Shared" / "model.bin"
VECTORS = ROOT / "ios" / "Test" / "vectors.json"
EXTRA = [
    "אמא אני בדרך הביתה",
    "קוד האימות שלך הוא 482913. אין למסור אותו",
    "זכית בפרס! לחץ עכשיו https://Win.example.com/u/5 או התקשר 050-1234567",
    "Hello   WORLD\nשורה שניה 1,500 ש\"ח עד 31.12",
    "חשבונך המסתיים בספרות 0851, אסמכתא AB-7731, a.b@example.com",
    "כנסו ל-l5k.me 🎉🎉 א",
]


def fnv1a(text):
    h = 0xCBF29CE484222325
    for byte in text.encode():
        h = ((h ^ byte) * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return h


def main():
    rows = load_rows(ROOT / "data" / "messages.csv")
    model = build(FEATURES).fit([anonymize(r["text"]) for r in rows], [r["label"] == "spam" for r in rows])
    vectorizer, classifier = (step for _, step in model.steps)
    grams = sorted(vectorizer.vocabulary_.items(), key=lambda item: fnv1a(item[0]))
    hashes = [fnv1a(gram) for gram, _ in grams]
    assert len(set(hashes)) == len(hashes), "hash collision"
    order = [i for _, i in grams]
    BIN.parent.mkdir(exist_ok=True)
    BIN.write_bytes(
        struct.pack("<4sIff", b"SMS1", len(grams), THRESHOLD, float(classifier.intercept_[0]))
        + np.array(hashes, "<u8").tobytes()
        + np.array(vectorizer.idf_[order], "<f4").tobytes()
        + np.array(classifier.coef_[0][order], "<f4").tobytes()
    )
    # רק הודעות מומצאות, כי הקובץ הזה עולה ל-GitHub
    texts = EXTRA + [r["text"] for f in ("data/preview.csv", "model/sample_messages.csv") for r in read(ROOT / f)]
    cleaned = [anonymize(" ".join(t.split())) for t in texts]
    proba = model.predict_proba(cleaned)[:, 1]
    VECTORS.parent.mkdir(exist_ok=True)
    VECTORS.write_text(json.dumps(
        [{"text": t, "clean": c, "p": float(p)} for t, c, p in zip(texts, cleaned, proba)],
        ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(rows)} הודעות, {len(grams)} רצפים, {BIN.stat().st_size / 1024:.0f}KB, {len(texts)} בדיקות")


if __name__ == "__main__":
    main()
