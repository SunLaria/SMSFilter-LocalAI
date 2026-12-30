"""בונה את model/out/roadmap.html מתוך model/history.csv. נקרא בסוף train.py."""
import csv
from datetime import date
from math import sqrt
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HISTORY = ROOT / "model" / "history.csv"
PAGE = ROOT / "model" / "out" / "roadmap.html"
FIELDS = ["date", "spam", "ham", "missed", "false_alarms", "size_kb"]
# (מספר הודעות מתויגות, מה זה נותן)
STAGES = [(50, "התהליך עובד מקצה לקצה"), (500, "גרסה ראשונה"), (2000, "יעד טוב לפרוייקט"), (5000, "יעד מורחב")]


def wilson(k, n):
    """טווח ביטחון 95% לשיעור k מתוך n."""
    if not n:
        return 0.0, 1.0
    z, p = 1.96, k / n
    center = p + z * z / (2 * n)
    half = z * sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return max((center - half) / (1 + z * z / n), 0), min((center + half) / (1 + z * z / n), 1)


def metrics(spam, ham, missed, false_alarms):
    """כל מדד כזוג (הצלחות, מתוך)."""
    caught, correct = spam - missed, spam - missed + ham - false_alarms
    flagged = caught + false_alarms
    return {
        "Recall (ספאם שנתפס)": (caught, spam),
        "Precision (מה שסומן ספאם ואכן ספאם)": (caught, flagged),
        "Accuracy (כל ההודעות)": (correct, spam + ham),
        "תקינות שסומנו בטעות": (false_alarms, ham),
    }


def record(result):
    """מוסיף שורה להיסטוריה, רק אם משהו השתנה."""
    rows = []
    if HISTORY.exists():
        with HISTORY.open(encoding="utf-8", newline="") as f:
            rows = list(csv.DictReader(f))
    row = {k: str(v) for k, v in {"date": date.today().isoformat(), **result}.items()}
    if not rows or any(rows[-1][k] != row[k] for k in FIELDS[1:]):
        rows.append(row)
        with HISTORY.open("w", encoding="utf-8", newline="") as f:
            writer = csv.DictWriter(f, FIELDS)
            writer.writeheader()
            writer.writerows(rows)
    render(rows)


def tile(title, value, note, fill, status):
    icon, text = status
    return (f'<div class="tile"><div class="sub">{title}</div><div class="big">{value}</div>'
            f'<div class="meter"><i style="width:{min(fill, 1):.0%}"></i></div>'
            f'<div>{icon} {text}</div><div class="sub">{note}</div></div>')


