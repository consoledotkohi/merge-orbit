import Foundation

public struct FreeGeneratorPartnerQuote: Equatable, Sendable {
    public let generator: Generator
    public let source: BoardPosition
    public let destination: BoardPosition
}

public struct ProcessingUpgradeQuote: Equatable, Sendable {
    public let machine: ProcessingMachine
    public let position: BoardPosition
    public let level: Int
}

struct GameUpgrades: Codable, Sendable {
    struct Target: Codable, Sendable {
        let chain: ItemChain
        let level: Int
        var completedOrders = 0
    }

    var target: Target?
    var claimedPartnerLevels: [String: Set<Int>] = [:]
    var machineClaims: [String: Int] = [:]
    var machineLevels: [String: Int] = [:]

    static func partnerRequirement(for level: Int) -> Int? {
        switch level {
        case 1: 8
        case 2: 16
        case 3: 32
        case 4: 64
        default: nil
        }
    }

    static func machineRequirement(for level: Int) -> Int? {
        switch level {
        case 1: 8
        case 2: 20
        default: nil
        }
    }

    func partnerClaimed(_ chain: ItemChain, level: Int) -> Bool {
        claimedPartnerLevels[chain.rawValue]?.contains(level) == true
    }

    mutating func claimPartner(_ generator: Generator) {
        claimedPartnerLevels[generator.chain.rawValue, default: []].insert(generator.level)
        target = nil
    }

    func machineLevel(_ machine: ProcessingMachine) -> Int {
        machineLevels[machine.rawValue, default: 1]
    }

    var trackedMachines: [ProcessingMachine] {
        Set(machineClaims.keys).union(machineLevels.keys).compactMap(ProcessingMachine.init(rawValue:))
    }

    var isValid: Bool {
        if let target {
            guard ItemChain.allCases.contains(target.chain),
                  let limit = Self.partnerRequirement(for: target.level),
                  (0...limit).contains(target.completedOrders),
                  !partnerClaimed(target.chain, level: target.level) else { return false }
        }
        return claimedPartnerLevels.allSatisfy { key, levels in
            ItemChain.allCases.contains { $0.rawValue == key } && levels.allSatisfy { (1...4).contains($0) }
        } && machineClaims.allSatisfy { key, count in
            ProcessingMachine(rawValue: key) != nil && (1...20).contains(count)
        } && machineLevels.allSatisfy { key, level in
            ProcessingMachine(rawValue: key) != nil && (2...3).contains(level)
                && machineClaims[key, default: 0] >= (Self.machineRequirement(for: level - 1) ?? Int.max)
        }
    }
}

/// Persists a candidate before publishing it. Call synchronously on the store's actor.
public enum UpgradeSave {
    public struct Revision: Equatable, Sendable {
        public let restore: Int
        public let interaction: Int

        public init(restore: Int, interaction: Int) {
            self.restore = restore
            self.interaction = interaction
        }
    }

    public static func commit<Value>(
        _ current: MergeGame, expected: Revision, currentRevision: Revision,
        change: (inout MergeGame) -> Value?, persist: (MergeGame) throws -> Data
    ) throws -> (game: MergeGame, value: Value, bytes: Data)? {
        guard expected == currentRevision else { return nil }
        var candidate = current
        guard let value = change(&candidate) else { return nil }
        let bytes = try persist(candidate)
        return (candidate, value, bytes)
    }
}
