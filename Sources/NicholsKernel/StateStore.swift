import Foundation

/// Atomic, versioned JSON persistence for `PetState`.
public final class StateStore: @unchecked Sendable {
    public struct LoadResult {
        public var state: PetState?
        public var recoveredFromCorruption: Bool
        public var backupURL: URL?
    }

    private let directory: URL
    private let fileName = "pet.json"
    private let queue = DispatchQueue(label: "\(Brand.bundleIdentifier).statestore")

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent(Brand.bundleIdentifier, isDirectory: true)
        }
    }

    public var fileURL: URL { directory.appendingPathComponent(fileName, isDirectory: false) }

    public func load(now: Date = Date()) -> LoadResult {
        queue.sync {
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                return LoadResult(state: nil, recoveredFromCorruption: false, backupURL: nil)
            }
            do {
                let data = try Data(contentsOf: fileURL)
                var state = try decodeState(from: data)
                Migrations.migrate(&state)
                Decay.advance(&state, to: now)
                return LoadResult(state: state, recoveredFromCorruption: false, backupURL: nil)
            } catch {
                let stamp = Int(Date().timeIntervalSince1970)
                let backup = directory.appendingPathComponent("pet.json.corrupt-\(stamp)")
                try? FileManager.default.moveItem(at: fileURL, to: backup)
                return LoadResult(state: nil, recoveredFromCorruption: true, backupURL: backup)
            }
        }
    }

    public func save(_ state: PetState) {
        queue.sync {
            do {
                try FileManager.default.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                let data = try encoder.encode(state)
                try atomicWrite(data, to: fileURL)
            } catch {
                Log.state.error("Failed to persist pet state: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Encoding

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func decodeState(from data: Data) throws -> PetState {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PetState.self, from: data)
    }

    /// Temp file in the same directory, then rename. A crash leaves the old file intact.
    private func atomicWrite(_ data: Data, to url: URL) throws {
        let temp = directory.appendingPathComponent(".\(fileName).\(UUID().uuidString).tmp")
        try data.write(to: temp, options: [.atomic])
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
        } else {
            try FileManager.default.moveItem(at: temp, to: url)
        }
    }
}
