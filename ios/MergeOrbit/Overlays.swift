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
        if case .special(let source) = store.game.board[position],
           let until = source.cooldownUntil, until > store.now {
            let left = Int(ceil(until.timeIntervalSince(store.now)))
            let quote = store.cooldownSkipQuote(for: .overlay, at: store.now)
            OverlayCard(dismiss: close) {
                details(source, left: left, cost: quote?.cost)
            } actions: {
                if let quote {
                    Button {
                        openConfirmation(quote)
                    } label: {
                        OverlayActionLabel(title: "즉시 완료", symbol: "bolt.fill")
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
                    .disabled(quote.balance < quote.cost)
                    .accessibilityLabel("다이아 \(quote.cost)개로 즉시 완료")
                    .accessibilityFocused(focus, equals: .overlay)
                }
            }
            .accessibilityAction(.escape, close)
        } else {
            // 그 사이 충전이 끝났거나 생성기를 옮겼다
            Color.clear.frame(height: 1).onAppear(perform: close)
        }
    }

    private func details(_ source: SpecialGenerator, left: Int, cost: Int?) -> some View {
        VStack(spacing: 10) {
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
            Text("다시 충전까지 \(String(format: "%02d:%02d", left / 60, left % 60))")
                .font(.title3.bold()).monospacedDigit()
                .accessibilityLabel("다시 충전까지 \(left / 60)분 \(left % 60)초")
            if let cost {
                let balance = store.game.station.darkMatter
                let missing = cost - balance
                VStack(spacing: 6) {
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
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .combine)
            }
            Text("남은 2분당 다이아 1개 · 최소 5개 · 최대 15개")
                .font(.caption)
            Label("광고 보고 즉시 완료는 준비 중이에요", systemImage: "play.rectangle.fill")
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
    @State private var shown = false

    var body: some View {
        OverlayCard(dismiss: nil) {
            VStack(spacing: 12) {
                Text("\(notice.level)")
                    .font(.system(size: 48, weight: .black, design: .rounded).monospacedDigit())
                    .frame(width: 100, height: 100)
                    .background(ToyPlanetPanels.lavender, in: Circle())
                    .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                    .scaleEffect(shown || reduced ? 1 : 0.4)
                    .accessibilityHidden(true)
                ClayTitle(title: "레벨업!")
                    .accessibilityLabel("레벨 \(notice.level) 달성")
                HStack(spacing: 8) {
                    EnergyIcon(size: 28)
                    Text(notice.energyFilled ? "에너지 가득! 100" : "에너지 \(notice.energy) 유지")
                        .font(.subheadline.bold())
                }
                .padding(8)
                .frame(maxWidth: .infinity)
                .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
                VStack(alignment: .leading, spacing: 8) {
                    ClayTitle(title: "보상", font: .jua(.headline))
                    let vertical = VStack(spacing: 8) {
                        rewards()
                    }
                    if textSize.isAccessibilitySize {
                        vertical
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 8) {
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
        .onAppear {
            withAnimation(reduced ? nil : .spring(response: 0.45, dampingFraction: 0.6)) { shown = true }
            AccessibilityNotification.Announcement("레벨 \(notice.level) 달성").post()
        }
    }

    @ViewBuilder
    private func rewards(horizontal: Bool = false) -> some View {
        reward("toy-planet-hud-coin", "금화", "+\(notice.credits.formatted())", horizontal: horizontal)
        reward("toy-planet-hud-darkmatter", "다이아", "+\(notice.darkMatter.formatted())개", horizontal: horizontal)
        reward("bonus-capsule-s", "작은 캡슐", "\(notice.capsules.formatted())개", horizontal: horizontal)
    }

    private func reward(_ asset: String, _ title: LocalizedStringKey, _ amount: String, horizontal: Bool) -> some View {
        VStack(spacing: 4) {
            Image(asset).resizable().scaledToFit()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            Text(title).font(.jua(.footnote))
            Text(amount)
                .font(.subheadline.bold().monospacedDigit())
                .fixedSize(horizontal: horizontal, vertical: true)
        }
        .padding(8)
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
    var id: Int { level }

    init(level: Int, energy: Int, energyFilled: Bool, credits: Int? = nil, darkMatter: Int = 5, capsules: Int = 1) {
        self.level = level
        self.energy = energy
        self.energyFilled = energyFilled
        self.credits = credits ?? level * 50
        self.darkMatter = darkMatter
        self.capsules = capsules
    }
}

// MARK: - O4 건설 완료

struct BuildCompleteOverlay: View {
    let notice: BuildNotice
    let close: () -> Void
    @ScaledMetric(relativeTo: .title2) private var titleSize = 22.0

    private let purple = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    private let cream = Color(red: 1, green: 246 / 255, blue: 232 / 255)
    private let lavender = Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)
    private let mint = Color(red: 175 / 255, green: 235 / 255, blue: 209 / 255)

    var body: some View {
        Group {
            if notice.lightsLighthouse {
                LastLightPanel(close: close) { width in
                    LastLightIllustration(lit: true, width: width)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("등대에 불이 켜졌어요")
                            .font(.jua(26))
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
        .task {
            Haptics.build()
            AccessibilityNotification.Announcement(notice.lightsLighthouse
                ? "등대에 불이 켜졌어요" : "\(notice.name) \(notice.stage)단계 완성").post()
        }
    }

    private var buildingCelebration: some View {
        ZStack {
            purple.opacity(0.4)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 16) {
                ViewThatFits(in: .vertical) {
                    celebration.fixedSize(horizontal: false, vertical: true)
                    ScrollView { celebration }
                }
                Button(action: close) {
                    Text("확인")
                        .font(.jua(.headline))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(mint, in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 0))
            }
            .padding(20)
            .frame(maxWidth: 330)
            .background { ClaySurface(radius: 24) }
            .foregroundStyle(purple)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
        }
    }

    private var celebration: some View {
        VStack(spacing: 12) {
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
            HStack(spacing: 10) {
                Text("\(notice.fromStage)")
                Image(systemName: "arrow.right")
                Text("\(notice.stage)")
            }
            .font(.title3.bold().monospacedDigit())
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .background(lavender, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(notice.fromStage)단계에서 \(notice.stage)단계")
            Text("\(notice.name) \(notice.stage)단계 완성!")
                .font(.jua(titleSize))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if notice.buildingID == 11 && notice.fromStage == 0 && notice.stage == notice.maxStage {
                Label("도킹 게이트 완공! 다음은 온실이에요.", systemImage: "leaf.fill")
                    .font(.subheadline.bold())
            } else if notice.buildingID == 11 && notice.stage == 1 {
                Label("비보: 받은 금화로 도킹 게이트에 불을 켰어요.", systemImage: "lightbulb.fill")
                    .font(.subheadline.bold())
            }
            if let unlock = notice.unlock {
                HStack(spacing: 10) {
                    VillageClayIcon("clay-check", symbol: "lock.open.fill")
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("해금").font(.jua(.caption))
                        Text(unlock).font(.subheadline.bold())
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(lavender, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct BuildNotice: Identifiable, Equatable {
    let id = UUID()
    let chapter: Int
    let buildingID: Int
    let name: String
    let fromStage: Int
    let stage: Int
    let maxStage: Int
    let unlock: String?
    var lightsLighthouse: Bool { chapter == 7 && buildingID == 76 && stage == maxStage }

    func art(stage: Int) -> String? {
        VillageSite.site(for: name)?.art(chapter: chapter, stage: stage)
    }
}

// MARK: - O5 스토리 컷신

struct CutscenePlayer: View {
    let scene: Cutscene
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
        .statusBarHidden()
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

            VStack(alignment: .leading, spacing: 6) {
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
                    VStack(spacing: 8) {
                        HStack {
                            Spacer()
                            skipButton
                        }
                        Spacer(minLength: 0)
                        scrollableDialogue(line, height: proxy.size.height * 0.5)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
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
                skipButton.padding(.trailing, 14).padding(.top, 4)
            }
        }
    }

    private func dialogue(_ line: Cutscene.Line) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            speaker(line)
                .offset(y: -26).padding(.bottom, -26)
            dialogueText(line)
            HStack {
                progress
                Spacer()
                Image(systemName: "arrowtriangle.down.fill").foregroundStyle(ToyPlanetSurface.ink).font(.caption)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 16)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background { ClaySurface(radius: 20) }
        .padding(.horizontal, 8).padding(.bottom, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(line.speaker.title): \(line.text)")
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
                VStack(alignment: .leading, spacing: 10) {
                    speaker(line)
                    dialogueText(line)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .id(index)
            .frame(maxHeight: height)

            HStack(spacing: 8) {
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
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(ToyPlanetSurface.cream)
        }
        .background { ClaySurface(radius: 20) }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func speaker(_ line: Cutscene.Line) -> some View {
        Text(line.speaker.title)
            .font(.jua(labelSize))
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 5)
            .background(line.speaker.tint, in: Capsule())
    }

    private func dialogueText(_ line: Cutscene.Line) -> some View {
        Text(line.text)
            .font(.system(size: dialogueSize, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.ink)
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

struct AffinityOverlay: View {
    let guest: Guest
    let stage: Int
    let movedIn: Bool
    var goToVillage: (() -> Void)?
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    init(guest: Guest, stage: Int, movedIn: Bool, goToVillage: (() -> Void)? = nil, close: @escaping () -> Void) {
        self.guest = guest
        self.stage = stage
        self.movedIn = movedIn
        self.goToVillage = goToVillage
        self.close = close
    }

    init(notice: AffinityNotice, goToVillage: (() -> Void)?, close: @escaping () -> Void) {
        self.init(guest: Guest(species: notice.species), stage: notice.hearts, movedIn: notice.movedIn,
                  goToVillage: goToVillage, close: close)
    }

    var body: some View {
        OverlayCard(dismiss: nil) {
            VStack(spacing: 12) {
                GuestPortrait(name: guest.name).frame(width: 104, height: 104)
                    .background(ToyPlanetPanels.lavender, in: Circle())
                    .overlay(Circle().strokeBorder(ToyPlanetSurface.edge))
                    .accessibilityHidden(true)
                Text(guest.name)
                    .font(.jua(.title2))
                    .accessibilityAddTraits(.isHeader)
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
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                }
                if movedIn {
                    Text("\(guest.name) 주문 금화 +\(Affinity.residentBonusPercent)%")
                        .font(.subheadline.bold())
                }
            }
        } actions: {
            if movedIn, let goToVillage {
                let layout = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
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
    }
}

// MARK: - O8 워프 지도

struct WarpMap: View {
    let chapter: Int
    var visitableChapters: Set<Int> = []
    var revisitHint = "마을의 워프 지도에서 이전 행성을 방문할 수 있어요"
    var showsNewRoute = false
    var onVisit: ((Int) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    private let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                CloseButton(label: "워프 지도 닫기") { dismiss() }
                ClayTitle(title: "워프 지도", font: .jua(.title3))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 12) {
                        if showsNewRoute {
                            Label("새 항로가 희미하게 보여요", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.jua(.subheadline))
                                .clayCard(tone: .locked)
                                .id(8)
                        }
                        ForEach(planets.indices.reversed(), id: \.self) { index in
                            destination(index + 1, name: planets[index])
                                .id(index + 1)
                        }
                        Text(revisitHint)
                            .font(.footnote.bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .onAppear {
                    if showsNewRoute { scroll.scrollTo(8, anchor: .top) }
                    else { scroll.scrollTo(chapter, anchor: .center) }
                }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .background {
            GeometryReader { proxy in
                Image("clay-sky")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private func destination(_ number: Int, name: String) -> some View {
        if let onVisit, visitableChapters.contains(number) {
            Button { onVisit(number) } label: {
                planet(number, name: name)
                    .contentShape(RoundedRectangle(cornerRadius: 22))
            }
            .buttonStyle(ClayPressStyle(depth: 0))
            .accessibilityLabel("\(name), 방문하기")
        } else {
            planet(number, name: name)
        }
    }

    private func planet(_ number: Int, name: String) -> some View {
        let current = number == chapter
        let cleared = number < chapter
        let status = current ? "지금 여기" : cleared ? "클리어" : "잠김"
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))

        return layout {
            if let art = RestorationVillageArt.chapter(number) {
                art.image(cleared)
                    .resizable()
                    .aspectRatio(art.aspectRatio, contentMode: .fit)
                    .frame(width: typeSize.isAccessibilitySize ? 124 : 110)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.85), lineWidth: 2))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(name)
                    .font(.jua(.headline))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if !current {
                        VillageClayIcon(cleared ? "clay-check" : "clay-lock",
                                        symbol: cleared ? "checkmark.circle.fill" : "lock.fill")
                            .frame(width: 20, height: 20)
                    }
                    Text(status)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(current ? ToyPlanetPanels.mint : ToyPlanetPanels.lavender, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background { ClaySurface(radius: 22, tone: current ? .mint : cleared ? .cream : .locked) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(status)")
    }
}
