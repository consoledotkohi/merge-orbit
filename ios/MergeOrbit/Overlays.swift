import SwiftUI
import MergeOrbitCore

// MARK: - O3 레벨업

struct LevelUpOverlay: View {
    let notice: LevelUpNotice
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .footnote) private var amountLineHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .caption2) private var compactAmountSize: CGFloat = 10
    @AccessibilityFocusState(for: .voiceOver) private var titleFocused: Bool
    @State private var shown = false

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            VStack(spacing: Theme.Spacing.regular) {
                heading.padding(.horizontal, -11).padding(.bottom, 12)
                ViewThatFits(in: .vertical) {
                    rewards.fixedSize(horizontal: false, vertical: true)
                    ScrollView { rewards.frame(maxWidth: .infinity) }
                        .scrollBounceBehavior(.basedOnSize)
                }
                Button(action: close) { Text("확인") }
                    .buttonStyle(VillageMoonSurface.action)
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(ConsoleModalPlate.ink)
            .padding(Theme.Inset.panel)
            .padding(.bottom, Theme.Inset.chip)
            .frame(maxWidth: 380)
            .background { ConsoleModalPlate() }
            .padding(.vertical, Theme.Inset.card)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .accessibilityAction(.escape) { close() }
        .onAppear {
            withAnimation(reduced ? nil : .spring(response: 0.45, dampingFraction: 0.6)) { shown = true }
            titleFocused = true
        }
    }

    private var heading: some View {
        ConsoleModalTitle(title: notice.title, emblem: "toy-planet-hud-star",
                          closeLabel: "레벨 상승 닫기", close: close) {
            $0.accessibilityLabel(notice.accessibilityTitle).accessibilityFocused($titleFocused)
        }
    }

    private var rewards: some View {
        VStack(spacing: Theme.Spacing.small) {
            VStack(spacing: 4) {
                Image(decorative: "toy-planet-hud-star").resizable().scaledToFit()
                    .frame(width: 88, height: 88)
                    .scaleEffect(shown || reduced ? 1 : 0.4)
                Text("Lv. \(notice.level)").font(.title3.bold())
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background { VillageMoonHero() }
            .accessibilityHidden(true)

            let vertical = VStack(spacing: Theme.Spacing.small) {
                rewardTiles(horizontal: false)
            }
            if textSize.isAccessibilitySize {
                vertical
            } else {
                ViewThatFits(in: .horizontal) {
                    RewardColumns { rewardTiles(horizontal: true) }
                    RewardColumns { rewardTiles(horizontal: true, amountFont: .caption) }
                    RewardColumns { rewardTiles(horizontal: true, amountFont: .system(size: compactAmountSize)) }
                    vertical
                }
            }
            Label {
                Text("작은 캡슐 ×\(notice.capsules) · 대기 카드에 도착했어요.")
            } icon: {
                Image(decorative: "bonus-capsule-s").resizable().scaledToFit().frame(width: 40, height: 40)
            }
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Inset.chip)
        .padding(.top, Theme.Inset.card)
        .padding(.bottom, Theme.Inset.small)
        .frame(maxWidth: .infinity)
        .background(ToyPlanetPanels.panelCream, in: RoundedRectangle(cornerRadius: 14))
    }

    private var energyResult: String? {
        if !notice.energyFilled { return String(localized: "유지") }
        // Regeneration can finish at the settlement boundary; present the result, not a grant amount.
        return notice.energy == Energy.maximum ? String(localized: "도달") : nil
    }

    @ViewBuilder
    private func rewardTiles(horizontal: Bool, amountFont: Font = .footnote) -> some View {
        reward("toy-planet-hud-coin", String(localized: "금화"), notice.credits,
               horizontal: horizontal, amountFont: amountFont)
        reward("toy-planet-hud-darkmatter", String(localized: "다이아"), notice.darkMatter,
               horizontal: horizontal, amountFont: amountFont)
        reward("toy-planet-hud-bolt", String(localized: "에너지"), notice.energy, isEnergy: true, status: energyResult,
               horizontal: horizontal, amountFont: amountFont)
    }

    private func reward(_ asset: String, _ title: String, _ count: Int, isEnergy: Bool = false, status: String? = nil,
                        horizontal: Bool, amountFont: Font) -> some View {
        let amount = count.formatted()
        let balance = status.map { "\(amount) \($0)" } ?? amount
        return VStack(spacing: Theme.Spacing.tight) {
            Image(decorative: asset).resizable().scaledToFit()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            Text(title)
                .font(.caption.weight(.semibold))
                .fixedSize(horizontal: horizontal, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.hairline) {
                Text(isEnergy ? amount : "+\(amount)")
                    .font(amountFont.weight(.heavy).monospacedDigit())
                if let status {
                    Text(status).font(.caption2.weight(.semibold))
                }
            }
            .fixedSize(horizontal: horizontal, vertical: true)
            .frame(minHeight: amountLineHeight)
            .padding(.horizontal, Theme.Spacing.tight)
        }
        .padding(.vertical, Theme.Inset.small)
        .frame(maxWidth: .infinity)
        .background {
            if isEnergy {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(ConsoleModalPlate.metal, lineWidth: 1)
            } else {
                Color.clear.clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEnergy ? Text("정산 후 에너지") : Text("레벨 보상 \(title)"))
        .accessibilityValue(isEnergy ? Text(balance) : Text("\(amount)개"))
    }

    private struct RewardColumns: Layout {
        private let spacing = Theme.Spacing.tight

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard !subviews.isEmpty else { return .zero }
            let gaps = spacing * CGFloat(subviews.count - 1)
            let minimum = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            let width = max(proposal.width ?? 0, minimum * CGFloat(subviews.count) + gaps)
            let column = (width - gaps) / CGFloat(subviews.count)
            let height = subviews.map { $0.sizeThatFits(.init(width: column, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard !subviews.isEmpty else { return }
            let column = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
            for (index, subview) in subviews.enumerated() {
                let x = bounds.minX + CGFloat(index) * (column + spacing)
                subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                              proposal: .init(width: column, height: bounds.height))
            }
        }
    }

}

struct LevelUpNotice: Identifiable, Equatable {
    let level: Int
    let energy: Int
    let energyFilled: Bool
    let credits: Int
    let darkMatter: Int
    let capsules: Int
    let orderSummaries: [String]
    var id: Int { level }

    var title: String {
        let start = max(1, level - max(1, capsules) + 1)
        let levels = (start...level).map(String.init).joined(separator: " · ")
        return "레벨 \(levels) 달성!"
    }

    var accessibilityTitle: String {
        ([title] + orderSummaries).joined(separator: ", ")
    }

    init(level: Int, energy: Int, energyFilled: Bool, credits: Int? = nil, darkMatter: Int = 5,
         capsules: Int = 1, orderSummaries: [String] = []) {
        self.level = level
        self.energy = energy
        self.energyFilled = energyFilled
        self.credits = credits ?? level * 50
        self.darkMatter = darkMatter
        self.capsules = capsules
        self.orderSummaries = orderSummaries
    }
}

extension Delivery {
    var orderAccessibilitySummary: String {
        var summary = "주문 완료, 금화 \(reward.credits)개"
        if let bonus = completedOrderBatch {
            summary += ", 주문 묶음 완료, 보너스 금화 \(bonus.bonusCredits)개"
        }
        return summary
    }
}

// MARK: - O4 건설 완료

struct BuildCompleteOverlay: View {
    let notice: BuildNotice
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulse: GatePulse = .waiting
    @State private var gateSaveFailed = false
    @Namespace private var gateReplyScrollSpace
    @AccessibilityFocusState(for: .voiceOver) private var focusesTitle: Bool
    @AccessibilityFocusState(for: .voiceOver) private var focusesSignal: Bool

    private let gateSaveFailureMessage = "저장하지 못했어요. 다시 확인해 주세요."
    private let mint = Color(red: 175 / 255, green: 235 / 255, blue: 209 / 255)

    var body: some View {
        Group {
            buildingCelebration
        }
        .onChange(of: reduced) { _, value in
            if value && pulse != .ended { pulse = .still }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && pulse != .ended { pulse = .still }
        }
        .task(id: notice.id) {
            if notice.resumesFirstGate {
                focusesTitle = true
                return
            }
            Haptics.build()
            if notice.answers {
                focusesSignal = true
                await showSignal()
                return
            }
            AccessibilityNotification.Announcement(notice.lightsLighthouse
                ? "등대에 불이 켜졌어요" : "\(notice.name) \(notice.stage)단계 완성").post()
        }
    }

    // One clock outside ViewThatFits. Switching to the scroll layout never replays the signal.
    private func showSignal() async {
        guard !reduced, scenePhase == .active, pulse == .waiting else {
            pulse = .still
            return
        }
        for (next, duration) in GatePulse.sequence {
            guard !Task.isCancelled, pulse != .still else { return }
            pulse = next
            do { try await Task.sleep(for: duration) } catch { return }
        }
        pulse = .ended
    }

    private var buildingCelebration: some View {
        ZStack {
            Color(red: 0.13, green: 0.10, blue: 0.26).opacity(0.57)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            Group {
                if notice.resumesFirstGate && !notice.answers {
                    completionPanel()
                        .padding(.vertical, Theme.Inset.card)
                } else if notice.answers || (notice.chapter == 1 && notice.buildingID == 11) {
                    CompletionPlacement(protectsVillageHUD: notice.answers) {
                        completionPanel()
                    }
                } else {
                    GeometryReader { geometry in
                        let compact = geometry.size.height <= 680 || geometry.size.width < 375
                        CompletionPlacement(protectsVillageHUD: compact) {
                            completionPanel(compact: compact)
                        }
                        .offset(y: (geometry.safeAreaInsets.bottom - geometry.safeAreaInsets.top) / 2)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, notice.answers ? acknowledgeGateReply : close)
        }
    }

    private func completionPanel(compact: Bool = false) -> some View {
        let short = compact && !notice.answers && notice.queued.count == 1
        return VStack(spacing: short ? 12 : compact ? 8 : 18) {
            if notice.answers {
                ViewThatFits(in: .vertical) {
                    gateReplyPanel(compact: false).fixedSize(horizontal: false, vertical: true)
                    gateReplyPanel(compact: true).fixedSize(horizontal: false, vertical: true)
                    gateReplyPanel(compact: true, scrolls: true)
                }
            } else {
                let details = completionDetails(
                    compact: false, includesHeading: true,
                    verticalArtSide: short ? 124 : compact && notice.queued.count > 1 ? 68 : 130, short: short,
                    verticalSpacing: compact ? 8 : 14
                )
                ViewThatFits(in: .vertical) {
                    details.fixedSize(horizontal: false, vertical: true)
                    ScrollView { details }
                }
                Button(action: close) { Text("확인") }
                    .buttonStyle(short ? compactConfirmStyle : confirmStyle)
            }
        }
        .padding(.horizontal, compact ? 12 : 18)
        .padding(.top, short ? 2 : 10)
        .padding(.bottom, compact ? 12 : 20)
        .frame(maxWidth: 374)
        .background {
            if short {
                Moonlight.panel.overlay(alignment: .top) { Moonlight.header.frame(height: 55) }
                    .clipShape(.rect(cornerRadius: 26))
                    .shadow(color: .indigo.opacity(0.25), radius: 10, y: 6)
            } else { ConsoleModalPlate() }
        }
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .overlayPreferenceValue(GateReplyMoreBelow.self) { moreBelow in
            if moreBelow {
                Label("아래로 더 보기", systemImage: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ConsoleModalPlate.ink)
                    .frame(height: Theme.Inset.panel)
                    .padding(.trailing, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, compact ? 16 : 20)
    }

    private func gateReplyPanel(compact: Bool, scrolls: Bool = false) -> some View {
        VStack(spacing: Theme.Spacing.small) {
            if scrolls {
                VStack(spacing: gateSaveFailed ? Theme.Spacing.compact : Theme.Spacing.small) {
                    completionHeading()
                    gateReplyScroll(compact: compact)
                }
            } else {
                gateReplyContent(compact: compact, includesHeading: true)
            }
            if gateSaveFailed {
                Text(gateSaveFailureMessage)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(MergeConsoleFrame.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Theme.Inset.small)
                    .padding(.vertical, Theme.Inset.compact)
                    .background(ConsoleModalPlate.navy, in: RoundedRectangle(cornerRadius: Theme.Radius.insetCard))
                    .onAppear { AccessibilityNotification.Announcement(gateSaveFailureMessage).post() }
            }
        }
    }

    private func gateReplyScroll(compact: Bool) -> some View {
        ScrollView {
            gateReplyContent(compact: compact, includesHeading: false,
                             compactArtSide: gateSaveFailed ? 48 : 76)
                .background {
                    GeometryReader { content in
                        Color.clear.preference(
                            key: GateReplyContentBottom.self,
                            value: content.frame(in: .named(gateReplyScrollSpace)).maxY
                        )
                    }
                }
                .padding(.bottom, gateSaveFailed ? Theme.Spacing.medium : Theme.Inset.modalMargin)
        }
        .coordinateSpace(name: gateReplyScrollSpace)
        .backgroundPreferenceValue(GateReplyContentBottom.self) { contentBottom in
            GeometryReader { viewport in
                Color.clear.preference(
                    key: GateReplyMoreBelow.self,
                    value: contentBottom.map { $0 > viewport.size.height + 1 } ?? false
                )
            }
        }
    }

    private struct GateReplyContentBottom: PreferenceKey {
        static let defaultValue: CGFloat? = nil
        static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
            value = nextValue() ?? value
        }
    }

    private struct GateReplyMoreBelow: PreferenceKey {
        static let defaultValue = false
        static func reduce(value: inout Bool, nextValue: () -> Bool) {
            let hasMore = nextValue()
            value = value || hasMore
        }
    }

    private func gateReplyContent(compact: Bool, includesHeading: Bool, compactArtSide: CGFloat = 76) -> some View {
        VStack(spacing: compact ? Theme.Spacing.small : Theme.Spacing.regular) {
            completionDetails(compact: compact, includesHeading: includesHeading, compactArtSide: compactArtSide)
            Button(action: acknowledgeGateReply) { Text(gateSaveFailed ? "다시 저장" : "확인") }
                .buttonStyle(confirmStyle)
                .padding(.horizontal, includesHeading ? 0 : Theme.Inset.small)
        }
    }

    private func acknowledgeGateReply() {
        guard scenePhase == .active else { return }
        close()
        // A successful save removes this notice. If it stays open, explain why.
        gateSaveFailed = true
    }

    private struct CompletionPlacement: Layout {
        let protectsVillageHUD: Bool

        // VillageScreen puts the 44pt HUD at y=4. HUDProfile's level badge extends 13pt below it.
        private let hudBottom: CGFloat = Theme.Spacing.tight + Theme.Touch.minimum + 13

        // Matches VillageNavigationBar.Layout's 56pt rail and its small bottom inset.
        private let bottomClearance: CGFloat = 56 + 2 * Theme.Spacing.small

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            if let width = proposal.width, let height = proposal.height {
                return CGSize(width: width, height: height)
            }
            return proposal.replacingUnspecifiedDimensions(
                by: subviews.first?.sizeThatFits(proposal) ?? .zero
            )
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard let panel = subviews.first else { return }
            let compactHeight = bounds.height < 630
            let top = bounds.minY + (protectsVillageHUD && !compactHeight ? hudBottom + Theme.Spacing.small : 4)
            let bottom = bounds.maxY - (compactHeight ? 4 : bottomClearance)
            let panelProposal = ProposedViewSize(width: bounds.width, height: max(0, bottom - top))
            let halfHeight = panel.sizeThatFits(panelProposal).height / 2
            let centerY = max(top + halfHeight, min(bounds.midY, bottom - halfHeight))
            panel.place(at: CGPoint(x: bounds.midX, y: centerY), anchor: .center, proposal: panelProposal)
        }
    }

    private var confirmStyle: ClayActionStyle {
        var style = VillageMoonSurface.action
        style.height = 56
        return style
    }

    private var compactConfirmStyle: ClayActionStyle {
        var style = VillageMoonSurface.action
        style.height = 46
        style.labelFont = .system(.body, weight: .heavy)
        return style
    }

    private func completionHeading(short: Bool = false) -> some View {
        ConsoleModalTitle(title: notice.lightsLighthouse ? "새 항로 발견" : notice.stage == notice.maxStage ? "건설 완료" : "수리 완료",
                          emblem: "clay-check", closeLabel: "건설 안내 닫기", headingSize: short ? 21 : 26,
                          close: notice.answers ? acknowledgeGateReply : close) {
            $0.accessibilityFocused($focusesTitle)
        }
        .padding(.horizontal, -7)
        .padding(.bottom, short ? 4 : 14)
    }

    private func completionArt(side: CGFloat) -> some View {
        VStack(spacing: 4) {
            if notice.lightsLighthouse {
                Image(decorative: "village-ch7-lighthouse-top-3").resizable().scaledToFit().frame(height: 147)
            } else if let art = notice.art(stage: notice.stage) {
                Image(decorative: art).resizable().scaledToFit()
                    .frame(width: side, height: side)
            }
            Text(notice.lightsLighthouse ? "라스트 라이트" : "\(notice.name)　\(notice.stage) / \(notice.maxStage)")
                .villageFont(22, black: true).multilineTextAlignment(.center)
                .accessibilityLabel("\(notice.name), \(notice.fromStage)단계에서 \(notice.stage)단계로 수리 완료")
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background { VillageMoonHero() }
    }

    private func completionDetails(
        compact: Bool, includesHeading: Bool, compactArtSide: CGFloat = 76,
        verticalArtSide: CGFloat = 120, short: Bool = false, verticalSpacing: CGFloat = Theme.Spacing.small
    ) -> some View {
        VStack(spacing: compact ? Theme.Spacing.tight : verticalSpacing) {
            if includesHeading { completionHeading(short: short) }
            completionArt(side: compact ? compactArtSide : verticalArtSide)
            if let unlock = notice.lightsLighthouse ? "등대 너머로 길이 이어져요." : notice.unlock {
                Text(unlock).font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .padding(10).frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.yellow.opacity(0.19), in: RoundedRectangle(cornerRadius: 12))
            }
            ForEach(notice.queued, id: \.self) { reward in
                VillageDeliveryRow(reward: reward, short: short)
            }
            if notice.answers {
                let signal: GatePulse = notice.resumesFirstGate || reduced ? .still : pulse
                VStack(spacing: compact ? Theme.Spacing.small : Theme.Spacing.medium) {
                    Text("유리 · \(FirstLight.greeting)")
                    HStack {
                        Image(systemName: "lightbulb.fill").opacity(signal.lamp ? 1 : 0.38)
                        Text("다녀왔어")
                        Spacer(minLength: 12)
                        Text("어서 와")
                        Image(systemName: "star.fill").opacity(signal.star ? 1 : 0.38)
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, Theme.Inset.small)
                    .padding(.vertical, Theme.Inset.compact)
                    .foregroundStyle(ToyPlanetPanels.panelInk)
                    .background(ToyPlanetPanels.lavender, in: Capsule())
                    .overlay(alignment: .bottom) {
                        if signal == .still || signal == .ended {
                            LightMarks(answer: true).foregroundStyle(.orange)
                                .padding(.horizontal, 26)
                        }
                    }
                    Text(FirstLight.reply)
                    Text("마을의 ‘지난 단서’에서 다시 읽을 수 있어요.").font(.caption)
                }
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityFocused($focusesSignal)
                .accessibilityLabel("유리. \(FirstLight.greeting) \(FirstLight.signal) \(FirstLight.reply) 마을의 지난 단서에서 다시 읽을 수 있어요.")
            } else if notice.buildingID == 11 && notice.stage == 1 {
                Label("비보: 받은 금화로 도킹 게이트에 불을 켰어요.", systemImage: "lightbulb.fill")
                    .font(.subheadline.bold())
            }
            if notice.chapter == 1, notice.buildingID == 14, notice.fromStage < notice.maxStage,
               notice.stage == notice.maxStage {
                Text("손님의 기억 · \(FirstLight.recollection)")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct VillageDeliveryRow: View {
    let reward: ItemCardReward
    let short: Bool

    private var name: String {
        switch reward {
        case .item(let item): item.name
        case .special(let source): source.kind == .crate ? "\(source.name) Lv.\(source.level)" : source.name
        case .processingMachine(let machine): machine.displayName
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch reward {
                case .item(let item): ItemArt(name: item.assetName)
                case .special(let source): ItemArt(name: source.assetName)
                case .processingMachine(let machine): ProcessingMachineArt(machine: machine)
                }
            }
            .frame(width: short ? 40 : 52, height: short ? 40 : 52).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).villageFont(17, black: true)
                Text("대기 카드에 도착했어요.").villageFont(14)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

/// Replaying an earned clue has no access to the store or settlement callbacks.
struct FirstLightReader: View {
    let clues: [FirstLight.Clue]
    var gate: Building? = nil
    let close: () -> Void
    @State private var selected: FirstLight.Clue?
    @AccessibilityFocusState private var returnFocus: FirstLight.Clue?
    @AccessibilityFocusState(for: .voiceOver) private var focusesHeading: Bool

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            if let selected, let scene = selected.replay {
                CutscenePlayer(scene: scene, finish: back)
            } else {
                VStack(spacing: 14) {
                    ConsoleModalTitle(title: selected?.title ?? "지난 단서", emblem: "clay-catalog",
                                      closeLabel: selected == nil ? "지난 단서 닫기" : "목록으로", close: back) {
                        $0.accessibilityFocused($focusesHeading)
                    }
                    .padding(.horizontal, -11).padding(.bottom, 12)
                ViewThatFits(in: .vertical) {
                        entries.fixedSize(horizontal: false, vertical: true)
                        ScrollView { entries }
                    }
                    if selected != nil {
                        Button("확인", action: back).buttonStyle(VillageMoonSurface.action)
                    }
                }
                .foregroundStyle(ConsoleModalPlate.ink)
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
                .frame(maxWidth: selected == .answer ? 374 : 408)
                .background { ConsoleModalPlate() }.padding(16)
                .onAppear { focusesHeading = true }
            }
        }
        .accessibilityAction(.escape, back)
    }

    private func back() {
        guard let selected else { close(); return }
        self.selected = nil
        returnFocus = selected
    }

    private var entries: some View {
        VStack(spacing: 10) {
            if let selected {
                if selected == .answer {
                    VStack(spacing: 4) {
                        Image(decorative: selected.artwork).resizable().scaledToFit().frame(height: 115)
                        if let gate, gate.isComplete {
                            Text("\(gate.name)　\(gate.stage) / \(gate.maxStage)").villageFont(22, black: true)
                        } else {
                            Text("도킹 게이트　3 / 3").villageFont(22, black: true)
                        }
                    }
                    .padding(.vertical, 10).frame(maxWidth: .infinity)
                    .background { VillageMoonHero() }
                    Text("✦　손님을 맞이할 수 있어요").font(.body.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.yellow.opacity(0.19), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 7) {
                        Text("유리").font(.headline.bold())
                        Text(FirstLight.greeting).font(.subheadline)
                        Text(FirstLight.reply).font(.body.bold())
                        Text(FirstLight.signal).font(.footnote.bold()).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Image(decorative: selected.artwork).resizable().scaledToFit()
                        .frame(height: 132).frame(maxWidth: .infinity)
                        .background { VillageMoonHero() }
                    statement(selected.text)
                }
            } else {
                ForEach(clues) { clue in
                    Button {
                        returnFocus = nil
                        selected = clue
                        focusesHeading = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(decorative: clue.artwork).resizable().scaledToFit()
                                .frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(clue.title).font(.headline)
                                Text(clue.rawValue).font(.caption)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .padding(10)
                        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityFocused($returnFocus, equals: clue)
                }
            }
        }
    }

    private func statement(_ text: String) -> some View {
        let paragraphs = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            ForEach(paragraphs.indices, id: \.self) { index in
                let words = paragraphs[index].split(whereSeparator: \.isWhitespace)
                StatementLines {
                    Text(verbatim: " ").hidden()
                    if words.isEmpty {
                        Text(verbatim: " ")
                    }
                    ForEach(words.indices, id: \.self) { word in
                        Text(verbatim: String(words[word]))
                            .lineSpacing(Theme.Spacing.tight)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .font(.body)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .accessibilityAddTraits(.isStaticText)
    }

    private struct StatementLines: Layout {
        private struct Word {
            let origin: CGPoint
            let proposal: ProposedViewSize
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            arrange(width: proposal.width ?? .infinity, subviews: subviews).size
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let layout = arrange(width: bounds.width, subviews: subviews)
            for (view, word) in zip(subviews.dropFirst(), layout.words) {
                view.place(at: CGPoint(x: bounds.minX + word.origin.x, y: bounds.minY + word.origin.y),
                           anchor: .topLeading, proposal: word.proposal)
            }
        }

        private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, words: [Word]) {
            // Use the same font to measure spaces and whole words. An oversize word
            // receives the line's width so Text can wrap it without shrinking.
            let space = subviews.first?.sizeThatFits(.unspecified).width ?? 0
            var right: CGFloat = 0
            var top: CGFloat = 0
            var lineHeight: CGFloat = 0
            var usedWidth: CGFloat = 0
            var words: [Word] = []
            for view in subviews.dropFirst() {
                let natural = view.sizeThatFits(.unspecified)
                let proposal: ProposedViewSize = natural.width > width
                    ? .init(width: width, height: nil) : .unspecified
                let size = proposal.width == nil ? natural : view.sizeThatFits(proposal)
                var left = right == 0 ? 0 : right + space
                if right > 0 && left + size.width > width {
                    top += lineHeight + Theme.Spacing.tight
                    right = 0
                    lineHeight = 0
                    left = 0
                }
                words.append(Word(origin: CGPoint(x: left, y: top), proposal: proposal))
                right = left + size.width
                lineHeight = max(lineHeight, size.height)
                usedWidth = max(usedWidth, right)
            }
            return (CGSize(width: usedWidth, height: top + lineHeight), words)
        }
    }
}

private enum GatePulse {
    case waiting, short, pause, long, ended, still

    static let sequence: [(GatePulse, Duration)] = [
        (.waiting, .milliseconds(600)), (.short, .milliseconds(240)), (.pause, .milliseconds(300)),
        (.short, .milliseconds(240)), (.pause, .milliseconds(600)), (.long, .milliseconds(1500))
    ]

    var lamp: Bool { self == .short || self == .still }
    var star: Bool { self == .long || self == .still }
}

private struct LightMarks: View {
    let answer: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 5, height: 5)
            Circle().frame(width: 5, height: 5)
            if answer {
                Spacer(minLength: 12)
                Capsule().frame(width: 24, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

struct BuildNotice: Identifiable, Equatable {
    let id = UUID()
    let restoreRevision: Int
    var resumesFirstGate = false
    var queued: [ItemCardReward] = []
    let chapter: Int
    let buildingID: Int
    let name: String
    let fromStage: Int
    let stage: Int
    let maxStage: Int
    let unlock: String?
    var answers: Bool {
        FirstLight.answers(chapter: chapter, buildingID: buildingID, from: fromStage, to: stage, maximum: maxStage)
    }
    var lightsLighthouse: Bool { chapter == 7 && buildingID == 76 && stage == maxStage }

    func art(stage: Int) -> String? {
        VillageSite.site(for: name)?.art(chapter: chapter, stage: stage)
    }
}

// MARK: - O5 스토리 컷신

struct CutscenePlayer: View {
    let scene: Cutscene
    var hidesStatusBar = true
    let finish: () -> Void
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @ScaledMetric(relativeTo: .body) private var dialogueSize: CGFloat = 18
    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 17

    var body: some View {
        let line = scene.lines[index]
        standardCutscene(line)
        .task(id: voiceOverEnabled ? nil : index) {
            guard !voiceOverEnabled, let interval = scene.autoAdvanceInterval else { return }
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled else { return }
            advance()
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.35), value: index)
        .statusBarHidden(hidesStatusBar)
        .accessibilityAction(named: "다음 대사", advance)
    }

    private func standardCutscene(_ line: Cutscene.Line) -> some View {
        GeometryReader { proxy in
            let short = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom <= 730
            ZStack {
                Button(action: advance) {
                    Image(decorative: line.image).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
                        .clipped().contentShape(Rectangle())
                        .id(line.image).transition(.opacity)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .offset(y: (proxy.safeAreaInsets.bottom - proxy.safeAreaInsets.top) / 2)
                .buttonStyle(.plain)
                .accessibilityLabel(line.caption)
                .accessibilityHint("다음 대사")

                VStack(spacing: 8) {
                    HStack {
                        Spacer()
                        Button(action: finish) {
                            Text("건너뛰기").villageFont(short ? 16 : 20)
                                .padding(.horizontal, 12).frame(minHeight: short ? 46 : 56)
                                .background { VillageMoonSurface() }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                            .accessibilityLabel("컷신 건너뛰기")
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: short ? 8 : 14) {
                        ViewThatFits(in: .vertical) {
                            dialogue(line, short: short).fixedSize(horizontal: false, vertical: true)
                            ScrollView { dialogue(line, short: short) }.id(index)
                        }
                        HStack {
                            HStack(spacing: 6) {
                                ForEach(0..<scene.lines.count, id: \.self) { step in
                                    Circle().strokeBorder(lineWidth: 1.5)
                                        .background(Circle().fill(step == index ? ToyPlanetPanels.panelInk : .clear))
                                        .frame(width: 12, height: 12)
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("대사 진행 \(index + 1) / \(scene.lines.count)")
                            Spacer()
                            Button(index + 1 == scene.lines.count ? "확인" : "다음", action: advance)
                                .buttonStyle(advanceStyle(short))
                                .frame(width: proxy.size.width * 0.49)
                        }
                    }
                    .padding(short ? 13 : 20)
                    .background(Moonlight.panel, in: RoundedRectangle(cornerRadius: 26))
                    .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(Color(red: 0.10, green: 0.42, blue: 0.75), lineWidth: 2) }
                    .frame(maxHeight: proxy.size.height * 0.64, alignment: .bottom)
                }
                .padding(.horizontal, proxy.size.width * 0.045)
                .padding(.top, max(0, (short ? 0.06 * proxy.size.height : 57) - proxy.safeAreaInsets.top))
                .padding(.bottom, max(8, (short ? 0.05 * proxy.size.height : 46) - proxy.safeAreaInsets.bottom))
                .foregroundStyle(ToyPlanetPanels.panelInk)
            }
        }
        .accessibilityAction(.escape, finish)
    }

    private func advanceStyle(_ short: Bool) -> ClayActionStyle {
        var style = VillageMoonSurface.action
        if short {
            style.height = 46
            style.labelFont = .system(.body, weight: .heavy)
        }
        return style
    }

    private func dialogue(_ line: Cutscene.Line, short: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(speakerTitle(line)).font(.system(size: labelSize + 5, weight: .black))
            Text(line.text).font(.system(size: dialogueSize * (short ? 0.88 : 1), weight: .heavy))
                .tracking(-0.5).lineSpacing(short ? 4 : 6).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: short ? 84 : 106, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .task(id: index) {
            if voiceOverEnabled { AccessibilityNotification.Announcement("\(speakerTitle(line)). \(line.text)").post() }
        }
    }

    private func speakerTitle(_ line: Cutscene.Line) -> String {
        scene.id == "intro" && line.speaker == .yuri ? "유리 · 신입 운송업자" : line.speaker.title
    }

    private func advance() {
        if index + 1 < scene.lines.count { index += 1 } else { finish() }
    }
}

// MARK: - O6 호감도 상승 / 입주

extension EnvironmentValues {
    @Entry var villageAffinityEntryRevision: Int? = nil
}

struct AffinityOverlay: View {
    let guest: Guest
    let stage: Int
    let movedIn: Bool
    var goToVillage: (() -> Void)?
    let close: () -> Void
    let isCurrent: () -> Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AccessibilityFocusState(for: .voiceOver) private var titleFocused: Bool

    init(notice: AffinityNotice, goToVillage: (() -> Void)?, isCurrent: @escaping () -> Bool,
         close: @escaping () -> Void) {
        guest = Guest(species: notice.species)
        stage = notice.hearts
        movedIn = notice.movedIn
        self.goToVillage = goToVillage
        self.isCurrent = isCurrent
        self.close = close
    }

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            GeometryReader { viewport in
                // The board already allocates a centered, inset viewport; the village fills its viewport.
                let available = viewport.size.width
                let margin = goToVillage == nil ? max(Theme.Inset.modalMargin, available / 16) : 0
                let width = min(380, max(0, available - 2 * margin))
                // Keep the artwork scale independent of whether the frame uses the host's full allocation.
                let artBudget = min(340, available - 2 * Theme.Inset.modalMargin)
                let artSide = 170 + max(0, artBudget - 280) / 3
                panel(width: width, artSide: artSide)
                    .padding(.vertical, Theme.Inset.card)
                    .frame(width: viewport.size.width, height: viewport.size.height)
            }
        }
        .accessibilityAction(.escape, close)
        .task(id: scenePhase == .active && voiceOver) {
            guard scenePhase == .active, voiceOver else { return }
            await Task.yield()
            guard !Task.isCancelled, isCurrent() else { return }
            titleFocused = true
        }
    }

    private func panel(width: CGFloat, artSide: CGFloat) -> some View {
        VStack(spacing: movedIn ? Theme.Spacing.medium : Theme.Spacing.regular) {
            heading.padding(.horizontal, -11).padding(.bottom, 12)
            ViewThatFits(in: .vertical) {
                noticeContent(artSide: artSide).fixedSize(horizontal: false, vertical: true)
                ScrollView { noticeContent(artSide: artSide) }
                    .scrollBounceBehavior(.basedOnSize)
            }
            actions
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(ConsoleModalPlate.ink)
        .padding(16)
        .padding(.bottom, 4)
        .frame(width: width)
        .background { ConsoleModalPlate() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var heading: some View {
        ConsoleModalTitle(title: movedIn ? "입주했어요!" : "호감도 상승",
                          emblem: "clay-picnic", closeLabel: "손님 안내 닫기", close: close) {
            $0.accessibilityFocused($titleFocused)
        }
    }

    private func noticeContent(artSide: CGFloat) -> some View {
        VStack(spacing: 8) {
            VStack(spacing: movedIn ? Theme.Spacing.compact : Theme.Spacing.small) {
                Group {
                    if movedIn {
                        residentPortrait(side: artSide)
                    } else {
                        GuestPortrait(name: guest.name)
                            .frame(width: 112, height: 112)
                    }
                }
                .accessibilityHidden(true)

                Text(guest.name)
                    .font(.headline.monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)

            }
            .padding(.horizontal, Theme.Inset.small)
            .padding(.top, movedIn ? Theme.Inset.compact : Theme.Inset.small)
            .padding(.bottom, movedIn ? Theme.Inset.card : Theme.Inset.small)
            .frame(maxWidth: .infinity)
            .background { VillageMoonHero() }

            Hearts(stage: stage, size: 20)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("호감도 \(stage)단계")

            if let story = guest.story(stage: stage), !story.isEmpty {
                Text(story)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Theme.Inset.card)
                .padding(.vertical, movedIn ? Theme.Inset.small : Theme.Inset.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ToyPlanetPanels.panelCream, in: RoundedRectangle(cornerRadius: 12))
            }

            if movedIn {
                Text("\(guest.name) 주문 금화 +\(Affinity.residentBonusPercent)%")
                    .font(.subheadline.bold().monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func residentPortrait(side: CGFloat) -> some View {
        let ink = Self.portraitInk(named: "guest-\(guest.id)")
        let height = (ink.upperBound - ink.lowerBound) * side + 2 * Theme.Inset.compact
        let offset = Theme.Inset.compact - ink.lowerBound * side + (side - height) / 2
        return GuestFullBody(guest: guest)
            .frame(width: side, height: side)
            .offset(y: offset)
            .frame(height: height)
            .allowsHitTesting(false)
    }

    @MainActor private static var portraitBounds: [String: ClosedRange<CGFloat>] = [:]

    // Measure the visible rows inside the scaled-to-fit square, without cropping the original image.
    private static func portraitInk(named name: String) -> ClosedRange<CGFloat> {
        if let cached = portraitBounds[name] { return cached }
        guard let image = UIImage(named: name)?.cgImage else { return 0...1 }
        let width = image.width
        let height = image.height
        let stride = width * 4
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return 0...1 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var top = height
        var bottom = 0
        for row in 0..<height {
            let alpha = row * stride + 3
            if (0..<width).contains(where: { pixels[alpha + $0 * 4] >= 128 }) {
                top = min(top, row)
                bottom = row + 1
            }
        }
        guard bottom > top else { return 0...1 }
        let side = CGFloat(max(width, height))
        let letterbox = (side - CGFloat(height)) / 2
        let bounds = ((CGFloat(top) + letterbox) / side)...((CGFloat(bottom) + letterbox) / side)
        portraitBounds[name] = bounds
        return bounds
    }

    @ViewBuilder
    private var actions: some View {
        if movedIn, let goToVillage {
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Button(action: close) {
                    Text("닫기")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(ToyPlanetPanels.panelInk)
                        .frame(minWidth: Theme.Touch.minimum, maxWidth: .infinity,
                               minHeight: Theme.Touch.minimum)
                        .background {
                            VillageMoonSurface()
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 1))
                Button(action: goToVillage) { Text("마을") }
                    .buttonStyle(VillageMoonSurface.action)
                    .accessibilityLabel("마을로 가기")
            }
        } else {
            Button(action: close) { Text("닫기") }
                .buttonStyle(ClayActionStyle(tone: .action, height: 52, surfaceTone: .cream))
        }
    }
}

// MARK: - O8 워프 지도

struct WarpMap: View {
    let chapter: Int
    var visitingChapter: Int? = nil
    var isProgressChapterComplete = false
    var visitableChapters: Set<Int> = []
    var revisitHint = "마을의 워프 지도에서 이전 행성을 방문할 수 있어요"
    var showsNewRoute = false
    var onClose: (() -> Void)?
    var onVisit: ((Int) -> Void)?
    @AccessibilityFocusState(for: .voiceOver) private var focusesTitle: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    private let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]
    @State private var inspected: Int?

    private var location: Int { visitingChapter ?? chapter }

    private var hint: String {
        guard let inspected else { return revisitHint }
        let destination = planets[inspected - 1]
        if inspected > chapter { return "\(destination) · 이전 행성의 시설을 모두 완공하세요." }
        if inspected == location { return "\(destination) · 현재 위치" }
        return revisitHint
    }

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            VStack(spacing: 14) {
                ConsoleModalTitle(title: "워프 지도", emblem: "clay-loading-planet",
                                  closeLabel: "워프 지도 닫기", close: close) {
                    $0.accessibilityFocused($focusesTitle)
                }
                .padding(.horizontal, -11).padding(.bottom, 12)
                ViewThatFits(in: .vertical) {
                    destinations.fixedSize(horizontal: false, vertical: true)
                    ScrollView { destinations }
                }
                .background(LinearGradient(colors: [.init(red: 0.45, green: 0.39, blue: 0.74),
                                                    .init(red: 0.27, green: 0.21, blue: 0.50)],
                                           startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 18))
                HStack {
                    VillageClayIcon((inspected ?? location) > chapter ? "clay-lock" : "clay-flag", symbol: "flag.fill")
                        .frame(width: 38, height: 38)
                    Text(hint).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(ToyPlanetPanels.panelInk)
                .accessibilityElement(children: .combine)
            }
            .padding(16).frame(maxWidth: 404)
            .background { ConsoleModalPlate() }.padding(16)
        }
        .preferredColorScheme(.light)
        .accessibilityAction(.escape, close)
        .onAppear { focusesTitle = true }
    }

    private var destinations: some View {
        VStack(spacing: 7) {
            ForEach(1...planets.count, id: \.self) { number in
                let current = number == location
                let canVisit = !current && onVisit != nil && visitableChapters.contains(number)
                let locked = number > chapter
                let status = current ? "보는 중" : canVisit ? "방문" : locked ? "잠김"
                    : number < chapter || isProgressChapterComplete ? "완공" : "진행 중"
                Button {
                    if canVisit { onVisit?(number) }
                    else {
                        inspected = number
                        AccessibilityNotification.Announcement(hint).post()
                    }
                } label: {
                    HStack(spacing: 10) {
                        if let prefix = VillageSite.layeredPrefix(chapter: number, isRevisiting: false) {
                            Image(decorative: prefix + "-background").resizable().scaledToFit()
                                .frame(width: 52, height: 42)
                        }
                        Text(planets[number - 1]).villageFont(17).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        if locked {
                            Image(decorative: "clay-lock").resizable().scaledToFit().frame(width: 26, height: 26)
                        } else { Text(status).font(.caption.bold()) }
                    }
                    .foregroundStyle(current ? ToyPlanetPanels.panelInk : .white)
                    .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 52)
                    .background(current ? Color(red: 1, green: 0.95, blue: 0.8) : Color.white.opacity(0.11),
                                in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(planets[number - 1]), \(status)")
                .accessibilityHint(canVisit ? "방문하기" : "항로 안내")
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            if showsNewRoute {
                Label("새 항로가 희미하게 보여요", systemImage: "sparkles")
                    .font(.subheadline.bold()).foregroundStyle(.white)
            }
        }
        .padding(12)
    }

    private func close() {
        if let onClose { onClose() }
        else { dismiss() }
    }
}
