import SwiftUI
import UIKit
import UserNotifications
import MergeOrbitCore

private enum ProfileColor {
    static var hero: some View {
        RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.88),
                                              Color(red: 0.90, green: 0.83, blue: 0.99)],
                       center: .center, startRadius: 12, endRadius: 210)
            .overlay {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.orange)
                    Spacer()
                    Image(systemName: "sparkles").foregroundStyle(.white)
                }
                .padding(.horizontal, 35)
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
    static let mint = Color(red: 132 / 255, green: 219 / 255, blue: 183 / 255)
    static let pink = Color(red: 225 / 255, green: 112 / 255, blue: 167 / 255)
}

struct ProfilePopup: View {
    let store: GameStore
    let close: () -> Void

    var body: some View {
        ProfileContent(store: store, close: close).accountTextScale()
    }
}

private struct ProfileContent: View {
    let store: GameStore
    let close: () -> Void
    @State private var editingName = false
    @State private var resumeAfterSettings = false
    @State private var picker: PortraitRequest?
    @State private var visible = false
    @State private var closing = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @AccessibilityFocusState private var portraitFocused: Bool

    private enum Destination: String, Identifiable, CaseIterable {
        case catalog = "도감", guests = "손님 호감도", settings = "설정", wardrobe = "옷장"
        var id: Self { self }
    }
    @State private var destination: Destination?
    @State private var origin: Destination?
    @AccessibilityFocusState private var menuFocus: Destination?

    private struct PortraitRequest: Identifiable {
        let revision: Int
        let id = UUID()
    }

    private func finish() {
        guard picker == nil, origin == nil, !closing else { return }
        closing = true
        withAnimation(.easeOut(duration: reduced ? 0.1 : 0.17)) {
            visible = false
        } completion: {
            close()
        }
    }

