import SwiftUI
import MergeOrbitCore

private enum ProfileColor {
    static let lavender = Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)
    static let background = Color(red: 245 / 255, green: 232 / 255, blue: 252 / 255)
    static let cream = Color(red: 255 / 255, green: 246 / 255, blue: 232 / 255)
    static let tile = Color(red: 241 / 255, green: 232 / 255, blue: 251 / 255)
    static let ink = Color(red: 74 / 255, green: 47 / 255, blue: 110 / 255)
    static let gold = Color(red: 255 / 255, green: 201 / 255, blue: 77 / 255)
    static let mint = Color(red: 132 / 255, green: 219 / 255, blue: 183 / 255)
    static let pink = Color(red: 225 / 255, green: 112 / 255, blue: 167 / 255)
}

/** S4 프로필 메뉴: 레벨 칸을 누르면 아래에서 올라오는 시트. 도감 / 손님 / 설정 */
struct ProfileSheet: View {
    enum Tab: Hashable { case catalog, guests, wardrobe, settings }

    let store: GameStore
    @State private var tab: Tab

    init(store: GameStore, tab: Tab) {
        self.store = store
        _tab = State(initialValue: tab)
    }
    @State private var guest: Guest?
    @State private var showsPortraits = false
    @AccessibilityFocusState private var portraitFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var nameSize = 18.0
    @ScaledMetric(relativeTo: .caption) private var levelSize = 14.0

