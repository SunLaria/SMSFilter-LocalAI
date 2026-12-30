import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "data"))
from anonymize import anonymize


class AnonymizeTest(unittest.TestCase):
    def test_phones(self):
        for phone in ["050-1234567", "0501234567", "+972 50 123 4567", "03-1234567"]:
            self.assertEqual(anonymize(f"התקשרו {phone} היום"), "התקשרו <PHONE> היום")

    def test_url_keeps_only_domain(self):
        self.assertEqual(anonymize("לחצו https://Example.com/u/abc?id=9"), "לחצו <URL:example.com>")
        self.assertEqual(anonymize("כנסו ל-bit.ly/3xYz"), "כנסו ל-<URL:bit.ly>")

    def test_email_and_long_numbers(self):
        self.assertEqual(anonymize("a.b@example.com ת.ז 123456782"), "<EMAIL> ת.ז XX")
        self.assertEqual(anonymize("כרטיס המסתיים ב-4321"), "כרטיס המסתיים ב-XX")
        self.assertEqual(anonymize("חשבונך המסתיים בספרות 0851"), "חשבונך המסתיים בספרות XX")

    def test_codes_and_references(self):
        self.assertEqual(anonymize("קוד האימות שלך הוא 4821"), "קוד האימות שלך הוא XX")
        self.assertEqual(anonymize("אסמכתא: AB-7731. מספר הזמנה 993"), "אסמכתא: XX. מספר הזמנה XX")
        self.assertEqual(anonymize("באישור עד 100,000 ₪"), "באישור עד 100,000 ₪")

    def test_keeps_amounts_and_is_stable(self):
        text = "חוב של 1,500 ש\"ח עד 2026"
        self.assertEqual(anonymize(text), text)
        once = anonymize("050-1234567 https://example.com/x")
        self.assertEqual(anonymize(once), once)


if __name__ == "__main__":
    unittest.main()
