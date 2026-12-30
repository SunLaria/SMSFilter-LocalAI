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
REPEATS = 10
sys.path.insert(0, str(ROOT / "data"))
from anonymize import anonymize, read  # noqa: E402
import roadmap  # noqa: E402


def build(max_features):
    return make_pipeline(
        TfidfVectorizer(analyzer="char_wb", ngram_range=(2, 4), max_features=max_features),
        LogisticRegression(alpha=0.1, class_weight="balanced", max_iter=1000),
    )


def load_rows(path, test=()):
    """הודעות מתויגות, בלי קבוצת הבדיקה הידנית והודעות דומות לה."""
    test = test or read(ROOT / "data" / "test.csv")
    held = {r["group_id"] for r in test} | {r["id"] for r in test}
    return [r for r in read(path)
            if r["label"] in ("spam", "ham") and r["id"] not in held and r["group_id"] not in held]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", type=Path, default=ROOT / "data" / "messages.csv")
    parser.add_argument("--features", type=int, default=30000)
    parser.add_argument("--threshold", type=float, default=0.9, help="מתחת לסף ההודעה עוברת כרגיל")
    args = parser.parse_args()

    test = read(ROOT / "data" / "test.csv")
    rows = load_rows(args.data, test)
    # אותה נרמלה שתרוץ על הטלפון לפני הסיווג
    texts = [anonymize(r["text"]) for r in rows]
    y = [int(r["label"] == "spam") for r in rows]
    groups = [r["group_id"] or r["id"] for r in rows]
    folds = min(5, *(len({g for g, t in zip(groups, y) if t == c}) for c in (0, 1))) if rows else 0
    if folds < 2:
        sys.exit("צריך לפחות 2 קבוצות הודעות מכל סוג (spam ו-ham)")

    # ממוצע על כמה חלוקות, כדי שהתוצאה לא תהיה תלויה בחלוקה אחת
    proba = sum(
        cross_val_predict(
            build(args.features), texts, y, groups=groups, method="predict_proba",
            cv=StratifiedGroupKFold(n_splits=folds, shuffle=True, random_state=seed),
        )[:, 1]
        for seed in range(REPEATS)
    ) / REPEATS
    flagged = proba >= args.threshold
    spam, ham = sum(y), len(y) - sum(y)
    missed = sum(t == 1 and not f for t, f in zip(y, flagged))
    false_alarm = sum(t == 0 and f for t, f in zip(y, flagged))
    print(f"הודעות: {len(y)} ({spam} ספאם, {ham} תקינות)")
    print(f"ספאם שפוספס: {missed}/{spam}")
    print(f"תקינות שסומנו בטעות: {false_alarm}/{ham}")
    for name, (k, n) in roadmap.metrics(spam, ham, missed, false_alarm).items():
        low, high = roadmap.wilson(k, n)
        print(f"{name}: {k / n if n else 0:.0%}  (טווח 95%: {low:.0%}-{high:.0%})")

    vectorizer, classifier = (step for _, step in build(args.features).fit(texts, y).steps)
    if test:
        flagged = classifier.predict_proba(vectorizer.transform([anonymize(r["text"]) for r in test]))[:, 1] >= args.threshold
        for label, name in (("spam", "ספאם שנתפס"), ("ham", "תקינות שסומנו בטעות")):
            picks = [f for r, f in zip(test, flagged) if r["label"] == label]
            print(f"בדיקה ידנית, {name}: {sum(picks)}/{len(picks)}")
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
    # היסטוריה נשמרת רק לאימון על ההודעות האמיתיות
    if args.data.resolve() == ROOT / "data" / "messages.csv":
        roadmap.record({"spam": spam, "ham": ham, "missed": int(missed), "false_alarms": int(false_alarm),
                        "size_kb": round(out.stat().st_size / 1024)})
        print(f"מפת דרכים: {roadmap.PAGE}")


if __name__ == "__main__":
    main()
