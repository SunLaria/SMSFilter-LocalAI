import SwiftUI

@main
struct SmsFilterApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                Text("מסנן SMS - ניסוי").font(.title2)
                Text("מפעילים בהגדרות, תחת הודעות, את הסינון של שולחים לא מוכרים ובוחרים באפליקציה הזו.")
                Text("בניסוי: הודעה עם המילה \"בדיקה\" עוברת לזבל.")
            }
            .multilineTextAlignment(.center)
            .padding()
            .environment(\.layoutDirection, .rightToLeft)
        }
    }
}
