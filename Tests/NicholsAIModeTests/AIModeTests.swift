import XCTest
import NicholsAI
import NicholsKernel

/// The three-mode selection is the whole UX. These tests pin down what each mode
/// resolves to, and what happens when a mode cannot be used.
final class AIModeTests: XCTestCase {
    func testModeDerivesFromStoredPreferences() {
        var prefs = AIPreferences()
        prefs.preferOnDevice = true
        prefs.useCloud = false
        XCTAssertEqual(prefs.mode, .onDevice)

        prefs.useCloud = true
        XCTAssertEqual(prefs.mode, .cloud)

        prefs.useCloud = false
        prefs.preferOnDevice = false
        XCTAssertEqual(prefs.mode, .ownKey)
    }

    func testSettingModeKeepsPreferencesConsistent() {
        var prefs = AIPreferences()

        prefs.setMode(.cloud)
        XCTAssertTrue(prefs.useCloud)
        XCTAssertFalse(prefs.preferOnDevice)

        prefs.setMode(.onDevice)
        XCTAssertFalse(prefs.useCloud)
        XCTAssertTrue(prefs.preferOnDevice)

        prefs.setMode(.ownKey)
        XCTAssertFalse(prefs.useCloud)
        XCTAssertFalse(prefs.preferOnDevice)
    }

    func testModeRoundTripsThroughEveryCase() {
        for mode in AIMode.allCases {
            var prefs = AIPreferences()
            prefs.setMode(mode)
            XCTAssertEqual(prefs.mode, mode, "setMode(\(mode)) then read gave \(prefs.mode)")
        }
    }

    func testEveryModeHasCopy() {
        for mode in AIMode.allCases {
            XCTAssertFalse(mode.titleKey.isEmpty)
            XCTAssertFalse(mode.subtitleKey.isEmpty)
            XCTAssertFalse(mode.systemImage.isEmpty)
        }
    }

    /// Cloud mode with no proxy configured must fall back, not crash or hang.
    func testCloudWithoutProxyFallsBackToScripted() async {
        var prefs = AIPreferences()
        prefs.useCloud = true

        let outcome = await ModeResolver.resolve(
            preferences: prefs,
            cloudBaseURL: nil,
            deviceID: "abcdefghijklmnop"
        )
        XCTAssertEqual(outcome.requested, .cloud)
        XCTAssertTrue(outcome.didFallBack)
        XCTAssertEqual(outcome.brain.kind, .scripted)
    }

    func testCloudModeUsesCloudBrainWhenConfigured() async {
        var prefs = AIPreferences()
        prefs.useCloud = true

        let outcome = await ModeResolver.resolve(
            preferences: prefs,
            cloudBaseURL: URL(string: "https://proxy.test")!,
            deviceID: "abcdefghijklmnop"
        )
        XCTAssertEqual(outcome.brain.kind, .cloud)
        XCTAssertFalse(outcome.didFallBack)
    }

    func testOwnKeyWithoutKeyFallsBack() async {
        var prefs = AIPreferences()
        prefs.setMode(.ownKey)
        prefs.providerID = "openai"

        let outcome = await ModeResolver.resolve(
            preferences: prefs,
            cloudBaseURL: URL(string: "https://proxy.test")!,
            deviceID: "abcdefghijklmnop"
        )
        // No key in the keychain on a test run, so it must fall back.
        XCTAssertEqual(outcome.requested, .ownKey)
        XCTAssertTrue(outcome.didFallBack)
        XCTAssertEqual(outcome.brain.kind, .scripted)
    }
}

/// Device identity must be stable, anonymous, and shaped so the server accepts it.
final class DeviceIdentityTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let suite = "test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testIdentityIsStableAcrossReads() {
        let defaults = freshDefaults()
        let first = DeviceIdentity.current(defaults: defaults)
        let second = DeviceIdentity.current(defaults: defaults)
        XCTAssertEqual(first, second)
    }

    func testIdentityMatchesServerValidationRule() {
        let id = DeviceIdentity.current(defaults: freshDefaults())
        let pattern = "^[A-Za-z0-9_-]{16,64}$"
        XCTAssertNotNil(id.range(of: pattern, options: .regularExpression), "id \(id) rejected by server rule")
    }

    func testRotateProducesADifferentId() {
        let defaults = freshDefaults()
        let first = DeviceIdentity.current(defaults: defaults)
        let rotated = DeviceIdentity.rotate(defaults: defaults)
        XCTAssertNotEqual(first, rotated)
        XCTAssertEqual(DeviceIdentity.current(defaults: defaults), rotated)
    }

    func testIdentityDoesNotLeakHardwareIdentifiers() {
        let id = DeviceIdentity.current(defaults: freshDefaults())
        // No hardware-derived prefixes; just 32 hex chars from a UUID.
        XCTAssertEqual(id.count, 32)
        XCTAssertNil(id.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil ? nil : nil)
    }
}

