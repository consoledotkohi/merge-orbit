import Foundation

enum HUDBalanceFormat {
    static func energy(_ balance: Int) -> String {
        balance.formatted(.number.locale(Locale(identifier: "ko_KR")))
    }

    /// Only the board abbreviates energy. Truncate the fractional digits so the label never overstates a balance.
    static func boardEnergy(_ balance: Int) -> String {
        guard balance >= 1_000_000 else { return energy(balance) }
        let digits = String(balance)
        let unit = (digits.count - 1) / 4
        let whole = digits.dropLast(unit * 4)
        var fraction = digits.prefix(3).dropFirst(whole.count)
        while fraction.last == "0" { fraction.removeLast() }
        let suffix = ["", "만", "억", "조", "경"][unit]
        guard let leading = Int(whole) else { return energy(balance) }
        return energy(leading) + (fraction.isEmpty ? "" : "." + fraction) + suffix
    }

    static func display(_ balance: Int) -> String {
        let magnitude = balance.magnitude
        guard magnitude >= 1_000 else { return String(balance) }

        let divisor: UInt = magnitude >= 1_000_000 ? 1_000_000 : 1_000
        let unit = divisor == 1_000_000 ? "m" : "k"
        let sign = balance < 0 ? "-" : ""
        let whole = magnitude / divisor
        let tenths = (magnitude % divisor) / (divisor / 10)
        let fraction = tenths == 0 ? "" : ".\(tenths)"
        return "\(sign)\(whole)\(fraction)\(unit)"
    }

    /// A bounded label for magnitudes beyond the space available at HUD widths.
    /// Accessibility always carries the exact amount.
    static func narrowDisplay(_ balance: Int) -> String {
        guard balance.magnitude >= 1_000_000_000 else { return display(balance) }
        return balance < 0 ? "-999m+" : "999m+"
    }
}
