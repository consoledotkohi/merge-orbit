import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct ClayBadge: View {
    enum Content {
        case check(size: CGFloat)
        case quantity(String)
        case multiplier(Int)
    }

    let content: Content
    var raised = false

    var body: some View {
        face
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var face: some View {
        switch content {
        case .check(let size):
            Image(decorative: "clay-check")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: ToyPlanetSurface.ink.opacity(Theme.Shadow.badgeOpacity),
                        radius: Theme.Shadow.badgeRadius, y: Theme.Shadow.badgeOffset)
        case .quantity(let value):
            Text(value)
                .font(Theme.Typography.roundedDigits(10))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: true)
                .foregroundStyle(ToyPlanetSurface.ink)
                .padding(.horizontal, Theme.Inset.chip)
                .padding(.vertical, 2)
                .background {
                    Capsule()
                        .fill(.white)
                        .shadow(color: ToyPlanetSurface.ink.opacity(raised ? Theme.Shadow.badgeOpacity : 0),
                                radius: Theme.Shadow.badgeRadius, y: Theme.Shadow.badgeOffset)
                }
        case .multiplier(let value):
            Text("×\(value)")
                .font(Theme.Typography.roundedDigits(12))
                .foregroundStyle(ToyPlanetSurface.ink)
                .frame(width: 24, height: 18)
                .background {
                    ClaySurface(radius: 9, tone: value == 1 ? .gray : .selected, elevation: .low)
                }
        }
    }
}

struct ClayArtShadow: View {
    let width: CGFloat

    var body: some View {
        Ellipse().fill(ToyPlanetSurface.ink.opacity(0.17))
            .frame(width: width, height: 11)
            .blur(radius: 4)
            .accessibilityHidden(true)
    }
}

struct InfoButton: View {
    let label: String
    var iconSize: CGFloat = 20
    var alignment: Alignment = .topTrailing
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(decorative: "clay-info").resizable().scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(ClayPressStyle())
        .accessibilityLabel(label)
    }
}

struct ClaySurface: View {
    enum Elevation { case standard, low, toolbar }

    enum Tone: Equatable {
        case cream, cushion, selected, mint, gold, locked, gray, violet, shelf
        case villageShop, villageMerge, villageWardrobe
        case custom(top: Color, bottom: Color)
    }

    let radius: CGFloat
    var tone: Tone = .cream
    var awningStripe = false
    var inset: CGFloat = 0
    var shadowTint: Color?
    var elevation: Elevation = .standard

    private var colors: [Color] {
        switch tone {
        case .villageShop:
            [Color(red: 255 / 255, green: 169 / 255, blue: 208 / 255),
             Color(red: 242 / 255, green: 122 / 255, blue: 174 / 255)]
        case .villageMerge:
            [Color(red: 255 / 255, green: 212 / 255, blue: 94 / 255),
             Color(red: 245 / 255, green: 194 / 255, blue: 74 / 255)]
        case .villageWardrobe:
            [Color(red: 205 / 255, green: 184 / 255, blue: 255 / 255),
             Color(red: 169 / 255, green: 140 / 255, blue: 232 / 255)]
        case .custom(let top, let bottom): [top, bottom]
        case .cream: [Color(red: 1, green: 0.98, blue: 1), Color(red: 0.95, green: 0.93, blue: 1)]
        case .cushion: [Color(red: 1, green: 0.99, blue: 0.96), Color(red: 0.97, green: 0.90, blue: 0.85)]
        case .selected: [Color(red: 1, green: 0.91, blue: 0.95), Color(red: 0.96, green: 0.71, blue: 0.84)]
        case .mint: [Color(red: 0.93, green: 0.99, blue: 0.89), Color(red: 0.75, green: 0.91, blue: 0.73)]
        case .gold: [Color(red: 1, green: 0.98, blue: 0.80), Color(red: 1, green: 0.90, blue: 0.55), Color(red: 1, green: 0.84, blue: 0.46)]
        case .locked: [Color(red: 0.92, green: 0.87, blue: 0.95), Color(red: 0.85, green: 0.79, blue: 0.91)]
        case .gray: [Color(white: 0.94), Color(white: 0.82)]
        case .violet: [Color(red: 0.98, green: 0.91, blue: 1), Color(red: 0.81, green: 0.70, blue: 0.96)]
        case .shelf: [Color(red: 1, green: 0.92, blue: 0.95), Color(red: 0.96, green: 0.83, blue: 0.93)]
        }
    }

