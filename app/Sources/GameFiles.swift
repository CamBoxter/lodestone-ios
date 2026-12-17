// The game files Horizon plays with, made by Lodestone on a computer from the player's own
// Minecraft and sent over Wi-Fi (Settings > iPhone > Send to iPhone there).
// Protocol 1: GET /lodestone/manifest and /lodestone/file/<index>, with X-Lodestone-Code.
import Foundation

enum Folders {
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    /// Horizon's prepared resources.
    static var resources: URL { documents.appendingPathComponent("Horizon/resources", isDirectory: true) }
    /// Worlds, options, resource packs, screenshots, logs.
    static var game: URL { documents.appendingPathComponent("Horizon/game", isDirectory: true) }
    /// What the files are, as the computer said.
    static var info: URL { documents.appendingPathComponent("Horizon/resources.json") }
}

struct FilesInfo: Codable {
    var minecraft: String
    var horizon: String
    var schema: Int?
    var outputVersion: Int?
    var total: Int64
}

@MainActor
final class Receiver: ObservableObject {
    @Published var progress: Double = 0
    @Published var status = ""
    @Published var busy = false
    @Published var error: String?
    private var task: Task<Void, Never>?

    static func installed() -> FilesInfo? {
        guard let d = try? Data(contentsOf: Folders.info) else { return nil }
        return try? JSONDecoder().decode(FilesInfo.self, from: d)
    }

    func start(address: String, code: String, done: @escaping () -> Void) {
        let host = address.trimmingCharacters(in: .whitespaces)
        let code = code.filter(\.isNumber)
        guard let base = URL(string: "http://\(host)"), !host.isEmpty else { error = "Enter the computer's address as Lodestone shows it."; return }
        busy = true
        error = nil
        progress = 0
        status = "Connecting…"
        task = Task {
            do {
                try await receive(base: base, code: code)
                done()
            } catch is CancellationError {
                status = ""
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            busy = false
        }
    }

    func cancel() { task?.cancel() }

    private func get(_ base: URL, _ path: String, code: String) -> URLRequest {
        var r = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 30)
        r.setValue(code, forHTTPHeaderField: "X-Lodestone-Code")
        return r
    }

    private func receive(base: URL, code: String) async throws {
        let (data, response) = try await URLSession.shared.data(for: get(base, "lodestone/manifest", code: code))
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 403: throw SignInError.message("That code isn't right. Check the code Lodestone shows.")
        default: throw SignInError.message("That computer didn't answer like Lodestone.")
        }
        guard let m = try JSONSerialization.jsonObject(with: data) as? [String: Any], (m["protocol"] as? Int) == 1,
              let files = m["files"] as? [[String: Any]] else {
            throw SignInError.message("This Lodestone is too new or too old for this app. Update both.")
        }
        let total = (m["total"] as? NSNumber)?.int64Value ?? 1
        let fm = FileManager.default
        // Into a folder of its own first, so a stopped transfer leaves the old files as they were.
        let incoming = Folders.documents.appendingPathComponent("Horizon/incoming", isDirectory: true)
        try? fm.removeItem(at: incoming)
        try fm.createDirectory(at: incoming, withIntermediateDirectories: true)
        var done: Int64 = 0
        for (i, f) in files.enumerated() {
            try Task.checkCancellation()
            guard let path = f["path"] as? String, !path.hasPrefix("/"), !path.split(separator: "/").contains("..") else {
                throw SignInError.message("The computer sent a file name that isn't allowed.")
            }
            let size = (f["size"] as? NSNumber)?.int64Value ?? 0
            status = "Getting \(path.split(separator: "/").last.map(String.init) ?? path)"
            let (tmp, r) = try await URLSession.shared.download(for: get(base, "lodestone/file/\(i)", code: code))
            guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw SignInError.message("The computer stopped sending.") }
            let got = ((try? fm.attributesOfItem(atPath: tmp.path))?[.size] as? NSNumber)?.int64Value ?? -1
            guard got == size else { throw SignInError.message("A file arrived damaged. Try again.") }
            let to = incoming.appendingPathComponent(path)
            try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: tmp, to: to)
            done += size
            progress = Double(done) / Double(max(total, 1))
        }
        try? fm.removeItem(at: Folders.resources)
        try fm.createDirectory(at: Folders.resources.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: incoming, to: Folders.resources)
        let info = FilesInfo(minecraft: m["minecraft"] as? String ?? "?", horizon: m["horizon"] as? String ?? "?",
                             schema: m["schema"] as? Int, outputVersion: m["output_version"] as? Int, total: total)
        try JSONEncoder().encode(info).write(to: Folders.info)
        // Nothing here is backed up to iCloud: it comes from the computer again.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var res = Folders.resources
        try? res.setResourceValues(values)
        status = "Done"
    }
}
