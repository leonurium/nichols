import Foundation
import os

public enum Log {
    public static let subsystem = Brand.bundleIdentifier
    public static let state = Logger(subsystem: subsystem, category: "state")
    public static let sim = Logger(subsystem: subsystem, category: "simulation")
    public static let ai = Logger(subsystem: subsystem, category: "ai")
    public static let touchbar = Logger(subsystem: subsystem, category: "touchbar")
    public static let app = Logger(subsystem: subsystem, category: "app")
}

public enum Migrations {
    public static func migrate(_ state: inout PetState) {
        if state.schemaVersion < 1 {
            state.schemaVersion = 1
        }
        if state.schemaVersion > PetState.currentSchemaVersion {
            // A newer build wrote this file. Do not attempt to guess; clamp down
            // to a readable state rather than corrupting it.
            state.schemaVersion = PetState.currentSchemaVersion
        }
    }
}

/// Injectable time source so tests never depend on the wall clock.
public protocol TimeSource: Sendable {
    func now() -> Date
}

public struct SystemTimeSource: TimeSource {
    public init() {}
    public func now() -> Date { Date() }
}

public struct FixedTimeSource: TimeSource {
    private let dates: [Date]
    private let state: LockedIndex

    public init(_ dates: [Date]) {
        self.dates = dates.isEmpty ? [Date()] : dates
        self.state = LockedIndex()
    }

    public func now() -> Date {
        let index = state.next()
        return dates[min(index, dates.count - 1)]
    }
}

final class LockedIndex: @unchecked Sendable {
    private let lock = NSLock()
    private var index = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let current = index
        index += 1
        return current
    }
}
