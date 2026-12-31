import Foundation
import CryptoKit

/// Storage Mode (offline support plan Phase 8): where the app's data lives.
/// Raw values are persisted in App Group UserDefaults — do not rename.
enum AppMode: String {
    /// Server-backed: the pre-Phase-8 behavior, including the optional
    /// "Offline Sync (Beta)" layer.
    case server
    /// Local-only: everything lives in the on-device database, no server
    /// required. The default for fresh installs.
    case standalone
}

class Settings {
    static let shared = Settings()

    // App Group identifier for sharing data between app and extension
    // (per build configuration: Debug = development app, Release = everyday app).
    private let appGroupIdentifier: String

    /// Servers this build may talk to (Debug: test environment and the
    /// server named at build time).
    let serverPolicy: ServerDestinationPolicy

    private var userDefaults: UserDefaults? {
        suiteOverride ?? UserDefaults(suiteName: appGroupIdentifier)
    }

    /// Test seam: a scratch suite instead of the real App Group container.
    private let suiteOverride: UserDefaults?

    private let apiUrlKey = "apiUrl"
    private let appModeKey = "appMode"

    private init() {
        self.suiteOverride = nil
        self.appGroupIdentifier = AppEnvironment.current.appGroupIdentifier
        self.serverPolicy = AppEnvironment.current.serverPolicy
    }

    /// Test-only initializer.
    init(userDefaults: UserDefaults, serverPolicy: ServerDestinationPolicy = AppEnvironment.current.serverPolicy) {
        self.suiteOverride = userDefaults
        self.appGroupIdentifier = AppEnvironment.current.appGroupIdentifier
        self.serverPolicy = serverPolicy
    }

    var apiUrl: String? {
        get {
            userDefaults?.string(forKey: apiUrlKey)
        }
        set {
            userDefaults?.set(newValue, forKey: apiUrlKey)
        }
    }

    /// Stores a server URL the user entered. Returns false, leaving the stored
    /// URL alone, when this build may not connect to it: `effectiveApiUrl`
    /// would otherwise silently use another server than the one entered.
    func saveApiUrl(_ url: String) -> Bool {
        guard serverPolicy.allows(url) else { return false }
        apiUrl = url
        return true
    }

    /// Storage Mode (offline support plan Phase 8). First-read resolution
    /// when the key is unset:
    /// - every fresh install starts .standalone (a just-installed app can
    ///   never have a URL configured), fully usable out of the box;
    /// - the apiUrl check matters in exactly one case: an EXISTING install
    ///   updated in place (UserDefaults survive the update, so the URL the
    ///   user once entered is still there) — that device keeps .server, so
    ///   upgrading server users see zero behavior change.
    /// The resolved value is persisted so the answer never flips later
    /// (e.g. when a URL is entered afterwards).
    var appMode: AppMode {
        get {
            if let mode = userDefaults?.string(forKey: appModeKey).flatMap(AppMode.init) {
                return mode
            }
            let resolved: AppMode = apiUrl != nil ? .server : .standalone
            userDefaults?.set(resolved.rawValue, forKey: appModeKey)
            return resolved
        }
        set {
            userDefaults?.set(newValue.rawValue, forKey: appModeKey)
        }
    }

    // The first server inherits the existing installation, including its unsent operations.
    // Other endpoints have independent mirrors, cursors and queues.
    var databaseFilename: String {
        guard appMode == .server else { return "local.sqlite" }
        let endpoint = effectiveApiUrl
        let legacyKey = "legacyDatabaseEndpoint"
        if userDefaults?.string(forKey: legacyKey) == nil {
            userDefaults?.set(endpoint, forKey: legacyKey)
        }
        if userDefaults?.string(forKey: legacyKey) == endpoint { return "local.sqlite" }
        let digest = SHA256.hash(data: Data(endpoint.utf8)).map { String(format: "%02x", $0) }.joined()
        return "server-" + digest + ".sqlite"
    }

    // Default API URL for initial setup
    static let defaultApiUrl = "http://localhost:3001"

    // Get API URL with fallback to default. A development build ignores a
    // stored or launch-argument URL its policy does not allow, so every caller
    // (requests, attachments, per-server DB) stays on an allowed server.
    var effectiveApiUrl: String {
        guard serverPolicy.isRestricted else { return apiUrl ?? Settings.defaultApiUrl }
        if let apiUrl, serverPolicy.allows(apiUrl) { return apiUrl }
        return serverPolicy.defaultApiUrl
    }
}
