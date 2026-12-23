import SwiftUI
import UIKit
import MergeOrbitCore

private enum ProfileColor {
    static let background = Color(red: 245 / 255, green: 232 / 255, blue: 252 / 255)
    static let mint = Color(red: 132 / 255, green: 219 / 255, blue: 183 / 255)
    static let pink = Color(red: 225 / 255, green: 112 / 255, blue: 167 / 255)
}

struct ProfilePopup: View {
    let store: GameStore
    let close: () -> Void
    @State private var picker: PortraitRequest?
    @State private var visible = false
    @State private var closing = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @AccessibilityFocusState private var portraitFocused: Bool

    private struct PortraitRequest: Identifiable {
        let revision: Int
        let id = UUID()
    }

    private func finish() {
        guard picker == nil, !closing else { return }
        closing = true
        withAnimation(.easeOut(duration: reduced ? 0.1 : 0.17)) {
            visible = false
        } completion: {
            close()
        }
    }

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: finish).opacity(visible ? 1 : 0)
            VStack(spacing: 10) {
                Text("프로필")
                    .font(.jua(26))
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum)
                    .overlay(alignment: .trailing) {
                        CloseButton(label: "프로필 닫기", action: finish)
                    }
                ScrollView {
                    VStack(spacing: 12) {
                        profile
                        Text("설정").font(.jua(22)).accessibilityAddTraits(.isHeader)
                        SettingsPanel(store: store, showsAccount: !closing && picker == nil)
                    }
                    .padding(.bottom, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(14)
            .frame(maxWidth: 380, maxHeight: 612)
            .background { ClayPopupSurface(radius: 32) }
            .padding(18)
            .foregroundStyle(ToyPlanetPanels.panelInk)
            .scaleEffect(reduced || visible ? 1 : 0.93)
            .opacity(visible ? 1 : 0)
            .disabled(closing)
        }
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, finish)
        .onAppear {
            withAnimation(reduced ? .easeOut(duration: 0.12) : .spring(duration: 0.27, bounce: 0.19)) {
                visible = true
            }
        }
        .task { await Task.yield(); portraitFocused = true }
        .sheet(item: $picker, onDismiss: { portraitFocused = true }) { request in
            ProfilePortraitPicker(store: store, isCurrent: {
                picker?.id == request.id && store.restoreRevision == request.revision
            }, close: {
                if picker?.id == request.id { picker = nil }
            })
            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private var profile: some View {
        let station = store.game.station
        let revision = store.restoreRevision
        return HStack(spacing: 12) {
            BoundedButton(actionID: revision, style: ClayPressStyle(depth: 0), isCurrent: {
                phase == .active && picker == nil && !closing && revision == store.restoreRevision
            }) {
                portraitFocused = false
                picker = PortraitRequest(revision: revision)
            } label: {
                ProfilePortraitArt(portrait: station.profilePortrait, side: 78)
                    .overlay(alignment: .bottom) {
                        Text("변경").font(.jua(14)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 3)
                            .background(ToyPlanetPanels.panelInk, in: Capsule())
                    }
            }
            .accessibilityLabel("프로필 초상 변경")
            .accessibilityValue(station.profilePortrait.name)
            .accessibilityFocused($portraitFocused)
            VStack(alignment: .leading, spacing: 5) {
                Text("Lv. \(station.level)").font(.jua(21))
                ProgressView(value: Double(station.experience), total: Double(max(1, station.experiencePerLevel)))
                    .tint(.mint)
                Text("경험치 \(station.experience.formatted()) / \(station.experiencePerLevel.formatted())")
                    .font(.jua(15)).monospacedDigit()
                Text("챕터 \(store.game.chapter)").font(.jua(15))
            }
            .accessibilityElement(children: .combine)
        }
        .padding(12)
        .background { ClaySurface(radius: 22, tone: .custom(top: ProfileColor.background, bottom: Theme.Palette.lavender)) }
    }
}

