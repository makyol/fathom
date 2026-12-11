import AppKit
import CryptoKit
import Foundation

private enum UpdatePolicy {
    static let repo = "makyol/fathom"
    static let teamID = "U22NGK4DZU"
    static let bundleID = "com.mehmetaliakyol.Fathom"
    static let checkInterval: TimeInterval = 6 * 60 * 60
}

struct ReleaseOffer: Equatable {
    var version: String
    var downloadURL: URL
    var digest: String?
}

enum UpdatePhase: Equatable {
    case idle
    case checking
    case current
    case available(String)
    case downloading
    case failed(String)
}

@MainActor
@Observable
final class AppUpdate {
    static let shared = AppUpdate()

    var phase: UpdatePhase = .idle
    private var offer: ReleaseOffer?
    private var busy = false

    private init() {
        UserDefaults.standard.register(defaults: [Pref.autoUpdate: true])
    }

    var canInstall: Bool {
        if case .available = phase { return offer != nil }
        return false
    }

    var settingsNote: String {
        switch phase {
        case .idle: return "Checks GitHub every few hours."
        case .checking: return "Checking GitHub…"
        case .current: return "This is the latest release."
        case .available(let version): return "Version \(version) is ready."
        case .downloading: return "Downloading and checking the signature…"
        case .failed(let message): return message
        }
    }

    func checkIfDue() async {
        let last = UserDefaults.standard.double(forKey: Pref.lastUpdateCheck)
        guard last == 0 || Date().timeIntervalSince1970 - last >= UpdatePolicy.checkInterval else { return }
        await check(installIfAutomatic: true)
    }

