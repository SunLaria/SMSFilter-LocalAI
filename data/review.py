"""חלון לתיוג ידני של קבוצת הבדיקה. נשמר ב-data/test.csv, שלא עולה ל-GitHub.

    python data/review.py
"""
import json
import random
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer

from anonymize import CLEAN, DATA, read, write

TEST = DATA / "test.csv"
PORT = 8765
HOSTS = {f"127.0.0.1:{PORT}", f"localhost:{PORT}"}
COUNT = 40

PAGE = """<!doctype html>
<html lang="he" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>בדיקת הודעות</title>
<style>
 body{font-family:system-ui,sans-serif;background:#f2f2f5;color:#111;margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;overflow:hidden}
 #card{width:min(380px,88vw);height:440px;background:#fff;border-radius:20px;box-shadow:0 10px 30px #0002;padding:24px;box-sizing:border-box;display:flex;transition:transform .25s,opacity .25s}
 #text{margin:auto;max-height:100%;overflow:auto;font-size:1.15rem;line-height:1.7;overflow-wrap:anywhere}
 #card.spam{transform:translateX(120%) rotate(14deg);opacity:0}
 #card.ham{transform:translateX(-120%) rotate(-14deg);opacity:0}
 #card.skip{transform:translateY(-40%);opacity:0}
 #buttons{display:flex;gap:28px;margin-top:28px;align-items:center}
 button{width:84px;height:84px;border-radius:50%;border:0;background:#fff;box-shadow:0 4px 14px #0002;font:inherit;font-size:.95rem;cursor:pointer}
 button b{display:block;font-size:2rem}
 button:active{transform:scale(.92)}
 [value=spam]{color:#c62828} [value=ham]{color:#2e7d32} [value=""]{width:60px;height:60px;color:#666;font-size:.8rem}
</style>
<h3 id="count"></h3><div id="card"><div id="text"></div></div>
<div id="buttons"><button value="spam"><b>✗</b>ספאם</button><button value="">דלג</button><button value="ham"><b>✓</b>תקינה</button></div>
<script>
let items = [], i = 0, busy = false;
const $ = id => document.getElementById(id);
function show() {
  const done = i >= items.length;
  $("count").textContent = done ? "סיימת, תודה" : `${i + 1} מתוך ${items.length}`;
  $("text").textContent = done ? "אפשר לסגור את החלון." : items[i].text;
  $("card").className = "";
  $("buttons").hidden = done;
}
async function answer(label) {
  if (busy || i >= items.length) return;
  busy = true;
  if (label) {
    const r = await fetch("/save", {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify({id: items[i].id, label})});
    if (!r.ok) { alert("השמירה נכשלה"); busy = false; return; }
  }
  $("card").className = label || "skip";
  setTimeout(() => { i++; busy = false; show(); }, 250);
}
for (const b of document.querySelectorAll("button")) b.onclick = () => answer(b.value);
document.onkeydown = e => { const label = {ArrowRight: "spam", ArrowLeft: "ham", ArrowUp: ""}[e.key]; if (label !== undefined) answer(label); };
fetch("/items").then(r => r.json()).then(data => { items = data; show(); });
</script>"""


def sample():
    """חצי מההודעות ש-Claude תייג כתקינות וחצי כספאם, אחת מכל קבוצה, בסדר אקראי."""
    done = {r["group_id"] for r in read(TEST)}
    rows = read(CLEAN)
    random.shuffle(rows)
    picked = []
    for label in ("ham", "spam"):
        count = 0
        for r in rows:
            if count == COUNT // 2:
                break
            if r["label"] == label and r["group_id"] and r["group_id"] not in done:
                done.add(r["group_id"])
                picked.append(r)
                count += 1
    random.shuffle(picked)
    return picked


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body, kind="application/json"):
        self.send_response(status)
        self.send_header("Content-Type", f"{kind}; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.headers["Host"] not in HOSTS:
            return self.reply(403, b"{}")
        if self.path == "/items":
            items = [{"id": r["id"], "text": r["text"]} for r in self.server.items.values()]
            return self.reply(200, json.dumps(items).encode())
        self.reply(200, PAGE.encode(), "text/html")

    def do_POST(self):
        if self.headers["Host"] not in HOSTS or self.headers["Content-Type"] != "application/json":
            return self.reply(403, b"{}")
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        row = self.server.items.get(data["id"])
        if not row or data["label"] not in ("spam", "ham"):
            return self.reply(400, b"{}")
        rows = [r for r in read(TEST) if r["id"] != row["id"]]
        write(TEST, rows + [{**row, "label": data["label"], "source": "hand"}])
        self.reply(200, b"{}")

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    server = HTTPServer(("127.0.0.1", PORT), Handler)
    server.items = {r["id"]: r for r in sample()}
    webbrowser.open(f"http://127.0.0.1:{PORT}")
    server.serve_forever()