    var body: some View {
        let station = store.game.station
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Button { showsPortraits = true } label: {
                    ProfilePortraitArt(portrait: station.profilePortrait, side: 48)
                        .overlay(Circle().strokeBorder(ProfileColor.lavender, lineWidth: 2))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 17, height: 17)
                                .background(ProfileColor.cream, in: Circle())
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(ClayPressStyle(depth: 0))
                .accessibilityLabel("프로필 초상 변경")
                .accessibilityValue(station.profilePortrait.name)
                .accessibilityFocused($portraitFocused)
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
                CloseButton(label: "프로필 닫기") { dismiss() }
            }
            .padding(8)
            .background { ClaySurface(radius: 18) }
            TabPills(tabs: [(.catalog, "도감"), (.guests, "손님"), (.wardrobe, "꾸미기"), (.settings, "설정")], selection: $tab)
            ScrollView {
                Group {
                    switch tab {
                    case .catalog: Catalog(store: store)
                    case .guests: GuestList(store: store, selected: $guest)
                    case .wardrobe: WardrobePanel(store: store)
                    case .settings: SettingsPanel()
                    }
                }
                .padding(.bottom, 12)
            }
            .id(tab)
            .scrollIndicators(tab == .settings ? .automatic : .hidden)
        }
        .foregroundStyle(ProfileColor.ink)
        .padding(.horizontal, 10)
        .padding(.top, 16)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground {
            LinearGradient(colors: [ProfileColor.lavender, ProfileColor.background],
                           startPoint: .top, endPoint: .bottom)
        }
        .sheet(isPresented: $showsPortraits, onDismiss: { portraitFocused = true }) {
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

    var body: some View {
        let station = store.game.station
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        VStack(spacing: 10) {
            HStack {
                Text("프로필 사진").font(.jua(.title2)).accessibilityAddTraits(.isHeader)
                Spacer()
                CloseButton(label: "초상 선택 닫기") { dismiss() }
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
        .foregroundStyle(ProfileColor.ink)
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
                            .background(selected ? ProfileColor.mint : ProfileColor.cream, in: Circle())
                    }
                }
            Text(portrait.name)
                .font(.jua(13))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let progress {
                Label("\(progress.current)/\(progress.needed)", systemImage: "heart.fill")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
            } else if locked {
                Text("의상 획득 필요")
                    .font(.system(size: 10, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 101)
        .background(selected ? ProfileColor.cream : ProfileColor.tile, in: shape)
        .overlay(shape.strokeBorder(selected ? ProfileColor.gold : ProfileColor.lavender,
                                    lineWidth: selected ? 2 : 1))
        .contentShape(shape)

        if locked {
            card.accessibilityElement(children: .ignore)
                .accessibilityLabel(portrait.name)
                .accessibilityValue(progress.map { "잠김, 호감도 첫 하트 필요, 납품 \($0.current)/\($0.needed)" }
                                    ?? "잠김, 유리 의상 획득 필요")
        } else {
            Button {
                store.selectProfilePortrait(portrait)
            } label: {
                card
            }
            .buttonStyle(ClayPressStyle(depth: 0))
            .accessibilityLabel(portrait.name)
            .accessibilityValue(selected ? "선택됨" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

// MARK: - 도감

private struct Catalog: View {
    let store: GameStore
    @State private var chain = ItemChain.miner
    @State private var receivedEnergy: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize
    private var large: Bool { typeSize.isAccessibilitySize }

    /** 미발견 칸의 위치 힌트 한 줄. 바로 앞 단계를 알 때만 구체적으로 알려 준다 */
    private func hint(level: Int, known: [Int]) -> String {
        if level == 1 { return "\(Generator(chain: chain).name)를 눌러 봐" }
        if known.contains(level - 1) { return "\(Item(chain: chain, level: level - 1).name) 두 개를 합쳐 봐" }
        return "앞 단계를 먼저 발견해요"
    }

    var body: some View {
        let discovered = store.game.discovered
        let levels = 1...ItemChain.maxLevel
        let known = levels.filter { discovered.contains(Item(chain: chain, level: $0)) }
        let total = ItemChain.allCases.count * levels.count
        let basicCount = discovered.count { levels.contains($0.level) }
        let rewards = store.game.catalogRewards(now: store.now)
        VStack(alignment: .leading, spacing: 10) {
            claimBar(rewards)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    chainButtons(rewards)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                    chainButtons(rewards)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(chain.generatorName).font(.jua(.headline)).fixedSize()
                    Text("\(known.count) / \(ItemChain.maxLevel)").font(.subheadline.bold()).fixedSize()
                    Spacer(minLength: 0)
                    Text("전체 \(basicCount) / \(total)").font(.caption.bold()).fixedSize()
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(chain.generatorName).font(.jua(.headline))
                    Text("\(known.count) / \(ItemChain.maxLevel) · 전체 \(basicCount) / \(total)")
                        .font(.subheadline.bold())
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { completionRewards(rewards) }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) { completionRewards(rewards) }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(levels, id: \.self) { level in
                    stageCard(Item(chain: chain, level: level), known: known, rewards: rewards)
                }
            }
            .id(chain)
            if let next = (1...ItemChain.maxLevel).first(where: { !known.contains($0) }) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("다음 발견").font(.caption)
                        Text(hint(level: next, known: known)).font(.subheadline.bold())
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "questionmark.circle.fill").accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background { ClaySurface(radius: 14) }
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear {
            if let selected = store.selected, case .item(let item) = store.game.board[selected] { chain = item.chain }
        }
    }

    private var columns: [GridItem] {
        let count = large ? 1 : typeSize >= .xxLarge ? 2 : 4
        return Array(repeating: GridItem(.flexible(), spacing: 6), count: count)
    }

    private func claimBar(_ rewards: CatalogRewards) -> some View {
        let summary: String
        if let receivedEnergy, rewards.pendingTotal == 0 {
            summary = "에너지 +\(receivedEnergy) 받았어요"
        } else {
            summary = "받을 에너지 \(rewards.pendingTotal)"
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label(summary, systemImage: "bolt.fill")
                    .font(.subheadline.weight(.heavy))
                    .accessibilityIdentifier("catalog-pending-energy")
                    .accessibilityAddTraits(.updatesFrequently)
                Spacer(minLength: 4)
                Button("모두 받기") {
                    if case .claimed(let amount) = store.claimAllCatalogRewards() {
                        receivedEnergy = amount
                    }
                }
                .buttonStyle(ClayActionStyle(tone: .action, height: 44, radius: 12))
                .frame(width: 96)
                .disabled(!rewards.canClaimAll)
            }
            if rewards.pendingTotal > 0 && !rewards.canClaimAll {
                Text("보유 한도 \(Energy.capacity). 에너지를 쓰면 보상을 모두 받을 수 있어요.")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background { ClaySurface(radius: 14) }
    }

    @ViewBuilder
    private func completionRewards(_ rewards: CatalogRewards) -> some View {
        rewardLabel("계열 완성", energy: CatalogRewards.sectionEnergy, status: rewards.sectionStatus(chain))
        rewardLabel("전체 완성", energy: CatalogRewards.completionEnergy, status: rewards.completionStatus)
    }

    private func rewardLabel(_ title: String? = nil, energy: Int, status: CatalogRewardStatus) -> some View {
        let symbol = switch status {
        case .locked: "lock.fill"
        case .pending: "bolt.fill"
        case .claimed: "checkmark"
        }
        return HStack(spacing: 4) {
            Image(systemName: symbol)
                .frame(width: 12, height: 15)
                .accessibilityHidden(true)
            Text(title.map { "\($0) +\(energy)" } ?? "+\(energy)")
        }
        .font(.caption2.weight(.semibold).monospacedDigit())
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(status == .pending ? ProfileColor.gold : ProfileColor.lavender, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title ?? "발견 보상") 에너지 \(energy), \(rewardStatus(status))")
    }

    private func rewardStatus(_ status: CatalogRewardStatus) -> String {
        switch status {
        case .locked: "미해금"
        case .pending: "받을 수 있음"
        case .claimed: "받음"
        }
    }

    private func chainButtons(_ rewards: CatalogRewards) -> some View {
        ForEach(ItemChain.allCases, id: \.self) { option in
            chainButton(option, hasPendingReward: rewards.hasPendingRewards(in: option))
        }
    }

    private func chainButton(_ option: ItemChain, hasPendingReward: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button {
            withAnimation(reduced ? nil : .snappy) { chain = option }
        } label: {
            Image("base-\(option.rawValue)")
                .resizable().scaledToFit()
                .frame(width: 34, height: 34)
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                .background(ProfileColor.tile, in: shape)
                .overlay {
                    if chain == option {
                        shape.strokeBorder(ProfileColor.gold, lineWidth: 3)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if chain == option {
                        Image(systemName: "sparkle")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ProfileColor.gold)
                            .shadow(color: ProfileColor.ink.opacity(0.7), radius: 1)
                            .padding(2)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if hasPendingReward {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8, weight: .heavy))
                            .frame(width: 14, height: 14)
                            .background(ProfileColor.gold, in: Circle())
                            .padding(2)
                    }
                }
                .contentShape(shape)
                .accessibilityHidden(true)
        }
        .buttonStyle(ClayPressStyle(depth: 0))
        .accessibilityLabel(option.generatorName)
        .accessibilityValue(hasPendingReward ? "받을 보상 있음" : "")
        .accessibilityAddTraits(chain == option ? .isSelected : [])
    }

    private func stageCard(_ item: Item, known: [Int], rewards: CatalogRewards) -> some View {
        let discovered = known.contains(item.level)
        let status = rewards.itemStatus(item)
        let energy = CatalogRewards.itemEnergy(item)
        let hint = hint(level: item.level, known: known)
        let art = Group {
            if discovered {
                ItemArt(name: item.assetName)
            } else {
                ProfileColor.ink.mask { ItemArt(name: item.assetName) }
            }
        }
        .frame(width: 46, height: 46)
        .frame(width: large ? 64 : nil, height: 62)
        .frame(maxWidth: large ? nil : .infinity)
        .background(ProfileColor.tile, in: RoundedRectangle(cornerRadius: 10))
        let levelChip = Text("Lv\(item.level)")
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(ProfileColor.lavender, in: Capsule())
        return Group {
            if large {
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 4) {
                        levelChip
                        art
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        if discovered { Text(item.name).font(.jua(.headline)) }
                        Text(discovered ? "발견함" : "미발견").font(.subheadline.bold())
                        if !discovered { Text(hint).font(.subheadline) }
                        rewardLabel(energy: energy, status: status)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 4) {
                    levelChip
                    art
                    Text(discovered ? item.name : "미발견")
                        .font(discovered ? .jua(.caption) : .caption.bold()).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    rewardLabel(energy: energy, status: status)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: 12) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(discovered ? "Lv\(item.level) \(item.name), 발견함" : "Lv\(item.level) 미발견")
        .accessibilityValue("에너지 보상 \(energy), \(rewardStatus(status))" + (discovered ? "" : ", \(hint)"))
    }
}

// MARK: - 손님 호감도

private let affinityLockedMessage = "손님 라운지를 고치면 호감도가 쌓여요"

private struct AffinityCountdown: View {
    let remaining: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text("다음 하트까지 납품 \(remaining)번").fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                Text("다음 하트까지")
                Text("납품 \(remaining)번")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("다음 하트까지 납품 \(remaining)번")
    }
}

private struct GuestList: View {
    let store: GameStore
    @Binding var selected: Guest?
    @Environment(\.dynamicTypeSize) private var typeSize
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
            return ("다음 하트까지 \(remaining)번", false, remaining)
        }
        return (station.residencyUnlocked ? "입주 준비 완료" : "숙소를 고치면 입주", false, nil)
    }

    @ViewBuilder
    private func card(_ guest: Guest, met: Bool) -> some View {
        if met {
            let hearts = store.game.station.affinity.hearts(guest.species)
            let chip = status(guest)
            Button {
                selected = guest
            } label: {
                cardLabel(guest, story: (hearts, chip.text, chip.resident, chip.remaining))
            }
            .buttonStyle(ClayPressStyle(depth: 0))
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
                    .background(story.resident ? ProfileColor.mint : ProfileColor.tile,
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
        .background(story == nil ? ProfileColor.tile : ProfileColor.cream, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }

    private var storyBadge: some View {
        Text("사연 보기").font(.jua(.subheadline))
            .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44)
            .background(ProfileColor.tile, in: RoundedRectangle(cornerRadius: 12))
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
        .background(ProfileColor.tile, in: RoundedRectangle(cornerRadius: 14))
    }
}

/** 손님 칸을 누르면: 하트, 다음 하트까지, 열린 사연 목록 */
private struct GuestStorySheet: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let guest: Guest
    let station: StationProgress
    let close: () -> Void

    var body: some View {
        let affinity = station.affinity
        let hearts = affinity.hearts(guest.species)
        ZStack {
            Color.black.opacity(0.42).ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                CloseButton(action: close)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                ViewThatFits(in: .vertical) {
                    stories(affinity, hearts: hearts).fixedSize(horizontal: false, vertical: true)
                    ScrollView { stories(affinity, hearts: hearts) }
                }
            }
            .padding(14)
            .frame(maxWidth: 340)
            .background { ClaySurface(radius: 24) }
            .padding(12)
            .accessibilityAction(.escape) { close() }
        }
    }

    private func stories(_ affinity: Affinity, hearts: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                GuestFullBody(guest: guest).frame(width: 72, height: 92)
                    .accessibilityHidden(true)
                Text(guest.name).font(.jua(.headline)).accessibilityAddTraits(.isHeader)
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
                        .foregroundStyle(open ? ProfileColor.pink : ProfileColor.ink)
                        .fixedSize()
                        .accessibilityHidden(true)
                    Text(open ? keepingFinalPunctuationTogether(text) : text)
                        .font(.subheadline.weight(open ? .semibold : .regular))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(text))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(ProfileColor.tile, in: RoundedRectangle(cornerRadius: 12))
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
                    .foregroundStyle(earned ? Color(red: 186 / 255, green: 75 / 255, blue: 139 / 255) : ProfileColor.ink)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("호감도 \(stage)단계")
    }
}

// MARK: - 꾸미기 (보유한 것만, 착용 바꾸기)

private struct WardrobePanel: View {
    let store: GameStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let owned = store.game.station.wardrobe.ownedItems
        VStack(alignment: .leading, spacing: 8) {
            ForEach(CosmeticKind.allCases, id: \.self) { kind in
                let items = owned.filter { $0.kind == kind }
                if !items.isEmpty {
                    HStack(spacing: 6) {
                        if kind == .outfit || kind == .paint {
                            Image(decorative: kind == .outfit ? "clay-outfit" : "clay-paint")
                                .resizable().scaledToFit().frame(width: 24, height: 24)
                        }
                        Text(kind.title).font(.jua(.headline))
                            .accessibilityAddTraits(.isHeader)
                    }
                    let count = typeSize.isAccessibilitySize ? 1 : typeSize >= .xxLarge ? 2 : 3
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: count), spacing: 8) {
                        ForEach(items) { tile($0) }
                    }
                }
            }
            Text("새 꾸미기는 상점에서 살 수 있어요").font(.caption)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }

    private func tile(_ item: CosmeticItem) -> some View {
        let equipped = store.game.station.wardrobe.isEquipped(item.id)
        return VStack(spacing: 6) {
            wardrobeArt(item)
                .padding(6)
                .frame(width: 72, height: 60)
                .background(ProfileColor.tile, in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .bottomTrailing) {
                    if item.isSeasonReward {
                        Image(decorative: "clay-gift")
                            .resizable().scaledToFit().frame(width: 19, height: 19)
                            .padding(3)
                    }
                }
                .accessibilityHidden(true)
            Text(item.name).font(.jua(.subheadline))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if item.kind.isEquippable {
                Button {
                    store.equipCosmetic(item.id)
                } label: {
                    wardrobeStatus(equipped ? "착용 중" : "착용", fill: equipped ? ProfileColor.tile : ProfileColor.mint)
                }
                .buttonStyle(ClayPressStyle(depth: 0))
                .disabled(equipped)
                .accessibilityLabel(equipped ? "\(item.name), 착용 중" : "\(item.name) 착용")
            } else {
                wardrobeStatus("보유 중", fill: ProfileColor.tile)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: 12) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.kind.title) \(item.name)")
    }

    @ViewBuilder
    private func wardrobeArt(_ item: CosmeticItem) -> some View {
        let asset: String? = switch item.id {
        case "outfit-basic": "clay-yuri-default"
        case "paint-basic": "clay-vivo-default"
        case "decor-lantern": "clay-lantern"
        case "decor-pot": "clay-pot"
        case "decor-flag": "clay-flag"
        case "decor-picnic": "clay-picnic"
        default: nil
        }
        if let asset {
            Image(decorative: asset).resizable().scaledToFit()
        } else {
            item.icon
        }
    }

    private func wardrobeStatus(_ text: String, fill: Color) -> some View {
        Text(text).font(.jua(.caption))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
    }
}

