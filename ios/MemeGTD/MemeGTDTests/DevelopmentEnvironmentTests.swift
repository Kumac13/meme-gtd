import Foundation
import XCTest
@testable import MemeGTD

/// Records every request that reaches the transport. A redirect off `a.test`
/// points at the everyday server port on the Mac.
private final class DestinationFixtureProtocol: URLProtocol {
    nonisolated(unsafe) static var requested: [String] = []
    private static let lock = NSLock()

    static func reset() {
        lock.lock(); requested = []; lock.unlock()
    }

    static func snapshot() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return requested
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.lock(); Self.requested.append(url.absoluteString); Self.lock.unlock()
        let redirectTarget: String? = switch url.path {
        case "/api/redirect-to-everyday": "http://127.0.0.1:3000/api/articles"
        case "/api/redirect-to-test": "https://b.test/api/articles"
        default: nil
        }
        if url.host == "unreachable.test" {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        if let redirectTarget, let target = URL(string: redirectTarget) {
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": redirectTarget])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data())
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("[]".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Debug = development app (Mëmo Dev) separated from the everyday Release app:
/// its own bundle IDs and App Group, and requests limited to the test
/// environment (test-env skill, port 3001) and the server named at build time.
final class DevelopmentEnvironmentTests: XCTestCase {
    private let developmentGroup = "group.com.memegtd.app.dev"

    private func developmentPolicy(testServerURL: String? = nil) -> ServerDestinationPolicy {
        ServerDestinationPolicy(appGroupIdentifier: developmentGroup, policy: "testOnly", testServerURL: testServerURL)
    }

    /// Mock hosts are allowed only through this test-side injection.
    private let fixturePolicy = ServerDestinationPolicy(fixtureOrigins: ["https://a.test", "https://b.test"])

    private func client(_ baseUrl: String, policy: ServerDestinationPolicy) -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DestinationFixtureProtocol.self]
        return APIClient(baseUrl: baseUrl, session: URLSession(configuration: configuration), serverPolicy: policy)
    }

    override func setUp() {
        DestinationFixtureProtocol.reset()
    }

    // MARK: - Built bundles (the test host is the Debug app)

    func testDebugHostIsTheDevelopmentApp() throws {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "name.kumac.MemeGTD.dev")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "Mëmo Dev")
        XCTAssertEqual(AppEnvironment.current.appGroupIdentifier, developmentGroup)
        XCTAssertTrue(AppEnvironment.current.serverPolicy.isRestricted)
        XCTAssertTrue(Settings.shared.serverPolicy.isRestricted)
        XCTAssertNotNil(
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: developmentGroup),
            "the signed entitlement must grant the development App Group"
        )
    }

    func testEmbeddedShareExtensionMatchesTheDevelopmentApp() throws {
        let appex = try XCTUnwrap(Bundle.main.builtInPlugInsURL?.appendingPathComponent("ShareExtension.appex"))
        let info = try XCTUnwrap(Bundle(url: appex)?.infoDictionary)
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "name.kumac.MemeGTD.dev.ShareExtension")
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, "Mëmo Dev", "share sheet must tell the builds apart")
        XCTAssertEqual(info["MemeGTDAppGroup"] as? String, developmentGroup)
        XCTAssertEqual(info["MemeGTDServerPolicy"] as? String, "testOnly")
        let extensionEnvironment = try AppEnvironment(validating: info, isDebugBuild: true)
        XCTAssertEqual(extensionEnvironment.serverPolicy, AppEnvironment.current.serverPolicy)
    }

    // MARK: - Source configuration (Release must stay the everyday app)

    private func source(_ path: String) throws -> String {
        try SourceTree.requireAvailable()
        return try String(contentsOf: SourceTree.projectDirectory.appendingPathComponent(path), encoding: .utf8)
    }

    private func projectSettings(_ configuration: String) throws -> String {
        let project = try source("MemeGTD.xcodeproj/project.pbxproj")
        // Project-level blocks are the ones that carry MEMEGTD_APP_GROUP.
        let blocks = project.components(separatedBy: "isa = XCBuildConfiguration;")
        let matches = blocks.filter { $0.contains("MEMEGTD_APP_GROUP =") && $0.contains("name = \(configuration);") }
        XCTAssertEqual(matches.count, 1, configuration)
        return matches.first ?? ""
    }

    func testReleaseKeepsTheEverydayIdentityAndDebugIsSeparate() throws {
        let release = try projectSettings("Release")
        XCTAssertTrue(release.contains("MEMEGTD_APP_GROUP = group.com.memegtd.app;"))
        XCTAssertTrue(release.contains("MEMEGTD_BUNDLE_IDENTIFIER = name.kumac.MemeGTD;"))
        XCTAssertTrue(release.contains("MEMEGTD_DISPLAY_NAME = \"Mëmo\";"))
        XCTAssertTrue(release.contains("MEMEGTD_SERVER_POLICY = unrestricted;"))

        let debug = try projectSettings("Debug")
        XCTAssertTrue(debug.contains("MEMEGTD_APP_GROUP = group.com.memegtd.app.dev;"))
        XCTAssertTrue(debug.contains("MEMEGTD_BUNDLE_IDENTIFIER = name.kumac.MemeGTD.dev;"))
        XCTAssertTrue(debug.contains("MEMEGTD_DISPLAY_NAME = \"Mëmo Dev\";"))
        XCTAssertTrue(debug.contains("MEMEGTD_SERVER_POLICY = testOnly;"))

        let project = try source("MemeGTD.xcodeproj/project.pbxproj")
        XCTAssertEqual(project.components(separatedBy: "PRODUCT_BUNDLE_IDENTIFIER = \"$(MEMEGTD_BUNDLE_IDENTIFIER)\";").count - 1, 2)
        XCTAssertEqual(project.components(separatedBy: "PRODUCT_BUNDLE_IDENTIFIER = \"$(MEMEGTD_BUNDLE_IDENTIFIER).ShareExtension\";").count - 1, 2)
    }

    func testBothEntitlementsAndInfoPlistsReadTheSameAppGroupSetting() throws {
        for path in ["MemeGTD/MemeGTD.entitlements", "ShareExtension/ShareExtension.entitlements"] {
            let entitlements = try source(path)
            XCTAssertTrue(entitlements.contains("<string>$(MEMEGTD_APP_GROUP)</string>"), path)
            XCTAssertFalse(entitlements.contains("group.com.memegtd.app"), path)
        }
        for path in ["Config/MemeGTD-Info.plist", "ShareExtension/Info.plist"] {
            let plist = try source(path)
            XCTAssertTrue(plist.contains("<string>$(MEMEGTD_APP_GROUP)</string>"), path)
            XCTAssertTrue(plist.contains("<string>$(MEMEGTD_SERVER_POLICY)</string>"), path)
            XCTAssertTrue(plist.contains("<string>$(MEMEGTD_TEST_SERVER_URL)</string>"), path)
        }
    }

    // MARK: - Destination policy

    func testDevelopmentPolicyAllowsOnlyTheTestEnvironment() {
        let policy = developmentPolicy()
        for allowed in ["http://localhost:3001", "http://127.0.0.1:3001/api/health", "http://[::1]:3001/api/articles",
                        "http://LOCALHOST:3001/api/tasks"] {
            XCTAssertTrue(policy.allows(allowed), allowed)
        }
        for blocked in [
            "http://localhost:3000", "http://127.0.0.1:3000/api/articles", // everyday API on the Mac
            "http://localhost", "https://localhost:3001",
            "https://mac.tailnet.ts.net", "https://mac.tailnet.ts.net:3001", // not named at build time
            "http://localhost:3001@mac.tailnet.ts.net/api/articles",         // userinfo trick
            "http://user:pw@localhost:3001/api/articles",
            "http://127.0.0.1.nip.io:3001", "http://192.168.1.2:3001",
            "ftp://localhost:3001", "not a url",
            // Reserved names are not a real-traffic exception (mocks inject fixtureOrigins).
            "https://a.test", "http://server.example:3001", "https://x.invalid",
        ] {
            XCTAssertFalse(policy.allows(blocked), blocked)
        }
        XCTAssertEqual(policy.defaultApiUrl, "http://localhost:3001")
    }

    func testExplicitDeviceTestServerIsAllowedAndBecomesTheDefault() {
        let policy = developmentPolicy(testServerURL: "https://mac.tailnet.ts.net:3001")
        XCTAssertTrue(policy.allows("https://mac.tailnet.ts.net:3001/api/articles"))
        XCTAssertFalse(policy.allows("https://mac.tailnet.ts.net/api/articles"), "everyday Tailscale serve (443)")
        XCTAssertFalse(policy.allows("http://mac.tailnet.ts.net:3001/api/articles"), "scheme is part of the origin")
        XCTAssertEqual(policy.defaultApiUrl, "https://mac.tailnet.ts.net:3001")
        XCTAssertTrue(policy.allows("http://localhost:3001"))
    }

    func testIPv6OriginsKeepASingleBracketPair() throws {
        let policy = developmentPolicy(testServerURL: "http://[FD7A:115C:A1E0::1]:3001")
        let origins = try XCTUnwrap(policy.allowedOrigins)
        XCTAssertTrue(origins.contains("http://[::1]:3001"))
        XCTAssertTrue(origins.contains("http://[fd7a:115c:a1e0::1]:3001"))
        XCTAssertFalse(origins.contains { $0.contains("[[") || $0.contains("]]") }, "\(origins)")
        XCTAssertEqual(policy.defaultApiUrl, "http://[fd7a:115c:a1e0::1]:3001")
        XCTAssertTrue(policy.allows("http://[fd7a:115c:a1e0::1]:3001/api/health"))
        XCTAssertFalse(policy.allows("http://[fd7a:115c:a1e0::1]:3000/api/health"))
        XCTAssertFalse(policy.allows("http://[::2]:3001"))

        let fixture = ServerDestinationPolicy(fixtureOrigins: ["http://[::1]:4000"])
        XCTAssertEqual(fixture.allowedOrigins, ["http://[::1]:4000"])
        XCTAssertTrue(fixture.allows("http://[::1]:4000/api"))
    }

    func testFixtureOriginsAreOnlyInjectedByTests() throws {
        let fixture = ServerDestinationPolicy(fixtureOrigins: ["https://a.test"])
        XCTAssertTrue(fixture.isRestricted)
        XCTAssertTrue(fixture.allows("https://a.test/api/articles"))
        XCTAssertFalse(fixture.allows("https://b.test/api/articles"))
        XCTAssertFalse(fixture.allows("http://127.0.0.1:3000/api/articles"))

        try SourceTree.requireAvailable()
        let fileManager = FileManager.default
        for folder in ["MemeGTD", "Shared", "ShareExtension"] {
            let root = SourceTree.projectDirectory.appendingPathComponent(folder)
            let files = try XCTUnwrap(fileManager.enumerator(at: root, includingPropertiesForKeys: nil))
            var scanned = 0
            for case let file as URL in files where file.pathExtension == "swift" {
                scanned += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                let uses = text.components(separatedBy: "fixtureOrigins:").count - 1
                let isDefinition = file.lastPathComponent == "AppEnvironment.swift"
                XCTAssertEqual(uses, isDefinition ? 1 : 0, file.lastPathComponent)
            }
            XCTAssertGreaterThan(scanned, 0, "\(folder) has no Swift sources to scan")
        }
    }

    func testExplicitServerMayUseAnyPort() {
        for (raw, shown) in [
            ("https://mac.tailnet.ts.net", "https://mac.tailnet.ts.net"),
            ("https://mac.tailnet.ts.net:443/", "https://mac.tailnet.ts.net"),
            ("https://mac.tailnet.ts.net:8443", "https://mac.tailnet.ts.net:8443"),
            ("http://mac.tailnet.ts.net", "http://mac.tailnet.ts.net"),
        ] {
            let policy = developmentPolicy(testServerURL: raw)
            XCTAssertTrue(policy.isRestricted, raw)
            XCTAssertEqual(policy.defaultApiUrl, shown, raw)
            XCTAssertTrue(policy.allows(shown + "/api/articles"), raw)
            XCTAssertTrue(policy.allows("http://localhost:3001"), raw)
        }
    }

    func testExplicitServerThatIsNotAPlainOriginIsIgnored() {
        for raw in ["ftp://mac.tailnet.ts.net", "https://mac.tailnet.ts.net/api", "https://mac.tailnet.ts.net:3001/api",
                    "https://u@mac.tailnet.ts.net:3001","https://mac.tailnet.ts.net:3001?x=1", "", "$(MEMEGTD_TEST_SERVER_URL)"] {
            let policy = developmentPolicy(testServerURL: raw)
            XCTAssertEqual(policy, developmentPolicy(), raw)
            XCTAssertEqual(policy.defaultApiUrl, "http://localhost:3001", raw)
        }
    }

    func testOnlyTheEverydayGroupCanBeUnrestricted() {
        let release = ServerDestinationPolicy(appGroupIdentifier: AppEnvironment.productionAppGroup, policy: "unrestricted", testServerURL: nil)
        XCTAssertFalse(release.isRestricted)
        XCTAssertTrue(release.allows("https://mac.tailnet.ts.net"))
        XCTAssertEqual(release.defaultApiUrl, Settings.defaultApiUrl)

        // A development group never opens up, even with a forged policy value.
        XCTAssertTrue(ServerDestinationPolicy(appGroupIdentifier: developmentGroup, policy: "unrestricted", testServerURL: nil).isRestricted)
        // A missing policy value fails safe.
        XCTAssertTrue(ServerDestinationPolicy(appGroupIdentifier: AppEnvironment.productionAppGroup, policy: nil, testServerURL: nil).isRestricted)
        XCTAssertTrue(ServerDestinationPolicy(appGroupIdentifier: AppEnvironment.productionAppGroup, policy: "$(MEMEGTD_SERVER_POLICY)", testServerURL: nil).isRestricted)
    }

    func testInfoDictionaryDrivesTheEnvironment() throws {
        let release = try AppEnvironment(validating: [
            "CFBundleIdentifier": "name.kumac.MemeGTD",
            "MemeGTDAppGroup": "group.com.memegtd.app", "MemeGTDServerPolicy": "unrestricted", "MemeGTDTestServerURL": "",
        ], isDebugBuild: false)
        XCTAssertEqual(release.appGroupIdentifier, "group.com.memegtd.app")
        XCTAssertEqual(release.serverPolicy, .unrestricted)

        let releaseExtension = try AppEnvironment(validating: [
            "CFBundleIdentifier": "name.kumac.MemeGTD.ShareExtension",
            "MemeGTDAppGroup": "group.com.memegtd.app", "MemeGTDServerPolicy": "unrestricted",
        ], isDebugBuild: false)
        XCTAssertEqual(releaseExtension.serverPolicy, .unrestricted)
    }

    // MARK: - Misconfiguration never opens the everyday App Group

    private func configurationError(_ info: [String: Any], isDebugBuild: Bool) -> AppEnvironment.ConfigurationError? {
        do {
            _ = try AppEnvironment(validating: info, isDebugBuild: isDebugBuild)
            return nil
        } catch {
            return error as? AppEnvironment.ConfigurationError
        }
    }

    func testDebugBuildRefusesTheEverydayAppGroup() {
        // e.g. MEMEGTD_APP_GROUP overridden on the command line or the Debug value reverted.
        for bundle in ["name.kumac.MemeGTD.dev", "name.kumac.MemeGTD.dev.ShareExtension", "name.kumac.MemeGTD"] {
            let info: [String: Any] = ["CFBundleIdentifier": bundle, "MemeGTDAppGroup": "group.com.memegtd.app",
                                       "MemeGTDServerPolicy": "unrestricted"]
            XCTAssertEqual(configurationError(info, isDebugBuild: true), .everydayGroupInDebugBuild, bundle)
        }
    }

    func testOnlyEverydayBundlesMayOpenTheEverydayAppGroup() {
        for bundle: String? in ["name.kumac.MemeGTD.dev", "name.kumac.MemeGTD.dev.ShareExtension", "name.kumac.Other", nil] {
            var info: [String: Any] = ["MemeGTDAppGroup": "group.com.memegtd.app", "MemeGTDServerPolicy": "unrestricted"]
            info["CFBundleIdentifier"] = bundle
            XCTAssertEqual(configurationError(info, isDebugBuild: false), .everydayGroupInOtherBundle, bundle ?? "nil")
        }
    }

    func testMissingAppGroupIsRejected() {
        for group: Any? in [nil, "", "$(MEMEGTD_APP_GROUP)", 1] {
            var info: [String: Any] = ["CFBundleIdentifier": "name.kumac.MemeGTD.dev"]
            info["MemeGTDAppGroup"] = group
            XCTAssertEqual(configurationError(info, isDebugBuild: true), .missingAppGroup)
        }
    }

    func testDebugBuildIsRestrictedEvenWithAForgedPolicy() throws {
        let environment = try AppEnvironment(validating: [
            "CFBundleIdentifier": "name.kumac.MemeGTD.dev", "MemeGTDAppGroup": "group.com.memegtd.app.dev",
            "MemeGTDServerPolicy": "unrestricted",
        ], isDebugBuild: true)
        XCTAssertTrue(environment.serverPolicy.isRestricted)
    }

    func testRunningDebugHostDidNotOpenTheEverydayGroup() {
        XCTAssertTrue(AppEnvironment.isDebugBuild)
        XCTAssertNotEqual(AppEnvironment.current.appGroupIdentifier, AppEnvironment.productionAppGroup)
        XCTAssertNotEqual(Settings.shared.serverPolicy, .unrestricted)
    }

    // MARK: - Settings bypasses

    private func scratchDefaults() throws -> (UserDefaults, String) {
        let suite = "development-environment-" + UUID().uuidString
        return (try XCTUnwrap(UserDefaults(suiteName: suite)), suite)
    }

    func testStoredEverydayUrlIsIgnoredByTheDevelopmentBuild() throws {
        let (defaults, suite) = try scratchDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // e.g. typed into Settings, copied over, or passed as `-apiUrl` launch argument
        defaults.set("http://127.0.0.1:3000", forKey: "apiUrl")
        let settings = Settings(userDefaults: defaults, serverPolicy: developmentPolicy())
        XCTAssertEqual(settings.effectiveApiUrl, "http://localhost:3001")
        XCTAssertEqual(APIClient(baseUrl: settings.effectiveApiUrl, serverPolicy: settings.serverPolicy).baseUrl, "http://localhost:3001")

        settings.apiUrl = "http://127.0.0.1:3001"
        XCTAssertEqual(settings.effectiveApiUrl, "http://127.0.0.1:3001")
    }

    func testReleaseSettingsKeepTheStoredUrl() throws {
        let (defaults, suite) = try scratchDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = Settings(userDefaults: defaults, serverPolicy: .unrestricted)
        XCTAssertEqual(settings.effectiveApiUrl, "http://localhost:3001")
        settings.apiUrl = "https://mac.tailnet.ts.net"
        XCTAssertEqual(settings.effectiveApiUrl, "https://mac.tailnet.ts.net")
    }

    func testLaunchArgumentCannotWidenThePolicy() {
        // Launch arguments land in UserDefaults; the policy comes only from
        // the signed Info.plist, so `-MemeGTDServerPolicy unrestricted` has no effect.
        UserDefaults.standard.set("unrestricted", forKey: "MemeGTDServerPolicy")
        defer { UserDefaults.standard.removeObject(forKey: "MemeGTDServerPolicy") }
        XCTAssertTrue(try AppEnvironment(validating: Bundle.main.infoDictionary ?? [:], isDebugBuild: true).serverPolicy.isRestricted)
    }

    // MARK: - Requests

    func testBlockedDestinationSendsNothing() async {
        let api = client("http://127.0.0.1:3000", policy: developmentPolicy())
        do {
            let _: [String] = try await api.get(path: "/api/articles", queryItems: [URLQueryItem(name: "q", value: "private-note")])
            XCTFail("request to the everyday server must be refused")
        } catch APIError.destinationNotAllowed {
            // The message must not echo the URL: paths and queries may hold personal data.
            let message = APIError.destinationNotAllowed.errorDescription ?? ""
            XCTAssertFalse(message.contains("private-note"))
            XCTAssertFalse(message.contains("127.0.0.1"))
            XCTAssertFalse(message.contains("/api/"))
        } catch {
            XCTFail("unexpected \(error)")
        }
        do {
            try await api.delete(path: "/api/articles/1")
            XCTFail("delete must be refused")
        } catch APIError.destinationNotAllowed {
        } catch {
            XCTFail("unexpected \(error)")
        }
        let connection = await api.testConnection()
        XCTAssertEqual(connection, .refused)
        let healthy = await api.probeServerReachability()
        XCTAssertFalse(healthy)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [])
    }

    // MARK: - Connecting from Settings

    private let deviceServer = "https://mac.tailnet.ts.net:3001"

    /// The everyday server: port 3000 on the Mac, 443 over Tailscale.
    private let everydayServers = [
        "https://mac.tailnet.ts.net", "https://mac.tailnet.ts.net:443", "http://mac.tailnet.ts.net",
        "https://mac.tailnet.ts.net:3000", "http://localhost:3000", "http://127.0.0.1:3000",
    ]

    private func scratchSettings(testServerURL: String?) throws -> Settings {
        let suite = "DevelopmentEnvironmentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return Settings(userDefaults: defaults, serverPolicy: developmentPolicy(testServerURL: testServerURL))
    }

    func testConnectionTestTellsARefusalFromANetworkFailure() async {
        for url in everydayServers {
            let result = await client(url, policy: developmentPolicy(testServerURL: deviceServer)).testConnection()
            XCTAssertEqual(result, .refused, url)
        }
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [], "a refused server receives nothing")

        let unreachable = "https://unreachable.test:3001"
        let failed = await client(unreachable, policy: developmentPolicy(testServerURL: unreachable)).testConnection()
        XCTAssertEqual(failed, .failed)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [unreachable + "/api/articles"])
    }

    func testRefusalNamesTheServerThisBuildConnectsTo() {
        XCTAssertEqual(developmentPolicy(testServerURL: deviceServer).refusalMessage,
                       "This development build only connects to https://mac.tailnet.ts.net:3001.")
        XCTAssertEqual(developmentPolicy().refusalMessage,
                       "This development build only connects to http://localhost:3001.")
    }

    func testSwitchingToTheNamedTestServerConnectsToIt() async throws {
        let settings = try scratchSettings(testServerURL: deviceServer)
        XCTAssertEqual(settings.appMode, .standalone)
        XCTAssertTrue(settings.saveApiUrl(deviceServer))
        XCTAssertEqual(settings.effectiveApiUrl, deviceServer)

        let result = await client(settings.effectiveApiUrl, policy: settings.serverPolicy).testConnection()
        XCTAssertEqual(result, .connected)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [deviceServer + "/api/articles"])
    }

    func testServerNamedOn443IsAllowedStoredAndConnected() async throws {
        let named = "https://mac.tailnet.ts.net"
        let settings = try scratchSettings(testServerURL: named)
        XCTAssertEqual(settings.effectiveApiUrl, named, "default before anything is entered")
        XCTAssertTrue(settings.saveApiUrl(named))
        XCTAssertEqual(settings.apiUrl, named)
        XCTAssertEqual(settings.effectiveApiUrl, named)

        let result = await client(settings.effectiveApiUrl, policy: settings.serverPolicy).testConnection()
        XCTAssertEqual(result, .connected)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [named + "/api/articles"])

        // Naming one server does not open any other.
        for other in ["http://mac.tailnet.ts.net", "https://mac.tailnet.ts.net:3000", "https://mac.tailnet.ts.net:3001",
                      "https://other.tailnet.ts.net", "http://localhost:3000", "http://127.0.0.1:3000"] {
            XCTAssertFalse(settings.saveApiUrl(other), other)
            let refused = await client(other, policy: settings.serverPolicy).testConnection()
            XCTAssertEqual(refused, .refused, other)
        }
        XCTAssertEqual(settings.apiUrl, named)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [named + "/api/articles"])
    }

    /// Switch and Save used to store a refused URL and then go on with the
    /// default test server instead of the one entered.
    func testARefusedServerIsNeitherStoredNorReplacedByAnother() throws {
        let settings = try scratchSettings(testServerURL: deviceServer)
        for url in everydayServers {
            XCTAssertFalse(settings.saveApiUrl(url), url)
            XCTAssertNil(settings.apiUrl, url)
        }
        XCTAssertTrue(settings.saveApiUrl("http://localhost:3001"))
        XCTAssertFalse(settings.saveApiUrl("https://mac.tailnet.ts.net"))
        XCTAssertEqual(settings.apiUrl, "http://localhost:3001")
    }

    func testRedirectOutOfTheTestEnvironmentIsNotFollowed() async {
        let api = client("https://a.test", policy: fixturePolicy)
        do {
            let _: [String] = try await api.get(path: "/api/redirect-to-everyday")
            XCTFail("the redirect response must surface instead of being followed")
        } catch APIError.serverError(let status, _) {
            XCTAssertEqual(status, 302)
        } catch {
            XCTFail("unexpected \(error)")
        }
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), ["https://a.test/api/redirect-to-everyday"])
    }

    func testRedirectInsideTheAllowedSetIsFollowed() async throws {
        let api = client("https://a.test", policy: fixturePolicy)
        let result: [String] = try await api.get(path: "/api/redirect-to-test")
        XCTAssertEqual(result, [])
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), ["https://a.test/api/redirect-to-test", "https://b.test/api/articles"])
    }

    func testRealDevelopmentPolicyRefusesMockHostsWithoutInjection() async {
        let api = client("https://a.test", policy: developmentPolicy())
        do {
            let _: [String] = try await api.get(path: "/api/articles")
            XCTFail("reserved names are not allowed for real traffic")
        } catch APIError.destinationNotAllowed {
        } catch {
            XCTFail("unexpected \(error)")
        }
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [])
    }

    func testDefaultClientUsesTheRestrictedBuildPolicy() async {
        // No injection: the Debug host's own policy applies.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DestinationFixtureProtocol.self]
        let api = APIClient(baseUrl: "https://a.test", session: URLSession(configuration: configuration))
        let connection = await api.testConnection()
        XCTAssertEqual(connection, .refused)
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), [])
    }

    func testReleaseClientFollowsRedirectsAsBefore() async throws {
        let api = client("https://a.test", policy: .unrestricted)
        do {
            let _: [String] = try await api.get(path: "/api/redirect-to-everyday")
        } catch {}
        XCTAssertEqual(DestinationFixtureProtocol.snapshot(), ["https://a.test/api/redirect-to-everyday", "http://127.0.0.1:3000/api/articles"])
    }
}
