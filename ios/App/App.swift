import CryptoKit
import SwiftUI

@main
struct SmsFilterApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

private struct Remote: Decodable { let sha256: String; let date: String }

private enum UpdateState {
    case checking, current, available, downloading, offline, unsupported

    var title: String {
        switch self {
        case .checking: return "בודק עדכונים..."
        case .current: return "המודל מעודכן"
        case .available: return "יש עדכון חדש"
        case .downloading: return "מוריד..."
        case .offline: return "אין חיבור. נסו שוב"
        case .unsupported: return "ההתקנה הזו לא תומכת בעדכון"
        }
    }

    var icon: String {
        switch self {
        case .current: return "checkmark"
        case .available: return "arrow.down"
        case .unsupported: return "exclamationmark"
        default: return "arrow.clockwise"
        }
    }
}

struct ContentView: View {
    @State private var state = UpdateState.checking
    @AppStorage("modelDate") private var modelDate = ""
    @Environment(\.scenePhase) private var phase
    @State private var choosing = UserDefaults.standard.bool(forKey: "showSettings")

    private static let versionURL = ModelStore.updateURL.deletingLastPathComponent().appendingPathComponent("version.json")

    @State private var settings = ModelStore.settings()

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 6) {
                Text("חוסם ספאם").font(.system(size: 36, weight: .bold, design: .rounded))
                Text("ההודעות נבדקות בטלפון ולא יוצאות ממנו").font(.subheadline).opacity(0.7)
            }
            .padding(.top, 24)
            Spacer()
            Button { Task { await tapped() } } label: {
                ZStack {
                    Circle().fill(Color.white.opacity(0.08)).frame(width: 236, height: 236)
                    Circle()
                        .fill(LinearGradient(colors: state == .available ? [.orange, .pink] : [Color(red: 0.31, green: 0.64, blue: 1), Color(red: 0.36, green: 0.3, blue: 0.95)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 188, height: 188)
                        .shadow(color: .blue.opacity(0.5), radius: 30, y: 12)
                    if state == .downloading || state == .checking {
                        ProgressView().tint(.white).scaleEffect(2)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: state.icon).font(.system(size: 52, weight: .bold))
                            Text(state == .available ? "עדכן" : "בדוק עדכון").font(.headline)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(state == .downloading || state == .checking)
            VStack(spacing: 6) {
                Text(state.title).font(.title3.weight(.semibold))
                Text(modelDate.isEmpty ? "מודל מובנה באפליקציה" : "עדכון אחרון: \(modelDate)")
                    .font(.footnote).opacity(0.65)
            }
            Spacer()
            VStack(spacing: 10) {
                Button { allToJunk() } label: {
                    Label(settings.sort ? "שלח את כל הספאם ישר לזבל" : "כל הספאם הולך ישר לזבל",
                          systemImage: settings.sort ? "trash" : "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(settings.sort ? Color.red.opacity(0.75) : Color.green.opacity(0.35),
                                    in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                Button { choosing = true } label: {
                    Label("לאן לשלוח הודעות", systemImage: "tray.full.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                Button { openMessageSettings() } label: {
                    Label("הגדרות הודעות", systemImage: "gearshape.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                Text("שם בוחרים: סינון הודעות טקסט ← חוסם ספאם").font(.caption).opacity(0.6)
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.09, blue: 0.2), Color(red: 0.09, green: 0.16, blue: 0.36)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .environment(\.layoutDirection, .rightToLeft)
        .sheet(isPresented: $choosing, onDismiss: { settings = ModelStore.settings() }) { DestinationsView().environment(\.layoutDirection, .rightToLeft) }
        .task { await check() }
        .onChange(of: phase) { newPhase in
            if newPhase == .active { Task { await check() } }
        }
    }

    /// ברירת המחדל: בלי תיקיות, כל מה שהמודל מסמן כספאם הולך לזבל
    private func allToJunk() {
        guard let url = ModelStore.shared("settings.json"),
              let data = try? JSONEncoder().encode(FilterSettings()) else { return }
        try? data.write(to: url, options: .atomic)
        settings = ModelStore.settings()
    }

    private func tapped() async {
        if state == .available { await update() } else { await check() }
    }

    private func fetch(_ url: URL) async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func activeModel() -> Data? {
        if let url = ModelStore.downloaded, Classifier(url: url) != nil { return try? Data(contentsOf: url) }
        return Bundle.main.url(forResource: "model", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }
    }

    /// רק מוריד. שום הודעה לא נשלחת
    private func check() async {
        guard state != .downloading else { return }
        state = .checking
        do {
            let remote = try JSONDecoder().decode(Remote.self, from: try await fetch(Self.versionURL))
            if activeModel().map(Self.sha256) == remote.sha256 {
                state = .current
            } else {
                state = ModelStore.downloaded == nil ? .unsupported : .available
            }
        } catch {
            state = .offline
        }
    }

    private func update() async {
        guard let destination = ModelStore.downloaded else { state = .unsupported; return }
        state = .downloading
        do {
            let remote = try JSONDecoder().decode(Remote.self, from: try await fetch(Self.versionURL))
            let data = try await fetch(ModelStore.updateURL)
            // הקובץ חייב להתאים לגרסה שפורסמה
            guard Self.sha256(data) == remote.sha256 else { throw URLError(.cannotDecodeContentData) }
            try data.write(to: destination, options: .atomic)
            modelDate = remote.date
            state = .current
        } catch {
            state = .offline
        }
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
}

private struct DestinationsView: View {
    @State private var settings = ModelStore.settings()
    @Environment(\.dismiss) private var dismiss
    private let available = ModelStore.shared("settings.json") != nil

    private let folders: [(Folder, String)] = [
        (.coupons, "שוברי הנחה"), (.offers, "מבצעים"), (.promotions, "פרסומות אחרות"),
        (.finance, "פיננסים"), (.orders, "הזמנות ומשלוחים"), (.reminders, "תזכורות"),
        (.health, "בריאות"), (.government, "שירות ציבורי"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                if !available {
                    Text("ההתקנה הזו לא תומכת בשינוי ההגדרות (אין אזור משותף). כל הספאם נשלח לזבל.")
                        .foregroundStyle(.orange)
                }
                Section {
                    Toggle("מיון לתיקיות", isOn: $settings.sort)
                } footer: {
                    Text("כבוי: כל הספאם לזבל, וכל השאר בתיבה הרגילה")
                }
                if settings.sort {
                    Section {
                        ForEach(folders, id: \.0) { folder, name in
                            Toggle(name, isOn: Binding(
                                get: { settings.junk.contains(folder.rawValue) },
                                set: { on in
                                    if on { settings.junk.insert(folder.rawValue) } else { settings.junk.remove(folder.rawValue) }
                                }))
                        }
                    } header: {
                        Text("לשלוח לזבל")
                    } footer: {
                        Text("תיקייה שמסומנת לא תופיע, וההודעות שלה יגיעו לזבל בלי התראה. זה כולל הודעות אמיתיות, למשל מהבנק")
                    }
                }
            }
            .disabled(!available)
            .navigationTitle("לאן לשלוח")
            .toolbar { Button("סגור") { dismiss() } }
        }
        .onChange(of: settings) { new in
            guard let url = ModelStore.shared("settings.json"), let data = try? JSONEncoder().encode(new) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
}
