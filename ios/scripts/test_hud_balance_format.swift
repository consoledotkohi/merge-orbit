@main
enum HUDBalanceFormatTests {
    static func main() {
        let cases: [(value: Int, expected: String)] = [
            (0, "0"),
            (1, "1"),
            (999, "999"),
            (1_000, "1k"),
            (1_099, "1k"),
            (1_100, "1.1k"),
            (1_200, "1.2k"),
            (12_099, "12k"),
            (999_999, "999.9k"),
            (1_000_000, "1m"),
            (1_099_999, "1m"),
            (1_100_000, "1.1m"),
            (1_500_000, "1.5m"),
            (-1_501_000, "-1.5m"),
            (Int.max, "9223372036854.7m"),
            (Int.min, "-9223372036854.7m")
        ]
        for test in cases {
            let actual = HUDBalanceFormat.display(test.value)
            precondition(actual == test.expected, "Balance \(test.value): expected \(test.expected), got \(actual)")
        }
        precondition(HUDBalanceFormat.narrowDisplay(Int.max) == "999m+")
        precondition(HUDBalanceFormat.narrowDisplay(Int.min) == "-999m+")
        precondition(HUDBalanceFormat.narrowDisplay(999_999) == "999.9k")
        print("\(cases.count + 3) HUD balance assertions passed")
    }
}
