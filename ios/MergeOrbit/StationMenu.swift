import SwiftUI

/** 머지 화면에서 여는 곳. 마을, 지도, 상점, 도감은 화면 전체를 덮고 프로필은 아래에서 올라오는 시트 */
enum StationPage: String, Identifiable, CaseIterable {
    case village = "마을", map = "워프 지도", shop = "상점", matter = "다이아"
    case profile = "프로필", catalog = "도감", guests = "손님"
    var id: String { rawValue }
    var isFullScreen: Bool { [.village, .map, .shop, .matter, .catalog].contains(self) }
}

struct StationCover: View {
    let store: GameStore
    let page: StationPage

    let onFirstDockingRepair: (Int?) -> Void

    /** 스크린샷용: -shopTab season */
    private static var debugTab: ShopScreen.Tab? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "shopTab") == "season" ? .season : nil
        #else
        nil
        #endif
    }

    var body: some View {
        switch page {
        case .village: VillageScreen(store: store, onFirstDockingRepair: onFirstDockingRepair)
        case .map: WarpMap(chapter: store.game.chapter, showsNewRoute: store.game.isLighthouseLit)
        case .matter: ShopScreen(store: store, tab: .darkMatter)
        case .catalog: CatalogScreen(store: store)
        default: ShopScreen(store: store, tab: Self.debugTab ?? .cosmetic)
        }
    }
}

struct StationSheet: View {
    let store: GameStore
    let page: StationPage

    var body: some View {
        switch page {
        case .guests: ProfileSheet(store: store, tab: .guests)
        default: ProfileSheet(store: store, tab: Self.debugTab ?? .catalog)
        }
    }

    /** 스크린샷용: -profileTab wardrobe */
    private static var debugTab: ProfileSheet.Tab? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "profileTab") == "wardrobe" ? .wardrobe : nil
        #else
        nil
        #endif
    }
}