struct GuestDirectory: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var sessionRevision: Int?
    @State private var guest: Guest?
    @State private var returningGuest: Guest.ID?
    @AccessibilityFocusState private var focusedGuest: Guest.ID?
    @FocusState private var keyboardGuest: Guest.ID?

    private var isCurrent: Bool {
        sessionRevision == store.restoreRevision && phase == .active
            && UIApplication.shared.applicationState == .active
    }

    var body: some View {
        CollectionPopupFrame { _, height in
            let panelHeight = min(558, height)
            let listHeight = max(0, panelHeight - Theme.Touch.minimum - Theme.Spacing.medium)
            VStack(spacing: Theme.Spacing.medium) {
                CollectionPopupHeader(title: guest == nil ? "손님" : "손님 사연", close: escape)
                ZStack {
                    ScrollView {
                        GuestList(store: store, focused: $focusedGuest, keyboardFocus: $keyboardGuest,
                                  isCurrent: { isCurrent && guest == nil }) { selection in
                            guard isCurrent, guest == nil else { return }
                            guest = selection
                        }
                        .padding(.bottom, 16)
                    }
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: 12)
                        }
                    }
                    .frame(height: listHeight)
                    .frame(height: guest == nil ? listHeight : 0)
                    .opacity(guest == nil ? 1 : 0)
                    .disabled(guest != nil)
                    .allowsHitTesting(guest == nil)
                    .accessibilityHidden(guest != nil)
                    if let guest {
                        GuestStoryPage(guest: guest, station: store.game.station, back: back)
                            .id(guest.id)
                    }
                }
                .task(id: returningGuest) {
                    guard let returningGuest else { return }
                    await Task.yield()
                    guard !Task.isCancelled, isCurrent, guest == nil,
                          self.returningGuest == returningGuest else { return }
                    focusedGuest = returningGuest
                    keyboardGuest = returningGuest
                    self.returningGuest = nil
                }
            }
            .frame(maxHeight: panelHeight)
        }
        .onAppear { sessionRevision = store.restoreRevision }
        .onChange(of: store.restoreRevision) { _, _ in dismiss() }
        .accessibilityAction(.escape, escape)
        .onKeyPress(.escape) {
            escape()
            return .handled
        }
    }

    private func close() {
        guard isCurrent else { return }
        sessionRevision = nil
        dismiss()
    }

    private func back() {
        guard isCurrent, let guest else { return }
        returningGuest = guest.id
        self.guest = nil
    }

    private func escape() {
        if guest == nil { close() } else { back() }
    }
}

private struct ProfilePortraitPicker: View {
    let store: GameStore
    let isCurrent: () -> Bool
    let close: () -> Void
    @Environment(\.isPresented) private var isPresented
    @Environment(\.scenePhase) private var scenePhase

    private var acceptsInput: Bool {
        isPresented && scenePhase == .active && isCurrent()
    }

