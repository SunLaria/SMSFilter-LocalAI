"""גרפים: הדיוק מול גודל המודל ומול כמות ההודעות. כותב docs/size-vs-accuracy.svg ו-docs/data-vs-accuracy.svg

    python model/size_chart.py
"""
from pathlib import Path

import numpy as np
from sklearn.model_selection import StratifiedGroupKFold, cross_val_predict

from train import ROOT, anonymize, build, load_rows

FEATURES = (1000, 3000, 10000, 30000, 60000)
REPEATS = 3
THRESHOLD = 0.9
W, H = 760, 330


def measure(features, texts, y, groups):
    proba = sum(
        cross_val_predict(
            build(features), texts, y, groups=groups, method="predict_proba", n_jobs=-1,
            cv=StratifiedGroupKFold(n_splits=5, shuffle=True, random_state=seed),
        )[:, 1]
        for seed in range(REPEATS)
    ) / REPEATS
    flagged = proba >= THRESHOLD
    caught = sum(f for t, f in zip(y, flagged) if t) / sum(y)
    wrong = sum(f for t, f in zip(y, flagged) if not t) / (len(y) - sum(y))
    return 100 * caught, 100 * wrong


def panel(x0, title, values, sizes, low, high, ticks, axis, target=None):
    left, right, top, bottom = x0 + 44, x0 + 360, 60, 270
    x = lambda i: left + 16 + i * (right - left - 32) / (len(values) - 1)
    y = lambda v: bottom - (v - low) / (high - low) * (bottom - top)
    out = [f'<text x="{x0 + 8}" y="30" font-size="15" font-weight="600" fill="#0b0b0b">{title}</text>']
    for t in ticks:
        out.append(f'<line x1="{left}" x2="{right}" y1="{y(t):.1f}" y2="{y(t):.1f}" stroke="#e1e0d9"/>'
                   f'<text x="{left - 6}" y="{y(t) + 4:.1f}" text-anchor="end" fill="#898781">{t:g}%</text>')
    if target is not None:
        out.append(f'<line x1="{left}" x2="{right}" y1="{y(target):.1f}" y2="{y(target):.1f}" stroke="#52514e" stroke-dasharray="4 4"/>'
                   f'<text x="{right}" y="{y(target) - 6:.1f}" text-anchor="end" fill="#52514e">target: under {target:g}%</text>')
    points = " ".join(f"{x(i):.1f},{y(v):.1f}" for i, v in enumerate(values))
    out.append(f'<polyline points="{points}" fill="none" stroke="#2a78d6" stroke-width="2"/>')
    for i, (v, size) in enumerate(zip(values, sizes)):
        out.append(f'<circle cx="{x(i):.1f}" cy="{y(v):.1f}" r="5" fill="#2a78d6" stroke="#fcfcfb" stroke-width="2"/>'
                   f'<text x="{x(i):.1f}" y="{y(v) - 11:.1f}" text-anchor="middle" fill="#0b0b0b">{v:.1f}%</text>'
                   f'<text x="{x(i):.1f}" y="{bottom + 18}" text-anchor="middle" fill="#898781">{size}</text>')
    out.append(f'<text x="{(left + right) / 2}" y="{bottom + 40}" text-anchor="middle" fill="#52514e">{axis}</text>')
    return "".join(out)


def main():
    rows = load_rows(ROOT / "data" / "messages.csv")
    texts = [anonymize(r["text"]) for r in rows]
    y = [int(r["label"] == "spam") for r in rows]
    groups = [r["group_id"] or r["id"] for r in rows]
    results = []
    for features in FEATURES:
        results.append(measure(features, texts, y, groups))
        print(f"{features}: {results[-1]}", flush=True)
    sizes = [round((16 + 16 * n) / 1024) for n in FEATURES]
    chart("size-vs-accuracy", results, sizes, "model size on the phone (KB)")

    results, counts = learning_curve(np.array(texts, dtype=object), np.array(y), np.array(groups))
    chart("data-vs-accuracy", results, [f"{n:,}" for n in counts], "messages used for training")


def learning_curve(texts, y, groups):
    """אימון על חלק מההודעות, בדיקה תמיד על אותן הודעות שלא נראו."""
    folds = list(StratifiedGroupKFold(5, shuffle=True, random_state=0).split(texts, y, groups))
    results, counts = [], []
    for share in (0.125, 0.25, 0.5, 1.0):
        proba, used = np.zeros(len(y)), 0
        for i, (train, held) in enumerate(folds):
            names = np.unique(groups[train])
            np.random.default_rng(i).shuffle(names)
            keep = train[np.isin(groups[train], names[:int(len(names) * share)])]
            used += len(keep)
            proba[held] = build(30000).fit(texts[keep], y[keep]).predict_proba(texts[held])[:, 1]
        flagged = proba >= THRESHOLD
        results.append((100 * flagged[y == 1].mean(), 100 * flagged[y == 0].mean()))
        counts.append(round(used / len(folds), -2).__int__())
        print(f"{counts[-1]}: {results[-1]}", flush=True)
    return results, counts


def chart(name, results, labels, axis):
    caught, wrong = zip(*results)
    floor = 5 * int(min(caught) // 5 - 1)
    ceiling = max(2, int(max(wrong)) + 1)
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
           f'font-family="system-ui, Segoe UI, sans-serif" font-size="12">'
           f'<rect width="{W}" height="{H}" rx="8" fill="#fcfcfb"/>'
           + panel(0, "Spam caught", caught, labels, floor, 100, range(floor, 101, 5), axis)
           + panel(384, "Legitimate messages flagged as spam", wrong, labels, 0, ceiling,
                   range(0, ceiling + 1), axis, target=1)
           + "</svg>")
    path = Path(ROOT / "docs" / f"{name}.svg")
    path.parent.mkdir(exist_ok=True)
    path.write_text(svg, encoding="utf-8")
    print(path)


if __name__ == "__main__":
    main()