def render(rows):
    last = {k: int(v) for k, v in rows[-1].items() if k != "date"}
    total = last["spam"] + last["ham"]
    missed = last["missed"] / last["spam"]
    false = last["false_alarms"] / last["ham"]
    goal = next((n for n, _ in STAGES if total < n), STAGES[-1][0])
    # פחות מ-300 תקינות לא מספיק כדי להוכיח פחות מ-1% טעויות
    if false >= 0.01:
        false_status = ("✗", "מעל היעד")
    elif last["ham"] < 300:
        false_status = ("?", "עוד אי אפשר לדעת, מעט מדי הודעות")
    else:
        false_status = ("✓", "ביעד")
    tiles = "".join([
        tile("הודעות מתויגות", total, f"השלב הבא: {goal:,}", total / goal, ("→", f"חסרות {max(goal - total, 0):,}")),
        tile("ספאם שנתפס", f"{1 - missed:.0%}", f'פוספסו {last["missed"]} מתוך {last["spam"]}. עוד לא נקבע יעד',
             1 - missed, ("•", "במעקב")),
        tile("תקינות שסומנו בטעות", f"{false:.1%}", f'{last["false_alarms"]} מתוך {last["ham"]}. היעד: פחות מ-1%',
             false, false_status),
        tile("גודל המודל", f'{last["size_kb"]}KB', "היעד: עד 1MB", last["size_kb"] / 1024,
             ("✓", "ביעד") if last["size_kb"] <= 1024 else ("✗", "מעל היעד")),
    ])
    exact = metrics(last["spam"], last["ham"], last["missed"], last["false_alarms"])
    table = "".join(
        f"<tr><td>{name}</td><td>{k / n if n else 0:.1%}</td><td>{k} / {n}</td>"
        f'<td><bdi dir="ltr">{wilson(k, n)[0]:.0%} – {wilson(k, n)[1]:.0%}</bdi></td></tr>'
        for name, (k, n) in exact.items())
    caught = last["spam"] - last["missed"]
    f1 = 2 * caught / (2 * caught + last["missed"] + last["false_alarms"])
    steps, current = "", True
    for n, what in STAGES:
        done = total >= n
        mark = "✓ הושלם" if done else "▶ עכשיו" if current else "○ בהמשך"
        current = current and done
        steps += f"<tr><td>{mark}</td><td>{n:,}</td><td>{what}</td></tr>"
    history = "".join(
        f'<tr><td>{r["date"]}</td><td>{r["spam"]}</td><td>{r["ham"]}</td>'
        f'<td>{int(r["missed"]) / int(r["spam"]):.0%}</td><td>{int(r["false_alarms"]) / int(r["ham"]):.1%}</td>'
        f'<td>{r["size_kb"]}KB</td></tr>' for r in reversed(rows))
    PAGE.parent.mkdir(exist_ok=True)
    PAGE.write_text(f"""<!doctype html>
<html lang="he" dir="rtl"><meta charset="utf-8"><title>מפת דרכים למודל</title>
<style>
 :root{{--bg:#fcfcfb;--ink:#0b0b0b;--sub:#52514e;--line:#e4e3df;--fill:#2a78d6;--track:#cde2fb}}
 @media(prefers-color-scheme:dark){{:root{{--bg:#1a1a19;--ink:#fff;--sub:#c3c2b7;--line:#383835;--fill:#3987e5;--track:#0d366b}}}}
 body{{font-family:system-ui,sans-serif;background:var(--bg);color:var(--ink);max-width:860px;margin:32px auto;padding:0 16px}}
 .tiles{{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:12px}}
 .tile{{border:1px solid var(--line);border-radius:8px;padding:14px}}
 .big{{font-size:2rem;font-weight:600}} .sub{{color:var(--sub);font-size:.85rem}}
 .meter{{height:8px;background:var(--track);border-radius:4px;margin:8px 0}}
 .meter i{{display:block;height:100%;background:var(--fill);border-radius:4px}}
 table{{width:100%;border-collapse:collapse}} td,th{{text-align:right;padding:8px;border-bottom:1px solid var(--line)}}
</style>
<h1>מפת דרכים למודל</h1>
<p class="sub">המדידה היא cross-validation על הודעות האימון, ולא על קבוצת בדיקה שתויגה ביד.</p>
<div class="tiles">{tiles}</div>
<h2>מדדים</h2><table><tr><th>מדד</th><th>ערך</th><th>ספירה</th><th>טווח 95%</th></tr>{table}
<tr><td>F1</td><td>{f1:.1%}</td><td></td><td></td></tr></table>
<p class="sub">הטווח מראה כמה המספר יכול להשתנות בגלל מדגם קטן. ככל שיש יותר הודעות, הוא מצטמצם.</p>
<h2>שלבים</h2><table><tr><th>מצב</th><th>הודעות</th><th>מה זה נותן</th></tr>{steps}</table>
<h2>מה עוד חסר</h2>
<ul>
 <li>קבוצת בדיקה שתויגה ביד: לפחות 300 תקינות וכ-200 ספאם. עדיין אין.</li>
 <li>הודעות פישינג אמיתיות (חבילות, בנקים, קנסות) והתראות אמיתיות שדומות להן.</li>
 <li>מדידה על אייפון: זיכרון עד 10MB וזמן החלטה עד 50 אלפיות שנייה. עדיין לא נמדד.</li>
</ul>
<h2>היסטוריית אימונים</h2>
<table><tr><th>תאריך</th><th>ספאם</th><th>תקינות</th><th>פוספסו</th><th>סומנו בטעות</th><th>גודל</th></tr>{history}</table>
</html>""", encoding="utf-8")
