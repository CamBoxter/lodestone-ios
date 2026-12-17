// iPhone apps can't replace themselves: the app says when a new version is out, and SideStore
// installs it from Lodestone's source.
import Foundation

enum Updates {
    static let latest = URL(string: "https://api.github.com/repos/CamBoxter/lodestone-ios/releases/latest")!

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    /// The newer version's number, if there is one.
    static func check() async -> String? {
        var r = URLRequest(url: latest, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: r),
              let v = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = v["tag_name"] as? String else { return nil }
        let newest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return newer(newest, than: current) ? newest : nil
    }

    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let (p, q) = (i < x.count ? x[i] : 0, i < y.count ? y[i] : 0)
            if p != q { return p > q }
        }
        return false
    }
}
