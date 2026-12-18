import Foundation

/// 12단계 생산기 개편의 가공 조합표. 기존 저장·플레이 코드와 분리된 독립 데이터다.
/// 결과 ID는 한 번 정하면 바꾸지 않는다. 새 조합은 각 기기 번호 뒤에 덧붙이고 번호를 재배열하지 않는다.
/// 이 파일은 기획 문서(생산기 12단계와 가공 조합 제안)에서 생성했다. 더블 터치와 합치기는 포함하지 않는다.
public enum KitchenMachine: String, CaseIterable, Codable, Hashable, Sendable {
    case mixer, oven, freezer, pan, counter
}

public struct KitchenRecipe: Hashable, Sendable {
    public let machine: KitchenMachine
    public let outputID: String
    public let outputName: String
    public let inputIDs: [String]

    init(_ machine: KitchenMachine, _ outputID: String, _ outputName: String, _ inputIDs: [String]) {
        self.machine = machine
        self.outputID = outputID
        self.outputName = outputName
        self.inputIDs = inputIDs
    }
}

public enum KitchenCatalog {
    public static let maximumIngredientKinds = 4

    /// 더블 터치·합치기로 만드는 중간재. ID와 이름은 `ConvertedIngredient`가 기준이다.
    public static let intermediateNames: [String: String] = Dictionary(
        uniqueKeysWithValues: ConvertedIngredient.allCases.map { ($0.rawValue, $0.displayName) }
    )

    public static let recipes: [KitchenRecipe] = mixerRecipes + ovenRecipes + freezerRecipes + panRecipes + counterRecipes

