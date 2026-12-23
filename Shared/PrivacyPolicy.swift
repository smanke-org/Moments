import SwiftUI

/// The bundled PRIVACY.md, so the app and the web page never differ.
enum PrivacyPolicy {
    struct Part: Identifiable { let id: Int, heading: String?, text: String }

    static let parts: [Part] = {
        guard let url = Bundle.main.url(forResource: "PRIVACY", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n## ").enumerated().map { index, part in
            let lines = part.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let body = lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return Part(id: index, heading: index == 0 ? nil : String(lines[0]), text: body)
        }
    }()
}

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(PrivacyPolicy.parts) { part in
                    VStack(alignment: .leading, spacing: 6) {
                        if let heading = part.heading { Text(heading).font(.headline) }
                        Text((try? AttributedString(markdown: part.text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(part.text))
                    }
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Privacy Policy")
    }
}

enum WeatherCredit {
    static let mark = "\u{F8FF} Weather"
    static let url = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!
}
