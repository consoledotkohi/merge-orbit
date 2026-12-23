import SwiftUI
import MergeOrbitCore

// MARK: - O2 쿨다운 창

/** 쿨다운 중인 특수 생성기를 탭하면 뜬다. 다이아 즉시 완료, 광고 즉시 완료 (하루 3번) */
struct CooldownOverlay: View {
    let store: GameStore
    let position: BoardPosition
    let focus: AccessibilityFocusState<CooldownFocus?>.Binding
    let openConfirmation: (CooldownSkipQuote) -> Void
    let close: () -> Void

    var body: some View {
        if case .special(let source) = store.game.board[position], source.totalRemaining > 0,
           let until = source.cooldownUntil, until > store.now {
            let left = Int(ceil(until.timeIntervalSince(store.now)))
            let quote = store.cooldownSkipQuote(for: .overlay, at: store.now)
            let revision = store.restoreRevision
            OverlayCard(dismiss: close) {
                details(source, left: left, cost: quote?.cost)
            } actions: {
                VStack(spacing: Theme.Spacing.small) {
                    if let quote {
                        Button {
                            openConfirmation(quote)
                        } label: {
                            OverlayActionLabel(title: "즉시 완료", symbol: "bolt.fill")
                        }
                        .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
                        .disabled(quote.balance < quote.cost || store.cooldownAdPending)
                        .accessibilityLabel("다이아 \(quote.cost)개로 즉시 완료")
                        .accessibilityFocused(focus, equals: .overlay)
                    }

                    Button {
                        Task { @MainActor in
                            guard await store.completeCooldownWithAd(at: position, revision: revision),
                                  store.restoreRevision == revision,
                                  store.cooldownPosition == position else { return }
                            close()
                            focus.wrappedValue = .info
                        }
                    } label: {
                        Label(store.cooldownAdPending ? "광고 확인 중…" : "광고 보고 즉시 완료",
                              systemImage: "play.rectangle.fill")
                            .font(.jua(.subheadline))
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .sky, height: 56))
                    .disabled(!store.cooldownAdAvailable || store.cooldownAdRemaining == 0
                              || store.cooldownAdPending || store.pendingRefillID != nil)
                }
            }
            .accessibilityAction(.escape, close)
        } else {
            // 그 사이 충전이 끝났거나 생성기를 옮겼다
            Color.clear.frame(height: 1).onAppear(perform: close)
        }
    }

    private func details(_ source: SpecialGenerator, left: Int, cost: Int?) -> some View {
        VStack(spacing: Theme.Spacing.medium) {
            ZStack {
                Circle().fill(ToyPlanetPanels.lavender).padding(7)
                Circle().stroke(ToyPlanetPanels.lavender, lineWidth: 8)
                Circle().trim(from: 0, to: max(0.02, 1 - Double(left) / (source.kind == .crate ? 1200 : 600)))
                    .stroke(ToyPlanetSurface.ink, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(source.assetName).resizable().scaledToFit().padding(18)
            }
            .frame(width: 88, height: 88)
            .accessibilityHidden(true)

            Text(source.name).font(.jua(.headline)).accessibilityAddTraits(.isHeader)
            Text("남은 \(source.totalRemaining)회").font(.jua(.subheadline))
            Text("다시 충전까지 \(String(format: "%02d:%02d", left / 60, left % 60))")
                .font(.title3.bold()).monospacedDigit()
                .accessibilityLabel("다시 충전까지 \(left / 60)분 \(left % 60)초")
            if let cost {
                let balance = store.game.station.darkMatter
                let missing = cost - balance
                VStack(spacing: Theme.Spacing.compact) {
                    Image("toy-planet-hud-darkmatter").resizable().scaledToFit()
                        .frame(width: 28, height: 28).accessibilityHidden(true)
                    Text("가격 다이아 \(cost.formatted())개")
                    Text("보유 다이아 \(balance.formatted())개")
                    if missing > 0 {
                        Text("다이아가 \(missing.formatted())개 부족해요")
                            .font(.subheadline.bold())
                    }
                }
                .font(.body.bold()).monospacedDigit()
                .padding(Theme.Inset.card)
                .frame(maxWidth: .infinity)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: Theme.Radius.insetCard))
                .accessibilityElement(children: .combine)
            }
            Text("남은 2분당 다이아 1개 · 최소 5개 · 최대 15개")
                .font(.caption)
            Text(store.cooldownAdAvailable
                 ? "오늘 광고 \(store.cooldownAdRemaining)회 남음"
                 : "광고 보고 즉시 완료는 준비 중이에요")
                .font(.caption)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - O3 레벨업

struct LevelUpOverlay: View {
    let notice: LevelUpNotice
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var textSize
    @AccessibilityFocusState(for: .voiceOver) private var titleFocused: Bool
    @State private var shown = false

    var body: some View {
        OverlayCard(dismiss: nil) {
            VStack(spacing: Theme.Spacing.regular) {
                Text("\(notice.level)")
                    .font(Theme.Typography.roundedDigits(48, weight: .black))
                    .frame(width: 100, height: 100)
                    .background(ToyPlanetPanels.lavender, in: Circle())
                    .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                    .scaleEffect(shown || reduced ? 1 : 0.4)
                    .accessibilityHidden(true)
                ClayTitle(title: "레벨업!")
                    .accessibilityLabel(notice.accessibilityTitle)
                    .accessibilityFocused($titleFocused)
                HStack(spacing: Theme.Spacing.small) {
                    EnergyIcon(size: 28)
                    Text(notice.energyFilled ? "에너지 가득! 100" : "에너지 \(notice.energy) 유지")
                        .font(.subheadline.bold())
                }
                .padding(Theme.Inset.small)
                .frame(maxWidth: .infinity)
                .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
                VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                    ClayTitle(title: "보상", font: .jua(.headline))
                    let vertical = VStack(spacing: Theme.Spacing.small) {
                        rewards()
                    }
                    if textSize.isAccessibilitySize {
                        vertical
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: Theme.Spacing.small) {
                                rewards(horizontal: true)
                            }
                            vertical
                        }
                    }
                }
            }
        } actions: {
            Button(action: close) {
                OverlayActionLabel(title: "확인", symbol: "checkmark")
            }
            .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
        }
        .accessibilityAction(.escape) { close() }
        .onAppear {
            withAnimation(reduced ? nil : .spring(response: 0.45, dampingFraction: 0.6)) { shown = true }
            titleFocused = true
        }
    }

    @ViewBuilder
    private func rewards(horizontal: Bool = false) -> some View {
        reward("toy-planet-hud-coin", "금화", "+\(notice.credits.formatted())", horizontal: horizontal)
        reward("toy-planet-hud-darkmatter", "다이아", "+\(notice.darkMatter.formatted())개", horizontal: horizontal)
        reward("bonus-capsule-s", "작은 캡슐", "\(notice.capsules.formatted())개", horizontal: horizontal)
    }

    private func reward(_ asset: String, _ title: LocalizedStringKey, _ amount: String, horizontal: Bool) -> some View {
        VStack(spacing: Theme.Spacing.tight) {
            Image(asset).resizable().scaledToFit()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            Text(title).font(Theme.Typography.caption)
            Text(amount)
                .font(.subheadline.bold().monospacedDigit())
                .fixedSize(horizontal: horizontal, vertical: true)
        }
        .padding(Theme.Inset.small)
        .frame(maxWidth: .infinity)
        .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
        .accessibilityElement(children: .combine)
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

    var accessibilityTitle: String {
        (["레벨 \(level) 달성"] + orderSummaries).joined(separator: ", ")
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
    @ScaledMetric(relativeTo: .title2) private var titleSize = 22.0

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulse: GatePulse = .waiting
    @AccessibilityFocusState(for: .voiceOver) private var focusesTitle: Bool
    @AccessibilityFocusState(for: .voiceOver) private var focusesSignal: Bool

    private let mint = Color(red: 175 / 255, green: 235 / 255, blue: 209 / 255)

    var body: some View {
        Group {
            if notice.lightsLighthouse {
                LastLightPanel(close: close) { width in
                    LastLightIllustration(lit: true, width: width)
                    VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                        Text("등대에 불이 켜졌어요")
                            .font(Theme.Typography.featureTitle)
                            .accessibilityAddTraits(.isHeader)
                        Text("등대 불빛이 저 멀리 닿았어요.").font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    StarlightAction(title: "새 항로 보기", icon: "sparkles", tone: .gold, action: close)
                }
            } else {
                buildingCelebration
            }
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
            ToyPlanetPanels.panelInk.opacity(0.4)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: Theme.Spacing.section) {
                ViewThatFits(in: .vertical) {
                    celebration.fixedSize(horizontal: false, vertical: true)
                    ScrollView { celebration }
                }
                Button(action: close) {
                    Text("확인")
                        .font(.jua(.headline))
                        .padding(.horizontal, Theme.Inset.card)
                        .padding(.vertical, Theme.Inset.small)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(mint, in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 0))
            }
            .padding(20)
            .frame(maxWidth: 330)
            .background { ClayPopupSurface() }
            .foregroundStyle(ToyPlanetPanels.panelInk)
            .padding(.horizontal, Theme.Inset.modalMargin)
            .padding(.vertical, Theme.Inset.card)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
        }
    }

    private var celebration: some View {
        VStack(spacing: Theme.Spacing.regular) {
            if let art = RestorationVillageArt.chapter(notice.chapter),
               let site = art.sites.first(where: { $0.id == notice.buildingID }) {
                RestorationThumbnail(art: art, site: site, stage: notice.stage, maximum: notice.maxStage)
                    .frame(width: 120, height: 120)
                    .accessibilityHidden(true)
            } else if let art = notice.art(stage: notice.stage) {
                Image(art).resizable().scaledToFit()
                    .frame(width: 120, height: 120)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Theme.Spacing.medium) {
                Text("\(notice.fromStage)")
                Image(systemName: "arrow.right")
                Text("\(notice.stage)")
            }
            .font(.title3.bold().monospacedDigit())
            .padding(.horizontal, 18)
            .padding(.vertical, Theme.Inset.compact)
            .background(Theme.Palette.lavender, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(notice.fromStage)단계에서 \(notice.stage)단계")
            Text("\(notice.name) \(notice.stage)단계 완성!")
                .font(.jua(titleSize))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focusesTitle)
            if notice.answers {
                let signal: GatePulse = notice.resumesFirstGate || reduced ? .still : pulse
                VStack(spacing: Theme.Spacing.medium) {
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
                    .foregroundStyle(.yellow)
                    .background(ToyPlanetPanels.panelInk, in: Capsule())
                    .overlay(alignment: .bottom) {
                        if signal == .still || signal == .ended {
                            LightMarks(answer: true).foregroundStyle(.yellow)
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
            if let unlock = notice.unlock {
                HStack(spacing: Theme.Spacing.medium) {
                    VillageClayIcon("clay-check", symbol: "lock.open.fill")
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                        Text("해금").font(Theme.Typography.captionSmall)
                        Text(unlock).font(.subheadline.bold())
                    }
                    Spacer(minLength: 0)
                }
                .padding(Theme.Inset.card)
                .background(Theme.Palette.lavender, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// An optional, read-only sheet. No game store, cutscene player or reward callbacks.
struct FirstLightReader: View {
    let clues: [FirstLight.Clue]
    let close: () -> Void
    @AccessibilityFocusState(for: .voiceOver) private var focusesHeading: Bool

    var body: some View {
        VStack(spacing: Theme.Spacing.medium) {
            ClayPopupHeader(close: CloseButton(label: "지난 단서 닫기", action: close)) {
                ClayTitle(title: "지난 단서")
                    .accessibilityFocused($focusesHeading)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    ForEach(clues) { clue in
                        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                            Text(clue.rawValue).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(clue.text).font(.body).lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(Theme.Inset.panel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background { ClaySurface(radius: Theme.Radius.card, tone: .cream) }
                    }
                }
                .padding(.bottom, Theme.Inset.panel)
            }
        }
        .padding(Theme.Inset.panel)
        .foregroundStyle(ToyPlanetSurface.ink)
        .accessibilityAction(.escape, close)
        .onAppear { focusesHeading = true }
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @ScaledMetric(relativeTo: .body) private var dialogueSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 15

    var body: some View {
        let line = scene.lines[index]
        Group {
            if scene.id == "ch7" {
                lastLightCutscene(line)
            } else {
                standardCutscene(line)
            }
        }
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

    private func lastLightCutscene(_ line: Cutscene.Line) -> some View {
        let isLastLine = index == scene.lines.count - 1
        return LastLightPanel(closeLabel: "컷신 건너뛰기", close: finish) { width in
            Button(action: advance) {
                Image(decorative: line.image)
                    .resizable().scaledToFill()
                    .frame(width: width, height: width * 0.95)
                    .clipped()
                    .clipShape(.rect(cornerRadius: 18))
                    .contentShape(.rect(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(line.caption)
            .accessibilityHint(isLastLine ? "마을로 돌아가기" : "다음 대사")
            .id(line.image)
            .transition(.opacity)

            VStack(alignment: .leading, spacing: Theme.Spacing.compact) {
                if line.image == "cutscene-ch7-02" {
                    ClayTitle(title: "새 항로가 보여요", font: .jua(25))
                }
                Text(line.speaker.title).font(.jua(labelSize))
                dialogueText(line)
                if isLastLine {
                    Label("챕터 보상 · 다이아 30", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            StarlightAction(title: isLastLine ? "마을로 돌아가기" : "다음 대사",
                            icon: isLastLine ? "house" : "chevron.right", tone: .green, action: advance)
                .accessibilityValue("대사 진행 \(index + 1) / \(scene.lines.count)")

        }
    }

    private func standardCutscene(_ line: Cutscene.Line) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Color(red: 0.05, green: 0.06, blue: 0.15).ignoresSafeArea()
                // 그림은 3:4. 아래 25%는 대사 상자 자리
                Image(line.image).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.width * 4 / 3)
                    .clipped()
                    .frame(maxHeight: .infinity, alignment: .top)
                    .id(line.image)
                    .transition(.opacity)
                    .accessibilityLabel(line.caption)
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: Theme.Spacing.small) {
                        HStack {
                            Spacer()
                            skipButton
                        }
                        Spacer(minLength: 0)
                        scrollableDialogue(line, height: proxy.size.height * 0.5)
                    }
                    .padding(.horizontal, Theme.Inset.small)
                    .padding(.vertical, Theme.Inset.compact)
                } else {
                    dialogue(line)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !dynamicTypeSize.isAccessibilitySize { advance() }
        }
        .overlay(alignment: .topTrailing) {
            if !dynamicTypeSize.isAccessibilitySize {
                skipButton.padding(.trailing, 14).padding(.top, Theme.Inset.chip)
            }
        }
    }

    private func dialogue(_ line: Cutscene.Line) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            speaker(line)
                .offset(y: -26).padding(.bottom, -26)
            dialogueText(line)
            HStack {
                progress
                Spacer()
                Image(systemName: "arrowtriangle.down.fill").foregroundStyle(ToyPlanetSurface.ink).font(.caption)
            }
        }
        .padding(.horizontal, Theme.Inset.modalMargin).padding(.top, 20).padding(.bottom, Theme.Inset.panel)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background { ClaySurface(radius: 20) }
        .padding(.horizontal, Theme.Inset.small).padding(.bottom, Theme.Inset.compact)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(speakerTitle(line)): \(line.text)")
        .accessibilityHint("두 번 탭하면 다음 대사")
        .accessibilityAddTraits(.isButton)
    }

    private var skipButton: some View {
        Button(action: finish) {
            OverlayActionLabel(title: "건너뛰기", symbol: "chevron.forward.2")
        }
        .buttonStyle(ChunkyButtonStyle(tone: .sky))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("컷신 건너뛰기")
    }

    private func scrollableDialogue(_ line: Cutscene.Line, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                    speaker(line)
                    dialogueText(line)
                }
                .padding(.horizontal, Theme.Inset.modalMargin)
                .padding(.vertical, 14)
            }
            .id(index)
            .frame(maxHeight: height)

            HStack(spacing: Theme.Spacing.small) {
                progress
                    .accessibilityLabel("대사 진행 \(index + 1) / \(scene.lines.count)")
                Spacer(minLength: 0)
                Button(action: advance) {
                    OverlayActionLabel(title: "다음", symbol: "chevron.right")
                }
                .buttonStyle(ChunkyButtonStyle(tone: .green))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("다음 대사")
            }
            .padding(.horizontal, Theme.Inset.card)
            .padding(.vertical, Theme.Inset.chip)
            .background(ToyPlanetSurface.cream)
        }
        .background { ClaySurface(radius: 20) }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func speakerTitle(_ line: Cutscene.Line) -> String {
        scene.id == "intro" && line.speaker == .yuri ? "유리 · 신입 운송업자" : line.speaker.title
    }

    private func speaker(_ line: Cutscene.Line) -> some View {
        HStack(spacing: Theme.Spacing.small) {
            Text(speakerTitle(line))
            if scene.id == "intro" && index == 0 {
                LightMarks(answer: false)
            } else if scene.id == "ch1" {
                LightMarks(answer: true).frame(width: 64)
            }
        }
        .font(.jua(labelSize))
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 5)
        .background(line.speaker.tint, in: Capsule())
    }

    private func dialogueText(_ line: Cutscene.Line) -> some View {
        Text(line.text)
            .font(.system(size: dialogueSize, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var progress: some View {
        Capsule().fill(ToyPlanetPanels.lavender).frame(width: 40, height: 4)
            .overlay(alignment: .leading) {
                Capsule().fill(ToyPlanetSurface.ink)
                    .frame(width: 40 * CGFloat(index + 1) / CGFloat(scene.lines.count), height: 4)
            }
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
        OverlayCard(dismiss: nil) {
            VStack(spacing: Theme.Spacing.regular) {
                GuestPortrait(name: guest.name).frame(width: 104, height: 104)
                    .background(ToyPlanetPanels.lavender, in: Circle())
                    .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                    .accessibilityHidden(true)
                Text(guest.name)
                    .font(.jua(.title2))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text(movedIn ? "\(guest.name)이(가) 마을에 입주했어요!" : "호감도 \(stage)단계")
                    .font(.headline)
                Hearts(stage: stage, size: 20)
                if let story = guest.story(stage: stage), !story.isEmpty {
                    Label {
                        Text(story).font(.body.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "quote.opening").accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(Theme.Inset.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: Theme.Radius.tile))
                }
                if movedIn {
                    Text("\(guest.name) 주문 금화 +\(Affinity.residentBonusPercent)%")
                        .font(.subheadline.bold())
                }
            }
        } actions: {
            if movedIn, let goToVillage {
                let layout = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Theme.Spacing.small))
                    : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
                layout {
                    Button(action: goToVillage) {
                        OverlayActionLabel(title: "마을", symbol: "house.fill")
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
                    .accessibilityLabel("마을로 가기")
                    Button(action: close) {
                        OverlayActionLabel(title: "닫기", symbol: "xmark")
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .sky, height: 56))
                }
            } else {
                Button(action: close) {
                    OverlayActionLabel(title: "확인", symbol: "checkmark")
                }
                .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
            }
        }
        .task(id: scenePhase == .active && voiceOver) {
            guard scenePhase == .active, voiceOver else { return }
            await Task.yield()
            guard !Task.isCancelled, isCurrent() else { return }
            titleFocused = true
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
    private let planetColumns: [CGFloat] = [0.26, 0.70, 0.35, 0.76, 0.24, 0.65, 0.31]
    private let planetDiameter: CGFloat = 76
    private let currentPlanetDiameter: CGFloat = 88
    private let planetTopSpace: CGFloat = 64
    private let planetTileHeight: CGFloat = 140
    private let spaceShade = Color(red: 32 / 255, green: 23 / 255, blue: 81 / 255)
    private let routeMint = Color(red: 0.39, green: 0.92, blue: 0.72)

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            HStack(spacing: Theme.Spacing.medium) {
                Color.clear
                    .frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                    .accessibilityHidden(true)
                Text("워프 지도")
                    .font(.jua(22))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusesTitle)
                CloseButton(label: "워프 지도 닫기", size: .glyph, tint: .white, action: close)
            }
            .padding(.horizontal, Theme.Inset.card)

            GeometryReader { viewport in
                ScrollViewReader { scroll in
                    ScrollView {
                        if typeSize.isAccessibilitySize {
                            destinationList
                        } else {
                            let width = min(viewport.size.width, 440)
                            positionedRouteMap(width: width, height: max(viewport.size.height, 660))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .onAppear {
                        if visitingChapter == nil && showsNewRoute {
                            scroll.scrollTo(planets.count + 1, anchor: .top)
                        } else {
                            scroll.scrollTo(visitingChapter ?? chapter, anchor: .center)
                        }
                    }
                }
            }

            Text(revisitHint)
                .font(.footnote.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Theme.Inset.card)
                .frame(maxWidth: 440 - 2 * Theme.Inset.panel)
                .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: Theme.Radius.insetCard))
                .padding(.horizontal, Theme.Inset.panel)
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .background {
            GeometryReader { proxy in
                Image("clay-sky")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            colors: [
                                spaceShade.opacity(0.64),
                                Color(red: 80 / 255, green: 52 / 255, blue: 152 / 255).opacity(0.54)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .preferredColorScheme(.light)
        .accessibilityAction(.escape, close)
        .task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            focusesTitle = true
        }
    }

    private func close() {
        if let onClose { onClose() }
        else { dismiss() }
    }

    private var newRouteLabel: some View {
        Label("새 항로가 희미하게 보여요", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
    }

    private var destinationList: some View {
        VStack(spacing: Theme.Spacing.regular) {
            if showsNewRoute {
                newRouteLabel
                    .font(.jua(.subheadline))
                    .clayCard(tone: .locked)
                    .id(planets.count + 1)
            }
            ForEach((1...planets.count).reversed(), id: \.self) { number in
                destination(number, name: planets[number - 1], width: nil)
            }
        }
        .padding(.horizontal, Theme.Inset.panel)
        .padding(.vertical, Theme.Inset.small)
        .accessibilityElement(children: .contain)
    }

    private func positionedRouteMap(width: CGFloat, height: CGFloat) -> some View {
        let step = (height - planetTopSpace - 78) / CGFloat(planets.count - 1)
        let halfMarker = min(step / 2, planetTopSpace)
        // Scroll targets follow the vertical layout of the route instead of
        // the bounds SwiftUI assigns to the independently positioned cards.
        return VStack(spacing: 0) {
            Color.clear.frame(height: planetTopSpace - halfMarker)
                .id(planets.count + 1)
            ForEach((1...planets.count).reversed(), id: \.self) { number in
                Color.clear.frame(height: 2 * halfMarker).id(number)
                if number > 1 { Color.clear.frame(height: step - 2 * halfMarker) }
            }
            Color.clear.frame(height: 78 - halfMarker)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
        .overlay { routeMap(width: width, height: height) }
    }

    private func routeMap(width: CGFloat, height: CGFloat) -> some View {
        let step = (height - planetTopSpace - 78) / CGFloat(planets.count - 1)
        let centers = planetColumns.enumerated().map { index, column in
            CGPoint(x: column * width, y: height - 78 - CGFloat(index) * step)
        }
        // The closest neighboring columns are 0.34 of the map width apart.
        let tileWidth = min(124, width * 0.34 - Theme.Spacing.small)

        return ZStack(alignment: .topTrailing) {
            routeLines(centers: centers, width: width)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            ForEach(1...planets.count, id: \.self) { number in
                let center = centers[number - 1]
                destinationControl(number, name: planets[number - 1], width: tileWidth)
                    .accessibilitySortPriority(Double(planets.count + 1 - number))
                    .position(x: center.x, y: center.y + planetTileHeight / 2 - planetTopSpace)
            }

            if showsNewRoute {
                newRouteLabel
                    .font(.jua(12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, Theme.Inset.small)
                    .padding(.vertical, Theme.Inset.chip)
                    .background(ToyPlanetSurface.cream, in: Capsule())
                    .frame(maxWidth: width * 0.51, alignment: .trailing)
                    .padding(.trailing, Theme.Inset.small)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .accessibilityElement(children: .contain)
    }

    private func routeLines(centers: [CGPoint], width: CGFloat) -> some View {
        let segments = centers.indices.dropFirst()
        let reached = routePath(centers: centers, segments: segments.filter { $0 < chapter })
        let locked = routePath(centers: centers, segments: segments.filter { $0 >= chapter })

        return ZStack {
            reached.stroke(spaceShade.opacity(0.9), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            locked.stroke(spaceShade.opacity(0.9), style: StrokeStyle(lineWidth: 7, lineCap: .round, dash: [5, 8]))
            reached.stroke(routeMint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .shadow(color: routeMint.opacity(0.85), radius: 5)
            reached.stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            locked.stroke(ToyPlanetSurface.cream.opacity(0.8),
                          style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [5, 8]))

            if showsNewRoute, let last = centers.last {
                Path { path in
                    path.move(to: last)
                    path.addQuadCurve(to: CGPoint(x: width, y: -8),
                                      control: CGPoint(x: width * 0.65, y: last.y - 12))
                }
                .stroke(Theme.credit.opacity(0.62), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3, 8]))
            }
        }
    }

    private func routePath(centers: [CGPoint], segments: [Int]) -> Path {
        Path { path in
            for endIndex in segments {
                let start = centers[endIndex - 1]
                let end = centers[endIndex]
                let controlOffset = (end.x - start.x) * 0.55
                path.move(to: start)
                path.addCurve(to: end,
                              control1: CGPoint(x: start.x + controlOffset, y: start.y),
                              control2: CGPoint(x: end.x - controlOffset, y: end.y))
            }
        }
    }

    private func destination(_ number: Int, name: String, width: CGFloat?) -> some View {
        destinationControl(number, name: name, width: width)
            .accessibilitySortPriority(Double(planets.count + 1 - number))
            .id(number)
    }

    @ViewBuilder
    private func destinationControl(_ number: Int, name: String, width: CGFloat?) -> some View {
        let current = number == (visitingChapter ?? chapter)
        let locked = number > chapter
        let cleared = number < chapter || (number == chapter && isProgressChapterComplete)
        let status = current ? "지금 여기" : cleared ? "클리어" : locked ? "잠김" : "진행 중"
        let card = Group {
            if let width {
                mapPlanet(number, name: name, current: current, locked: locked, cleared: cleared, width: width)
            } else {
                listPlanet(number, name: name, status: status, current: current, locked: locked, cleared: cleared)
            }
        }

        if !current, let onVisit, visitableChapters.contains(number) {
            Button { onVisit(number) } label: {
                card
                    .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
            }
            .buttonStyle(ClayPressStyle(depth: 0))
            .accessibilityLabel("\(name), \(status), 방문하기")
        } else {
            card
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name), \(status)")
        }
    }

    private func mapPlanet(_ number: Int, name: String, current: Bool, locked: Bool, cleared: Bool,
                           width: CGFloat) -> some View {
        let diameter = current ? currentPlanetDiameter : planetDiameter

        return VStack(spacing: 0) {
            planetGlobe(number, current: current, locked: locked, cleared: cleared, diameter: diameter)
                .padding(.top, planetTopSpace - diameter / 2)

            Text(name)
                .font(.jua(16))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Theme.Inset.small)
                .padding(.vertical, Theme.Inset.chip)
                .background(current ? ToyPlanetPanels.mint : ToyPlanetSurface.cream, in: Capsule())
                .padding(.top, -5)

            if !current && !locked && !cleared {
                Text("진행 중")
                    .font(.jua(11))
                    .padding(.horizontal, Theme.Inset.small)
                    .background(ToyPlanetPanels.lavender, in: Capsule())
                    .padding(.top, Theme.Spacing.hairline)
            }
        }
        .frame(width: width, height: planetTileHeight, alignment: .top)
    }

    private func planetGlobe(_ number: Int, current: Bool, locked: Bool, cleared: Bool,
                             diameter: CGFloat) -> some View {
        Circle()
            .fill(ToyPlanetPanels.lavender)
            .overlay {
                if let art = RestorationVillageArt.chapter(number) {
                    art.image(cleared)
                        .resizable()
                        .scaledToFill()
                        .frame(width: diameter, height: diameter)
                }
            }
            .overlay {
                LinearGradient(colors: [.clear, .clear, spaceShade.opacity(0.68)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipShape(Circle())
            .overlay {
                Circle().strokeBorder(ToyPlanetSurface.cream.opacity(0.9), lineWidth: 2)
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: spaceShade.opacity(0.9), radius: 3, y: 4)
            .overlay {
                if current {
                    ZStack {
                        Circle()
                            .stroke(Theme.credit, lineWidth: 2)
                            .frame(width: diameter + 6, height: diameter + 6)
                        Circle()
                            .stroke(Theme.credit.opacity(0.65), lineWidth: 1.5)
                            .frame(width: diameter + 12, height: diameter + 12)
                    }
                }
            }
            .overlay(alignment: .top) {
                if current {
                    VStack(spacing: -2) {
                        Text("지금 여기")
                            .font(.jua(11))
                            .padding(.horizontal, Theme.Inset.small)
                            .frame(height: 16)
                            .background(Theme.credit, in: Capsule())
                        Rectangle()
                            .fill(Theme.credit)
                            .frame(width: 5, height: 5)
                            .rotationEffect(.degrees(-45))
                    }
                    .alignmentGuide(.top) { $0[.bottom] }
                }
            }
            .overlay(alignment: .topTrailing) {
                if !current && (cleared || locked) {
                    VillageClayIcon(cleared ? "clay-check" : "clay-lock",
                                    symbol: cleared ? "checkmark.circle.fill" : "lock.fill")
                        .frame(width: 22, height: 22)
                        .offset(x: 4, y: -3)
                }
            }
    }

    private func listPlanet(_ number: Int, name: String, status: String,
                            current: Bool, locked: Bool, cleared: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            if let art = RestorationVillageArt.chapter(number) {
                art.image(cleared)
                    .resizable()
                    .aspectRatio(art.aspectRatio, contentMode: .fit)
                    .frame(width: 124)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.85), lineWidth: 2))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(name)
                    .font(.jua(.headline))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if !current && (cleared || locked) {
                        VillageClayIcon(cleared ? "clay-check" : "clay-lock",
                                        symbol: cleared ? "checkmark.circle.fill" : "lock.fill")
                            .frame(width: 20, height: 20)
                    }
                    Text(status)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, Theme.Inset.chip)
                .background(current ? ToyPlanetPanels.mint : ToyPlanetPanels.lavender, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
        .background { ClaySurface(radius: Theme.Radius.card, tone: current ? .mint : locked ? .locked : .cream) }
    }
}