    var body: some View {
        let station = store.game.station
        let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.small), count: 4)
        VStack(spacing: Theme.Spacing.medium) {
            ClayPopupHeader(close: CloseButton(label: "초상 선택 닫기") {
                guard acceptsInput else { return }
                close()
            }) {
                ClayTitle(title: "프로필 사진")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                    Text(station.affinityUnlocked ? "손님 첫 하트와 유리 의상 획득으로 사진을 열어요"
                                                   : "손님 사진은 라운지 수리 후 첫 하트로, 유리 의상 사진은 의상 획득으로 열어요")
                        .font(.footnote.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: columns, spacing: Theme.Spacing.small) {
                        ForEach(ProfilePortrait.all, id: \.self) { portrait in
                            portraitCard(portrait, station: station)
                        }
                    }
                }
                .padding(.bottom, Theme.Inset.card)
            }
        }
        .padding(.horizontal, Theme.Inset.card)
        .padding(.top, Theme.Inset.panel)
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
                .font(Theme.Typography.caption)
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
                  border: selected ? ToyPlanetPanels.panelGold : Theme.Palette.lavender,
                  borderWidth: selected ? 2 : 1)
        .contentShape(shape)

        if locked {
            card.accessibilityElement(children: .ignore)
                .accessibilityLabel(portrait.name)
                .accessibilityValue(progress.map { "잠김, 호감도 첫 하트 필요, 주문 완료 \($0.current)/\($0.needed)" }
                                    ?? "잠김, 유리 의상 획득 필요")
        } else {
            BoundedButton(actionID: portrait.id, style: ClayPressStyle(depth: 0), isCurrent: {
                acceptsInput && store.game.station.canSelectProfilePortrait(portrait)
            }) {
                guard acceptsInput else { return }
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
            VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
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
    var focused: AccessibilityFocusState<Guest.ID?>.Binding
    var keyboardFocus: FocusState<Guest.ID?>.Binding
    let isCurrent: () -> Bool
    let select: (Guest) -> Void

    var body: some View {
        let chapter = store.game.chapter
        let upcoming = Dictionary(grouping: Guest.all.filter { $0.chapter > chapter }, by: \.chapter)
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            HStack {
                Text("손님 호감도").font(.jua(.headline)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("입주 \(store.game.station.residents.count) / \(Guest.all.count)").font(.caption.bold())
            }
            if !store.game.station.affinityUnlocked {
                hint(affinityLockedMessage)
            } else if !store.game.station.residencyUnlocked {
                hint("하트 5개 손님은 나무 위 숙소(버던)를 고치면 입주해요")
            }
            ForEach(Guest.all.filter { $0.chapter <= chapter }) { guest in
                card(guest)
            }
            ForEach(upcoming.keys.sorted(), id: \.self) { number in
                lockedChapter(number, count: upcoming[number, default: []].count)
            }
            GuestVisitors()
        }
    }

    private func hint(_ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(decorative: "clay-info").resizable().scaledToFit().frame(width: 19, height: 19)
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Inset.small)
        .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
    }

    private func lockedChapter(_ chapter: Int, count: Int) -> some View {
        HStack(spacing: Theme.Spacing.medium) {
            HStack(spacing: Theme.Spacing.tight) {
                ForEach(0..<count, id: \.self) { _ in
                    Image(decorative: "clay-lock").resizable().scaledToFit()
                        .frame(width: 26, height: 26)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                Text("챕터 \(chapter)").font(.jua(.subheadline))
                Text("마을에서 만나요").font(.caption)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Inset.small)
        .clayTile(fill: ToyPlanetPanels.lavender)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("아직 못 만난 손님 \(count)명, 챕터 \(chapter) 마을에서 만나요")
    }

    private func status(_ guest: Guest) -> String? {
        let station = store.game.station
        guard station.affinityUnlocked else { return nil }
        if station.isResident(guest.species) { return "입주" }
        if let progress = station.affinity.progress(guest.species) {
            return AffinityCountdown.message(remaining: progress.needed - progress.current)
        }
        return station.residencyUnlocked ? "입주 준비 완료" : "숙소를 고치면 입주"
    }

    private func card(_ guest: Guest) -> some View {
        let station = store.game.station
        let hearts = station.affinity.hearts(guest.species)
        let message = status(guest)
        let revision = store.restoreRevision
        return BoundedButton(actionID: guest.id, style: ClayPressStyle(depth: 0), isCurrent: {
            isCurrent() && revision == store.restoreRevision && guest.chapter <= store.game.chapter
        }) {
            select(guest)
        } label: {
            HStack(spacing: Theme.Spacing.small) {
                GuestPortrait(name: guest.name).frame(width: 60, height: 60)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(guest.name).font(.jua(.headline))
                    Hearts(stage: hearts, size: 13)
                    if let message {
                        Text(message).font(.caption.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 5).padding(.vertical, 3)
                            .clayTile(radius: 10, fill: station.isResident(guest.species)
                                      ? ProfileColor.mint : ToyPlanetPanels.lavender)
                    }
                }
                Spacer(minLength: 0)
                Text("사연 보기").font(.jua(14))
                    .fixedSize()
                    .padding(.horizontal, Theme.Inset.small)
                    .frame(minWidth: Theme.Touch.minimum, minHeight: Theme.Touch.minimum)
                    .clayTile(radius: 12, fill: ToyPlanetPanels.lavender)
            }
            .padding(Theme.Inset.small)
            .frame(minHeight: 82)
            .clayTile(fill: Color(red: 1, green: 0.97, blue: 0.94),
                      border: Theme.Palette.lavender, borderWidth: 1)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(guest.name), 하트 \(Affinity.maxHearts)개 중 \(hearts)개")
        .accessibilityValue([message, "열린 사연 \(hearts)개"].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("사연 보기")
        .accessibilityFocused(focused, equals: guest.id)
        .focused(keyboardFocus, equals: guest.id)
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
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            Text("방문객").font(.jua(.headline)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52, maximum: 72), spacing: Theme.Spacing.small)], spacing: Theme.Spacing.small) {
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
        .padding(Theme.Inset.card)
        .clayTile(radius: 14, fill: ToyPlanetPanels.lavender)
    }
}

/** 손님 칸을 누르면: 하트, 다음 하트까지, 열린 사연 목록 */
private struct GuestStoryPage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var headingFocused: Bool
    let guest: Guest
    let station: StationProgress
    let back: () -> Void

    var body: some View {
        let affinity = station.affinity
        let hearts = affinity.hearts(guest.species)
        VStack(spacing: Theme.Spacing.medium) {
            ViewThatFits(in: .vertical) {
                stories(affinity, hearts: hearts)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    stories(affinity, hearts: hearts)
                        .padding(.bottom, Theme.Inset.small)
                }
            }
            BoundedClayAction(actionID: guest.id, style: ClayActionStyle(surfaceTone: .cream), action: back) {
                Text("목록으로")
            }
        }
        .task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            headingFocused = true
        }
    }

    private func stories(_ affinity: Affinity, hearts: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            HStack(spacing: Theme.Spacing.medium) {
                characterArt
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(guest.name)
                        .font(.jua(.title2))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($headingFocused)
                    Hearts(stage: hearts, size: 16)
                    status(affinity)
                        .font(.caption.bold())
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.Inset.small)
            .clayTile(radius: 16, fill: ToyPlanetPanels.lavender)
            ForEach(Array(guest.species.stories.enumerated()), id: \.offset) { index, line in
                let open = index < hearts
                let layout = open && typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.small))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.small))
                let text = open ? line : "하트 \(index + 1)개가 되면 열려요"
                layout {
                    Image(systemName: open ? "heart.fill" : "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(open ? ProfileColor.pink : ToyPlanetPanels.panelInk)
                        .fixedSize()
                        .accessibilityHidden(true)
                    Text(open ? keepingFinalWordTogether(text) : text)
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

    private var characterArt: some View {
        // The full-body PNGs share a 400 × 520 canvas and baseline, with a different top per guest.
        let top: CGFloat = switch guest.species {
        case .porong, .sparky, .nova: 286
        case .kkumul, .lumiwhale: 306
        case .fros: 226
        case .echoling: 166
        case .murimuri, .octo, .owlprof: 146
        case .pengla: 106
        default: 186
        }
        let bottom: CGFloat = 498
        let artWidth: CGFloat = switch guest.species {
        case .porong, .sparky, .kkumul, .lumiwhale: 200
        case .nova: 230
        case .fros, .tinkerbot: 276
        case .echoling: 296
        default: 380
        }
        let scale = min(104.0 / artWidth, 104.0 / (bottom - top))
        return GuestFullBody(guest: guest)
            .frame(width: 400 * scale, height: 520 * scale)
            .offset(y: (260 - (top + bottom) / 2) * scale)
            .frame(width: 104, height: 104)
            .clipped()
    }

    private func keepingFinalWordTogether(_ line: String) -> String {
        guard let boundary = line.lastIndex(of: " ") else { return line }
        let wordStart = line.index(after: boundary)
        // Keep the final Korean word and its punctuation on one line when space permits.
        let finalWord = line[wordStart...].map(String.init).joined(separator: "\u{2060}")
        return String(line[..<wordStart]) + finalWord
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
        HStack(spacing: Theme.Spacing.hairline) {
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
                if !store.restartSandboxGame() { failed = true }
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
    let showsAccount: Bool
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
            let track = MusicTrack(chapter: store.game.chapter, location: store.playLocation)
            let musicStatus: String? = if let track, track.url() == nil {
                "설정만 저장돼요. 재생은 준비 중이에요."
            } else {
                nil
            }
            row("배경음", controlHasLabel: true, status: musicStatus) {
                volumeSlider("배경음", value: $music, status: musicStatus ?? "")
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
            row("기기 자동 저장") { value("이 기기에 저장") }
            if showsAccount { AccountConnectionSection(store: store) }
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
                .padding(.vertical, Theme.Inset.card)
        }
        .padding(.horizontal, Theme.Inset.panel)
        .background { ClaySurface(radius: 18) }
        .padding(.horizontal, 6)
    }

    private func notificationRows(_ alerts: LocalGameAlerts) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("알림")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Theme.Inset.card)
            notificationNote("세 알림을 합쳐 하루 최대 한 번 알려요. 하루는 오전 5시에 시작해요.")
                .padding(.top, Theme.Spacing.tight)
            notificationRow("에너지 가득", kind: .energyFull, alerts: alerts)
            notificationRow("특수 생성기 완료", kind: .specialGeneratorReady, alerts: alerts)
            notificationRow("시즌 시작", kind: .seasonStart, alerts: alerts,
                            status: alerts.confirmedSeasonStartsAt == nil ? "일정 미정" : nil)
            if alerts.requestingKind != nil {
                notificationNote("알림 권한을 확인하고 있어요.")
                    .padding(.vertical, Theme.Inset.card)
            } else if alerts.authorization == .blocked {
                notificationNote("기기에서 알림이 차단됐어요. 앱에서 켜 둔 알림은 기기에서 허용할 때까지 발송되지 않아요.")
                    .padding(.top, Theme.Inset.card)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    notificationAction("기기 설정 열기")
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.Palette.lavender)
            } else if alerts.permissionCheckFailed && alerts.authorization == .notDetermined {
                notificationNote("권한을 확인하지 못했어요. 알림을 다시 켜 주세요.")
                    .padding(.vertical, Theme.Inset.card)
            }
            if alerts.schedulingFailed {
                notificationNote("알림을 예약하지 못했어요.")
                    .padding(.top, Theme.Inset.card)
                Button {
                    alerts.retryScheduling()
                } label: {
                    notificationAction("알림 예약 다시 시도")
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.Palette.lavender)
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
            .frame(minWidth: Theme.Touch.minimum, minHeight: Theme.Touch.minimum, alignment: .leading)
            .contentShape(Rectangle())
    }

    private func notificationRow(_ title: String, kind: LocalGameAlerts.Kind, alerts: LocalGameAlerts,
                                 status: String? = nil) -> some View {
        let enabled = Binding(get: { alerts.isEnabled(kind) }, set: { alerts.setEnabled($0, for: kind) })
        let accessibilityTitle = status.map { "\(title), \($0)" } ?? title
        return row(title, controlHasLabel: true, status: status) {
            settingToggle(accessibilityTitle, isOn: enabled)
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
                .frame(minWidth: 156, maxWidth: .infinity, minHeight: Theme.Touch.minimum)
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
            .frame(minWidth: 64, minHeight: Theme.Touch.minimum)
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
        _ title: String, controlHasLabel: Bool = false, status: String? = nil,
        @ViewBuilder control: () -> some View
    ) -> some View {
        let heading = VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            Text(title)
                .font(.jua(.body))
                .accessibilityHidden(controlHasLabel)
            if let status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(captionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        return VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.regular) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    control().fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.compact) {
                    heading
                    control()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            Divider().overlay(Theme.Palette.lavender)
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
