import SwiftUI
import UIKit
import MergeOrbitCore

private enum ProfileColor {
    static let lavender = Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)
    static let background = Color(red: 245 / 255, green: 232 / 255, blue: 252 / 255)
    static let mint = Color(red: 132 / 255, green: 219 / 255, blue: 183 / 255)
    static let pink = Color(red: 225 / 255, green: 112 / 255, blue: 167 / 255)
}

/** S4 프로필 메뉴: 레벨 칸을 누르면 아래에서 올라오는 시트. 도감 / 손님 / 설정 */
struct ProfileSheet: View {
    enum Tab: Hashable { case catalog, guests, wardrobe, settings }

    private enum Entry: Hashable { case catalog, wardrobe, portrait }

    private struct EntryTarget: Hashable {
        let entry: Entry
        let tab: Tab
    }

    let store: GameStore
    @State private var tab: Tab

    init(store: GameStore, tab: Tab) {
        self.store = store
        _tab = State(initialValue: tab)
    }
    @State private var guest: Guest?
    @State private var showsPortraits = false
    @State private var showsCatalog = false
    @State private var showsWardrobe = false
    @State private var opener: EntryTarget?
    @AccessibilityFocusState private var focusedEntry: Entry?
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var nameSize = 18.0
    @ScaledMetric(relativeTo: .caption) private var levelSize = 14.0

    private var showsChildScreen: Bool {
        showsPortraits || showsCatalog || showsWardrobe || guest != nil
    }

