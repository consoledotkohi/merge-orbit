import SwiftUI
import MergeOrbitCore

/** S4 프로필 메뉴: 레벨 칸을 누르면 아래에서 올라오는 시트. 도감 / 손님 / 설정 */
struct ProfileSheet: View {
    enum Tab: Hashable { case catalog, guests, wardrobe, settings }

    let store: GameStore
    @State var tab: Tab
    @State private var guest: Guest?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let station = store.game.station
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                YuriPortrait(expression: .neutral).frame(width: 48, height: 48)
                    .background(Theme.panel, in: Circle()).overlay(Circle().stroke(Theme.panelEdge, lineWidth: 2))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("유리").font(.system(size: 18, weight: .heavy, design: .rounded))
                        Text("Lv \(station.level)").font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.selection)
                    }
                    HStack(spacing: 8) {
                        ProgressView(value: Double(station.experience), total: Double(station.experiencePerLevel))
                            .tint(Theme.selection)
                        Text("\(station.experience.formatted()) / \(station.experiencePerLevel.formatted())")
                            .font(.caption2.bold()).monospacedDigit()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("유리, 레벨 \(station.level), 경험치 \(station.experience) / \(station.experiencePerLevel)")
                CloseButton(label: "프로필 닫기") { dismiss() }
            }
            TabPills(tabs: [(.catalog, "도감"), (.guests, "손님"), (.wardrobe, "꾸미기"), (.settings, "설정")], selection: $tab)
            ScrollView {
                switch tab {
                case .catalog: Catalog(store: store)
                case .guests: GuestList(store: store, selected: $guest)
                case .wardrobe: WardrobePanel(store: store)
                case .settings: SettingsPanel()
                }
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.top, 16)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.panel)
        .preferredColorScheme(.dark)
        .overlay {
            if let guest {
                GuestStorySheet(guest: guest, station: store.game.station) { self.guest = nil }
            }
        }
    }
}

// MARK: - 도감

private struct Catalog: View {
    let store: GameStore
    @State private var chain = ItemChain.miner
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let discovered = store.game.discovered
        let known = (1...ItemChain.maxLevel).filter { discovered.contains(Item(chain: chain, level: $0)) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(ItemChain.allCases, id: \.self) { option in
                    Button {
                        withAnimation(reduced ? nil : .snappy) { chain = option }
                    } label: {
                        Image("base-\(option.assetBase)")
                            .resizable().scaledToFit().padding(3)
                            .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                            .background(chain == option ? Palette.pink.opacity(0.35) : .black.opacity(0.3),
                                        in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(chain == option ? Palette.pink : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Generator(chain: option).name)
                    .accessibilityAddTraits(chain == option ? .isSelected : [])
                }
            }
            HStack {
                Text(Generator(chain: chain).name).font(.headline.bold())
                Text("\(known.count) / \(ItemChain.maxLevel)").font(.subheadline.bold()).foregroundStyle(Theme.selection)
                Spacer()
                Text("전체 \(discovered.count) / 61").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(1...ItemChain.maxLevel, id: \.self) { level in
                    let item = Item(chain: chain, level: level)
                    let isKnown = known.contains(level)
                    VStack(spacing: 3) {
                        ItemArt(name: item.assetName)
                            .padding(4)
                            .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                            .background(Color(red: 0.16, green: 0.19, blue: 0.40), in: RoundedRectangle(cornerRadius: 9))
                            .brightness(isKnown ? 0 : -0.55).saturation(isKnown ? 1 : 0).opacity(isKnown ? 1 : 0.6)
                            .overlay(alignment: .topLeading) {
                                Text("Lv\(level)").font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white).padding(4)
                            }
                        Text(isKnown ? item.name : "???").font(.system(size: 11, weight: .bold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(5)
                    .lightCard(radius: 11)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isKnown ? "Lv\(level) \(item.name)" : "Lv\(level) 미발견")
                }
            }
            .id(chain)
            if let next = (1...ItemChain.maxLevel).first(where: { !known.contains($0) }) {
                HStack(spacing: 10) {
                    Image(systemName: "questionmark.circle.fill").font(.title2).foregroundStyle(Theme.panelEdge)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("다음 발견").font(.caption).foregroundStyle(.white.opacity(0.7))
                        Text(next == 1 ? "\(Generator(chain: chain).name)를 눌러 봐"
                             : "\(Item(chain: chain, level: next - 1).name) 두 개를 합쳐 봐")
                            .font(.subheadline.bold())
                    }
                    Spacer()
                }
                .padding(12)
                .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.panelEdge.opacity(0.6)))
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear {
            if let selected = store.selected, case .item(let item) = store.game.board[selected] { chain = item.chain }
        }
    }
}

