import Foundation

/// המודל שהורד נשמר באזור משותף לאפליקציה ולתוסף. התוסף רק קורא ממנו.
enum ModelStore {
    static let updateURL = URL(string: "https://raw.githubusercontent.com/SunLaria/SMSFilter-LocalAI/main/ios/Shared/model.bin")!

    /// SideStore משנה את שם הקבוצה בחתימה, ורושם את השם החדש ב-ALTAppGroups
    static var downloaded: URL? { shared("model.bin") }

    static func shared(_ name: String) -> URL? {
        let renamed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        return (renamed + ["group.com.hebsmsfilter.app"]).lazy
            .compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
            .first?.appendingPathComponent(name)
    }

    /// ההגדרות שהאפליקציה כותבת והתוסף קורא. בלי אזור משותף: ברירת המחדל
    static func settings() -> FilterSettings {
        guard let url = shared("settings.json"), let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(FilterSettings.self, from: data) else { return FilterSettings() }
        return settings
    }

    /// המודל שהורד, ואם אין או שהוא פגום: המודל שנבנה עם האפליקציה
    static func load() -> Classifier? {
        if let url = downloaded, let classifier = Classifier(url: url) { return classifier }
        return Bundle.main.url(forResource: "model", withExtension: "bin").flatMap(Classifier.init(url:))
    }
}
