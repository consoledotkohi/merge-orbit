enum HUDBalanceFormat {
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
