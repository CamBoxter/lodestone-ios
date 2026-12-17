// Starting Horizon inside the app, with the command line its Launch API describes
// (github.com/horizon-rust/horizon, docs/api/launch.md).
import Foundation

enum Horizon {
    /// The session goes to the game in a file it reads once and deletes (owner-only, under two
    /// minutes old), never on the command line.
    static func writeSession(_ s: Session) throws -> URL {
        let dir = Folders.game.appendingPathComponent("sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("session-\(UUID().uuidString).json")
        let json: [String: Any] = ["name": s.profile.name, "uuid": s.profile.uuid, "access_token": s.accessToken, "user_type": "msa"]
        let data = try JSONSerialization.data(withJSONObject: json)
        guard FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw SignInError.message("Couldn't hand your sign-in to the game.")
        }
        return file
    }

    /// Plays until the game ends. Call on the main thread: the game's window joins the app's.
    @MainActor
    static func play(_ session: Session) throws {
        try FileManager.default.createDirectory(at: Folders.game, withIntermediateDirectories: true)
        let sessionFile = try writeSession(session)
        let args = [
            "horizon-client",
            "--resources", Folders.resources.path,
            "--game-dir", Folders.game.path,
            "--home", Folders.game.path,
            "--session-file", sessionFile.path,
        ]
        // The controls go on top once the game's window is there (the call below doesn't return).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { ControlsWindow.show() }
        // The strings stay alive as long as the game: it runs until the app ends.
        var argv: [UnsafeMutablePointer<CChar>] = args.map { strdup($0)! }
        _ = argv.withUnsafeMutableBufferPointer { buf in
            lodestone_horizon_main(Int32(buf.count), buf.baseAddress!)
        }
    }
}
