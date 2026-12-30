import SwiftUI

@main
struct SmsFilterApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var text = ""
    @State private var classifier = ModelStore.load()
    @State private var status = ""
    @State private var updating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("בדיקת הודעה").font(.title2)
            TextEditor(text: $text)
                .frame(height: 180)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.gray))
            if !text.isEmpty, let classifier {
                let p = classifier.probability(text)
                Text(p >= classifier.threshold ? "חשודה: תעבור לזבל" : "תעבור כרגיל").font(.headline)
                Text("ציון ספאם: \(Int(p * 100))%")
            }
            Text("המסנן יכול לטעות. גם הודעה שעברה לא בהכרח בטוחה.").font(.footnote)
            Spacer()
            Button(updating ? "מוריד..." : "עדכון מודל") { Task { await update() } }
                .buttonStyle(.borderedProminent)
                .disabled(updating)
            Text(status).font(.footnote)
        }
        .padding()
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// רק מוריד. שום הודעה לא נשלחת
    private func update() async {
        updating = true
        defer { updating = false }
        guard let destination = ModelStore.downloaded else {
            status = "ההתקנה הזו לא תומכת בעדכון (אין אזור משותף)."
            return
        }
        do {
            let request = URLRequest(url: ModelStore.updateURL, cachePolicy: .reloadIgnoringLocalCacheData)
            let (file, response) = try await URLSession.shared.download(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, Classifier(url: file) != nil else {
                status = "הקובץ שהתקבל לא תקין. נשארים עם המודל הקודם."
                return
            }
            try Data(contentsOf: file).write(to: destination, options: .atomic)
            classifier = ModelStore.load()
            status = "המודל עודכן."
        } catch {
            status = "העדכון נכשל: \(error.localizedDescription)"
        }
    }
}
