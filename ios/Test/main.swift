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
exit(failures == 0 ? 0 : 1)