    private static let mixerRecipes: [KitchenRecipe] = [
        KitchenRecipe(.mixer, "dish-mixer-001", "딸기 주스", ["fruit-1"]),
        KitchenRecipe(.mixer, "dish-mixer-002", "딸기 스무디", ["fruit-1", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-003", "복숭아 주스", ["fruit-2"]),
        KitchenRecipe(.mixer, "dish-mixer-004", "복숭아 스무디", ["fruit-2", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-005", "사과 주스", ["fruit-3"]),
        KitchenRecipe(.mixer, "dish-mixer-006", "사과 스무디", ["fruit-3", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-007", "포도 주스", ["fruit-4"]),
        KitchenRecipe(.mixer, "dish-mixer-008", "포도 스무디", ["fruit-4", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-009", "베리 주스", ["fruit-5"]),
        KitchenRecipe(.mixer, "dish-mixer-010", "베리 스무디", ["fruit-5", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-011", "망고 주스", ["fruit-6"]),
        KitchenRecipe(.mixer, "dish-mixer-012", "망고 스무디", ["fruit-6", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-013", "멜론 주스", ["fruit-7"]),
        KitchenRecipe(.mixer, "dish-mixer-014", "멜론 스무디", ["fruit-7", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-015", "파인애플 주스", ["fruit-8"]),
        KitchenRecipe(.mixer, "dish-mixer-016", "파인애플 스무디", ["fruit-8", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-017", "토마토 주스", ["vegetable-4"]),
        KitchenRecipe(.mixer, "dish-mixer-018", "토마토 스무디", ["vegetable-4", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-019", "케일 주스", ["vegetable-8"]),
        KitchenRecipe(.mixer, "dish-mixer-020", "케일 스무디", ["vegetable-8", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-021", "ABC 주스", ["fruit-3", "beet", "vegetable-7"]),
        KitchenRecipe(.mixer, "dish-mixer-022", "ABC 스무디", ["fruit-3", "beet", "vegetable-7", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-023", "호박 베리 주스", ["vegetable-6", "fruit-5"]),
        KitchenRecipe(.mixer, "dish-mixer-024", "호박 베리 스무디", ["vegetable-6", "fruit-5", "drink-1"]),
        KitchenRecipe(.mixer, "tomato-berry-juice", "토마토 베리 주스", ["vegetable-4", "fruit-5"]),
        KitchenRecipe(.mixer, "dish-mixer-025", "토마토 베리 스무디", ["vegetable-4", "fruit-5", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-026", "그린 애플 주스", ["fruit-3", "vegetable-8"]),
        KitchenRecipe(.mixer, "dish-mixer-027", "그린 애플 스무디", ["fruit-3", "vegetable-8", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-028", "당근 망고 주스", ["vegetable-7", "fruit-6"]),
        KitchenRecipe(.mixer, "dish-mixer-029", "당근 망고 스무디", ["vegetable-7", "fruit-6", "drink-1"]),
        KitchenRecipe(.mixer, "sprout-smoothie", "새싹 스무디", ["vegetable-2", "vegetable-3"]),
        KitchenRecipe(.mixer, "dish-mixer-030", "새싹 프라페", ["vegetable-2", "vegetable-3", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-031", "빵가루", ["dish-oven-002"]),
        KitchenRecipe(.mixer, "dish-mixer-032", "토마토소스", ["vegetable-4", "mushroom-2"]),
        KitchenRecipe(.mixer, "mushroom-6", "버섯 수프", ["mushroom-5", "drink-3"]),
        KitchenRecipe(.mixer, "dish-mixer-033", "옥수수 수프", ["corn-kernels", "drink-3"]),
        KitchenRecipe(.mixer, "dish-mixer-034", "호박 수프", ["vegetable-6", "drink-3"]),
        KitchenRecipe(.mixer, "dish-mixer-035", "딸기 셰이크", ["fruit-1", "drink-3", "icecream-1"]),
        KitchenRecipe(.mixer, "dish-mixer-036", "베리 요거트", ["fruit-5", "drink-3"]),
        KitchenRecipe(.mixer, "dish-mixer-037", "황금 배 주스", ["fruit-9"]),
        KitchenRecipe(.mixer, "dish-mixer-038", "황금 배 스무디", ["fruit-9", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-039", "오로라 키위 주스", ["fruit-10"]),
        KitchenRecipe(.mixer, "dish-mixer-040", "오로라 키위 스무디", ["fruit-10", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-041", "유성 자두 주스", ["fruit-11"]),
        KitchenRecipe(.mixer, "dish-mixer-042", "유성 자두 스무디", ["fruit-11", "drink-1"]),
        KitchenRecipe(.mixer, "dish-mixer-043", "은하 용과 주스", ["fruit-12"]),
        KitchenRecipe(.mixer, "dish-mixer-044", "은하 용과 스무디", ["fruit-12", "drink-1"]),
    ]

    private static let ovenRecipes: [KitchenRecipe] = [
        KitchenRecipe(.oven, "dish-oven-001", "모닝빵", ["dough-1"]),
        KitchenRecipe(.oven, "dish-oven-002", "식빵", ["dough-2"]),
        KitchenRecipe(.oven, "dish-oven-003", "햄버거빵", ["dough-3"]),
        KitchenRecipe(.oven, "dish-oven-004", "바게트", ["dough-4"]),
        KitchenRecipe(.oven, "dish-oven-005", "피자 베이스", ["dough-5"]),
        KitchenRecipe(.oven, "dish-oven-006", "크루아상", ["dough-6"]),
        KitchenRecipe(.oven, "dish-oven-007", "케이크 시트", ["dough-7"]),
        KitchenRecipe(.oven, "dish-oven-008", "별빛 브리오슈", ["dough-8"]),
        KitchenRecipe(.oven, "dish-oven-009", "닭다리 구이", ["poultry-2"]),
        KitchenRecipe(.oven, "dish-oven-010", "칠면조 구이", ["poultry-3"]),
        KitchenRecipe(.oven, "dish-oven-011", "칠면조 다리 구이", ["poultry-4"]),
        KitchenRecipe(.oven, "dish-oven-012", "왕관새 가슴살 구이", ["poultry-5"]),
        KitchenRecipe(.oven, "dish-oven-013", "불사조 날개 구이", ["poultry-6"]),
        KitchenRecipe(.oven, "dish-oven-014", "익룡 다리 구이", ["poultry-11"]),
        KitchenRecipe(.oven, "dish-oven-015", "익룡 고기 구이", ["poultry-12"]),
        KitchenRecipe(.oven, "dish-oven-016", "삼겹살 구이", ["meat-2"]),
        KitchenRecipe(.oven, "dish-oven-017", "소고기 구이", ["meat-3"]),
        KitchenRecipe(.oven, "dish-oven-018", "티본 구이", ["meat-4"]),
        KitchenRecipe(.oven, "dish-oven-019", "왕갈비 구이", ["meat-5"]),
        KitchenRecipe(.oven, "dish-oven-020", "우주 들소 갈빗살 구이", ["meat-6"]),
        KitchenRecipe(.oven, "dish-oven-021", "외계 야수 등심 구이", ["meat-11"]),
        KitchenRecipe(.oven, "dish-oven-022", "외계 괴물 고기 구이", ["meat-12"]),
        KitchenRecipe(.oven, "dish-oven-023", "별 토마토 구이", ["vegetable-4"]),
        KitchenRecipe(.oven, "dish-oven-024", "황금 옥수수 구이", ["vegetable-5"]),
        KitchenRecipe(.oven, "dish-oven-025", "오로라 호박 구이", ["vegetable-6"]),
        KitchenRecipe(.oven, "dish-oven-026", "당근 구이", ["vegetable-7"]),
        KitchenRecipe(.oven, "dish-oven-027", "꼬마 버섯 구이", ["mushroom-2"]),
        KitchenRecipe(.oven, "dish-oven-028", "점박이 버섯 구이", ["mushroom-3"]),
        KitchenRecipe(.oven, "dish-oven-029", "빛버섯 구이", ["mushroom-4"]),
        KitchenRecipe(.oven, "dish-oven-030", "버섯 묶음 구이", ["mushroom-5"]),
        KitchenRecipe(.oven, "dish-oven-031", "스테이크 정식", ["meat-4", "vegetable-4", "vegetable-6", "mushroom-6"]),
        KitchenRecipe(.oven, "roasted-tomato", "허브 토마토 구이", ["vegetable-4", "vegetable-3"]),
        KitchenRecipe(.oven, "mushroom-gratin", "버섯 그라탱", ["mushroom-3", "vegetable-3"]),
        KitchenRecipe(.oven, "dish-oven-032", "마르게리타 피자", ["dough-5", "dish-mixer-032", "cheese"]),
        KitchenRecipe(.oven, "dish-oven-033", "베이컨 피자", ["dough-5", "dish-mixer-032", "cheese", "meat-1"]),
        KitchenRecipe(.oven, "dish-oven-034", "버섯 피자", ["dough-5", "mushroom-3", "cheese"]),
        KitchenRecipe(.oven, "dish-oven-035", "라자냐", ["noodle-7", "ground-beef", "dish-mixer-032", "cheese"]),
        KitchenRecipe(.oven, "dish-oven-036", "애플파이", ["dough-6", "apple-slices"]),
        KitchenRecipe(.oven, "dish-oven-037", "콘치즈", ["corn-kernels", "cheese"]),
        KitchenRecipe(.oven, "dish-oven-038", "치즈 라비올리", ["dumpling-3", "cheese", "dish-mixer-032"]),
        KitchenRecipe(.oven, "dish-oven-039", "설원새 다리 구이", ["poultry-7"]),
        KitchenRecipe(.oven, "dish-oven-040", "천둥새 날개 구이", ["poultry-8"]),
        KitchenRecipe(.oven, "dish-oven-041", "불새 안심 구이", ["poultry-9"]),
        KitchenRecipe(.oven, "dish-oven-042", "별깃새 가슴살 구이", ["poultry-10"]),
        KitchenRecipe(.oven, "dish-oven-043", "운석 멧돼지 목살 구이", ["meat-7"]),
        KitchenRecipe(.oven, "dish-oven-044", "설원 들소 안심 구이", ["meat-8"]),
        KitchenRecipe(.oven, "dish-oven-045", "용뿔소 갈비 구이", ["meat-9"]),
        KitchenRecipe(.oven, "dish-oven-046", "성운 야수 채끝 구이", ["meat-10"]),
        KitchenRecipe(.oven, "dish-oven-047", "보라 양배추 구이", ["vegetable-9"]),
        KitchenRecipe(.oven, "dish-oven-048", "태양 파프리카 구이", ["vegetable-10"]),
        KitchenRecipe(.oven, "dish-oven-049", "달빛 아스파라거스 구이", ["vegetable-11"]),
        KitchenRecipe(.oven, "dish-oven-050", "별송이 브로콜리 구이", ["vegetable-12"]),
        KitchenRecipe(.oven, "dish-oven-051", "달빛 송이 구이", ["mushroom-9"]),
        KitchenRecipe(.oven, "dish-oven-052", "황금 살구버섯 구이", ["mushroom-10"]),
        KitchenRecipe(.oven, "dish-oven-053", "오로라 곰보버섯 구이", ["mushroom-11"]),
        KitchenRecipe(.oven, "dish-oven-054", "은하 트러플 구이", ["mushroom-12"]),
        KitchenRecipe(.oven, "dish-oven-055", "프레첼", ["dough-9"]),
        KitchenRecipe(.oven, "dish-oven-056", "별고리 베이글", ["dough-10"]),
        KitchenRecipe(.oven, "dish-oven-057", "달빛 파이", ["dough-11"]),
        KitchenRecipe(.oven, "dish-oven-058", "은하 파네토네", ["dough-12"]),
    ]

    private static let freezerRecipes: [KitchenRecipe] = [
        KitchenRecipe(.freezer, "dish-freezer-001", "딸기 셔벗", ["dish-mixer-001"]),
        KitchenRecipe(.freezer, "dish-freezer-002", "딸기 젤라토", ["fruit-1", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-003", "복숭아 셔벗", ["dish-mixer-003"]),
        KitchenRecipe(.freezer, "dish-freezer-004", "복숭아 젤라토", ["fruit-2", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-005", "사과 셔벗", ["dish-mixer-005"]),
        KitchenRecipe(.freezer, "dish-freezer-006", "사과 젤라토", ["fruit-3", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-007", "포도 셔벗", ["dish-mixer-007"]),
        KitchenRecipe(.freezer, "dish-freezer-008", "포도 젤라토", ["fruit-4", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-009", "베리 셔벗", ["dish-mixer-009"]),
        KitchenRecipe(.freezer, "dish-freezer-010", "베리 젤라토", ["fruit-5", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-011", "망고 셔벗", ["dish-mixer-011"]),
        KitchenRecipe(.freezer, "dish-freezer-012", "망고 젤라토", ["fruit-6", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-013", "멜론 셔벗", ["dish-mixer-013"]),
        KitchenRecipe(.freezer, "dish-freezer-014", "멜론 젤라토", ["fruit-7", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-015", "파인애플 셔벗", ["dish-mixer-015"]),
        KitchenRecipe(.freezer, "dish-freezer-016", "파인애플 젤라토", ["fruit-8", "fresh-cream"]),
        KitchenRecipe(.freezer, "comet-sorbet", "혜성 셔벗", ["drink-2", "vegetable-4"]),
        KitchenRecipe(.freezer, "sprout-pop", "새싹 아이스바", ["drink-1", "vegetable-2"]),
        KitchenRecipe(.freezer, "dish-freezer-017", "밀크 젤라토", ["drink-3", "whipped-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-018", "베리 프로즌 요거트", ["dish-mixer-036"]),
        KitchenRecipe(.freezer, "dish-freezer-019", "소다 아이스바", ["drink-5"]),
        KitchenRecipe(.freezer, "dish-freezer-020", "딸기 아이스 케이크", ["dish-oven-007", "dish-freezer-002"]),
        KitchenRecipe(.freezer, "dish-freezer-021", "얼음 그릇", ["drink-2"]),
        KitchenRecipe(.freezer, "dish-freezer-022", "혜성 주스바", ["drink-4"]),
        KitchenRecipe(.freezer, "dish-freezer-023", "무지개 슬러시", ["drink-6"]),
        KitchenRecipe(.freezer, "dish-freezer-024", "성운 얼음 큐브", ["drink-7"]),
        KitchenRecipe(.freezer, "dish-freezer-025", "황금 배 셔벗", ["dish-mixer-037"]),
        KitchenRecipe(.freezer, "dish-freezer-026", "황금 배 젤라토", ["fruit-9", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-027", "오로라 키위 셔벗", ["dish-mixer-039"]),
        KitchenRecipe(.freezer, "dish-freezer-028", "오로라 키위 젤라토", ["fruit-10", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-029", "유성 자두 셔벗", ["dish-mixer-041"]),
        KitchenRecipe(.freezer, "dish-freezer-030", "유성 자두 젤라토", ["fruit-11", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-031", "은하 용과 셔벗", ["dish-mixer-043"]),
        KitchenRecipe(.freezer, "dish-freezer-032", "은하 용과 젤라토", ["fruit-12", "fresh-cream"]),
        KitchenRecipe(.freezer, "dish-freezer-033", "밀크티 아이스바", ["drink-9"]),
        KitchenRecipe(.freezer, "dish-freezer-034", "라테 얼음 큐브", ["drink-10"]),
        KitchenRecipe(.freezer, "dish-freezer-035", "극광 슬러시", ["drink-11"]),
        KitchenRecipe(.freezer, "dish-freezer-036", "초신성 셔벗", ["drink-12"]),
    ]

    private static let panRecipes: [KitchenRecipe] = [
        KitchenRecipe(.pan, "dish-pan-001", "치킨", ["poultry-2", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-002", "칠면조 튀김", ["poultry-3", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-003", "칠면조 다리 튀김", ["poultry-4", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-004", "왕관새 가슴살 튀김", ["poultry-5", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-005", "불사조 날개 튀김", ["poultry-6", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-006", "익룡 다리 튀김", ["poultry-11", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-007", "익룡 고기 튀김", ["poultry-12", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-008", "돈카츠", ["meat-2", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-009", "비프카츠", ["meat-3", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-010", "티본 튀김", ["meat-4", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-011", "왕갈비 튀김", ["meat-5", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-012", "우주 들소 갈빗살 튀김", ["meat-6", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-013", "외계 야수 등심 튀김", ["meat-11", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-014", "외계 괴물 고기 튀김", ["meat-12", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-015", "포자 튀김만두", ["dumpling-1"]),
        KitchenRecipe(.pan, "dish-pan-016", "새우튀김만두", ["dumpling-4"]),
        KitchenRecipe(.pan, "dish-pan-017", "왕만두튀김", ["dumpling-5"]),
        KitchenRecipe(.pan, "dish-pan-018", "오색 튀김만두", ["dumpling-6"]),
        KitchenRecipe(.pan, "dish-pan-019", "달빛 튀김만두", ["dumpling-11"]),
        KitchenRecipe(.pan, "dish-pan-020", "거대 별빛 튀김만두", ["dumpling-12"]),
        KitchenRecipe(.pan, "dish-pan-021", "계란후라이", ["poultry-1"]),
        KitchenRecipe(.pan, "dish-pan-022", "베이컨 구이", ["meat-1"]),
        KitchenRecipe(.pan, "dish-pan-023", "브런치", ["poultry-1", "meat-1"]),
        KitchenRecipe(.pan, "dish-pan-024", "팝콘", ["vegetable-5"]),
        KitchenRecipe(.pan, "dish-pan-025", "버터 팝콘", ["corn-kernels", "butter"]),
        KitchenRecipe(.pan, "mushroom-saute", "버섯 볶음", ["mushroom-2", "vegetable-3"]),
        KitchenRecipe(.pan, "tomato-stir-fry", "토마토 버섯 볶음", ["mushroom-2", "vegetable-4"]),
        KitchenRecipe(.pan, "dish-pan-026", "패티", ["ground-beef"]),
        KitchenRecipe(.pan, "dish-pan-027", "프렌치토스트", ["dish-oven-002", "drink-3", "poultry-1"]),
        KitchenRecipe(.pan, "dish-pan-028", "치즈 오믈렛", ["poultry-1", "cheese"]),
        KitchenRecipe(.pan, "dish-pan-029", "계란 볶음면", ["noodle-1", "poultry-1"]),
        KitchenRecipe(.pan, "dish-pan-030", "베이컨 볶음면", ["noodle-2", "meat-1", "poultry-1"]),
        KitchenRecipe(.pan, "dish-pan-031", "버섯 야키우동", ["noodle-3", "mushroom-2", "meat-2"]),
        KitchenRecipe(.pan, "dish-pan-032", "미트 스파게티", ["noodle-4", "ground-beef", "dish-mixer-032"]),
        KitchenRecipe(.pan, "dish-pan-033", "크림 파스타", ["noodle-5", "fresh-cream", "meat-1"]),
        KitchenRecipe(.pan, "dish-pan-034", "버터 리본 파스타", ["noodle-6", "butter", "mushroom-3"]),
        KitchenRecipe(.pan, "dish-pan-035", "오색 볶음면", ["noodle-8", "vegetable-7", "vegetable-5"]),
        KitchenRecipe(.pan, "dish-pan-036", "버섯 크림 라비올리", ["dumpling-3", "mushroom-2", "fresh-cream"]),
        KitchenRecipe(.pan, "dish-pan-037", "설원새 다리 튀김", ["poultry-7", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-038", "천둥새 날개 튀김", ["poultry-8", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-039", "불새 안심 튀김", ["poultry-9", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-040", "별깃새 가슴살 튀김", ["poultry-10", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-041", "운석 멧돼지 목살 튀김", ["meat-7", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-042", "설원 들소 안심 튀김", ["meat-8", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-043", "용뿔소 갈비 튀김", ["meat-9", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-044", "성운 야수 채끝 튀김", ["meat-10", "dish-mixer-031"]),
        KitchenRecipe(.pan, "dish-pan-045", "달토끼 튀김만두", ["dumpling-7"]),
        KitchenRecipe(.pan, "dish-pan-046", "삼색 꽃튀김만두", ["dumpling-8"]),
        KitchenRecipe(.pan, "dish-pan-047", "별고리 튀김만두", ["dumpling-9"]),
        KitchenRecipe(.pan, "dish-pan-048", "은하 용튀김만두", ["dumpling-10"]),
        KitchenRecipe(.pan, "dish-pan-049", "옥수수 볶음면", ["noodle-9", "meat-1"]),
        KitchenRecipe(.pan, "dish-pan-050", "버섯 메밀볶음면", ["noodle-10", "mushroom-2"]),
        KitchenRecipe(.pan, "dish-pan-051", "먹물 크림 파스타", ["noodle-11", "fresh-cream"]),
        KitchenRecipe(.pan, "dish-pan-052", "오로라 토마토 파스타", ["noodle-12", "dish-mixer-032"]),
    ]

    private static let counterRecipes: [KitchenRecipe] = [
        KitchenRecipe(.counter, "dish-counter-001", "딸기 생크림 케이크", ["dish-counter-010", "fruit-1"]),
        KitchenRecipe(.counter, "dish-counter-002", "복숭아 생크림 케이크", ["dish-counter-010", "fruit-2"]),
        KitchenRecipe(.counter, "dish-counter-003", "사과 생크림 케이크", ["dish-counter-010", "fruit-3"]),
        KitchenRecipe(.counter, "dish-counter-004", "포도 생크림 케이크", ["dish-counter-010", "fruit-4"]),
        KitchenRecipe(.counter, "dish-counter-005", "베리 생크림 케이크", ["dish-counter-010", "fruit-5"]),
        KitchenRecipe(.counter, "dish-counter-006", "망고 생크림 케이크", ["dish-counter-010", "fruit-6"]),
        KitchenRecipe(.counter, "dish-counter-007", "멜론 생크림 케이크", ["dish-counter-010", "fruit-7"]),
        KitchenRecipe(.counter, "dish-counter-008", "파인애플 생크림 케이크", ["dish-counter-010", "fruit-8"]),
        KitchenRecipe(.counter, "dish-counter-009", "코리안 바베큐", ["dish-oven-016", "vegetable-3"]),
        KitchenRecipe(.counter, "dish-counter-010", "생크림 케이크", ["dish-oven-007", "fresh-cream"]),
        KitchenRecipe(.counter, "dish-counter-011", "치즈케이크", ["dish-oven-007", "cheese"]),
        KitchenRecipe(.counter, "dish-counter-012", "베리 치즈케이크", ["dish-counter-011", "fruit-5"]),
        KitchenRecipe(.counter, "dish-counter-013", "복숭아 크루아상", ["dish-oven-006", "whipped-cream", "fruit-2"]),
        KitchenRecipe(.counter, "dish-counter-014", "딸기 샌드", ["dish-oven-002", "fresh-cream", "fruit-1"]),
        KitchenRecipe(.counter, "dish-counter-015", "햄버거", ["dish-oven-003", "dish-pan-026", "vegetable-3"]),
        KitchenRecipe(.counter, "dish-counter-016", "치즈버거", ["dish-counter-015", "cheese"]),
        KitchenRecipe(.counter, "dish-counter-017", "치킨버거", ["dish-oven-003", "dish-pan-001", "vegetable-3"]),
        KitchenRecipe(.counter, "dish-counter-018", "카츠산도", ["dish-oven-002", "dish-pan-008"]),
        KitchenRecipe(.counter, "dish-counter-019", "BLT 샌드위치", ["dish-oven-002", "dish-pan-022", "vegetable-3", "vegetable-4"]),
        KitchenRecipe(.counter, "dish-counter-020", "별빛 샐러드", ["vegetable-3", "vegetable-4", "vegetable-2"]),
        KitchenRecipe(.counter, "dish-counter-021", "은하 채소 정원", ["dish-counter-020", "vegetable-7", "vegetable-8", "dish-oven-024"]),
        KitchenRecipe(.counter, "dish-counter-022", "과일 바구니", ["fruit-1", "fruit-2", "fruit-3"]),
        KitchenRecipe(.counter, "dish-counter-023", "은하 과일탑", ["dish-counter-022", "fruit-4", "fruit-6", "fruit-8"]),
        KitchenRecipe(.counter, "dish-counter-024", "치킨 샐러드", ["dish-counter-020", "dish-pan-001"]),
        KitchenRecipe(.counter, "dish-counter-025", "딤섬 세트", ["dumpling-2", "dish-pan-016"]),
        KitchenRecipe(.counter, "dish-counter-026", "딸기 선데", ["icecream-4", "fruit-1", "whipped-cream"]),
        KitchenRecipe(.counter, "dish-counter-027", "멜론 플로트", ["drink-5", "dish-freezer-014"]),
        KitchenRecipe(.counter, "dish-counter-028", "혜성 빙수", ["dish-freezer-021", "dish-freezer-017", "fruit-5"]),
        KitchenRecipe(.counter, "dish-counter-029", "우주 피크닉 세트", ["dish-pan-023", "dish-oven-001", "dish-mixer-005"]),
        KitchenRecipe(.counter, "dish-counter-030", "은하수 플로트", ["drink-8", "icecream-4"]),
        KitchenRecipe(.counter, "dish-counter-031", "딸기 더블 디저트", ["icecream-2", "fruit-1"]),
        KitchenRecipe(.counter, "dish-counter-032", "복숭아 더블콘", ["icecream-3", "fruit-2"]),
        KitchenRecipe(.counter, "dish-counter-033", "삼색 크루아상 샌드", ["dish-oven-006", "icecream-5"]),
        KitchenRecipe(.counter, "dish-counter-034", "별빛 베리 선데", ["icecream-6", "fruit-5"]),
        KitchenRecipe(.counter, "dish-counter-035", "혜성 파르페 세트", ["icecream-7", "dish-mixer-009"]),
        KitchenRecipe(.counter, "dish-counter-036", "은하 생일상", ["icecream-8", "dish-counter-022"]),
        KitchenRecipe(.counter, "dish-counter-037", "버터 바게트", ["dish-oven-004", "butter"]),
        KitchenRecipe(.counter, "dish-counter-038", "별빛 브리오슈 샌드", ["dish-oven-008", "dish-pan-021", "dish-pan-022"]),
        KitchenRecipe(.counter, "dish-counter-039", "얼음 과일 화채", ["dish-counter-022", "dish-freezer-024"]),
        KitchenRecipe(.counter, "dish-counter-040", "갈비 소풍 도시락", ["dish-oven-019", "dish-counter-020"]),
        KitchenRecipe(.counter, "dish-counter-041", "버섯 수프 세트", ["mushroom-6", "dish-oven-004"]),
        KitchenRecipe(.counter, "dish-counter-042", "익룡 만찬", ["dish-oven-015", "dish-oven-025"]),
        KitchenRecipe(.counter, "dish-counter-043", "괴물 카츠 정식", ["dish-pan-014", "dish-counter-020"]),
        KitchenRecipe(.counter, "dish-counter-044", "해피버스데이 케이크", ["icecream-8", "cargo-dock-2", "plasma-5"]),
        KitchenRecipe(.counter, "dish-counter-045", "여름 해변 소다", ["relic-4", "drink-5"]),
        KitchenRecipe(.counter, "dish-counter-046", "고대 탐사 배낭", ["relic-7", "cargo-dock-6"]),
        KitchenRecipe(.counter, "dish-counter-047", "딸기 소풍 꾸러미", ["dish-counter-014", "cargo-dock-1"]),
        KitchenRecipe(.counter, "dish-counter-048", "행운의 브런치 박스", ["dish-pan-023", "cargo-dock-2", "relic-3"]),
        KitchenRecipe(.counter, "dish-counter-049", "치킨 배달 상자", ["dish-pan-001", "cargo-dock-2"]),
        KitchenRecipe(.counter, "dish-counter-050", "별빛 과일 선물", ["dish-counter-022", "cargo-dock-1", "relic-3"]),
        KitchenRecipe(.counter, "dish-counter-051", "포자 만두 도시락", ["dish-pan-015", "cargo-dock-2"]),
        KitchenRecipe(.counter, "dish-counter-052", "우주 비상식량", ["cargo-dock-3", "dish-oven-001", "dish-pan-022"]),
        KitchenRecipe(.counter, "dish-counter-053", "탐사대 도시락", ["dish-counter-052", "cargo-dock-2", "dish-mixer-005"]),
        KitchenRecipe(.counter, "dish-counter-054", "보온 도시락통", ["cargo-dock-2", "plasma-2", "plasma-3"]),
        KitchenRecipe(.counter, "dish-counter-055", "따끈한 돈카츠 도시락", ["dish-counter-054", "dish-pan-008", "vegetable-3"]),
        KitchenRecipe(.counter, "dish-counter-056", "휴대용 냉장 상자", ["cargo-dock-2", "plasma-4", "drink-1"]),
        KitchenRecipe(.counter, "dish-counter-057", "셔벗 선물 세트", ["dish-counter-056", "dish-freezer-011", "dish-freezer-001"]),
        KitchenRecipe(.counter, "dish-counter-058", "반짝 생일초", ["plasma-1", "cargo-dock-1"]),
        KitchenRecipe(.counter, "dish-counter-059", "소원 케이크", ["dish-counter-010", "dish-counter-058"]),
        KitchenRecipe(.counter, "dish-counter-060", "번개 팝콘", ["plasma-1", "dish-pan-024"]),
        KitchenRecipe(.counter, "dish-counter-061", "네온 에이드", ["drink-6", "plasma-5"]),
        KitchenRecipe(.counter, "dish-counter-062", "전구 소다", ["drink-5", "plasma-2", "plasma-3"]),
        KitchenRecipe(.counter, "dish-counter-063", "조개 파르페", ["relic-4", "icecream-7"]),
        KitchenRecipe(.counter, "dish-counter-064", "여름 해변 세트", ["dish-counter-045", "dish-counter-049"]),
        KitchenRecipe(.counter, "dish-counter-065", "해변 아이스 플로트", ["dish-counter-045", "dish-freezer-017"]),
        KitchenRecipe(.counter, "dish-counter-066", "은하 축하 파티", ["dish-counter-044", "drink-7", "dish-counter-058"]),
        KitchenRecipe(.counter, "dish-counter-067", "행운의 금화빵", ["relic-3", "dish-oven-001"]),
        KitchenRecipe(.counter, "dish-counter-068", "고대 문양 토스트", ["relic-5", "dish-pan-027"]),
        KitchenRecipe(.counter, "dish-counter-069", "복원한 별 접시", ["relic-2", "cargo-dock-4"]),
        KitchenRecipe(.counter, "dish-counter-070", "왕실 스테이크", ["dish-counter-069", "dish-oven-031"]),
        KitchenRecipe(.counter, "dish-counter-071", "고대 만찬", ["dish-counter-069", "dish-oven-010", "dish-counter-022"]),
        KitchenRecipe(.counter, "dish-counter-072", "화석 표본", ["relic-1", "cargo-dock-4"]),
        KitchenRecipe(.counter, "dish-counter-073", "별자리 지도", ["relic-5", "relic-7"]),
        KitchenRecipe(.counter, "dish-counter-074", "유적 조사 키트", ["dish-counter-072", "cargo-dock-7"]),
        KitchenRecipe(.counter, "dish-counter-075", "비밀 항로 상자", ["relic-6", "dish-counter-073"]),
        KitchenRecipe(.counter, "dish-counter-076", "보물 사냥꾼 배낭", ["dish-counter-046", "relic-6"]),
        KitchenRecipe(.counter, "dish-counter-077", "야간 탐사 배낭", ["cargo-dock-6", "mushroom-7", "plasma-3"]),
        KitchenRecipe(.counter, "dish-counter-078", "생명 유지 슈트", ["cargo-dock-5", "plasma-4"]),
        KitchenRecipe(.counter, "dish-counter-079", "자기장 보호복", ["dish-counter-078", "plasma-6"]),
        KitchenRecipe(.counter, "dish-counter-080", "정밀 수리 키트", ["cargo-dock-4", "plasma-2", "plasma-1"]),
        KitchenRecipe(.counter, "dish-counter-081", "휴대용 발전기", ["plasma-6", "plasma-3", "cargo-dock-4"]),
        KitchenRecipe(.counter, "dish-counter-082", "별빛 캠프", ["dish-counter-081", "cargo-dock-6", "dish-counter-041"]),
        KitchenRecipe(.counter, "dish-counter-083", "혜성 배달선", ["cargo-dock-8", "dish-counter-056"]),
        KitchenRecipe(.counter, "dish-counter-084", "궤도 급식선", ["dish-counter-083", "dish-counter-053"]),
        KitchenRecipe(.counter, "dish-counter-085", "플라즈마 탐사선", ["cargo-dock-8", "plasma-7"]),
        KitchenRecipe(.counter, "dish-counter-086", "고대 항로 탐사선", ["dish-counter-085", "relic-7"]),
        KitchenRecipe(.counter, "dish-counter-087", "복원된 퓨전 코어", ["relic-8", "plasma-7", "dish-counter-080"]),
        KitchenRecipe(.counter, "dish-counter-088", "별빛 방주", ["cargo-dock-8", "plasma-8", "dish-counter-087"]),
        KitchenRecipe(.counter, "dish-counter-089", "은하 종자 보관함", ["vegetable-1", "mushroom-1", "dish-counter-056"]),
        KitchenRecipe(.counter, "dish-counter-090", "떠다니는 버섯 정원", ["mushroom-8", "dish-counter-089", "plasma-5"]),
        KitchenRecipe(.counter, "dish-counter-091", "황금 배 생크림 케이크", ["dish-counter-010", "fruit-9"]),
        KitchenRecipe(.counter, "dish-counter-092", "오로라 키위 생크림 케이크", ["dish-counter-010", "fruit-10"]),
        KitchenRecipe(.counter, "dish-counter-093", "유성 자두 생크림 케이크", ["dish-counter-010", "fruit-11"]),
        KitchenRecipe(.counter, "dish-counter-094", "은하 용과 생크림 케이크", ["dish-counter-010", "fruit-12"]),
        KitchenRecipe(.counter, "dish-counter-095", "달토끼 디저트 상자", ["icecream-9", "cargo-dock-2"]),
        KitchenRecipe(.counter, "dish-counter-096", "별고리 간식 세트", ["icecream-10", "drink-3"]),
        KitchenRecipe(.counter, "dish-counter-097", "오로라 빙산 파르페", ["icecream-11", "fruit-5"]),
        KitchenRecipe(.counter, "dish-counter-098", "초신성 파티 세트", ["icecream-12", "dish-counter-058"]),
        KitchenRecipe(.counter, "dish-counter-099", "새벽 배송선", ["cargo-dock-9", "plasma-9", "dish-oven-001"]),
        KitchenRecipe(.counter, "dish-counter-100", "유적 착륙선", ["cargo-dock-10", "relic-9"]),
        KitchenRecipe(.counter, "dish-counter-101", "장거리 수송선", ["cargo-dock-11", "plasma-10"]),
        KitchenRecipe(.counter, "dish-counter-102", "우주항 전망대", ["cargo-dock-12", "relic-10"]),
        KitchenRecipe(.counter, "dish-counter-103", "태양 온실", ["plasma-11", "vegetable-1", "drink-2"]),
        KitchenRecipe(.counter, "dish-counter-104", "잊힌 항로 지도", ["relic-11", "relic-7"]),
        KitchenRecipe(.counter, "dish-counter-105", "최초의 워프 게이트", ["relic-12", "plasma-12", "cargo-dock-8"]),
        KitchenRecipe(.counter, "dish-counter-106", "트러플 크림 파스타", ["mushroom-12", "dish-pan-033"]),
        KitchenRecipe(.counter, "dish-counter-107", "별고리 베이글 샌드", ["dish-oven-056", "dish-pan-022", "dish-pan-021"]),
    ]

    /// 기기와 재료 구성(순서 무관, 수량 보존)으로 조합을 찾는다. 재료는 1~4종이다.
    public static func recipe(machine: KitchenMachine, ingredientIDs: [String]) -> KitchenRecipe? {
        guard (1...maximumIngredientKinds).contains(Set(ingredientIDs).count) else { return nil }
        return index[Key(machine: machine, ingredientIDs: ingredientIDs)]
    }

    public static func recipe(forOutputID outputID: String) -> KitchenRecipe? {
        recipes.first { $0.outputID == outputID }
    }

    public static func recipes(for machine: KitchenMachine) -> [KitchenRecipe] {
        recipes.filter { $0.machine == machine }
    }

    /// 재료와 결과물의 표시 이름. 기본 재료는 `ProductionCatalog.namesByID`(#230)를 먼저 본다.
    public static func displayName(for id: String) -> String? {
        ProductionCatalog.namesByID[id] ?? intermediateNames[id] ?? resultNames[id]
    }

    private static let resultNames: [String: String] = {
        var names: [String: String] = [:]
        for recipe in recipes { names[recipe.outputID] = recipe.outputName }
        return names
    }()

    private static let index: [Key: KitchenRecipe] = {
        var table: [Key: KitchenRecipe] = [:]
        for recipe in recipes {
            table[Key(machine: recipe.machine, ingredientIDs: recipe.inputIDs)] = recipe
        }
        return table
    }()

    /// 구분자 문자열 대신 기기와 정렬된 ID 배열을 그대로 키로 쓴다. ID에 어떤 문자가 있어도 충돌하지 않는다.
    struct Key: Hashable, Sendable {
        let machine: KitchenMachine
        let sortedIDs: [String]

        init(machine: KitchenMachine, ingredientIDs: [String]) {
            self.machine = machine
            sortedIDs = ingredientIDs.sorted()
        }
    }
}
