import SwiftUI
import MergeOrbitCore

// MARK: - O2 쿨다운 창

/** 쿨다운 중인 특수 생성기를 탭하면 뜬다. 다크 매터 즉시 완료, 광고 즉시 완료 (하루 3번) */
struct CooldownOverlay: View {
    let store: GameStore
    let position: BoardPosition
    let close: () -> Void
    @State private var confirming: Int?

    var body: some View {
        if case .special(let source) = store.game.board[position],
           let until = source.cooldownUntil, until > store.now {
            let left = Int(ceil(until.timeIntervalSince(store.now)))
            let cost = source.skipCost(at: store.now)
            OverlayCard(dismiss: close) {
                details(source, left: left, cost: cost)
            } actions: {
                if let cost {
                    Button {
                        confirming = cost
                    } label: {
                        OverlayActionLabel(title: "즉시 완료", symbol: "bolt.fill")
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .green, height: 56))
                    .disabled(store.game.station.darkMatter < cost)
                    .accessibilityLabel("다크 매터 \(cost)개로 즉시 완료")
                }
            }
            .accessibilityAction(.escape, close)
            .alert("대기 건너뛰기", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                   presenting: confirming) { price in
                Button("취소", role: .cancel) { confirming = nil }
                Button("사용") {
                    confirming = nil
                    if store.skipCooldown(at: position, maxCost: price) { close() }
                }
            } message: { price in
                Text("다크 매터 \(price)개로 바로 충전할까요?")
            }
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

            Text(source.name).font(.headline).accessibilityAddTraits(.isHeader)
            Text("다시 충전까지 \(String(format: "%02d:%02d", left / 60, left % 60))")
                .font(.title3.bold()).monospacedDigit()
                .accessibilityLabel("다시 충전까지 \(left / 60)분 \(left % 60)초")
            if let cost {
                let balance = store.game.station.darkMatter
                let missing = cost - balance
                VStack(spacing: 6) {
                    Image("toy-planet-hud-darkmatter").resizable().scaledToFit()
                        .frame(width: 28, height: 28).accessibilityHidden(true)
                    Text("가격 다크 매터 \(cost.formatted())개")
                    Text("보유 다크 매터 \(balance.formatted())개")
                    if missing > 0 {
                        Text("다크 매터가 \(missing.formatted())개 부족해요")
                            .font(.subheadline.bold())
                    }
                }
                .font(.body.bold()).monospacedDigit()
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .combine)
            }
            Text("남은 2분당 다크 매터 1개 · 최소 5개 · 최대 15개")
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
                Text("레벨업!")
                    .font(.system(.title2, design: .rounded, weight: .black))
                    .accessibilityLabel("레벨 \(notice.level) 달성")
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Image("toy-planet-hud-bolt").resizable().scaledToFit()
                        .frame(width: 28, height: 28).accessibilityHidden(true)
                    Text(notice.energyFilled ? "에너지 가득! 100" : "에너지 \(notice.energy) 유지")
                        .font(.subheadline.bold())
                }
                .padding(8)
                .frame(maxWidth: .infinity)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 8) {
                    Text("보상").font(.headline).accessibilityAddTraits(.isHeader)
                    let layout = textSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    layout {
                        reward("toy-planet-hud-coin", "금화", "+\(notice.credits.formatted())")
                        reward("toy-planet-hud-darkmatter", "다크 매터", "+5개")
                        reward("bonus-capsule-s", "작은 캡슐", "1개")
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

    private func reward(_ asset: String, _ title: LocalizedStringKey, _ amount: String) -> some View {
        VStack(spacing: 4) {
            Image(asset).resizable().scaledToFit()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            Text(title).font(.footnote.bold())
            Text(amount).font(.subheadline.bold().monospacedDigit())
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct LevelUpNotice: Identifiable, Equatable {
    let level: Int
    let energy: Int
    let energyFilled: Bool
    var id: Int { level }
    var credits: Int { level * 50 }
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
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(mint, in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .frame(maxWidth: 330)
            .background(cream, in: RoundedRectangle(cornerRadius: 24))
            .foregroundStyle(purple)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
        }
        .task {
            Haptics.build()
            AccessibilityNotification.Announcement("\(notice.name) \(notice.stage)단계 완성").post()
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
                Text("\(notice.stage - 1)")
                Image(systemName: "arrow.right")
                Text("\(notice.stage)")
            }
            .font(.title3.bold().monospacedDigit())
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .background(lavender, in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(notice.stage - 1)단계에서 \(notice.stage)단계")
            Text("\(notice.name) \(notice.stage)단계 완성!")
                .font(.system(size: titleSize, weight: .black, design: .rounded))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if notice.buildingID == 11 && notice.stage == 1 {
                Label("비보: 받은 금화로 도킹 게이트에 불을 켰어요.", systemImage: "lightbulb.fill")
                    .font(.subheadline.bold())
            }
            if let unlock = notice.unlock {
                HStack(spacing: 10) {
                    VillageClayIcon("clay-check", symbol: "lock.open.fill")
                        .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("해금").font(.caption.bold())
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
    let stage: Int
    let maxStage: Int
    let unlock: String?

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
        .task(id: voiceOverEnabled ? nil : index) {
            guard !voiceOverEnabled, let interval = scene.autoAdvanceInterval else { return }
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled else { return }
            advance()
        }
        .overlay(alignment: .topTrailing) {
            if !dynamicTypeSize.isAccessibilitySize {
                skipButton.padding(.trailing, 14).padding(.top, 4)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.35), value: index)
        .statusBarHidden()
        .accessibilityAction(named: "다음 대사", advance)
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
        .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 20))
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
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func speaker(_ line: Cutscene.Line) -> some View {
        Text(line.speaker.title)
            .font(.system(size: labelSize, weight: .heavy, design: .rounded))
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
                    .font(.system(.title2, design: .rounded, weight: .heavy))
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
    var onVisit: ((Int) -> Void)?
    @Environment(\.dismiss) private var dismiss
    private let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]
    private let tints: [Color] = [Color(red: 0.62, green: 0.66, blue: 0.92), Color(red: 0.70, green: 0.90, blue: 1.0),
                                  Color(red: 0.45, green: 0.85, blue: 0.55), Color(red: 0.85, green: 0.70, blue: 0.95),
                                  Color(red: 1.0, green: 0.86, blue: 0.40), Color(red: 0.62, green: 0.55, blue: 0.95),
                                  Color(red: 1.0, green: 0.72, blue: 0.45)]
    // 아래에서 위로 굽이치는 항로 (화면 비율 좌표)
    private let spots: [CGPoint] = [CGPoint(x: 0.27, y: 0.88), CGPoint(x: 0.75, y: 0.74), CGPoint(x: 0.30, y: 0.60),
                                    CGPoint(x: 0.68, y: 0.47), CGPoint(x: 0.27, y: 0.36), CGPoint(x: 0.68, y: 0.25),
                                    CGPoint(x: 0.36, y: 0.13)]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                CloseButton(label: "워프 지도 닫기") { dismiss() }
                Text("워프 지도")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(ToyPlanetSurface.cream, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            GeometryReader { proxy in
                let size = proxy.size
                let points = spots.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
                ZStack {
                    Path { path in
                        path.addLines(points)
                    }
                    .stroke(Theme.panelEdge, style: StrokeStyle(lineWidth: 2, dash: [5, 6]))
                    Path { path in
                        path.addLines(Array(points.prefix(chapter)))
                    }
                    .stroke(Theme.credit, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    ForEach(planets.indices, id: \.self) { index in
                        let destination = index + 1
                        if let onVisit, visitableChapters.contains(destination) {
                            Button { onVisit(destination) } label: { planet(index).contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(planets[index]), 방문하기")
                                .position(points[index])
                        } else {
                            planet(index).position(points[index])
                        }
                    }
                }
            }
            Text(revisitHint).font(.footnote.bold()).multilineTextAlignment(.center)
                .foregroundStyle(ToyPlanetSurface.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 16))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .background(StarField().ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func planet(_ index: Int) -> some View {
        let current = index + 1 == chapter
        let cleared = index + 1 < chapter
        let size: CGFloat = current ? 86 : cleared ? 70 : 48
        return VStack(spacing: 4) {
            ZStack {
                if index + 1 <= chapter {
                    Circle().fill(RadialGradient(colors: [.white, tints[index], tints[index].opacity(0.6)],
                                                 center: .topLeading, startRadius: 2, endRadius: size))
                        .shadow(color: tints[index].opacity(current ? 0.9 : 0.4), radius: current ? 18 : 6)
                    if cleared {
                        VillageClayIcon("clay-check", symbol: "checkmark.circle.fill")
                            .foregroundStyle(Theme.energy)
                            .frame(width: 22, height: 22)
                            .offset(x: size * 0.36, y: -size * 0.36)
                    }
                } else {
                    Circle().fill(Theme.panel).overlay(Circle().stroke(Theme.panelEdge, lineWidth: 2))
                    VillageClayIcon("clay-lock", symbol: "lock.fill")
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 20, height: 20)
                }
            }
            .frame(width: size, height: size)
            Text(planets[index]).font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(ToyPlanetSurface.ink)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(index + 1 <= chapter ? ToyPlanetSurface.cream : ToyPlanetPanels.lavender, in: Capsule())
                .overlay(alignment: .top) {
                    if current {
                        Text("지금 여기").font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(ToyPlanetSurface.ink)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(ToyPlanetPanels.mint, in: Capsule()).offset(y: -size - 24)
                    }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(planets[index]), \(current ? "지금 여기" : cleared ? "클리어" : "잠김")")
    }
}
