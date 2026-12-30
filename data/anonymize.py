"""מוחק פרטים מזהים מהודעות. ראו data/LABELING.md."""
import csv
import re
import sys
from pathlib import Path

DATA = Path(__file__).parent
RAW = DATA / "raw" / "messages.csv"
REVIEW = DATA / "raw" / "review.csv"
CLEAN = DATA / "messages.csv"
FIELDS = ["id", "text", "label", "source", "group_id"]

EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
# שומרים את הדומיין (סימן חשוב להונאה) ומוחקים את הנתיב, שעלול להכיל מזהה אישי
URL = re.compile(
    r"<URL:[^>]*>"  # כבר נוקה
    r"|(?:https?://|www\.)[^\s<>\"']+"
    r"|(?<![a-z0-9])(?:[a-z0-9][a-z0-9-]*\.)+(?:com|net|org|info|co\.il|org\.il|gov\.il|ly|me|io|xyz|top|link)\b(?:/[^\s<>\"']*)?",
    re.IGNORECASE,
)
PHONE = re.compile(r"(?<!\d)(?:\+?972[-\s]?|0)(?:[23489]|[57]\d)(?:[-\s]?\d){7}(?!\d)")
NUMBER = re.compile(r"\d(?:[-\s]?\d){4,}")
CARD_TAIL = re.compile(r"((?:המסתיים|שמסתיים|ספרות אחרונות)\D{0,12})\d{4}")

CODE = re.compile(r'''((?:קוד|אסמכת[אה]|אישור|סידורי|הזמנה|משלוח)[^\d\n<.!?]{0,20}?)(?<![A-Za-z0-9])(?=[A-Za-z-]*\d)[A-Za-z0-9-]{3,}(?![A-Za-z0-9]|[,.]\d|\s*(?:₪|ש"ח|ש״ח))''')


def _domain(match):
    if match.group().startswith("<"):
        return match.group()
    url = re.sub(r"^https?://", "", match.group(), flags=re.IGNORECASE)
    host = re.split(r"[/?#]", url)[0].rstrip(".,!:;)").lower()
    return f"<URL:{host.split('@')[-1]}>"


def anonymize(text):
    text = EMAIL.sub("<EMAIL>", text)
    text = URL.sub(_domain, text)
    text = PHONE.sub("<PHONE>", text)
    text = CARD_TAIL.sub(r"\1XX", text)
    text = CODE.sub(r"\1XX", text)
    return NUMBER.sub("XX", text)


def read(path):
    if not path.exists():
        return []
    with path.open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def write(path, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, FIELDS, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def main():
    done = read(CLEAN)
    done_ids = {row["id"] for row in done}
    if "--approve" in sys.argv:
        new = [r for r in read(REVIEW) if r["id"] not in done_ids]
        if not new:
            sys.exit("אין מה לאשר")
        write(CLEAN, done + new)
        REVIEW.unlink()
        print(f"נוספו {len(new)} הודעות ל-{CLEAN}")
        return
    if REVIEW.exists():
        sys.exit(f"{REVIEW} עוד לא אושר. אשרו עם --approve או מחקו אותו.")
    rows = [r for r in read(RAW) if r["id"] not in done_ids]
    if not rows:
        sys.exit(f"אין הודעות חדשות ב-{RAW}")
    for row in rows:
        row["text"] = anonymize(row["text"])
    write(REVIEW, rows)
    print(f"{len(rows)} הודעות ב-{REVIEW}. מחקו שמות ביד ואז הריצו עם --approve")


if __name__ == "__main__":
    main()