    @State private var renamed = false
    @State private var notifications = false
    @State private var managingAccount = false
    @State private var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            if destination != .catalog {
                ModalBackdrop(dismiss: finish).opacity(visible && !managingAccount ? 1 : 0)
            }
            if destination != .catalog && destination != .settings {
                AccountPanel(title: "프로필", close: finish) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 5))
                    layout {
                        ForEach([Destination.catalog, .guests, .settings]) { entry in
                            menu(entry)
                        }
                    }
                    profile
                    menu(.wardrobe)
                }
                .scaleEffect(reduced || visible ? 1 : 0.93)
                .opacity(visible && destination == nil && picker == nil && !editingName ? 1 : 0)
                .disabled(closing)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.height < 600 } action: { compact = $0 }
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, finish)
        .onAppear {
            withAnimation(reduced ? .easeOut(duration: 0.12) : .spring(duration: 0.27, bounce: 0.19)) {
                visible = true
            }
        }
        .task { await Task.yield(); portraitFocused = true }
        .fullScreenCover(item: $destination, onDismiss: {
            menuFocus = origin
            origin = nil
            if resumeAfterSettings {
                resumeAfterSettings = false
                finish()
            }
        }) { entry in
            switch entry {
            case .catalog: CatalogScreen(store: store)
            case .guests: GuestDirectory(store: store)
            case .wardrobe: WardrobeScreen(store: store, profileSummary: true)
            case .settings:
                AccountPanel(title: notifications ? "" : "설정", close: notifications ? nil : { destination = nil }) {
                    SettingsPanel(store: store, managingAccount: $managingAccount, notifications: $notifications) {
                        resumeAfterSettings = true
                        destination = nil
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityHidden(notifications)
                .allowsHitTesting(!notifications)
                .opacity(managingAccount ? 0 : 1)
                .presentationBackground(.clear)
                .accessibilityAction(.escape) { destination = nil }
            }
        }
        .fullScreenCover(isPresented: $editingName, onDismiss: { renamed = false }) {
            Group {
                if renamed {
                    AccountPanel(title: "닉네임을 바꿨어요") {
                        ProfilePortraitArt(portrait: store.game.station.profilePortrait, side: 76)
                        Text(store.player.nickname ?? "").font(.title2.bold())
                        Text("고유 ID와 진행은 그대로예요.").font(.footnote)
                        AccountAction(title: "프로필로") { editingName = false }
                    }
                } else {
                    NicknameEditor(initial: store.player.nickname ?? "", editing: true) { name in
                        guard store.rename(name) else { return false }
                        renamed = true
                        return true
                    } cancel: { editingName = false }
                }
            }
            .presentationBackground(.clear)
            .accessibilityAction(.escape) { editingName = false }
        }
        .fullScreenCover(item: $picker, onDismiss: { portraitFocused = true }) { request in
            ProfilePortraitPicker(store: store, isCurrent: {
                picker?.id == request.id && store.restoreRevision == request.revision
            }, close: {
                if picker?.id == request.id { picker = nil }
            })
            .presentationBackground(.clear)
        }
    }

    private func menu(_ entry: Destination) -> some View {
        let pending = entry == .catalog && store.game.catalogCollection.hasPending
        return BoundedButton(actionID: entry, style: ClayPressStyle(), isCurrent: {
            phase == .active && origin == nil && picker == nil && !closing
        }, requiresSingleContact: true, shieldsRepeat: true) {
            menuFocus = nil
            origin = entry
            destination = entry
        } label: {
            if entry == .wardrobe {
                ProfileLink(asset: "clay-wardrobe", title: "옷장", caption: "의상과 장식 보기")
            } else {
                Text(entry.rawValue).font(.callout.weight(.heavy)).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: compact ? 44 : 48)
                .accountSurface(.plain)
                .overlay(alignment: .topTrailing) { if pending { CatalogPendingDot().padding(3) } }
            }
        }
        .accessibilityLabel(entry.rawValue)
        .accessibilityValue(pending ? "받을 보상 있음" : "")
        .accessibilityFocused($menuFocus, equals: entry)
    }

    private var profile: some View {
        let station = store.game.station
        let revision = store.restoreRevision
        return VStack(spacing: compact ? 8 : 14) {
            VStack(spacing: 2) {
                if station.profilePortrait == .yuri {
                    Image(decorative: "clay-yuri-default").resizable().scaledToFit().frame(height: compact ? 84 : 144)
                } else {
                    ProfilePortraitArt(portrait: station.profilePortrait, side: compact ? 84 : 140)
                }
                BoundedButton(actionID: revision, style: ClayPressStyle(), requiresSingleContact: true, accountTransition: true) {
                    guard revision == store.restoreRevision else { return }
                    editingName = true
                } label: {
                    HStack {
                        Text(store.player.nickname ?? "닉네임 설정")
                        Text("Lv. \(station.level)")
                        Image(systemName: "pencil").font(.footnote.bold())
                    }
                    .font(.title3.weight(.black))
                    .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("닉네임 변경")
                .accessibilityValue("\(store.player.nickname ?? "게스트"), 레벨 \(station.level)")
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background { ProfileColor.hero }
            BoundedButton(actionID: revision, style: ClayPressStyle(), isCurrent: {
                phase == .active && origin == nil && picker == nil && !closing && revision == store.restoreRevision
            }, requiresSingleContact: true, shieldsRepeat: true) {
                portraitFocused = false
                picker = PortraitRequest(revision: revision)
            } label: {
                Text("초상 변경").frame(maxWidth: .infinity, minHeight: 52).accountSurface(.plain)
            }
            .accessibilityLabel("프로필 초상 변경")
            .accessibilityValue(station.profilePortrait.name)
            .accessibilityFocused($portraitFocused)
            let progressLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
            progressLayout {
                Text("경험치  \(station.experience.formatted()) / \(station.experiencePerLevel.formatted())")
                    .font(.subheadline.bold()).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                ProgressView(value: Double(station.experience), total: Double(max(1, station.experiencePerLevel)))
                    .tint(.orange).accessibilityHidden(true)
            }
            .accountTile(AccountPalette.cream)
        }
    }
}

struct ProfileLink: View {
    let asset: String
    let title: String
    var caption = ""

    var body: some View {
        HStack(spacing: 10) {
            Image(decorative: asset).resizable().scaledToFit().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline.bold())
                if !caption.isEmpty { Text(caption).font(.footnote.bold()) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true)
        }
        .accountTile()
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
        AccountPanel(title: "손님 호감도", close: escape) {
            GuestList(store: store, focused: $focusedGuest, keyboardFocus: $keyboardGuest,
                      isCurrent: { isCurrent && guest == nil }) { selection in
                guard isCurrent, guest == nil else { return }
                guest = selection
            }
        }
        .presentationBackground(.clear)
        .fullScreenCover(item: $guest, onDismiss: {
            focusedGuest = returningGuest
            keyboardGuest = returningGuest
            returningGuest = nil
        }) { item in
            AccountPanel(title: "손님 사연", close: back) {
                GuestStoryPage(guest: item, station: store.game.station)
            }
            .presentationBackground(AccountPalette.dim)
            .accessibilityAction(.escape, back)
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

    @State private var preview: ProfilePortrait?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let station = store.game.station
        let current = preview ?? station.profilePortrait
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3)
        return VStack(spacing: 0) {
            AccountHeading(title: "초상 변경") { if acceptsInput { close() } }
            ProfilePortraitArt(portrait: current, side: 100)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .background { ProfileColor.hero }
                .padding(14)
            ScrollView {
                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(ProfilePortrait.all, id: \.self) { portrait in
                        portraitCard(portrait, station: station)
                    }
                }
                .padding(.horizontal, 14)
                Text(station.affinityUnlocked ? "손님 첫 하트와 유리 의상 획득으로 사진을 열어요"
                                               : "손님 사진은 라운지 수리 후 첫 하트로, 유리 의상 사진은 의상 획득으로 열어요")
                    .font(.footnote).padding(12)
            }
            .frame(maxHeight: 320)
            AccountAction(title: "적용") {
                guard acceptsInput, store.game.station.canSelectProfilePortrait(current) else { return }
                store.selectProfilePortrait(current)
                close()
            }
            .padding(16)
        }
        .accountPaper()
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder
    private func portraitCard(_ portrait: ProfilePortrait, station: StationProgress) -> some View {
        let progress = portrait.lockedProgress(in: station.affinity)
        let locked = !station.canSelectProfilePortrait(portrait)
        let selected = portrait == (preview ?? station.profilePortrait)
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
            Text(locked ? "잠김" : portrait.name)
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
                preview = portrait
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
                Text("손님").font(.headline)
                Spacer(minLength: 0)
                Text("입주 \(store.game.station.residents.count) / \(Guest.all.count)").font(.caption.bold())
            }
            if !store.game.station.affinityUnlocked {
                hint(affinityLockedMessage)
            } else if !store.game.station.residencyUnlocked {
                hint("하트 5개 손님은 나무 위 숙소(버던)를 고치면 입주해요")
            }
            ForEach(Set(Guest.all.map(\.chapter)).filter { $0 <= chapter }.sorted(), id: \.self) { number in
                Text("\(number)장").font(.headline.bold()).accessibilityAddTraits(.isHeader)
                ForEach(Guest.all.filter { $0.chapter == number }) { guest in
                    card(guest)
                }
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
                Image(systemName: hearts == 0 ? "lock.fill" : "chevron.right")
                    .accessibilityHidden(true)
            }
            .accountTile()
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
    let guest: Guest
    let station: StationProgress

    var body: some View {
        let affinity = station.affinity
        let hearts = affinity.hearts(guest.species)
        VStack(spacing: 12) {
            VStack {
                characterArt.accessibilityHidden(true)
                Text(guest.name).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            }
            .padding(14).frame(maxWidth: .infinity)
            .background { ProfileColor.hero }
            Hearts(stage: hearts, size: 17)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AccountPalette.cream, in: RoundedRectangle(cornerRadius: 14))
            if hearts == 0 {
                Text("호감도가 오르면 사연을 읽을 수 있어요.")
            } else {
                ForEach(Array(guest.species.stories.prefix(hearts).enumerated()), id: \.offset) { _, line in
                    Text(keepingFinalWordTogether(line))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(line))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            status(affinity).font(.footnote.bold()).fixedSize(horizontal: false, vertical: true)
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
    @Binding var managingAccount: Bool
    @Binding var notifications: Bool
    let resume: () -> Void
    @State private var backup = false
    @State private var temporary = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var notificationTextSize = DynamicTypeSize.large
    @Environment(\.layoutDirection) private var direction
    @AppStorage(Settings.musicKey) private var music = 0.7
    @AppStorage(Settings.effectsKey) private var effects = 0.85
    @AppStorage(Settings.hapticsKey) private var haptics = true
    @AppStorage("settings.lastAudibleEffects") private var lastAudibleEffects = 0.85
    private let captionInk = Color(red: 0.38, green: 0.30, blue: 0.52)

    private var soundEnabled: Binding<Bool> {
        Binding(get: { effects > 0 }, set: { enabled in
            if !enabled && effects > 0 { lastAudibleEffects = effects }
            effects = enabled ? lastAudibleEffects : 0
            Sound.shared.volume = Float(effects)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("배경음")
                Spacer()
                Text(music.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
            }
            .accessibilityHidden(true)
            Slider(value: $music, in: 0...1)
                .tint(AccountPalette.violet)
                .frame(minHeight: 44)
                .accessibilityLabel("배경음")
                .background {
                    GeometryReader { bounds in
                        Color.clear.contentShape(Rectangle())
                            .simultaneousGesture(DragGesture(minimumDistance: 18).onChanged { drag in
                                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                                setVolume(at: drag.location.x, width: bounds.size.width)
                            })
                            .accessibilityHidden(true)
                    }
                }
            if let track = MusicTrack(chapter: store.game.chapter, location: store.playLocation), track.url() == nil {
                notificationNote("설정만 저장돼요. 재생은 준비 중이에요.")
            }
            toggle("효과음", value: soundEnabled)
            toggle("진동", value: $haptics)
            if let alerts = store.localAlerts {
                Button { notifications = true } label: {
                    ProfileLink(asset: "clay-settings", title: "알림", caption: "에너지 · 생성기 · 시즌")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("알림")
                .accessibilityHint("에너지, 생성기, 시즌 알림 설정")
                .fullScreenCover(isPresented: $notifications) {
                    AccountPanel(title: "알림 설정", close: { notifications = false }) {
                        notificationRows(alerts)
                    }
                    .overlay(alignment: .topLeading) {
                        if !notificationTextSize.isAccessibilitySize {
                            Canvas { context, _ in
                                context.draw(Text("✦ · ✧").font(.system(size: 21, weight: .heavy)).foregroundStyle(.white),
                                             at: .zero, anchor: .topLeading)
                            }
                                .frame(width: 64, height: 30)
                                .foregroundStyle(.white).shadow(color: AccountPalette.violet.opacity(0.35), radius: 2, y: 2)
                                .padding(.leading, 35).padding(.top, 29)
                                .accessibilityHidden(true).allowsHitTesting(false)
                        }
                    }
                    .presentationBackground(AccountPalette.dim)
                    .accessibilityAction(.escape) { notifications = false }
                }
            }
            info("언어", "한국어")
            info("자동 저장", store.isSaveBlocked ? "중단됨" : "켜짐")
            AccountManagementButton(store: store, resume: resume, managesAccount: $managingAccount)
            if store.isSaveBlocked {
                Text("기기 저장 중단 · 원본을 읽지 못해 임시 판을 열었어요. 원본은 덮어쓰지 않아요.")
                    .font(.footnote.bold()).foregroundStyle(AccountPalette.danger)
                    .accountTile(Color.red.opacity(0.08))
            } else {
                info("기기 저장", "정상")
            }
            Button { backup = true } label: {
                ProfileLink(asset: "clay-lock", title: "복구키로 저장")
            }
            .buttonStyle(.plain)
            .fullScreenCover(isPresented: $backup) {
                AccountPanel(title: "계정 연결", close: { backup = false }) {
                    AccountConnectionSection(store: store)
                }
                .presentationBackground(AccountPalette.dim)
                .accessibilityAction(.escape) { backup = false }
            }
            #if MERGE_ORBIT_SANDBOX
            if Bundle.main.bundleIdentifier == "com.mergeorbit.app.sandbox" {
                SandboxRestartButton(store: store)
            }
            #endif
            Text("Merge Orbit   \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(.footnote.bold()).foregroundStyle(captionInk).frame(maxWidth: .infinity)
        }
    }

    private func setVolume(at x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        let fraction = Double(min(1, max(0, x / width)))
        music = direction == .rightToLeft ? 1 - fraction : fraction
    }

    private func info(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
            Text(value).font(.footnote.bold()).foregroundStyle(captionInk)
        }
        .accountTile()
        .accessibilityElement(children: .combine)
    }

    private func toggle(_ title: String, value: Binding<Bool>, extendTouch: Bool = true) -> some View {
        Toggle(title, isOn: value)
            .tint(Color(red: 0.29, green: 0.65, blue: 0.52))
            .frame(minHeight: 44)
            .overlay {
                if extendTouch {
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 18).exclusively(before: TapGesture())
                            .onEnded { event in
                                switch event {
                                case .first(let drag):
                                    guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                                    let movesRight = drag.location.x > drag.startLocation.x
                                    value.wrappedValue = direction == .rightToLeft ? !movesRight : movesRight
                                case .second:
                                    value.wrappedValue.toggle()
                                }
                            })
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(AccountPalette.tile, in: RoundedRectangle(cornerRadius: 15))
    }

    private func notificationRows(_ alerts: LocalGameAlerts) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if alerts.requestingKind != nil {
                permissionStatus("기기에서 권한을 요청하는 중…")
            } else if alerts.authorization == .blocked {
                Text("알림이 꺼져 있어요. 기기 설정에서 알림을 허용해 주세요.")
                    .font(.footnote.bold()).foregroundStyle(AccountPalette.danger)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).accountTile(Color.red.opacity(0.08))
                Button("기기 설정 열기") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .frame(minHeight: 44)
            } else if alerts.authorization == .allowed {
                permissionStatus(temporary ? "알림이 일시적으로 허용됐어요." : "알림 허용됨")
            } else if alerts.permissionCheckFailed {
                notificationNote("권한을 확인하지 못했어요. 알림을 다시 켜 주세요.")
            } else {
                permissionStatus("처음 켤 때 기기에서 알림 권한을 요청해요.")
            }
            notificationRow("에너지 자연 회복 완료", kind: .energyFull, alerts: alerts)
            notificationRow("특수 생성기 완료", kind: .specialGeneratorReady, alerts: alerts)
                .disabled(true)
                .accessibilityHint("예정된 특수 생성기가 없어요.")
            notificationRow("시즌 시작", kind: .seasonStart, alerts: alerts)
            if alerts.confirmedSeasonStartsAt == nil { notificationNote("시즌 시작 일정은 아직 정해지지 않았어요.") }
            notificationNote("오전 5시부터 다음 날 오전 5시 전까지 모두 합쳐 한 번만 알려드려요.")
            if alerts.schedulingFailed {
                notificationNote("알림을 예약하지 못했어요.")
                Button("알림 예약 다시 시도") { alerts.retryScheduling() }.frame(minHeight: 44)
            }
        }
        .dynamicTypeSize(notificationTextSize)
        .transaction { if reduceMotion { $0.disablesAnimations = true; $0.animation = nil } }
        .onAppear {
            updateNotificationTextSize()
            store.refreshLocalAlerts()
        }
        .onChange(of: phase) { if phase == .active { store.refreshLocalAlerts() } }
        .task(id: alerts.authorization) {
            guard alerts.authorization == .allowed else { temporary = false; return }
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            if !Task.isCancelled { temporary = status == .provisional || status == .ephemeral }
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

    private func permissionStatus(_ text: String) -> some View {
        Text(text).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true)
            .accountTile(AccountPalette.cream)
    }

    private func notificationNote(_ text: String) -> some View {
        Text(text).font(.footnote.bold()).foregroundStyle(captionInk).fixedSize(horizontal: false, vertical: true)
    }

    private func notificationRow(_ title: String, kind: LocalGameAlerts.Kind, alerts: LocalGameAlerts) -> some View {
        let enabled = Binding(get: { alerts.isEnabled(kind) }, set: { alerts.setEnabled($0, for: kind) })
        return toggle(title, value: enabled, extendTouch: false)
            .disabled(alerts.authorization == .blocked || (alerts.requestingKind != nil && !enabled.wrappedValue))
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