    var body: some View {
        let top = awningStripe ? 0 : radius
        let low = elevation == .low
        let toolbar = elevation == .toolbar
        let tintOpacity = tone == .gold ? 1 : low ? 0.32 : toolbar ? 0.90 : 0.86
        let inkOpacity = low ? 0.08 : toolbar ? 0.12 : tone == .locked ? 0.06 : 0.18
        let base = shadowTint ?? (tone == .gold ? Color(red: 0.91, green: 0.64, blue: 0.31) : colors[1])
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: radius,
                                           bottomTrailingRadius: radius, topTrailingRadius: top)
            .inset(by: inset)
        shape
            .fill(.linearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.fill(.radialGradient(colors: [.white.opacity(0.65), .clear],
                                            center: .top, startRadius: 1, endRadius: 65))
            }
            .overlay {
                if !awningStripe {
                    shape.strokeBorder(.linearGradient(colors: [.white.opacity(0.82), .white.opacity(0.12)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .shadow(color: base.opacity(awningStripe ? 0 : tintOpacity),
                    radius: tone == .gold ? 0 : low || toolbar ? 0.75 : 1.5, y: low ? 1 : 3)
            .shadow(color: ToyPlanetSurface.ink.opacity(awningStripe ? 0 : inkOpacity),
                    radius: low ? 1.5 : toolbar ? 2 : 3, y: low ? 1.5 : toolbar ? 2 : 4)
            .accessibilityHidden(true)
    }
}

struct ClayPressStyle: PointerButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var depth: CGFloat = 2
    var shade = 0.06
    var pointerPressed = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(ClayPressFeedback(
            pressed: configuration.isPressed || pointerPressed, depth: reduced ? 0 : depth, shade: shade
        ))
    }
}

private struct ClayPressFeedback: ViewModifier {
    let pressed: Bool
    let depth: CGFloat
    let shade: Double

    func body(content: Content) -> some View {
        content
            .brightness(pressed ? -shade : 0)
            .offset(y: pressed ? depth : 0)
    }
}

struct MoonlightClosePlate: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(.linearGradient(colors: [.white, Color(red: 0.93, green: 0.89, blue: 1)],
                                  startPoint: .top, endPoint: .bottom))
            .frame(width: 44, height: 44)
            .shadow(color: Color(red: 0.71, green: 0.62, blue: 0.85), radius: 0, y: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct MoonlightCloseFace: View {
    var symbol = "xmark"
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .black))
            .foregroundStyle(Color(red: 0.33, green: 0.25, blue: 0.49))
            .frame(width: 44, height: 44)
            .background { MoonlightClosePlate() }
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

struct CloseButton: View {
    enum Size { case compact, glyph }

    var label = "닫기"
    var size: Size = .compact
    var tone: ClaySurface.Tone = .selected
    var tint: Color = ToyPlanetSurface.ink
    let action: () -> Void

    var body: some View {
        BoundedButton(actionID: label, style: ClayPressStyle(), shieldsRepeat: true, action: action) { face }
            .accessibilityLabel(label)
    }

    @ViewBuilder private var face: some View {
        if size == .glyph {
            ClayCloseGlyph(font: .system(size: 17, weight: .black), tint: tint)
                .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                .contentShape(Rectangle())
        } else {
            MoonlightCloseFace()
        }
    }
}

extension View {
    func clayTile(radius: CGFloat = Theme.Radius.tile, fill: Color, border: Color = .clear,
                  borderWidth: CGFloat = 0) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return background(fill, in: shape)
            .overlay { shape.strokeBorder(border, lineWidth: borderWidth).allowsHitTesting(false) }
    }

    func clayCard(radius: CGFloat = Theme.Radius.card, inset: CGFloat = Theme.Inset.card, tone: ClaySurface.Tone = .cream) -> some View {
        padding(inset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(ToyPlanetSurface.ink)
            .background { ClaySurface(radius: radius, tone: tone) }
    }
}

struct ClayActionStyle: PointerButtonStyle {
    enum Tone { case action, currencyPrice, cashPrice, green, gold, sky, grey }

    var tone: Tone = .green
    var height: CGFloat = Theme.Touch.actionHeight
    var radius: CGFloat = Theme.Radius.tile
    var insets = EdgeInsets(top: Theme.Inset.compact, leading: 5,
                            bottom: Theme.Inset.compact, trailing: 5)
    var alignment: Alignment = .center
    var surfaceTone: ClaySurface.Tone?
    var disabledTone: ClaySurface.Tone = .locked
    var labelFont: Font?
    var labelColor: Color = ToyPlanetSurface.ink
    var disabledLabelColor: Color?
    var elevation: ClaySurface.Elevation = .standard
    var disabledElevation: ClaySurface.Elevation?
    var expands = true
    var pointerPressed = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var surface: ClaySurface.Tone {
        guard enabled else { return disabledTone }
        if let surfaceTone { return surfaceTone }
        switch tone {
        case .action, .green: return .mint
        case .currencyPrice, .cashPrice, .gold: return .gold
        case .sky: return .violet
        case .grey: return .locked
        }
    }

    private var defaultFont: Font {
        switch tone {
        case .currencyPrice, .cashPrice: .system(.subheadline, design: .rounded, weight: .heavy)
        default: height >= Theme.Touch.actionHeight ? Moonlight.action : .headline.bold()
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(labelFont ?? defaultFont)
            .foregroundStyle(enabled ? labelColor : disabledLabelColor ?? labelColor)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(insets)
            .frame(minWidth: Theme.Touch.minimum, maxWidth: expands ? .infinity : nil,
                   minHeight: max(Theme.Touch.minimum, height), alignment: alignment)
            .background { ClaySurface(radius: radius, tone: surface, elevation: enabled ? elevation : disabledElevation ?? elevation) }
            .modifier(ClayPressFeedback(pressed: configuration.isPressed || pointerPressed, depth: reduced ? 0 : 2, shade: 0.05))
            .contentShape(Rectangle())
    }
}

protocol PointerButtonStyle: ButtonStyle {
    var pointerPressed: Bool { get set }
}

typealias BoundedClayAction<Label: View> = BoundedButton<ClayActionStyle, Label>

struct ClayConfirmation<Value> {
    let id = UUID()
    let value: Value
}

struct ClayConfirmationActions<CancelLabel: View, ConfirmLabel: View>: View {
    let id: UUID
    var spacing: CGFloat = 9
    var cancelStyle = ClayActionStyle(tone: .grey)
    var confirmStyle = ClayActionStyle(tone: .action)
    let isCurrent: () -> Bool
    var confirmContact: ButtonContact?
    let cancel: () -> Void
    let confirm: () -> Void
    @ViewBuilder let cancelLabel: () -> CancelLabel
    @ViewBuilder let confirmLabel: () -> ConfirmLabel

    private enum ActionID: Hashable {
        case cancel(UUID)
        case confirm(UUID)
    }

    var body: some View {
        HStack(spacing: spacing) {
            BoundedClayAction(actionID: ActionID.cancel(id), style: cancelStyle,
                              isCurrent: isCurrent, action: cancel, label: cancelLabel)
                .keyboardShortcut(.cancelAction)
            BoundedClayAction(actionID: ActionID.confirm(id), style: confirmStyle,
                              isCurrent: isCurrent, contact: confirmContact, action: confirm, label: confirmLabel)
        }
    }
}


/// Keeps the native Button for focus and activation while UIKit tracks pointer
/// contacts against the unshifted layout bounds.
struct ButtonContact {
    let begin: (CGPoint) -> Bool
    var end: () -> Void = {}
}

struct BoundedButton<Style: PointerButtonStyle, Label: View>: View {
    let actionID: AnyHashable
    let style: Style
    var isCurrent: () -> Bool = { true }
    var requiresSingleContact = false
    var shieldsRepeat = false
    var accountTransition = false
    var contact: ButtonContact?
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @Environment(\.isEnabled) private var enabled
    @State private var pressed = false

    var body: some View {
        var style = style
        style.pointerPressed = enabled && pressed
        return Button(action: activate, label: label)
            .buttonStyle(style)
            .allowsHitTesting(false)
            .overlay {
                BoundedActionTouchSurface(actionID: actionID, enabled: enabled, isCurrent: isCurrent,
                                          requiresSingleContact: requiresSingleContact, shieldsRepeat: shieldsRepeat,
                                          accountTransition: accountTransition, contact: contact, action: activate) {
                    pressed = $0
                }
                .accessibilityHidden(true)
            }
            .onChange(of: actionID) { pressed = false }
            .onChange(of: enabled) { pressed = false }
    }

    private func activate() {
        guard enabled, isCurrent() else { return }
        action()
    }
}

/// Keep the dismissed control's hit area out of the parent route until taps stop.
private final class AccountTouchShield: UIView {
    private var protection: AccountTransitionGuard?

    static func arm(in window: UIWindow, at point: CGPoint) {
        let guardWindow = AccountTransitionGuard(point: point, now: .now)
        let shield = AccountTouchShield(frame: window.bounds)
        shield.protection = guardWindow
        shield.accessibilityElementsHidden = true
        window.addSubview(shield)
        Task { @MainActor [weak shield] in
            try? await Task.sleep(until: guardWindow.until, clock: .continuous)
            shield?.removeFromSuperview()
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        protection?.blocks(point, at: .now) == true
    }
}

private final class RepeatTouchShield: UIView {
    private var expiry: Task<Void, Never>?

    func arm() {
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.removeFromSuperview()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { arm() }
}

/// Let UIKit own both activation and hit testing for modal close controls.
/// A separate gesture overlay would hide the semantic button from direct AX taps.
struct ModalCloseControl: UIViewRepresentable {
    let label: String
    let identifier: String
    let action: () -> Void

    final class Control: UIButton {
        var close: (() -> Void)?

        @objc func activateClose() {
            guard isEnabled, let window, window.windowScene?.activationState == .foregroundActive else { return }
            let shield = RepeatTouchShield(frame: convert(bounds, to: window))
            shield.accessibilityElementsHidden = true
            window.addSubview(shield)
            shield.arm()
            close?()
        }

        override var isHighlighted: Bool {
            didSet { alpha = isHighlighted ? 0.62 : 1 }
        }
    }

    func makeUIView(context: Context) -> Control {
        let control = Control(type: .custom)
        control.addTarget(control, action: #selector(Control.activateClose), for: .primaryActionTriggered)
        control.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(
            pointSize: 17, weight: .black)), for: .normal)
        control.tintColor = UIColor(red: 0.33, green: 0.25, blue: 0.49, alpha: 1)
        return control
    }

    func updateUIView(_ control: Control, context: Context) {
        control.isEnabled = context.environment.isEnabled
        control.accessibilityIdentifier = identifier
        control.accessibilityLabel = label
        control.close = action
    }
}

private struct BoundedActionTouchSurface: UIViewRepresentable {
    let actionID: AnyHashable
    let enabled: Bool
    let isCurrent: () -> Bool
    let requiresSingleContact: Bool
    let shieldsRepeat: Bool
    let accountTransition: Bool
    let contact: ButtonContact?
    let action: () -> Void
    let onPressChange: (Bool) -> Void

    func makeCoordinator() -> PointerPress {
        let press = PointerPress()
        press.cancelsTouchesInView = false
        press.observeDeactivation()
        return press
    }

    func makeUIView(context: Context) -> UIView {
        let press = context.coordinator
        let view = TouchView(press: press, tracksWindow: requiresSingleContact)
        press.surface = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let press = context.coordinator
        if press.actionID != actionID || !enabled { press.trackingTouch = nil }
        press.actionID = actionID
        press.isCurrent = isCurrent
        press.contact = contact
        press.shieldsRepeat = shieldsRepeat
        press.accountTransition = accountTransition
        press.action = action
        press.onPressChange = onPressChange
        view.isUserInteractionEnabled = enabled
    }

    static func dismantleUIView(_ view: UIView, coordinator: PointerPress) {
        NotificationCenter.default.removeObserver(coordinator)
        coordinator.onPressChange = nil
        coordinator.action = nil
        coordinator.isCurrent = nil
        coordinator.invalidatePress()
        coordinator.view?.removeGestureRecognizer(coordinator)
    }

    private final class TouchView: UIView {
        private let press: PointerPress
        private let tracksWindow: Bool

        init(press: PointerPress, tracksWindow: Bool) {
            self.press = press
            self.tracksWindow = tracksWindow
            super.init(frame: .zero)
            if !tracksWindow { addGestureRecognizer(press) }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard tracksWindow else { return }
            press.invalidatePress()
            press.view?.removeGestureRecognizer(press)
            window?.addGestureRecognizer(press)
        }
    }

    // Observe down immediately, even while a scroll view delays delivery to its
    // content. Stay possible until release so its pan can cancel the press.
    final class PointerPress: UIGestureRecognizer {
        var actionID: AnyHashable?
        var action: (() -> Void)?
        var isCurrent: (() -> Bool)?
        var onPressChange: ((Bool) -> Void)?
        weak var trackingTouch: UITouch?
        weak var surface: UIView?
        private var start = CGPoint.zero

        func observeDeactivation() {
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(appWillDeactivate(_:)),
                               name: UIApplication.willResignActiveNotification, object: nil)
            center.addObserver(self, selector: #selector(sceneWillDeactivate(_:)),
                               name: UIScene.willDeactivateNotification, object: nil)
        }

        @objc private func appWillDeactivate(_ notification: Notification) {
            invalidatePress()
        }

        @objc private func sceneWillDeactivate(_ notification: Notification) {
            guard let scene = view?.window?.windowScene, notification.object as? UIScene === scene else { return }
            invalidatePress()
        }

        func invalidatePress() {
            guard trackingTouch != nil else { return }
            clearPress()
            if state == .possible { state = .failed }
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            let tracksWindow = view !== surface
            guard trackingTouch == nil, let touch = touches.first, contains(touch),
                  !tracksWindow || (touches.count == 1 && touch.view === surface) else {
                clearPress()
                state = .failed
                return
            }
            trackingTouch = touch
            rejected = contact?.begin(touch.location(in: nil)) == false
            if rejected { return }
            start = touch.location(in: view)
            onPressChange?(true)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard !rejected, let touch = trackingTouch, touches.contains(touch), !isValidRelease(touch) else { return }
            state = .failed
            clearPress()
        }

        var shieldsRepeat = false
        var accountTransition = false
        var contact: ButtonContact?
        private var rejected = false

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard !rejected, let touch = trackingTouch, touches.contains(touch), isValidRelease(touch) else {
                clearPress()
                state = .failed
                return
            }
            clearPress()
            state = .recognized
            if accountTransition, let window = surface?.window {
                AccountTouchShield.arm(in: window, at: touch.location(in: window))
            } else if shieldsRepeat, let surface, let window = surface.window {
                let shield = RepeatTouchShield(frame: surface.convert(surface.bounds, to: window))
                window.addSubview(shield)
                shield.arm()
            }
            action?()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            state = .failed
            clearPress()
        }

        override func reset() {
            super.reset()
            clearPress()
        }

        private func isValidRelease(_ touch: UITouch) -> Bool {
            guard contains(touch) else { return false }
            guard view !== surface else { return true }
            let point = touch.location(in: view)
            return hypot(point.x - start.x, point.y - start.y) <= 10
        }

        private func contains(_ touch: UITouch) -> Bool {
            guard isCurrent?() == true, UIApplication.shared.applicationState == .active,
                  let view = surface, view.isUserInteractionEnabled, let window = view.window,
                  window.windowScene.map({ $0.activationState == .foregroundActive }) ?? true else { return false }
            return view.bounds.contains(touch.location(in: view))
        }

        private func clearPress() {
            guard trackingTouch != nil else { return }
            trackingTouch = nil
            rejected = false
            contact?.end()
            onPressChange?(false)
        }
    }
}

struct CurrencyAmount: View {
    let currency: Currency
    let amount: Int
    var iconSize: CGFloat = 21
    var minimumScale: CGFloat = 0.6
    var spacing: CGFloat = Theme.Spacing.tight

    var body: some View {
        HStack(spacing: spacing) {
            CurrencyIcon(currency: currency, size: iconSize)
            Text(amount.formatted())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(minimumScale)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(currency.name) \(amount.formatted())")
    }
}

struct CashPriceLabel: View {
    let amount: Int

    var body: some View {
        Text(won(amount))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}


struct ClayCloseGlyph: View {
    var font: Font = .caption2.bold()
    var tint: Color = ToyPlanetSurface.ink

    var body: some View {
        Image(systemName: "xmark")
            .font(font)
            .foregroundStyle(tint)
            .accessibilityHidden(true)
    }
}

struct ClayTabButton<Label: View>: View {
    let id: AnyHashable
    let selected: Bool
    var tone: ClaySurface.Tone = .selected
    var idleTone: ClaySurface.Tone?
    var radius: CGFloat = 16
    var elevation: ClaySurface.Elevation = .standard
    var pressDepth: CGFloat = 0
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        BoundedButton(actionID: id, style: ClayPressStyle(depth: pressDepth), action: action) {
            label()
                .background {
                    if let fill = selected ? tone : idleTone {
                        ClaySurface(radius: radius, tone: fill, elevation: elevation)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ClayGestureGuide: View {
    let start: CGPoint
    let end: CGPoint?
    let side: CGFloat
    let paused: Bool
    @State private var began = Date()
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused || finished)) { tick in
            let elapsed = max(0, tick.date.timeIntervalSince(began))
            let t = elapsed.truncatingRemainder(dividingBy: 2.45)
            let phase = min(1, max(0, (t - 0.58) / 0.92))
            let travel = phase * phase * (3 - 2 * phase)
            let point = end ?? start
            let press = min(1, max(0, min((t - 0.27) * 5, ((end == nil ? 0.77 : 1.7) - t) * 5)))
            let alpha = min(1, max(0, min(t * 6, ((end == nil ? 1.18 : 2.0) - t) * 4)))
            let x = start.x + (point.x - start.x) * travel
            let y = start.y + (point.y - start.y) * travel
            ZStack {
                Circle().stroke(ToyPlanetPanels.panelGold, lineWidth: 3)
                    .frame(width: side, height: side)
                    .scaleEffect(0.35 + press * 0.6).opacity(press)
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: side * 0.64, weight: .heavy))
                    .foregroundStyle(ToyPlanetSurface.cream)
                    .shadow(color: ToyPlanetSurface.ink, radius: 1.2, y: 2)
                    .shadow(color: ToyPlanetSurface.edge, radius: 1)
                    .scaleEffect(1 - press * 0.18)
                    .offset(x: side * 0.28, y: side * 0.28 - (1 - press) * 7)
            }
            .opacity(elapsed < 4.9 ? alpha : 0).position(x: x, y: y)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(4_900))
            if !Task.isCancelled { finished = true }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
