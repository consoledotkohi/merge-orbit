import SwiftUI
import MergeOrbitCore

enum StationPage: String, Identifiable {
    case village = "마을", map = "워프 지도", shop = "상점", matter = "다크 매터"
    case profile = "프로필", catalog = "도감", guests = "손님"
    var id: String { rawValue }
}

struct StationMenu: View {
    let store: GameStore
    let root: StationPage
    @Environment(\.dismiss) private var dismiss
    @State private var built: String?
    @State private var chain = ItemChain.miner
    private let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]
    private let guests = ["틴커봇", "뽀롱이", "펭글라", "프로스", "무리무리", "꾸물상단", "옥토 선장", "루미웨일",
                          "전기 생명체", "도마뱀 엔지니어", "메아리족", "학자 부엉이", "등대지기", "별의 아이"]
    private var station: StationProgress { store.game.station }

    var body: some View {
        NavigationStack {
            content(root)
                .navigationDestination(for: StationPage.self) { content($0) }
                .toolbar {
                    Button(root == .village ? "머지" : "닫기") { dismiss() }
                }
        }
        .tint(Theme.selection)
    }

    private func content(_ page: StationPage) -> some View {
        List {
            switch page {
            case .village:
                village
            case .map:
                ForEach(planets.indices, id: \.self) { index in
                    Label(planets[index], systemImage: index + 1 <= store.game.chapter ? "globe" : "lock.fill")
                }
            case .shop, .matter:
                Shop(store: store, tab: page == .matter ? 3 : 0)
            case .profile:
                HStack {
                    YuriPortrait(expression: .neutral).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text("유리 · Lv \(station.level)").bold()
                        Text("경험치 \(station.experience) / \(station.experiencePerLevel)").font(.caption)
                    }
                }
                daily
                NavigationLink("도감", value: StationPage.catalog)
                NavigationLink("손님", value: StationPage.guests)
                Link("기기 설정", destination: URL(string: UIApplication.openSettingsURLString)!)
            case .guests:
                ForEach(guests, id: \.self) { guest in
                    HStack {
                        GuestPortrait(name: guest).frame(width: 44, height: 44)
                        Text(guest)
                    }
                }
            case .catalog:
                Picker("생성기", selection: $chain) {
                    ForEach(ItemChain.allCases, id: \.self) { option in
                        Text(Generator(chain: option).name).tag(option)
                    }
                }
                ForEach(1...ItemChain.maxLevel, id: \.self) { level in
                    let item = Item(chain: chain, level: level)
                    HStack {
                        ItemArt(name: item.assetName).frame(width: 44, height: 44)
                            .brightness(stationDiscovered(item) ? 0 : -1)
                        Text("Lv \(level) · \(stationDiscovered(item) ? item.name : "미발견")")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(StarField().ignoresSafeArea())
        .navigationTitle(page.rawValue)
        .onAppear {
            if page == .catalog, let selected = store.selected, case .item(let item) = store.game.board[selected] {
                chain = item.chain
            }
        }
    }

    private func stationDiscovered(_ item: Item) -> Bool { store.game.discovered.contains(item) }

    private var daily: some View {
        Text(station.dailyLimit == 0 ? "비보의 관제실을 완성하면 일일 주문이 열려요"
             : "일일 주문 \(station.dailyCompleted) / \(station.dailyLimit)")
            .font(.subheadline).foregroundStyle(Theme.credit)
    }

    @ViewBuilder private var village: some View {
        let buildings = store.game.buildings
        let done = buildings.reduce(0) { $0 + $1.stage }
        let total = buildings.reduce(0) { $0 + $1.maxStage }
        NavigationLink(value: StationPage.map) {
            Label("\(planets[store.game.chapter - 1]) · \(done)/\(total)", systemImage: "globe")
        }
        NavigationLink("상점", value: StationPage.shop)
        daily
        if let built { Label(built, systemImage: "sparkles").foregroundStyle(Theme.energy) }
        Section("보유 코어 \(station.cores)") {
            ForEach(buildings) { building in
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(building.name) · \(building.stage)/\(building.maxStage)").font(.subheadline.bold())
                        ProgressView(value: Double(building.stage), total: Double(building.maxStage))
                    }
                    if let cost = building.cost, building.isUnlocked {
                        Button("짓기 · \(cost)") {
                            if store.build(building) {
                                built = "\(building.name) \(building.stage + 1)단계 완성!"
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(station.cores < cost)
                    } else {
                        Image(systemName: building.isComplete ? "checkmark.circle.fill" : "lock.fill")
                    }
                }
            }
        }
    }
}

private struct Shop: View {
    let store: GameStore
    @State var tab: Int
    private let tabs = ["꾸미기", "시즌 패스", "편의", "다크 매터"]

    var body: some View {
        Picker("상점", selection: $tab) {
            ForEach(tabs.indices, id: \.self) { Text(tabs[$0]).tag($0) }
        }
        .pickerStyle(.segmented)
        Text("크레딧 \(store.game.station.credits) · 다크 매터 \(store.game.station.darkMatter)")
        if tab == 2 {
            StorageExpansion(store: store)
        } else {
            Text("\(tabs[tab]) 상품 준비 중").foregroundStyle(.secondary)
        }
    }
}
