"""מאמן מודל זעיר: רצפי אותיות + רגרסיה לוגיסטית, ומדווח על שני סוגי הטעויות בנפרד.

    python model/train.py                  # data/messages.csv
    python model/train.py --data FILE.csv
"""
import argparse
import json
import sys
from pathlib import Path

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import StratifiedGroupKFold, cross_val_predict
from sklearn.pipeline import make_pipeline

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "data"))
from anonymize import anonymize, read  # noqa: E402


def build(max_features):
    return make_pipeline(
        TfidfVectorizer(analyzer="char_wb", ngram_range=(2, 4), max_features=max_features),
        LogisticRegression(alpha=0.1, class_weight="balanced", max_iter=1000),
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", type=Path, default=ROOT / "data" / "messages.csv")
    parser.add_argument("--features", type=int, default=5000)
    parser.add_argument("--threshold", type=float, default=0.7, help="מתחת לסף ההודעה עוברת כרגיל")
    args = parser.parse_args()

    rows = [r for r in read(args.data) if r["label"] in ("spam", "ham")]
    # אותה נרמלה שתרוץ על הטלפון לפני הסיווג
    texts = [anonymize(r["text"]) for r in rows]
    y = [int(r["label"] == "spam") for r in rows]
    groups = [r["group_id"] or r["id"] for r in rows]
    folds = min(5, *(len({g for g, t in zip(groups, y) if t == c}) for c in (0, 1))) if rows else 0
    if folds < 2:
        sys.exit("צריך לפחות 2 קבוצות הודעות מכל סוג (spam ו-ham)")

    cv = StratifiedGroupKFold(n_splits=folds, shuffle=True, random_state=0)
    proba = cross_val_predict(
        build(args.features), texts, y, groups=groups, cv=cv, method="predict_proba"
    )[:, 1]
    flagged = proba >= args.threshold
    spam, ham = sum(y), len(y) - sum(y)
    missed = sum(t == 1 and not f for t, f in zip(y, flagged))
    false_alarm = sum(t == 0 and f for t, f in zip(y, flagged))
    print(f"הודעות: {len(y)} ({spam} ספאם, {ham} תקינות)")
    print(f"ספאם שפוספס: {missed}/{spam}")
    print(f"תקינות שסומנו בטעות: {false_alarm}/{ham}")

    vectorizer, classifier = (step for _, step in build(args.features).fit(texts, y).steps)
    export = {
        "threshold": args.threshold,
        "intercept": round(float(classifier.intercept_[0]), 5),
        # לכל רצף אותיות: [idf, משקל]
        "features": {
            gram: [round(float(vectorizer.idf_[i]), 5), round(float(classifier.coef_[0][i]), 5)]
            for gram, i in vectorizer.vocabulary_.items()
        },
    }
    out = ROOT / "model" / "out" / "model.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(export, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"גודל המודל: {out.stat().st_size / 1024:.0f}KB -> {out}")


if __name__ == "__main__":
    main()
