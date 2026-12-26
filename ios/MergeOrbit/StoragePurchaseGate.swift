import Foundation

struct StoragePurchaseGate {
    static let presentationDelay: Duration = .milliseconds(450)
    static let repeatDelay: Duration = .milliseconds(900)
    private(set) var availableAt: ContinuousClock.Instant?
    private var nearPriceUntil: ContinuousClock.Instant?
    private var pricePoint: CGPoint?
    private var blocked = false

    mutating func present(at now: ContinuousClock.Instant, pricePoint: CGPoint? = nil) {
        guard availableAt == nil else { return }
        self.pricePoint = pricePoint
        blocked = false
        availableAt = now + Self.presentationDelay
        nearPriceUntil = now + Self.repeatDelay
    }

    func accepts(at now: ContinuousClock.Instant) -> Bool {
        !blocked && availableAt.map { now >= $0 } == true
    }

    mutating func begin(at now: ContinuousClock.Instant, point: CGPoint) -> Bool {
        let nearPrice = pricePoint.map { hypot(point.x - $0.x, point.y - $0.y) <= 22 } ?? false
        blocked = !accepts(at: now) || (nearPrice && nearPriceUntil.map { now < $0 } == true)
        return !blocked
    }

    // Only the original presentation sets the deadlines. A rejected contact stays
    // rejected through its release, even when held across both deadlines.
    mutating func end() { blocked = false }

    mutating func invalidate() { self = Self() }
}

/// Storage R6 uses a fixed title above the five-column grid.
struct StoragePanelMetrics {
    let width: CGFloat
    let closeSide: CGFloat
    let closeInset: CGFloat
    let gap: CGFloat
    let slot: CGFloat
    var titleInset: CGFloat { closeInset - (52 - closeSide) / 2 }

    init(screenWidth: CGFloat) {
        width = min(max(0, screenWidth - 32), 400)
        switch screenWidth {
        case 440...: (closeSide, closeInset) = (52, 12)
        case 390...: (closeSide, closeInset) = (48, 10)
        case 375...: (closeSide, closeInset) = (46, 7.5)
        default: (closeSide, closeInset) = (44, 5)
        }
        gap = (width * 0.02).rounded()
        slot = max(44, floor((width - 30 - 4 * gap) / 5))
    }
}
