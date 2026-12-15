import Foundation

public enum EnergyPiece: Int, Hashable, Codable, Sendable {
    case one = 1
    case two = 2
    case eight = 8
    case thirty = 30
    case hundred = 100

    public var amount: Int { rawValue }

    var merged: Self? {
        switch self {
        case .one: .two
        case .two: .eight
        case .eight: .thirty
        case .thirty: .hundred
        case .hundred: nil
        }
    }
}

public struct EnergyBox: Hashable, Codable, Sendable {
    static let dropCount = 12
    public private(set) var remainingDrops = Self.dropCount

    init() {}

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        remainingDrops = try values.decode(Int.self, forKey: .remainingDrops)
        guard (1...Self.dropCount).contains(remainingDrops) else {
            throw DecodingError.dataCorruptedError(
                forKey: .remainingDrops, in: values, debugDescription: "Invalid energy box drop count"
            )
        }
    }

    mutating func takePiece() -> EnergyPiece {
        let index = Self.dropCount - remainingDrops
        remainingDrops -= 1
        return index % 3 == 2 ? .two : .one
    }
}

public enum EnergyBoxTapResult: Equatable, Sendable {
    case produced(EnergyPiece, at: BoardPosition)
    case boardFull
    case notAnEnergyBox
}

public enum EnergyPieceCollectionResult: Equatable, Sendable {
    case collected(Int)
    case capacityExceeded
    case notAnEnergyPiece
}
