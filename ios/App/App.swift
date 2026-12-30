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
            Button("פתיחת הגדרות ההודעות") { openMessageSettings() }
                .buttonStyle(.bordered)
            Text("שם: סינון הודעות טקסט ← SMS Filter").font(.footnote)
            Spacer()
            Button(updating ? "מוריד..." : "עדכון מודל") { Task { await update() } }
                .buttonStyle(.borderedProminent)
                .disabled(updating)
            Text(status).font(.footnote)
            Text(modelInfo).font(.footnote).foregroundColor(.secondary)
        }
        .padding()
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// איזה מודל פעיל כרגע
    private var modelInfo: String {
        guard classifier != nil else { return "לא נטען מודל, כל ההודעות עוברות" }
        guard let url = ModelStore.downloaded, Classifier(url: url) != nil,
              let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return "מודל פעיל: המובנה באפליקציה" }
        return "מודל פעיל: הורד ב-\(date.formatted(date: .numeric, time: .shortened))"
    }

    /// קישור לא רשמי: אפל לא מציעה דרך לפתוח את הגדרות הסינון.
    /// להסיר לפני הפצה ב-TestFlight או בחנות
    private func openMessageSettings() {
        guard let messages = URL(string: "App-prefs:com.apple.MobileSMS"),
              let fallback = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(messages) { opened in
            if !opened { UIApplication.shared.open(fallback) }
        }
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