private extension ItemChain {
    /** 생성기 그림 이름: base-<체인> */
    var assetBase: String {
        switch self {
        case .miner: "miner"
        case .hydrofarm: "hydrofarm"
        case .cometTank: "comet-tank"
        case .sporeFarm: "spore-farm"
        case .cargoDock: "cargo-dock"
        case .plasma: "plasma"
        case .relic: "relic"
        }
    }
}

// MARK: - 손님 호감도

private struct GuestList: View {
    let store: GameStore
    @Binding var selected: Guest?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("손님 호감도").font(.headline.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("입주 \(store.game.station.residents.count) / \(Guest.all.count)").font(.caption.bold())
            }
            if !store.game.station.affinityUnlocked {
                hint("마을의 손님 라운지를 고치면 호감도가 쌓여요")
            } else if !store.game.station.residencyUnlocked {
                hint("하트 5개 손님은 나무 위 숙소(버던)를 고치면 입주해요")
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Guest.all) { guest in
                    let met = guest.chapter <= store.game.chapter
                    Button { if met { selected = guest } } label: { tile(guest, met: met) }
                        .buttonStyle(.plain)
                        .disabled(!met)
                }
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Label(text, systemImage: "info.circle.fill").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ guest: Guest, met: Bool) -> some View {
        let station = store.game.station
        let hearts = station.affinity.hearts(guest.species)
        let resident = station.isResident(guest.species)
        return HStack(spacing: 8) {
            Image("\(guest.id)-face").resizable().scaledToFit().frame(width: 54, height: 54)
                .brightness(met ? 0 : -1).opacity(met ? 1 : 0.35)
                .overlay(alignment: .bottomTrailing) {
                    if met && resident {
                        Image(systemName: "house.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .padding(4).background(Palette.pink, in: Circle())
                            .accessibilityHidden(true)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(met ? guest.name : "???").font(.system(size: 14, weight: .heavy, design: .rounded))
                if met {
                    Hearts(stage: hearts)
                    HStack(spacing: 4) {
                        Text("사연 \(hearts)/\(Affinity.maxHearts)").font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Theme.panelEdge, in: Capsule())
                        if resident {
                            Text("입주").font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Palette.pink, in: Capsule())
                        }
                    }
                } else {
                    Text("아직 못 만났어요").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .frame(minHeight: 74)
        .modifier(GuestTileStyle(met: met))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(met ? "\(guest.name), 호감도 \(hearts)단계, 사연 \(hearts)/\(Affinity.maxHearts)\(resident ? ", 입주" : "")"
                            : "아직 못 만난 손님")
        .accessibilityAddTraits(met ? .isButton : [])
    }
}

/** 손님 칸을 누르면: 하트, 다음 하트까지, 열린 사연 목록 */
private struct GuestStorySheet: View {
    let guest: Guest
    let station: StationProgress
    let close: () -> Void

    var body: some View {
        let affinity = station.affinity
        let hearts = affinity.hearts(guest.species)
        OverlayCard(dismiss: close) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image("\(guest.id)-face").resizable().scaledToFit().frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(guest.name).font(.system(size: 19, weight: .heavy, design: .rounded))
                        Hearts(stage: hearts, size: 16)
                        Text(status(affinity, hearts: hearts)).font(.caption.bold()).foregroundStyle(Palette.cardEdge)
                    }
                }
                ForEach(Array(guest.species.stories.enumerated()), id: \.offset) { index, line in
                    let open = index < hearts
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: open ? "heart.fill" : "lock.fill")
                            .foregroundStyle(open ? Palette.pink : Palette.cardEdge).frame(width: 18)
                        Text(open ? line : "하트 \(index + 1)개가 되면 열려요")
                            .font(.system(size: 14, weight: open ? .semibold : .regular, design: .rounded))
                            .foregroundStyle(open ? Palette.ink : Palette.cardEdge)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(Color(red: 0.93, green: 0.94, blue: 1.0), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .combine)
                }
            }
            .foregroundStyle(Palette.ink)
        }
    }

    private func status(_ affinity: Affinity, hearts: Int) -> String {
        if station.isResident(guest.species) {
            return "마을에 입주 · 주문 크레딧 +\(Affinity.residentBonusPercent)%"
        }
        if let progress = affinity.progress(guest.species) {
            return "다음 하트까지 납품 \(progress.needed - progress.current)번"
        }
        return "나무 위 숙소를 고치면 입주해요"
    }
}

