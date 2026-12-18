/**
 아이템, 생성기 이름.
 아이템 이름은 아트 원본(design/art/src/c_*.py)에 붙어 있는 이름을 그대로 쓴다.
 기획서상 Lv7~8과 새 체인 이름은 아직 미정이라 바뀔 수 있다.
 */
extension ItemChain {
    /** 생성기 이름 */
    public var generatorName: String {
        switch self {
        case .miner: "소행성 채굴기"
        case .hydrofarm: "수경 농장"
        case .cometTank: "얼음 혜성 탱크"
        case .sporeFarm: "포자 농장"
        case .cargoDock: "화물 도크"
        case .plasma: "플라즈마 발전기"
        case .relic: "유물 발굴기"
        case .starlight: "별빛 렌즈"
        }
    }

    /** 단계별 아이템 이름 (인덱스 0 = Lv1) */
    public var itemNames: [String] {
        switch self {
        case .miner: ["돌조각", "철광석", "금속판", "볼트", "톱니바퀴", "부품 상자", "엔진", "워프 엔진"]
        case .hydrofarm: ["씨앗", "새싹", "우주 상추", "별 토마토", "달빛 베리", "망고", "고리별 멜론", "별빛 파인애플"]
        case .cometTank: Array(ProductionLine.drink.itemNames.prefix(8))
        case .sporeFarm: ["포자", "꼬마 버섯", "점박이 버섯", "빛버섯", "버섯 묶음", "버섯 수프", "포자 랜턴", "거대 버섯 나무"]
        case .cargoDock: ["포장지", "작은 상자", "보급품", "공구함", "우주복", "탐사 배낭", "탐사 장비 세트", "미니 셔틀"]
        case .plasma: ["스파크", "전선", "배터리", "전지 팩", "플라즈마 구슬", "발전 코일", "플라즈마 코어", "별 동력로"]
        case .starlight: ["별빛 가루", "별빛 조각", "별빛 결정", "별빛 구슬", "등대의 불씨"]
        case .relic: ["먼지 덩어리", "깨진 도자기", "고대 동전", "메아리 조개", "문양 석판", "유물 상자", "고대 나침반", "퓨전 코어 조각"]
        }
    }
}

extension Item {
    public var name: String { chain.itemNames[level - 1] }

    /** 에셋 카탈로그 이미지 이름 (ios/scripts/export_item_art.py 참고) */
    public var assetName: String {
        // 수경 6~8단계는 과일 6~8 원화를 쓴다. `ProductionCatalog`를 다시 부르면 순환하므로 여기서 직접 정한다.
        if chain == .hydrofarm, level >= 6 { return "fruit-\(level)" }
        if chain == .cometTank {
            switch level {
            case 2: return "comet-tank-3"
            case 3, 6...8: return "drink-\(level)"
            default: break
            }
        }
        return "\(chain.rawValue)-\(level)"
    }
}

extension Generator {
    public var name: String { chain.generatorName }
}
