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
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var built: String?
    @State private var builtToken = 0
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
                    Label {
                        Text(planets[index])
                    } icon: {
                        Image(systemName: index + 1 <= store.game.chapter ? "globe" : "lock.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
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
                        Text(GuestPortrait(name: guest).displayName)
                    }
                }
            case .catalog:
                Picker("생성기", selection: $chain.animation(.station(reduced))) {
                    ForEach(ItemChain.allCases, id: \.self) { option in
                        Text(Generator(chain: option).name).tag(option)
                    }
                }
                ForEach(1...ItemChain.maxLevel, id: \.self) { level in
                    let item = Item(chain: chain, level: level)
                    HStack {
                        let known = store.game.discovered.contains(item)
                        ItemArt(name: item.assetName).frame(width: 44, height: 44)
                            .brightness(known ? 0 : -1)
                        Text("Lv \(level) · \(known ? item.name : "미발견")")
                    }
                    .id("\(chain)-\(level)")
                    .transition(.station(reduced))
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
            Label {
                Text("\(planets[store.game.chapter - 1]) · \(done)/\(total)")
                    .contentTransition(reduced ? .opacity : .numericText(value: Double(done)))
                    .id(store.game.chapter)
                    .transition(.station(reduced))
            } icon: {
                Image(systemName: "globe")
            }
        }
        NavigationLink("상점", value: StationPage.shop)
        daily
        if let built {
            Label {
                Text(built)
            } icon: {
                Image(systemName: "sparkles")
                    .symbolEffect(.bounce, value: reduced ? 0 : builtToken)
            }
            .foregroundStyle(Theme.energy)
            .id(builtToken)
            .transition(reduced ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
        }
        Section {
            ForEach(buildings) { building in
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(building.name) · \(building.stage)/\(building.maxStage)").font(.subheadline.bold())
                            .contentTransition(reduced ? .opacity : .numericText(value: Double(building.stage)))
                        ProgressView(value: Double(building.stage), total: Double(building.maxStage))
                    }
                    if let cost = building.cost, building.isUnlocked {
                        Button("짓기 · \(cost)") {
                            // 상태는 즉시 반영하고, 그 변화만 애니메이션으로 이어 준다
                            withAnimation(.station(reduced)) {
                                if store.build(building) {
                                    built = "\(building.name) \(building.stage + 1)단계 완성!"
                                    builtToken += 1
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(station.cores < cost)
                        .contentTransition(reduced ? .opacity : .numericText(value: Double(cost)))
                        .transition(reduced ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                    } else {
                        Image(systemName: building.isComplete ? "checkmark.circle.fill" : "lock.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .transition(reduced ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .transition(.station(reduced))
            }
        } header: {
            Text("보유 코어 \(station.cores)")
                .contentTransition(reduced ? .opacity : .numericText(value: Double(station.cores)))
        }
        .animation(.station(reduced), value: store.game.chapter)
    }
}

private struct Shop: View {
    let store: GameStore
    @State var tab: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let tabs = ["꾸미기", "시즌 패스", "편의", "다크 매터"]

    var body: some View {
        Picker("상점", selection: $tab.animation(.station(reduced))) {
            ForEach(tabs.indices, id: \.self) { Text(tabs[$0]).tag($0) }
        }
        .pickerStyle(.segmented)
        Text("크레딧 \(store.game.station.credits) · 다크 매터 \(store.game.station.darkMatter)")
            .contentTransition(reduced ? .opacity : .numericText())
            .animation(.station(reduced), value: store.game.station.credits)
            .animation(.station(reduced), value: store.game.station.darkMatter)
        Group {
            if tab == 2 {
                StorageExpansion(store: store)
            } else {
                Text("\(tabs[tab]) 상품 준비 중").foregroundStyle(.secondary)
            }
        }
        .id(tab)
        .transition(.station(reduced))
    }
}

// 스테이션 화면 공용 모션: 한 번만 재생, 반복·점멸 없음. 동작 줄이기면 짧은 페이드만.
private extension Animation {
    static func station(_ reduced: Bool) -> Animation {
        reduced ? .easeInOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.84)
    }
}

private extension AnyTransition {
    static func station(_ reduced: Bool) -> AnyTransition {
        reduced ? .opacity : .asymmetric(insertion: .offset(x: 14).combined(with: .opacity),
                                         removal: .offset(x: -14).combined(with: .opacity))
    }
}
