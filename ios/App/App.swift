import SwiftUI

@main
struct SmsFilterApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("בדיקת הודעה").font(.title2)
            TextEditor(text: $text)
                .frame(height: 180)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.gray))
            if !text.isEmpty, let classifier = Classifier.bundled {
                let p = classifier.probability(text)
                Text(p >= classifier.threshold ? "חשודה: תעבור לזבל" : "תעבור כרגיל").font(.headline)
                Text("ציון ספאם: \(Int(p * 100))%")
            }
            Text("המסנן יכול לטעות. גם הודעה שעברה לא בהכרח בטוחה.").font(.footnote)
            Spacer()
        }
        .padding()
        .environment(\.layoutDirection, .rightToLeft)
    }
}
