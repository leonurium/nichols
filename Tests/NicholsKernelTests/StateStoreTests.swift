import XCTest
@testable import NicholsKernel

final class StateStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nichols-tests-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func testRoundTripPreservesState() {
        let store = StateStore(directory: directory)
        var state = PetState.newborn(name: "Mochi", species: .capybara, personality: .grumpy, now: t0)
        state.satiety = 42
        state.poop = [Poop(createdAt: t0)]
        store.save(state)

        let loaded = store.load(now: t0)
        XCTAssertEqual(loaded.state?.satiety, 42)
        XCTAssertEqual(loaded.state?.name, "Mochi")
        XCTAssertEqual(loaded.state?.species, .capybara)
        XCTAssertEqual(loaded.state?.personality, .grumpy)
        XCTAssertEqual(loaded.state?.poop.count, 1)
    }

    func testLoadAppliesOfflineDecay() {
        let store = StateStore(directory: directory)
        let state = PetState.newborn(name: "Mochi", species: .cat, personality: .lazy, now: t0)
        store.save(state)

        let loaded = store.load(now: t0.addingTimeInterval(3600))
        XCTAssertEqual(loaded.state?.satiety ?? 0,
                       Balance.startSatiety - Balance.satietyPerHour,
                       accuracy: 0.01)
    }

    func testMissingFileReturnsNilWithoutError() {
        let store = StateStore(directory: directory)
        let result = store.load(now: t0)
        XCTAssertNil(result.state)
        XCTAssertFalse(result.recoveredFromCorruption)
    }

    func testCorruptFileIsBackedUpAndReported() throws {
        let store = StateStore(directory: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("this is not json".utf8).write(to: store.fileURL)

        let result = store.load(now: t0)
        XCTAssertNil(result.state)
        XCTAssertTrue(result.recoveredFromCorruption)
        let backup = try XCTUnwrap(result.backupURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path))
    }

    func testCustomPersonalitySurvivesRoundTrip() {
        let store = StateStore(directory: directory)
        let state = PetState.newborn(
            name: "Mochi", species: .cat,
            personality: .custom("dramatic and poetic"), now: t0
        )
        store.save(state)
        let loaded = store.load(now: t0)
        XCTAssertEqual(loaded.state?.personality, .custom("dramatic and poetic"))
    }
}

final class LinePoolTests: XCTestCase {
    func testEveryKeyHasBothLanguages() {
        for key in LineKey.allCases {
            let en = LinePool.options(for: key, language: .en)
            let id = LinePool.options(for: key, language: .id)
            XCTAssertFalse(en.isEmpty, "Missing English lines for \(key)")
            XCTAssertFalse(id.isEmpty, "Missing Indonesian lines for \(key)")
        }
    }

    func testSystemLanguageResolvesFromLocale() {
        XCTAssertEqual(AppLanguage.system.resolved(preferred: ["id-ID", "en-US"]), .id)
        XCTAssertEqual(AppLanguage.system.resolved(preferred: ["en-US", "id-ID"]), .en)
        XCTAssertEqual(AppLanguage.system.resolved(preferred: []), .en)
        XCTAssertEqual(AppLanguage.id.resolved(preferred: ["en-US"]), .id)
    }

    func testSeedSelectsDeterministically() {
        let a = LinePool.line(for: .hungry, language: .en, seed: 3)
        let b = LinePool.line(for: .hungry, language: .en, seed: 3)
        XCTAssertEqual(a, b)
    }

    func testNegativeSeedDoesNotCrash() {
        XCTAssertFalse(LinePool.line(for: .happy, language: .en, seed: -7).isEmpty)
    }
}