    func check(installIfAutomatic: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        if !installIfAutomatic { phase = .checking }
        do {
            let remote = try await Self.fetchOffer()
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Pref.lastUpdateCheck)
            guard let remote, Self.isNewer(remote.version, than: Self.localVersion) else {
                offer = nil
                if !installIfAutomatic { phase = .current }
                return
            }
            offer = remote
            phase = .available(remote.version)
            if installIfAutomatic, UserDefaults.standard.bool(forKey: Pref.autoUpdate) {
                await install()
            }
        } catch {
            if !installIfAutomatic {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func install() async {
        guard let offer, !busy || phase == .available(offer.version) else { return }
        guard let destination = Bundle.main.bundleURL as URL? else { return }
        let parent = destination.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            phase = .failed("Move Fathom into Applications, then update.")
            return
        }
        busy = true
        phase = .downloading
        let result = await Task.detached(priority: .userInitiated) {
            Self.stage(offer)
        }.value
        switch result {
        case .failure(let error):
            busy = false
            phase = .failed(error.localizedDescription)
        case .success(let staged):
            if Self.launchReplacer(staged: staged, destination: destination) {
                NSApp.terminate(nil)
            } else {
                busy = false
                phase = .failed("Could not start the installer.")
            }
        }
    }

    /// Used by `--verify-zip`. Does not replace the running app.
    nonisolated static func verifyZip(at url: URL) throws -> String {
        let offer = ReleaseOffer(version: versionFromZipName(url.lastPathComponent) ?? "0", downloadURL: url, digest: nil)
        let staged = try stage(offer).get()
        return staged.path
    }

    nonisolated static var localVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    nonisolated static func isNewer(_ remote: String, than local: String) -> Bool {
        let left = parts(remote)
        let right = parts(local)
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    nonisolated private static func fetchOffer() async throws -> ReleaseOffer? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(UpdatePolicy.repo)/releases/latest")!)
        request.setValue("Fathom", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError("GitHub did not return a release.")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let assets = json["assets"] as? [[String: Any]] else {
            throw UpdateError("GitHub returned an unreadable release.")
        }
        for asset in assets {
            guard let name = asset["name"] as? String,
                  let version = versionFromZipName(name),
                  let raw = asset["browser_download_url"] as? String,
                  let url = URL(string: raw),
                  trusted(url) else { continue }
            let digest = asset["digest"] as? String
            return ReleaseOffer(version: version, downloadURL: url, digest: digest)
        }
        return nil
    }

    nonisolated private static func stage(_ offer: ReleaseOffer) -> Result<URL, Error> {
        Result {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("fathom-update-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let zip = root.appendingPathComponent("Fathom.zip")
            if offer.downloadURL.isFileURL {
                try FileManager.default.copyItem(at: offer.downloadURL, to: zip)
            } else {
                guard trusted(offer.downloadURL) else { throw UpdateError("Refusing a download outside GitHub.") }
                let (file, response) = try synchronousDownload(offer.downloadURL)
                if let final = response.url, !trusted(final) { throw UpdateError("Refusing a download outside GitHub.") }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    throw UpdateError("The release zip did not download.")
                }
                try FileManager.default.moveItem(at: file, to: zip)
            }
            if let digest = offer.digest, !digest.isEmpty {
                let actual = "sha256:" + sha256Hex(of: zip)
                guard actual.caseInsensitiveCompare(digest) == .orderedSame else {
                    throw UpdateError("The download did not match the GitHub checksum.")
                }
            }
            let unpacked = root.appendingPathComponent("unpacked", isDirectory: true)
            try run("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path])
            let staged = unpacked.appendingPathComponent("Fathom.app")
            guard FileManager.default.fileExists(atPath: staged.path) else {
                throw UpdateError("The zip did not contain Fathom.app.")
            }
            try run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", staged.path])
            try requireOfficialApp(staged, expectedVersion: offer.version)
            return staged
        }
    }

    nonisolated private static func requireOfficialApp(_ app: URL, expectedVersion: String) throws {
        let plistURL = app.appendingPathComponent("Contents/Info.plist")
        guard let plist = NSDictionary(contentsOf: plistURL),
              plist["CFBundleIdentifier"] as? String == UpdatePolicy.bundleID,
              let version = plist["CFBundleShortVersionString"] as? String,
              !isNewer(expectedVersion, than: version),
              !isNewer(version, than: expectedVersion) else {
            throw UpdateError("The zip is not this app.")
        }
        try run("/usr/bin/codesign", ["--verify", "--strict", "--verbose=2", app.path])
        let identity = try run("/usr/bin/codesign", ["-dv", "--verbose=4", app.path])
        guard identity.contains("Identifier=\(UpdatePolicy.bundleID)"),
              identity.contains("TeamIdentifier=\(UpdatePolicy.teamID)"),
              identity.contains("Authority=Developer ID Application: Mehmet Ali Akyol (\(UpdatePolicy.teamID))") else {
            throw UpdateError("The download is not signed by this Developer ID.")
        }
        let gatekeeper = try run("/usr/sbin/spctl", ["--assess", "--type", "execute", "--verbose=4", app.path])
        guard gatekeeper.contains("accepted"), gatekeeper.contains("Notarized Developer ID") else {
            throw UpdateError("The download is not notarized.")
        }
    }

    nonisolated private static func launchReplacer(staged: URL, destination: URL) -> Bool {
        let label = "com.mehmetaliakyol.Fathom.update"
        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Fathom", isDirectory: true)
        let agents = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        let script = support.appendingPathComponent("replace.zsh")
        let plistURL = agents.appendingPathComponent("\(label).plist")
        // A child of this app dies when the app quits. launchd is not a child, so it can finish the swap.
        let body = #"""
        set -u
        log="$HOME/Library/Logs/Fathom-update.log"
        mkdir -p "$HOME/Library/Logs"
        echo "start $(date)" >> "$log"
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        sleep 0.4
        if [ ! -d "$2" ]; then
          echo "missing staged app $2" >> "$log"
          exit 1
        fi
        rm -rf -- "$3.new" "$3.old"
        ditto "$2" "$3.new"
        mv "$3" "$3.old"
        mv "$3.new" "$3"
        rm -rf -- "$3.old"
        xattr -dr com.apple.quarantine "$3" || true
        echo "replaced $3" >> "$log"
        open "$3"
        uid=$(id -u)
        launchctl bootout "gui/${uid}/com.mehmetaliakyol.Fathom.update" || true
        rm -f "$HOME/Library/LaunchAgents/com.mehmetaliakyol.Fathom.update.plist"
        echo "done $(date)" >> "$log"
        """#
        do {
            try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
            try body.write(to: script, atomically: true, encoding: .utf8)
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": [
                    "/bin/zsh",
                    script.path,
                    String(ProcessInfo.processInfo.processIdentifier),
                    staged.path,
                    destination.path,
                ],
                "RunAtLoad": true,
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL)
            let uid = getuid()
            _ = try? run("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"])
            try run("/bin/launchctl", ["bootstrap", "gui/\(uid)", plistURL.path])
            return true
        } catch {
            return false
        }
    }

    nonisolated private static func synchronousDownload(_ url: URL) throws -> (URL, URLResponse) {
        let semaphore = DispatchSemaphore(value: 0)
        var downloaded: URL?
        var received: URLResponse?
        var failure: Error?
        let task = URLSession.shared.downloadTask(with: url) { file, response, error in
            downloaded = file
            received = response
            failure = error
            if let file {
                let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
                try? FileManager.default.moveItem(at: file, to: kept)
                downloaded = kept
            }
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        if let failure { throw failure }
        guard let downloaded, let received else { throw UpdateError("The release zip did not download.") }
        return (downloaded, received)
    }

    nonisolated private static func sha256Hex(of url: URL) -> String {
        let data = (try? Data(contentsOf: url)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func versionFromZipName(_ name: String) -> String? {
        guard name.hasPrefix("Fathom-"), name.hasSuffix(".zip") else { return nil }
        let version = String(name.dropFirst("Fathom-".count).dropLast(".zip".count))
        guard !version.isEmpty, version.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
        return version
    }

    nonisolated private static func parts(_ raw: String) -> [Int] {
        var body = raw.trimmingCharacters(in: .whitespaces)
        if body.first == "v" || body.first == "V" { body.removeFirst() }
        return body.split(separator: ".").map { Int($0) ?? 0 }
    }

    nonisolated private static func trusted(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com" || host == "objects.githubusercontent.com" || host == "release-assets.githubusercontent.com" || host.hasSuffix(".github.com")
    }

    @discardableResult
    nonisolated private static func run(_ launch: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launch)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0 else {
            throw UpdateError(output.split(separator: "\n").last.map(String.init) ?? "Check failed.")
        }
        return output
    }
}

private struct UpdateError: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
