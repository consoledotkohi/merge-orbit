import Foundation

enum SaveReplacement {
    private static let backupPrefix = "merge-game.backup-"
    private static let retainedCount = 3

    static func replace(
        _ data: Data,
        at saveURL: URL,
        snapshot: Data? = nil,
        now: Date = Date(),
        makeID: () -> UUID = { UUID() },
        manager: FileManager = .default,
        write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    ) throws {
        let folder = saveURL.deletingLastPathComponent()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let backup = try (snapshot != nil || manager.fileExists(atPath: saveURL.path))
            ? prepareBackup(of: saveURL, snapshot: snapshot, in: folder, now: now, makeID: makeID, manager: manager)
            : nil
        try write(data, saveURL)
        if let backup {
            pruneBackups(in: folder, keeping: backup, manager: manager)
        }
    }

    private static func prepareBackup(
        of saveURL: URL, snapshot: Data?, in folder: URL, now: Date, makeID: () -> UUID, manager: FileManager
    ) throws -> URL {
        if snapshot == nil {
            guard try saveURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else { throw CocoaError(.fileReadUnknown) }
        }
        if let contents = snapshot ?? (try? Data(contentsOf: saveURL)),
           let existing = shortIDBackups(in: folder, manager: manager).first(where: { entry in
               let stamp = String(format: "%015lld", entry.stamp)
               return Int32(exactly: entry.stamp) == nil
                   && entry.url.lastPathComponent.hasPrefix("\(backupPrefix)\(stamp)-")
                   && (try? Data(contentsOf: entry.url)) == contents
           }) {
            return existing.url
        }

        let milliseconds = Int64(now.timeIntervalSince1970 * 1_000)
        let stamp = String(format: "%015lld", milliseconds)
        while true {
            let name = "\(backupPrefix)\(stamp)-\(makeID().uuidString.prefix(8)).json"
            let backup = folder.appendingPathComponent(name)
            do {
                if let snapshot {
                    try snapshot.write(to: backup, options: .withoutOverwriting)
                } else {
                    try manager.copyItem(at: saveURL, to: backup)
                }
                return backup
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            }
        }
    }

    private static func shortIDBackups(in folder: URL, manager: FileManager) -> [(url: URL, stamp: Int64)] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        guard let files = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        else { return [] }
        return files.compactMap { file in
            let name = file.lastPathComponent
            guard name.hasPrefix(backupPrefix), file.pathExtension == "json"
            else { return nil }
            let stem = name.dropFirst(backupPrefix.count).dropLast(".json".count)
            guard let separator = stem.lastIndex(of: "-"),
                  let stamp = Int64(stem[..<separator]),
                  stem[stem.index(after: separator)...].count == 8,
                  stem[stem.index(after: separator)...].allSatisfy(\.isHexDigit),
                  let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink == false
            else { return nil }
            return (file, stamp)
        }
    }

    private static func pruneBackups(in folder: URL, keeping backup: URL, manager: FileManager) {
        guard let current = try? Data(contentsOf: backup) else { return }
        let previous = shortIDBackups(in: folder, manager: manager).filter {
            $0.url.lastPathComponent != backup.lastPathComponent
        }

        // The backup for this replacement has priority even if the clock moved backwards.
        var retained = [current]
        let dated = previous.filter { Int32(exactly: $0.stamp) == nil }.sorted {
            ($0.stamp, $0.url.lastPathComponent) > ($1.stamp, $1.url.lastPathComponent)
        }
        for entry in dated {
            if retained.count < retainedCount {
                guard let contents = try? Data(contentsOf: entry.url) else { continue }
                if !retained.contains(contents) {
                    retained.append(contents)
                    continue
                }
            }
            try? manager.removeItem(at: entry.url)
        }
        // Legacy names wrapped every 2^32 milliseconds, and copyItem can preserve source dates.
        // Keep legacy recovery points unless their bytes are already in a retained backup.
        for entry in previous where Int32(exactly: entry.stamp) != nil {
            if let contents = try? Data(contentsOf: entry.url), retained.contains(contents) {
                try? manager.removeItem(at: entry.url)
            }
        }
    }
}