// MARK: - 설정

private struct SettingsPanel: View {
    @AppStorage(Settings.musicKey) private var music = 0.7
    @AppStorage(Settings.effectsKey) private var effects = 0.85
    @AppStorage(Settings.hapticsKey) private var haptics = true
    @AppStorage(Settings.notificationsKey) private var notifications = true
    private let volumeAccent = Color(red: 255 / 255, green: 209 / 255, blue: 232 / 255)
    private let controlTrack = Color(red: 120 / 255, green: 93 / 255, blue: 140 / 255)
    private let toggleAccent = Color(red: 56 / 255, green: 131 / 255, blue: 105 / 255)
    private let captionInk = Color(red: 110 / 255, green: 90 / 255, blue: 129 / 255)

    var body: some View {
        VStack(spacing: 0) {
            row("배경음") { volumeSlider("배경음", value: $music) }
            row("효과음") {
                volumeSlider("효과음", value: $effects)
                    .onChange(of: effects) { Sound.shared.volume = Float(effects) }
            }
            row("진동") { settingToggle("진동", isOn: $haptics) }
            row("알림") { settingToggle("알림", isOn: $notifications) }
            row("언어") { value("한국어") }
            row("계정 연결") { value("준비 중") }
            row("자동 저장") { value("이 기기에만 저장") }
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

    private func volumeSlider(_ title: String, value: Binding<Double>) -> some View {
        let volume = value.wrappedValue
        let readout = volume == 0 ? "음소거"
            : volume < 0.01 ? "1% 미만" : volume.formatted(.percent.precision(.fractionLength(0)))
        return VStack(alignment: .leading, spacing: 0) {
            Slider(value: value, in: 0...1)
                .tint(volumeAccent)
                .frame(minHeight: 44)
                .background {
                    Capsule().fill(controlTrack)
                        .frame(height: 28)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .accessibilityLabel(title)
                .accessibilityValue(readout)
            Text(readout)
                .font(volume == 0 ? .caption.weight(.semibold) : .body.bold())
                .foregroundStyle(volume == 0 ? captionInk : ProfileColor.ink)
                .accessibilityHidden(true)
        }
        .frame(width: 156, alignment: .leading)
    }

    private func settingToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .labelsHidden()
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

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(title).font(.body.weight(.semibold)).fixedSize()
                    Spacer(minLength: 0)
                    control().fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.body.weight(.semibold))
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