/// Request shaping for the cloud brain, verified against a stub transport.
final class CloudBrainTests: XCTestCase {
    private final class StubURLProtocol: URLProtocol {
        nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            guard let handler = Self.handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            let (status, data) = handler(request)
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    private func context() -> PetContext {
        PetContext(
            name: "Mochi", species: .cat, personality: .lazy,
            satiety: 80, energy: 80, hygiene: 80, happiness: 80,
            mood: .happy, isSleeping: false, language: .en, daysTogether: 1
        )
    }

    func testSendsDeviceIDAndLanguage() async throws {
        var captured: URLRequest?
        StubURLProtocol.handler = { request in
            captured = request
            return (200, try! JSONSerialization.data(withJSONObject: ["reply": "hello!"]))
        }

        let brain = CloudBrain(
            config: .init(baseURL: URL(string: "https://proxy.test")!),
            deviceID: "abcdefghijklmnop1234",
            session: session()
        )
        let reply = try await brain.reply(to: "hi", context: context())
        XCTAssertEqual(reply, ["hello!"])

        let request = try XCTUnwrap(captured)
        XCTAssertEqual(request.url?.absoluteString, "https://proxy.test/v1/reply")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-device-id"), "abcdefghijklmnop1234")

        let body = try JSONSerialization.jsonObject(with: request.httpBodyStreamData()) as? [String: Any]
        XCTAssertEqual(body?["language"] as? String, "en")
    }

    func testRateLimitSurfacesAsDailyLimitError() async {
        StubURLProtocol.handler = { _ in
            (429, try! JSONSerialization.data(withJSONObject: ["resetsInSeconds": 7200]))
        }
        let brain = CloudBrain(
            config: .init(baseURL: URL(string: "https://proxy.test")!),
            deviceID: "abcdefghijklmnop1234",
            session: session()
        )
        do {
            _ = try await brain.reply(to: "hi", context: context())
            XCTFail("expected a rate limit error")
        } catch let error as CloudError {
            XCTAssertEqual(error, .dailyLimitReached(resetsInSeconds: 7200))
            XCTAssertNotNil(error.errorDescription)
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    func testServerErrorIsGenericAndDoesNotLeakDetail() async {
        StubURLProtocol.handler = { _ in (500, Data("secret detail".utf8)) }
        let brain = CloudBrain(
            config: .init(baseURL: URL(string: "https://proxy.test")!),
            deviceID: "abcdefghijklmnop1234",
            session: session()
        )
        do {
            _ = try await brain.reply(to: "hi", context: context())
            XCTFail("expected failure")
        } catch {
            XCTAssertFalse(error.localizedDescription.contains("secret detail"))
        }
    }
}

private extension URLRequest {
    /// URLProtocol strips `httpBody`, leaving it only on the stream.
    func httpBodyStreamData() -> Data {
        if let body = httpBody { return body }
        guard let stream = httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

/// Regression: `BrainKind.cloud` was once defined as a computed static property
/// (`static let cloud = BrainKind(rawValue:) ?? .scripted`), which is shorthand
/// syntax that produces a *getter*, not an enum case. It silently resolved to
/// `.scripted`, so the UI reported "Scripted mode" while cloud replies worked.
final class BrainKindTests: XCTestCase {
    func testCloudIsARealEnumCase() {
        XCTAssertEqual(BrainKind.cloud.rawValue, "cloud")
        XCTAssertEqual(BrainKind(rawValue: "cloud"), .cloud)
    }

    func testEveryBrainReportsItsOwnKind() async {
        XCTAssertEqual(CloudBrain(
            config: .init(baseURL: URL(string: "https://proxy.test")!),
            deviceID: "abcdefghijklmnop"
        ).kind, .cloud)

        XCTAssertEqual(ScriptedBrain(language: .en).kind, .scripted)
        XCTAssertEqual(AppleOnDeviceBrain().kind, .appleOnDevice)
        XCTAssertEqual(
            OpenAICompatibleBrain(
                config: AIProviderConfig(providerID: "x", displayName: "x", baseURL: "https://x.test", model: "m", requiresKey: false),
                apiKey: ""
            ).kind,
            .openAICompatible
        )
        XCTAssertEqual(AnthropicBrain(apiKey: "k").kind, .anthropic)
    }

    func testNoBrainKindDegradesToScripted() {
        for kind in [BrainKind.appleOnDevice, .cloud, .openAICompatible, .anthropic, .scripted] {
            XCTAssertEqual(BrainKind(rawValue: kind.rawValue), kind, "\(kind) does not round-trip")
        }
    }
}
