import Foundation

/// Build configuration values baked into each bundle's Info.plist from the
/// project-level `MEMEGTD_*` build settings. The app and the Share Extension
/// read their own Info.plist, and the same build settings also fill both
/// entitlements, so the App Group in code always matches the signed one.
///
/// Debug = development app (Mëmo Dev, `group.com.memegtd.app.dev`, restricted
/// servers). Release = the everyday app, unchanged.
nonisolated struct AppEnvironment {
    static let productionAppGroup = "group.com.memegtd.app"

    /// The only bundles allowed to open the everyday App Group.
    static let everydayBundleIdentifiers: Set<String> = ["name.kumac.MemeGTD", "name.kumac.MemeGTD.ShareExtension"]

    /// Compiled with `DEBUG` (the Debug configuration of every target).
    static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    static let current: AppEnvironment = {
        do {
            return try AppEnvironment(validating: Bundle.main.infoDictionary ?? [:], isDebugBuild: isDebugBuild)
        } catch {
            // A misconfigured build must stop before it opens any container —
            // above all, a development build must never fall into the
            // everyday App Group.
            fatalError("Invalid MemeGTD build configuration: \(error)")
        }
    }()

    enum ConfigurationError: Error, Equatable {
        case missingAppGroup
        case everydayGroupInDebugBuild
        case everydayGroupInOtherBundle
    }

    let appGroupIdentifier: String
    let serverPolicy: ServerDestinationPolicy

    init(validating infoDictionary: [String: Any], isDebugBuild: Bool) throws {
        guard let group = infoDictionary["MemeGTDAppGroup"] as? String,
              !group.isEmpty, !group.hasPrefix("$(") else {
            throw ConfigurationError.missingAppGroup
        }
        if group == Self.productionAppGroup {
            guard !isDebugBuild else { throw ConfigurationError.everydayGroupInDebugBuild }
            guard let bundle = infoDictionary["CFBundleIdentifier"] as? String,
                  Self.everydayBundleIdentifiers.contains(bundle) else {
                throw ConfigurationError.everydayGroupInOtherBundle
            }
        }
        self.appGroupIdentifier = group
        self.serverPolicy = ServerDestinationPolicy(
            appGroupIdentifier: group,
            // A Debug build is always restricted, whatever the plist says.
            policy: isDebugBuild ? nil : infoDictionary["MemeGTDServerPolicy"] as? String,
            testServerURL: infoDictionary["MemeGTDTestServerURL"] as? String
        )
    }
}

/// Which API servers a build may talk to.
///
/// By default the development app only uses the test environment (test-env
/// skill: loopback `:3001`). A build may name one more server explicitly with
/// `MEMEGTD_TEST_SERVER_URL`; it becomes the default. That can be the everyday
/// server, in which case the app reads and writes everyday data.
nonisolated struct ServerDestinationPolicy: Equatable {
    /// Port of the isolated test API server (`pnpm server:dev`).
    static let testServerPort = 3001

    /// Same value as `Settings.defaultApiUrl` (kept literal: Settings is
    /// main-actor isolated in the app target).
    static let localTestServer = "http://localhost:3001"

    /// `nil` = unrestricted (everyday Release build only).
    let allowedOrigins: Set<String>?

    /// Default server for a fresh install (no apiUrl stored yet).
    let defaultApiUrl: String

    static let unrestricted = ServerDestinationPolicy(allowedOrigins: nil, defaultApiUrl: localTestServer)

    private init(allowedOrigins: Set<String>?, defaultApiUrl: String) {
        self.allowedOrigins = allowedOrigins
        self.defaultApiUrl = defaultApiUrl
    }

    /// Test-only: a restricted policy for injected URLProtocol fixtures
    /// (e.g. `https://a.test`). App code never calls this
    /// (DevelopmentEnvironmentTests checks the sources).
    init(fixtureOrigins: [String]) {
        let origins = Set(fixtureOrigins.compactMap { URLComponents(string: $0).flatMap(Self.origin(of:)) })
        self.init(allowedOrigins: origins, defaultApiUrl: fixtureOrigins.first ?? Self.localTestServer)
    }

    /// Restriction is the fail-safe: only the everyday App Group with an
    /// explicit `unrestricted` policy may talk to any server.
    init(appGroupIdentifier: String, policy: String?, testServerURL: String?) {
        if policy == "unrestricted" && appGroupIdentifier == AppEnvironment.productionAppGroup {
            self = .unrestricted
            return
        }
        var origins: Set<String> = [
            "http://localhost:\(Self.testServerPort)",
            "http://127.0.0.1:\(Self.testServerPort)",
            "http://[::1]:\(Self.testServerPort)",
        ]
        var defaultUrl = Self.localTestServer
        if let explicit = testServerURL.flatMap(Self.explicitTestServer) {
            origins.insert(explicit)
            // Shown in Settings: leave out the port the scheme implies.
            let impliedPort = explicit.hasPrefix("https:") ? ":443" : ":80"
            defaultUrl = explicit.hasSuffix(impliedPort) ? String(explicit.dropLast(impliedPort.count)) : explicit
        }
        self.init(allowedOrigins: origins, defaultApiUrl: defaultUrl)
    }

    /// The build-time server must be a plain http(s) origin, on any port;
    /// anything else is ignored rather than widening the allow list.
    private static func explicitTestServer(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$("),
              let components = URLComponents(string: trimmed),
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/",
              let origin = origin(of: components) else { return nil }
        return origin
    }

    var isRestricted: Bool { allowedOrigins != nil }

    func allows(_ url: URL) -> Bool {
        guard let allowedOrigins else { return true }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.user == nil, components.password == nil,
              components.host != nil else { return false }
        guard let origin = Self.origin(of: components) else { return false }
        return allowedOrigins.contains(origin)
    }

    func allows(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return !isRestricted }
        return allows(url)
    }

    /// Shown when the user enters a server this build may not connect to.
    var refusalMessage: String {
        "This development build only connects to \(defaultApiUrl)."
    }

    private static func origin(of components: URLComponents) -> String? {
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host?.lowercased(), !host.isEmpty else { return nil }
        let port = components.port ?? (scheme == "https" ? 443 : 80)
        // URLComponents may or may not keep IPv6 brackets; normalize to one pair.
        let bareHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        guard !bareHost.isEmpty else { return nil }
        let formattedHost = bareHost.contains(":") ? "[\(bareHost)]" : bareHost
        return "\(scheme)://\(formattedHost):\(port)"
    }
}