private struct GuestTileStyle: ViewModifier {
    let met: Bool
    func body(content: Content) -> some View {
        if met {
            content.lightCard(radius: 14)
        } else {
            content.background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.panelEdge.opacity(0.5)))
        }
    }
}

struct Hearts: View {
    let stage: Int
    var size: CGFloat = 11

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                Image(systemName: "heart.fill").font(.system(size: size))
                    .foregroundStyle(index < stage ? Palette.pink : Color(red: 0.24, green: 0.27, blue: 0.52))
            }
        }
        .accessibilityLabel("호감도 \(stage)단계")
    }
}

// MARK: - 꾸미기 (보유한 것만, 착용 바꾸기)

private struct WardrobePanel: View {
    let store: GameStore

    var body: some View {
        let owned = store.game.station.wardrobe.ownedItems
        VStack(alignment: .leading, spacing: 8) {
            ForEach(CosmeticKind.allCases, id: \.self) { kind in
                let items = owned.filter { $0.kind == kind }
                if !items.isEmpty {
                    Text(kind.title).font(.system(size: 15, weight: .heavy, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(items) { CosmeticTile(item: $0, store: store) }
                    }
                }
            }
            Text("새 꾸미기는 상점에서 살 수 있어요").font(.caption).foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }
}

// MARK: - 설정

private struct SettingsPanel: View {
    @AppStorage(Settings.musicKey) private var music = 0.7
    @AppStorage(Settings.effectsKey) private var effects = 0.85
    @AppStorage(Settings.hapticsKey) private var haptics = true
    @AppStorage(Settings.notificationsKey) private var notifications = true

    var body: some View {
        VStack(spacing: 0) {
            row("배경음") { Slider(value: $music, in: 0...1).frame(width: 170).accessibilityLabel("배경음") }
            row("효과음") {
                Slider(value: $effects, in: 0...1).frame(width: 170).accessibilityLabel("효과음")
                    .onChange(of: effects) { Sound.shared.volume = Float(effects) }
            }
            row("진동") { Toggle("진동", isOn: $haptics).labelsHidden().tint(Theme.energy) }
            row("알림") { Toggle("알림", isOn: $notifications).labelsHidden().tint(Theme.energy) }
            row("언어") { value("한국어") }
            row("계정 연결") { value("준비 중") }
            row("클라우드 저장", detail: "이 기기에 자동 저장 중") { value("준비 중") }
            Text("버전 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(.caption).foregroundStyle(.white.opacity(0.6)).padding(.top, 14)
        }
        .padding(.horizontal, 14)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.panelEdge.opacity(0.6)))
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.subheadline.bold()).foregroundStyle(.white.opacity(0.7))
    }

    private func row(_ title: String, detail: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .heavy, design: .rounded))
                    if let detail { Text(detail).font(.caption2).foregroundStyle(.white.opacity(0.6)) }
                }
                Spacer()
                control()
            }
            .frame(minHeight: 56)
            Divider().overlay(Theme.panelEdge.opacity(0.5))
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
