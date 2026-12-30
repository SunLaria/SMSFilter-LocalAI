import Foundation

/// אותו חישוב כמו model/train.py. כל שינוי כאן או ב-anonymize.py חייב להיעשות בשניהם.
struct Classifier {
    private let data: Data
    private let count: Int
    let threshold: Double
    private let intercept: Double

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped), data.count >= 16,
              data.prefix(4) == Data("SMS1".utf8) else { return nil }
        self.data = data
        count = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })
        guard data.count == 16 + count * 16 else { return nil }
        threshold = Double(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 8, as: Float32.self) })
        intercept = Double(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 12, as: Float32.self) })
    }

    func isSpam(_ text: String) -> Bool { probability(text) >= threshold }

    func probability(_ text: String) -> Double {
        var counts: [Int: Double] = [:]
        let clean = Classifier.anonymize(text).lowercased()
        data.withUnsafeBytes { buffer in
            for word in clean.split(whereSeparator: { $0.isWhitespace }) {
                let scalars = Array((" " + word + " ").unicodeScalars)
                for n in 2...4 {
                    // כמו char_wb: מילה קצרה מ-n נספרת פעם אחת
                    var start = 0
                    repeat {
                        var hash: UInt64 = 0xCBF29CE484222325
                        for scalar in scalars[start..<min(start + n, scalars.count)] {
                            for byte in String(scalar).utf8 {
                                hash = (hash ^ UInt64(byte)) &* 0x100000001B3
                            }
                        }
                        if let index = find(hash, in: buffer) { counts[index, default: 0] += 1 }
                        start += 1
                    } while start + n <= scalars.count
                    if scalars.count <= n { break }
                }
            }
        }
        var norm = 0.0, dot = 0.0
        data.withUnsafeBytes { buffer in
            for (index, tf) in counts {
                let idf = Double(buffer.loadUnaligned(fromByteOffset: 16 + count * 8 + index * 4, as: Float32.self))
                let weight = Double(buffer.loadUnaligned(fromByteOffset: 16 + count * 12 + index * 4, as: Float32.self))
                let value = tf * idf
                norm += value * value
                dot += value * weight
            }
        }
        let z = intercept + (norm > 0 ? dot / norm.squareRoot() : 0)
        return 1 / (1 + exp(-z))
    }

    private func find(_ hash: UInt64, in buffer: UnsafeRawBufferPointer) -> Int? {
        var low = 0, high = count - 1
        while low <= high {
            let mid = (low + high) / 2
            let value = buffer.loadUnaligned(fromByteOffset: 16 + mid * 8, as: UInt64.self)
            if value == hash { return mid }
            if value < hash { low = mid + 1 } else { high = mid - 1 }
        }
        return nil
    }

    // MARK: - אנונימיזציה (כמו data/anonymize.py)

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let email = regex(#"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#)
    private static let link = regex(#"<URL:[^>]*>|(?:https?://|www\.)[^\s<>"']+|(?<![a-z0-9])(?:[a-z0-9][a-z0-9-]*\.)+(?:com|net|org|info|co\.il|org\.il|gov\.il|ly|me|io|xyz|top|link)\b(?:/[^\s<>"']*)?"#, [.caseInsensitive])
    private static let phone = regex(#"(?<!\d)(?:\+?972[-\s]?|0)(?:[23489]|[57]\d)(?:[-\s]?\d){7}(?!\d)"#)
    private static let code = regex(#"((?:קוד|אסמכת[אה]|אישור|סידורי|הזמנה|משלוח)[^\d\n<.!?]{0,20}?)(?<![A-Za-z0-9])(?=[A-Za-z-]*\d)[A-Za-z0-9-]{3,}(?![A-Za-z0-9]|[,.]\d|\s*(?:₪|ש"ח|ש״ח))"#)
    private static let number = regex(#"(<[^>]*>)|\d+(?:[-,.:/]\d+)*"#)

    private static func replace(_ regex: NSRegularExpression, in text: String,
                                with transform: (NSTextCheckingResult, NSString) -> String) -> String {
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            result += transform(match, source)
            last = match.range.location + match.range.length
        }
        return result + source.substring(from: last)
    }

    static func anonymize(_ raw: String) -> String {
        var text = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        text = replace(email, in: text) { _, _ in "<EMAIL>" }
        text = replace(link, in: text) { match, source in
            var value = source.substring(with: match.range)
            if value.hasPrefix("<") { return value }
            if let scheme = value.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) {
                value.removeSubrange(scheme)
            }
            var host = String(value.prefix { !"/?#".contains($0) })
            while let end = host.last, ".,!:;)".contains(end) { host.removeLast() }
            host = host.lowercased()
            if let at = host.lastIndex(of: "@") { host = String(host[host.index(after: at)...]) }
            return "<URL:\(host)>"
        }
        text = replace(phone, in: text) { _, _ in "<PHONE>" }
        text = replace(code, in: text) { match, source in source.substring(with: match.range(at: 1)) + "XX" }
        return replace(number, in: text) { match, source in
            match.range(at: 1).location == NSNotFound ? "XX" : source.substring(with: match.range)
        }
    }
}

extension Classifier {
    static let bundled = Bundle.main.url(forResource: "model", withExtension: "bin").flatMap(Classifier.init(url:))
}
