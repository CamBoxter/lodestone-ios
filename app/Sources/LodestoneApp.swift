// Lodestone for iPhone: sign in, get the game files from the computer, play.
import SwiftUI

@main
struct LodestoneApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        WindowGroup {
            Home().environmentObject(model).preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var profile: Profile? = Model.savedProfile()
    @Published var files: FilesInfo? = Receiver.installed()
    @Published var signInCode: Microsoft.Code?
    @Published var error: String?
    @Published var busy: String?
    @Published var update: String?
    private var signIn: Task<Void, Never>?

    static func savedProfile() -> Profile? {
        UserDefaults.standard.data(forKey: "profile").flatMap { try? JSONDecoder().decode(Profile.self, from: $0) }
    }

    func startSignIn() {
        error = nil
        signIn = Task {
            do {
                let code = try await Microsoft.code()
                signInCode = code
                let ms = try await Microsoft.wait(for: code)
                signInCode = nil
                busy = "Signing in…"
                let session = try await Microsoft.minecraft(ms.access)
                Keychain.save(ms.refresh, for: session.profile.uuid)
                UserDefaults.standard.set(try? JSONEncoder().encode(session.profile), forKey: "profile")
                profile = session.profile
            } catch is CancellationError {
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            signInCode = nil
            busy = nil
        }
    }

    func cancelSignIn() {
        signIn?.cancel()
        signInCode = nil
    }

    func signOut() {
        if let p = profile { Keychain.delete(for: p.uuid) }
        UserDefaults.standard.removeObject(forKey: "profile")
        profile = nil
    }

    /// A fresh session, then the game.
    func play() {
        guard let p = profile, let refresh = Keychain.load(for: p.uuid) else { error = "Sign in again."; return }
        error = nil
        busy = "Signing in…"
        Task {
            do {
                let ms = try await Microsoft.refresh(refresh)
                Keychain.save(ms.refresh, for: p.uuid)
                let session = try await Microsoft.minecraft(ms.access)
                busy = "Starting Horizon…"
                try Horizon.play(session)
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            busy = nil
        }
    }

    func checkUpdates() async {
        update = await Updates.check()
    }
}

struct Home: View {
    @EnvironmentObject var model: Model
    @State private var getting = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                if let v = model.update {
                    Section {
                        Label("Lodestone \(v) is out. Open SideStore to update.", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(.tint)
                    }
                }
                Section("Account") {
                    if let p = model.profile {
                        LabeledContent("Signed in as", value: p.name)
                        Button("Sign out", role: .destructive) { model.signOut() }
                    } else if let code = model.signInCode {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Enter this code on Microsoft's page:")
                            Text(code.userCode).font(.system(.largeTitle, design: .monospaced).bold())
                                .textSelection(.enabled)
                            HStack {
                                Button("Copy code and open the page") {
                                    UIPasteboard.general.string = code.userCode
                                    openURL(code.page)
                                }.buttonStyle(.borderedProminent)
                                Button("Cancel") { model.cancelSignIn() }
                            }
                        }.padding(.vertical, 4)
                    } else {
                        Button("Sign in with Microsoft") { model.startSignIn() }
                        Text("Use the account that owns Minecraft: Java Edition.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Game files") {
                    if let f = model.files {
                        LabeledContent("Minecraft", value: f.minecraft)
                        LabeledContent("Made by Horizon", value: f.horizon)
                    } else {
                        Text("Horizon builds the game from your own copy of Minecraft. Lodestone on your computer makes the files: open Settings › iPhone › Send to iPhone there.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(model.files == nil ? "Get game files" : "Get them again") { getting = true }
                }
                Section {
                    Button {
                        model.play()
                    } label: {
                        Label(model.busy ?? "Play", systemImage: "play.fill").frame(maxWidth: .infinity).font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.profile == nil || model.files == nil || model.busy != nil)
                    if let e = model.error {
                        Text(e).foregroundStyle(.red).font(.footnote)
                    }
                } footer: {
                    Text("Minecraft \(model.files?.minecraft ?? "26.3") through Horizon, Minecraft: Java Edition rewritten in Rust. Not affiliated with Mojang or Microsoft.")
                }
            }
            .navigationTitle("Lodestone")
            .sheet(isPresented: $getting) {
                GetFiles { model.files = Receiver.installed(); getting = false }
            }
            .task { await model.checkUpdates() }
        }
    }
}

struct GetFiles: View {
    var done: () -> Void
    @StateObject private var receiver = Receiver()
    @AppStorage("computer") private var address = ""
    @State private var code = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Computer, like 192.168.1.20:52814", text: $address)
                        .keyboardType(.numbersAndPunctuation).autocorrectionDisabled().textInputAutocapitalization(.never)
                    TextField("Code", text: $code).keyboardType(.numberPad)
                } footer: {
                    Text("On your computer: Lodestone › Settings › iPhone › Send to iPhone. Keep both on the same Wi-Fi.")
                }
                if receiver.busy {
                    Section {
                        ProgressView(value: receiver.progress)
                        Text(receiver.status).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let e = receiver.error {
                    Text(e).foregroundStyle(.red)
                }
            }
            .navigationTitle("Get game files")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { receiver.cancel(); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Get") { receiver.start(address: address, code: code, done: done) }
                        .disabled(receiver.busy || address.isEmpty || code.count != 6)
                }
            }
        }
    }
}
