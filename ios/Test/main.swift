import Foundation

struct Vector: Decodable { let text: String; let clean: String; let p: Double }

let arguments = CommandLine.arguments
guard let classifier = Classifier(url: URL(fileURLWithPath: arguments[1])) else { fatalError("bad model") }
let vectors = try JSONDecoder().decode([Vector].self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
var failures = 0
for vector in vectors {
    let clean = Classifier.anonymize(vector.text)
    let p = classifier.probability(vector.text)
    if clean != vector.clean || abs(p - vector.p) > 0.001 {
        failures += 1
        print("MISMATCH \(vector.text)\n  swift \(p) \(clean)\n  python \(vector.p) \(vector.clean)")
    }
}
print("\(vectors.count - failures)/\(vectors.count) match Python")
let folders: [(String, Bool, Folder)] = [
    ("זכית בפרס! להסרה השב הסר", true, .junk),
    ("מבצע! הנחה על הכל. להסרה השב הסר", true, .offers),
    ("שובר מתנה מחכה לך. להסרה השב הסר", true, .coupons),
    ("מסיבה הלילה. להסרה השב הסר", true, .promotions),
    ("הלוואה מיידית", true, .junk),
    ("קוד האימות שלך לבנק הוא XX", false, .inbox),
    ("בוצעה העברה מחשבונך, בנק לאומי", false, .finance),
    ("החבילה שלך מחכה בלוקר", false, .orders),
    ("תזכורת: התור שלך במכבי מחר", false, .health),
    ("תזכורת למוסך מחר", false, .reminders),
    ("עדכון מהחמ״ל: נשמעה אזעקה", false, .inbox),
    ("אמא אני בדרך", false, .inbox),
]
for (text, spam, expected) in folders where Folder.route(text, isSpam: spam) != expected {
    failures += 1
    print("FOLDER \(text): \(Folder.route(text, isSpam: spam)), expected \(expected)")
}
let off = FilterSettings()
let banking = FilterSettings(sort: true, junk: ["finance"])
let decisions: [(String, Bool, FilterSettings, Folder)] = [
    ("מבצע! הנחה על הכל. להסרה השב הסר", true, off, .junk),
    ("בוצעה העברה מחשבונך, בנק לאומי", false, off, .inbox),
    ("בוצעה העברה מחשבונך, בנק לאומי", false, banking, .junk),
    ("מבצע! הנחה על הכל. להסרה השב הסר", true, banking, .offers),
    ("אמא אני בדרך", false, banking, .inbox),
]
for (text, spam, settings, expected) in decisions where Folder.decide(text, isSpam: spam, settings: settings) != expected {
    failures += 1
    print("DECIDE \(text): expected \(expected)")
}
exit(failures == 0 ? 0 : 1)
