import Foundation

/// לאיזו תיקייה הודעה הולכת. המודל מחליט אם זה ספאם, וכללים מחליטים על התיקייה.
enum Folder: Equatable {
    case inbox, junk
    case offers, coupons, promotions
    case finance, orders, reminders, health, government

    static func route(_ text: String, isSpam: Bool) -> Folder {
        func has(_ words: String) -> Bool { text.range(of: words, options: .regularExpression) != nil }
        if isSpam {
            // סימני הונאה גוברים על "להסרה", כדי שהונאה לא תגיע לקידומים
            let scam = has("אימות זהות|ייחסם|נחסם|הכרטיס שלך|חשבונך|לתשלום|חוב|קנס|חבילתך|זכית|פרטי אשראי")
            if scam || !has("להסרה|להסר|הסר") { return .junk }
            if has("קופון|שובר|קוד הנחה") { return .coupons }
            if has("מבצע|הנחה|%") { return .offers }
            return .promotions
        }
        // חירום וקודי אימות נשארים ברשימה הראשית
        if has("חמ\"ל|חמ״ל|אזעקה|פיקוד העורף|קוד (ה)?אימות|קוד חד|הקוד שלך") { return .inbox }
        if has("כללית|מכבי|מאוחדת|קופת חולים|מרפא|רופא") { return .health }
        if has("משלוח|חבילה|ההזמנה|הזמנתך|איסוף|לוקר") { return .orders }
        if has("בנק|אשראי|העברה|קבלה|חשבונית|עסקה בסך|תשלום") { return .finance }
        if has("תזכורת|התור שלך") { return .reminders }
        if has("עיריית|העירייה|ביטוח לאומי|משרד ה|קלפי") { return .government }
        return .inbox
    }
}
