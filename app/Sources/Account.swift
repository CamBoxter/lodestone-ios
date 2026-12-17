// Signing in with the Microsoft account that owns Minecraft: Java Edition, the same way Lodestone
// does on a computer: a code to enter at microsoft.com/link, then Xbox Live, then Minecraft.
import Foundation
import Security

struct Profile: Codable, Equatable {
    var name: String
    var uuid: String
}

/// A Minecraft session: what the game joins online servers with.
struct Session {
    var profile: Profile
    var accessToken: String
}

enum SignInError: LocalizedError {
    case message(String)
    case cancelled
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        case .cancelled: return "Sign-in was cancelled."
        }
    }
}

enum Microsoft {
    /// Lodestone's app registration with Microsoft (the same one the computer launcher uses).
    static let clientID = "421fba11-536b-42e7-bfd3-5cf8bc1c1dc1"
    static let scope = "XboxLive.signin offline_access"
    static let base = "https://login.microsoftonline.com/consumers/oauth2/v2.0"

    struct Code {
        var userCode: String
        var page: URL
        var deviceCode: String
        var interval: TimeInterval
        var expires: Date
    }

    static func post(_ url: String, form: [String: String]) async throws -> (Int, [String: Any]) {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        r.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&").data(using: .utf8)
        return try await send(r)
    }

    static func postJSON(_ url: String, _ body: [String: Any], token: String? = nil) async throws -> (Int, [String: Any]) {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(r)
    }

    static func send(_ r: URLRequest) async throws -> (Int, [String: Any]) {
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return (status, json)
    }

    /// Step 1: a code for the player to enter on Microsoft's page.
    static func code() async throws -> Code {
        let (status, v) = try await post("\(base)/devicecode", form: ["client_id": clientID, "scope": scope])
        guard status == 200, let user = v["user_code"] as? String, let device = v["device_code"] as? String,
              let page = (v["verification_uri"] as? String).flatMap(URL.init(string:)) else {
            throw SignInError.message("Microsoft didn't give a sign-in code (HTTP \(status)).")
        }
        let interval = (v["interval"] as? Double) ?? 5
        let expires = Date().addingTimeInterval((v["expires_in"] as? Double) ?? 900)
        return Code(userCode: user, page: page, deviceCode: device, interval: interval, expires: expires)
    }

    /// Step 2: waits until the player has signed in on Microsoft's page. Returns Microsoft's tokens.
    static func wait(for code: Code) async throws -> (access: String, refresh: String) {
        var interval = code.interval
        while Date() < code.expires {
            try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            try Task.checkCancellation()
            guard let (status, v) = try? await post("\(base)/token", form: [
                "client_id": clientID, "grant_type": "urn:ietf:params:oauth:grant-type:device_code", "device_code": code.deviceCode,
            ]) else { continue }
            switch v["error"] as? String {
            case "authorization_pending": continue
            case "slow_down": interval += 5
            case "authorization_declined", "access_denied": throw SignInError.cancelled
            case "expired_token": throw SignInError.message("The code expired. Try again.")
            case .some(let e): throw SignInError.message("Microsoft refused the sign-in (\(e)).")
            case .none:
                guard status == 200, let a = v["access_token"] as? String, let r = v["refresh_token"] as? String else {
                    throw SignInError.message("Microsoft sent an unexpected reply (HTTP \(status)).")
                }
                return (a, r)
            }
        }
        throw SignInError.message("The code expired. Try again.")
    }

    /// Renews Microsoft's tokens with the saved refresh token.
    static func refresh(_ token: String) async throws -> (access: String, refresh: String) {
        let (status, v) = try await post("\(base)/token", form: [
            "client_id": clientID, "grant_type": "refresh_token", "refresh_token": token, "scope": scope,
        ])
        guard status == 200, let a = v["access_token"] as? String else {
            throw SignInError.message("Your sign-in expired. Sign in again.")
        }
        return (a, (v["refresh_token"] as? String) ?? token)
    }

    /// Step 3: Xbox Live, then Minecraft, then the player's profile.
    static func minecraft(_ msAccess: String) async throws -> Session {
        let (s1, xbl) = try await postJSON("https://user.auth.xboxlive.com/user/authenticate", [
            "Properties": ["AuthMethod": "RPS", "SiteName": "user.auth.xboxlive.com", "RpsTicket": "d=\(msAccess)"],
            "RelyingParty": "http://auth.xboxlive.com", "TokenType": "JWT",
        ])
        guard s1 == 200, let xblToken = xbl["Token"] as? String else { throw SignInError.message("Xbox Live sign-in failed (HTTP \(s1)).") }
        let (s2, xsts) = try await postJSON("https://xsts.auth.xboxlive.com/xsts/authorize", [
            "Properties": ["SandboxId": "RETAIL", "UserTokens": [xblToken]],
            "RelyingParty": "rp://api.minecraftservices.com/", "TokenType": "JWT",
        ])
        guard s2 == 200, let xstsToken = xsts["Token"] as? String,
              let hash = (((xsts["DisplayClaims"] as? [String: Any])?["xui"] as? [[String: Any]])?.first?["uhs"]) as? String else {
            switch xsts["XErr"] as? Int {
            case 2148916233: throw SignInError.message("This Microsoft account has no Xbox profile yet. Create one at xbox.com, then try again.")
            case 2148916238: throw SignInError.message("This is a child account. An adult needs to add it to a Microsoft family first.")
            default: throw SignInError.message("Xbox Live refused the sign-in (HTTP \(s2)).")
            }
        }
        let (s3, mc) = try await postJSON("https://api.minecraftservices.com/authentication/login_with_xbox", ["identityToken": "XBL3.0 x=\(hash);\(xstsToken)"])
        guard s3 == 200, let token = mc["access_token"] as? String else {
            throw SignInError.message(s3 == 429 ? "Too many sign-ins in a short time. Wait a minute and try again." : "Minecraft sign-in failed (HTTP \(s3)).")
        }
        var r = URLRequest(url: URL(string: "https://api.minecraftservices.com/minecraft/profile")!)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (s4, p) = try await send(r)
        guard s4 == 200, let name = p["name"] as? String, let id = p["id"] as? String else {
            throw SignInError.message(s4 == 404
                ? "This account doesn't own Minecraft: Java Edition. Horizon plays only for an owner."
                : "Couldn't load your Minecraft profile (HTTP \(s4)).")
        }
        return Session(profile: Profile(name: name, uuid: id), accessToken: token)
    }
}

/// The saved account: its profile in the app's settings, its refresh token in the Keychain.
enum Keychain {
    static let service = "lodestone-microsoft"

    static func save(_ token: String, for uuid: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: uuid]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(token.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(for uuid: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: uuid, kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete(for uuid: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: uuid] as CFDictionary)
    }
}