    var body: some View {
        let station = store.game.station
        let portrait = EntryTarget(entry: .portrait, tab: tab)
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                BoundedButton(actionID: portrait, style: ClayPressStyle(depth: 0), isCurrent: {
                    canOpen(portrait)
                }) {
                    open(portrait)
                } label: {
                    ProfilePortraitArt(portrait: station.profilePortrait, side: 48)
                        .overlay(Circle().strokeBorder(ProfileColor.lavender, lineWidth: 2))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 17, height: 17)
                                .background(ToyPlanetPanels.panelCream, in: Circle())
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("프로필 초상 변경")
                .accessibilityValue(station.profilePortrait.name)
                .accessibilityFocused($focusedEntry, equals: .portrait)
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            profileName.fixedSize()
                            profileLevel(station.level).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            profileName
                            profileLevel(station.level)
                        }
                    }
                    ProgressView(value: Double(station.experience), total: Double(station.experiencePerLevel))
                        .tint(ProfileColor.pink)
                    Text("\(station.experience.formatted()) / \(station.experiencePerLevel.formatted())")
                        .font(.caption.bold()).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("프로필, 레벨 \(station.level), 경험치 \(station.experience) / \(station.experiencePerLevel)")
                CloseButton(label: "프로필 닫기") {
                    guard !showsChildScreen else { return }
                    dismiss()
                }
                .disabled(showsChildScreen)
            }
            .padding(8)
            .background { ClaySurface(radius: 18) }
            TabPills(tabs: [(.catalog, "도감"), (.guests, "손님"), (.wardrobe, "옷장"), (.settings, "설정")], selection: $tab)
            ScrollView {
                Group {
                    switch tab {
                    case .catalog:
                        openButton("도감 열기", target: EntryTarget(entry: .catalog, tab: .catalog))
                    case .guests: GuestList(store: store, selected: $guest)
                    case .wardrobe:
                        openButton("옷장 열기", target: EntryTarget(entry: .wardrobe, tab: .wardrobe))
                    case .settings: SettingsPanel(store: store)
                    }
                }
                .padding(.bottom, 12)
            }
            .id(tab)
            .scrollIndicators(tab == .settings ? .automatic : .hidden)
        }
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .padding(.horizontal, 10)
        .padding(.top, 16)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground {
            LinearGradient(colors: [ProfileColor.lavender, ProfileColor.background],
                           startPoint: .top, endPoint: .bottom)
        }
        .fullScreenCover(isPresented: $showsCatalog, onDismiss: { restoreFocus(to: .catalog) }) {
            CatalogScreen(store: store)
        }
        .fullScreenCover(isPresented: $showsWardrobe, onDismiss: { restoreFocus(to: .wardrobe) }) {
            WardrobeScreen(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .sheet(isPresented: $showsPortraits, onDismiss: { restoreFocus(to: .portrait) }) {
            ProfilePortraitPicker(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .preferredColorScheme(.light)
        .accessibilityHidden(guest != nil)
        .overlay {
            if let guest {
                GuestStorySheet(guest: guest, station: store.game.station) { self.guest = nil }
                    .accessibilityAddTraits(.isModal)
            }
        }
    }

    private func openButton(_ title: String, target: EntryTarget) -> some View {
        BoundedButton(actionID: target, style: ClayActionStyle(), isCurrent: { canOpen(target) }) {
            open(target)
        } label: {
            Text(title)
        }
        .accessibilityFocused($focusedEntry, equals: target.entry)
    }

    private func canOpen(_ target: EntryTarget) -> Bool {
        isPresented && scenePhase == .active && tab == target.tab && !showsChildScreen
    }

    private func open(_ target: EntryTarget) {
        opener = target
        focusedEntry = nil
        switch target.entry {
        case .catalog: showsCatalog = true
        case .wardrobe: showsWardrobe = true
        case .portrait: showsPortraits = true
        }
    }

    private func restoreFocus(to entry: Entry) {
        guard let target = opener, target.entry == entry else { return }
        opener = nil
        guard canOpen(target) else { return }
        focusedEntry = entry
    }

    private var profileName: some View {
        Text("프로필").font(.jua(nameSize))
    }

    private func profileLevel(_ level: Int) -> some View {
        Text("Lv \(level)")
            .font(.system(size: max(12, levelSize), weight: .heavy, design: .rounded))
    }
}

private struct ProfilePortraitPicker: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let station = store.game.station
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        VStack(spacing: 10) {
            ClayPopupHeader(close: CloseButton(label: "초상 선택 닫기") { dismiss() }) {
                ClayTitle(title: "프로필 사진")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(station.affinityUnlocked ? "손님 첫 하트와 유리 의상 획득으로 사진을 열어요"
                                                   : "손님 사진은 라운지 수리 후 첫 하트로, 유리 의상 사진은 의상 획득으로 열어요")
                        .font(.footnote.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(ProfilePortrait.all, id: \.self) { portrait in
                            portraitCard(portrait, station: station)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(ProfileColor.background)
    }

    @ViewBuilder
    private func portraitCard(_ portrait: ProfilePortrait, station: StationProgress) -> some View {
        let progress = portrait.lockedProgress(in: station.affinity)
        let locked = !station.canSelectProfilePortrait(portrait)
        let selected = portrait == station.profilePortrait
        let shape = RoundedRectangle(cornerRadius: 14)
        let card = VStack(spacing: 3) {
            ProfilePortraitArt(portrait: portrait, side: 58)
                .opacity(locked ? 0.6 : 1)
                .overlay(alignment: .bottomTrailing) {
                    if locked || selected {
                        Image(systemName: selected ? "checkmark.circle.fill" : "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 20, height: 20)
                            .background(selected ? ProfileColor.mint : ToyPlanetPanels.panelCream, in: Circle())
                    }
                }
            Text(portrait.name)
                .font(.jua(13))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Group {
                if let progress {
                    Label("\(progress.current)/\(progress.needed)", systemImage: "heart.fill")
                        .monospacedDigit()
                } else if locked {
                    Text("의상 획득 필요")
                } else {
                    Color.clear.frame(height: 0)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .frame(minHeight: 16)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 101)
        .clayTile(fill: selected ? ToyPlanetPanels.panelCream : ToyPlanetPanels.lavender,
                  border: selected ? ToyPlanetPanels.panelGold : ProfileColor.lavender,
                  borderWidth: selected ? 2 : 1)
        .contentShape(shape)

        if locked {
            card.accessibilityElement(children: .ignore)
                .accessibilityLabel(portrait.name)
                .accessibilityValue(progress.map { "잠김, 호감도 첫 하트 필요, 주문 완료 \($0.current)/\($0.needed)" }
                                    ?? "잠김, 유리 의상 획득 필요")
        } else {
            BoundedButton(actionID: portrait.id, style: ClayPressStyle(depth: 0), isCurrent: {
                isPresented && scenePhase == .active && store.game.station.canSelectProfilePortrait(portrait)
            }) {
                store.selectProfilePortrait(portrait)
            } label: {
                card
            }
            .accessibilityLabel(portrait.name)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

// MARK: - 손님 호감도

private let affinityLockedMessage = "손님 라운지를 고치면 호감도가 쌓여요"

private struct AffinityCountdown: View {
    let remaining: Int

    static func message(remaining: Int) -> String {
        "다음 하트까지 주문 완료 \(remaining)번"
    }

    var body: some View {
        let message = Self.message(remaining: remaining)
        ViewThatFits(in: .horizontal) {
            Text(message).fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                Text("다음 하트까지")
                Text("주문 완료 \(remaining)번")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
    }
}

private struct GuestList: View {
    let store: GameStore
    @Binding var selected: Guest?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase
    /** 사연을 닫으면 눌렀던 카드로 VoiceOver 초점을 돌려준다 */
    @AccessibilityFocusState private var focused: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let heading = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            heading {
                Text("손님 호감도").font(.jua(.headline)).accessibilityAddTraits(.isHeader)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text("입주 \(store.game.station.residents.count) / \(Guest.all.count)").font(.caption.bold())
            }
            if !store.game.station.affinityUnlocked {
                hint(affinityLockedMessage)
            } else if !store.game.station.residencyUnlocked {
                hint("하트 5개 손님은 나무 위 숙소(버던)를 고치면 입주해요")
            }
            VStack(spacing: 8) {
                ForEach(Guest.all) { guest in
                    let met = guest.chapter <= store.game.chapter
                    card(guest, met: met)
                }
            }
            GuestVisitors()
        }
        .onChange(of: selected) { old, new in
            focused = new == nil ? old?.id : nil
        }
    }

    private func hint(_ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(decorative: "clay-info").resizable().scaledToFit().frame(width: 19, height: 19)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /** 현재 상태 칩 하나: 입주 > 다음 하트까지 > 만렙 안내 */
    private func status(_ guest: Guest) -> (text: String, resident: Bool, remaining: Int?) {
        let station = store.game.station
        guard station.affinityUnlocked else { return (affinityLockedMessage, false, nil) }
        if station.isResident(guest.species) { return ("입주", true, nil) }
        if let progress = station.affinity.progress(guest.species) {
            let remaining = progress.needed - progress.current
            return (AffinityCountdown.message(remaining: remaining), false, remaining)
        }
        return (station.residencyUnlocked ? "입주 준비 완료" : "숙소를 고치면 입주", false, nil)
    }

    @ViewBuilder
    private func card(_ guest: Guest, met: Bool) -> some View {
        if met {
            let hearts = store.game.station.affinity.hearts(guest.species)
            let chip = status(guest)
            BoundedButton(actionID: guest.id, style: ClayPressStyle(depth: 0), isCurrent: {
                isPresented && scenePhase == .active && selected == nil && guest.chapter <= store.game.chapter
            }) {
                selected = guest
            } label: {
                cardLabel(guest, story: (hearts, chip.text, chip.resident, chip.remaining))
            }
            .accessibilityLabel("\(guest.name), 하트 \(Affinity.maxHearts)개 중 \(hearts)개")
            .accessibilityValue("\(chip.text), 열린 사연 \(hearts)개")
            .accessibilityHint("사연 보기")
            .accessibilityFocused($focused, equals: guest.id)
        } else {
            cardLabel(guest, story: nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("아직 못 만난 손님")
                .accessibilityValue("챕터 \(guest.chapter) 마을에서 만나요")
        }
    }

    private func cardLabel(_ guest: Guest, story: (hearts: Int, status: String, resident: Bool, remaining: Int?)?) -> some View {
        let face = GuestPortrait(name: guest.name).frame(width: 52, height: 52)
            .brightness(story == nil ? -1 : 0).opacity(story == nil ? 0.4 : 1)
            .accessibilityHidden(true)
        let title = VStack(alignment: .leading, spacing: 2) {
            Text(story == nil ? "아직 못 만난 손님" : guest.name).font(story == nil ? .headline.bold() : .jua(.headline))
            if story == nil {
                Text("챕터 \(guest.chapter) 마을에서 만나요").font(.caption)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        return Group {
            if let story {
                let details = VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 8 : 4) {
                    Hearts(stage: story.hearts, size: 13).accessibilityHidden(true)
                    Group {
                        if let remaining = story.remaining {
                            AffinityCountdown(remaining: remaining)
                        } else {
                            Text(story.status)
                        }
                    }
                    .font(.caption.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(story.resident ? ProfileColor.mint : ToyPlanetPanels.lavender,
                                in: RoundedRectangle(cornerRadius: 12))
                }
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 10) { face; title }
                        details
                        storyBadge
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 10) {
                            face
                            VStack(alignment: .leading, spacing: 4) { title; details }
                            Spacer(minLength: 0)
                            storyBadge
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 10) {
                                face
                                VStack(alignment: .leading, spacing: 4) { title; details }
                            }
                            storyBadge
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 10) { face; title }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .clayTile(fill: story == nil ? ToyPlanetPanels.lavender : ToyPlanetPanels.panelCream)
        .contentShape(Rectangle())
    }

    private var storyBadge: some View {
        Text("사연 보기").font(.jua(.subheadline))
            .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44)
            .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
            .accessibilityHidden(true)
    }
}

private struct GuestVisitors: View {
    private static let portraits = [
        ("order-portrait-b02", "흰 로봇"),
        ("order-portrait-b04", "별 방울"),
        ("order-portrait-b07", "보라 토끼"),
        ("order-portrait-b08", "해파리")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("방문객").font(.jua(.headline)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52, maximum: 72), spacing: 8)], spacing: 8) {
                ForEach(Self.portraits, id: \.0) { asset, name in
                    Image(asset)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 52, height: 52)
                        .accessibilityLabel(Text(name))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .clayTile(radius: 14, fill: ToyPlanetPanels.lavender)
    }
}

/** 손님 칸을 누르면: 하트, 다음 하트까지, 열린 사연 목록 */
private struct GuestStorySheet: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var headingFocused: Bool
    let guest: Guest
    let station: StationProgress
    let close: () -> Void

    var body: some View {
        let affinity = station.affinity
        let hearts = affinity.hearts(guest.species)
        ZStack {
            ModalBackdrop(dismiss: close)
            VStack(spacing: 8) {
                CloseButton(label: "손님 사연 닫기", action: close)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                ViewThatFits(in: .vertical) {
                    stories(affinity, hearts: hearts).fixedSize(horizontal: false, vertical: true)
                    ScrollView { stories(affinity, hearts: hearts) }
                }
            }
            .padding(14)
            .frame(maxWidth: 340)
            .background { ClayPopupSurface() }
            .padding(12)
            .accessibilityAction(.escape) { close() }
            .onAppear { headingFocused = true }
        }
    }

    private func stories(_ affinity: Affinity, hearts: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                GuestFullBody(guest: guest).frame(width: 72, height: 92)
                    .accessibilityHidden(true)
                Text(guest.name)
                    .font(.jua(.headline))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($headingFocused)
            }
            Hearts(stage: hearts, size: 16)
            status(affinity)
                .font(.caption.bold())
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(guest.species.stories.enumerated()), id: \.offset) { index, line in
                let open = index < hearts
                let layout = open && typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                let text = open ? line : "하트 \(index + 1)개가 되면 열려요"
                layout {
                    Image(systemName: open ? "heart.fill" : "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(open ? ProfileColor.pink : ToyPlanetPanels.panelInk)
                        .fixedSize()
                        .accessibilityHidden(true)
                    Text(open ? keepingFinalPunctuationTogether(text) : text)
                        .font(.subheadline.weight(open ? .semibold : .regular))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(text))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func keepingFinalPunctuationTogether(_ line: String) -> String {
        guard let punctuation = line.last, punctuation.isPunctuation else { return line }
        // A word joiner keeps the punctuation with the preceding character when wrapping.
        return "\(line.dropLast())\u{2060}\(punctuation)"
    }

    @ViewBuilder
    private func status(_ affinity: Affinity) -> some View {
        if !station.affinityUnlocked {
            Text(affinityLockedMessage)
        } else if station.isResident(guest.species) {
            Text("마을에 입주 · 주문 금화 +\(Affinity.residentBonusPercent)%")
        } else if let progress = affinity.progress(guest.species) {
            AffinityCountdown(remaining: progress.needed - progress.current)
        } else {
            Text("나무 위 숙소를 고치면 입주해요")
        }
    }
}

struct Hearts: View {
    let stage: Int
    var size: CGFloat = 11

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<Affinity.maxHearts, id: \.self) { index in
                let earned = index < stage
                Image(systemName: earned ? "heart.fill" : "heart").font(.system(size: size, weight: .semibold))
                    .foregroundStyle(earned ? Color(red: 186 / 255, green: 75 / 255, blue: 139 / 255) : ToyPlanetPanels.panelInk)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("호감도 \(stage)단계")
    }
}

// MARK: - 설정

#if MERGE_ORBIT_SANDBOX
private struct SandboxRestartButton: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        Button(role: .destructive) { confirming = true } label: {
            Label("진행 초기화", systemImage: "arrow.counterclockwise")
                .font(.jua(.body))
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("sandbox-reset")
        .alert("처음부터 다시 시작할까요?", isPresented: $confirming) {
            Button("취소", role: .cancel) {}
            Button("초기화하고 다시 시작", role: .destructive) {
                if store.restartSandboxGame() { dismiss() }
                else { failed = true }
            }
        } message: {
            Text("이 기기의 Sandbox 진행 상황과 보유 재화가 초기화되고 첫 장면부터 시작해요. 음량·진동·알림 설정은 유지돼요.")
        }
        .alert("초기화할 수 없어요", isPresented: $failed) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("기존 진행 상황은 그대로예요. 기기 저장 공간을 확인하고 다시 시도해 주세요.")
        }
    }
}
#endif

private struct SettingsPanel: View {
    let store: GameStore
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notificationTextSize = DynamicTypeSize.large
    @AppStorage(Settings.musicKey) private var music = 0.7
    @AppStorage(Settings.effectsKey) private var effects = 0.85
    @AppStorage(Settings.hapticsKey) private var haptics = true
    private let volumeAccent = Color(red: 255 / 255, green: 209 / 255, blue: 232 / 255)
    private let controlTrack = Color(red: 120 / 255, green: 93 / 255, blue: 140 / 255)
    private let toggleAccent = Color(red: 56 / 255, green: 131 / 255, blue: 105 / 255)
    private let volumeFormat = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
    private let captionInk = Color(red: 110 / 255, green: 90 / 255, blue: 129 / 255)

    var body: some View {
        VStack(spacing: 0) {
            let musicStatus = "설정만 저장돼요. 재생은 준비 중이에요."
            row("배경음", controlHasLabel: true, status: musicStatus) {
                volumeSlider("배경음", value: $music, status: musicStatus)
            }
            row("효과음", controlHasLabel: true) {
                volumeSlider("효과음", value: $effects)
                    .onChange(of: effects) { Sound.shared.volume = Float(effects) }
            }
            row("진동", controlHasLabel: true) { settingToggle("진동", isOn: $haptics) }
            if let alerts = store.localAlerts {
                notificationRows(alerts)
            }
            row("언어") { value("한국어") }
            AccountConnectionSection(store: store)
            row("자동 저장") { value("이 기기에만 저장") }
            #if MERGE_ORBIT_SANDBOX
            if Bundle.main.bundleIdentifier == "com.mergeorbit.app.sandbox" {
                SandboxRestartButton(store: store)
            }
            #endif
            Text("버전 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(.caption)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .background { ClaySurface(radius: 18) }
        .padding(.horizontal, 6)
    }

    private func notificationRows(_ alerts: LocalGameAlerts) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("알림")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            notificationNote("세 알림을 합쳐 하루 최대 한 번 알려요. 하루는 오전 5시에 시작해요.")
                .padding(.top, 4)
            notificationRow("에너지 가득", kind: .energyFull, alerts: alerts)
            notificationRow("특수 생성기 완료", kind: .specialGeneratorReady, alerts: alerts)
            notificationRow("시즌 시작", kind: .seasonStart, alerts: alerts,
                            status: alerts.confirmedSeasonStartsAt == nil ? "일정 미정" : nil)
            if alerts.requestingKind != nil {
                notificationNote("알림 권한을 확인하고 있어요.")
                    .padding(.vertical, 12)
            } else if alerts.authorization == .blocked {
                notificationNote("기기에서 알림이 차단됐어요. 앱에서 켜 둔 알림은 기기에서 허용할 때까지 발송되지 않아요.")
                    .padding(.top, 12)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    notificationAction("기기 설정 열기")
                }
                .buttonStyle(.plain)
                Divider().overlay(ProfileColor.lavender)
            } else if alerts.permissionCheckFailed && alerts.authorization == .notDetermined {
                notificationNote("권한을 확인하지 못했어요. 알림을 다시 켜 주세요.")
                    .padding(.vertical, 12)
            }
            if alerts.schedulingFailed {
                notificationNote("알림을 예약하지 못했어요.")
                    .padding(.top, 12)
                Button {
                    alerts.retryScheduling()
                } label: {
                    notificationAction("알림 예약 다시 시도")
                }
                .buttonStyle(.plain)
                Divider().overlay(ProfileColor.lavender)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(notificationTextSize)
        .transaction {
            if reduceMotion {
                $0.disablesAnimations = true
                $0.animation = nil
            }
        }
        .onAppear {
            updateNotificationTextSize()
            store.refreshLocalAlerts()
        }
        .onChange(of: alerts.permissionProblem) { _, problem in
            if let problem, UIAccessibility.isVoiceOverRunning {
                AccessibilityNotification.Announcement(problem.message).post()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { _ in
            updateNotificationTextSize()
        }
    }

    private func updateNotificationTextSize() {
        notificationTextSize = DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory) ?? .large
    }

    private func notificationNote(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(captionInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func notificationAction(_ title: String) -> some View {
        Text(title)
            .font(.body.weight(.semibold))
            .underline()
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }

    private func notificationRow(_ title: String, kind: LocalGameAlerts.Kind, alerts: LocalGameAlerts,
                                 status: String? = nil) -> some View {
        let enabled = Binding(get: { alerts.isEnabled(kind) }, set: { alerts.setEnabled($0, for: kind) })
        return row(title, controlHasLabel: true, status: status, readsStatus: true) {
            settingToggle(title, isOn: enabled)
                .disabled(alerts.requestingKind != nil && !enabled.wrappedValue)
        }
    }

    private func volumeSlider(_ title: String, value: Binding<Double>, status: String = "") -> some View {
        let volume = value.wrappedValue
        let readout = volume == 0 ? "음소거"
            : volume < 0.01 ? "1% 미만" : volume.formatted(volumeFormat)
        return VStack(alignment: .leading, spacing: 0) {
            Slider(value: value, in: 0...1)
                .tint(volumeAccent)
                .frame(minWidth: 156, maxWidth: .infinity, minHeight: 44)
                .background {
                    Capsule().fill(controlTrack)
                        .frame(height: 28)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .accessibilityLabel(title)
                .accessibilityValue(readout)
                .accessibilityHint(status)
            ZStack(alignment: .leading) {
                Text("음소거").hidden()
                Text("1% 미만").hidden()
                Text(1.0.formatted(volumeFormat)).hidden()
                Text(readout)
                    .foregroundStyle(volume == 0 ? captionInk : ToyPlanetPanels.panelInk)
            }
            .font(.body.bold().monospacedDigit())
            .accessibilityHidden(true)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func settingToggle(_ title: String, isOn: Binding<Bool>, status: String = "") -> some View {
        Toggle(title, isOn: isOn)
            .labelsHidden()
            .accessibilityHint(status)
            .tint(toggleAccent)
            .frame(minWidth: 64, minHeight: 44)
            .background {
                if !isOn.wrappedValue {
                    Capsule().fill(controlTrack)
                        .frame(width: 64, height: 32)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.body.bold())
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(
        _ title: String, controlHasLabel: Bool = false, status: String? = nil, readsStatus: Bool = false,
        @ViewBuilder control: () -> some View
    ) -> some View {
        let heading = VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.body.weight(.semibold))
                .accessibilityHidden(controlHasLabel)
            if let status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(captionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(!readsStatus)
            }
        }
        return VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    control().fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    heading
                    control()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            Divider().overlay(ProfileColor.lavender)
        }
        .accessibilityElement(children: .combine)
    }
}

/** 설정 저장 키. 효과음과 진동은 앱 전체에서 읽는다 */
enum Settings {
    static let musicKey = "settings.music"
    static let effectsKey = "settings.effects"
    static let hapticsKey = "settings.haptics"
    static let notificationsKey = "settings.notifications"

    static var hapticsEnabled: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }
    static var effectsVolume: Float { Float(UserDefaults.standard.object(forKey: effectsKey) as? Double ?? 0.85) }
}
