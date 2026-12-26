import Darwin
import Foundation
import Observation
import UIKit
import UserNotifications
import MergeOrbitCore

/** 보드 위의 말 하나. 칸이 아니라 말에 id를 붙여서 이동, 자리 바꾸기, 정리가 미끄러지듯 움직이게 한다 */
struct Piece: Identifiable, Equatable {
    enum Entrance: Hashable {
        case none
        case merge(input: Cell, target: Cell, offset: CGSize)
        /** 창고에서 꺼내기 등: 통통 튀며 등장 */
        case pop
        /** 생성기에서 포물선을 그리며 날아옴 */
        case fly(from: BoardPosition)
    }

    let id: Int
    var position: BoardPosition
    var cell: Cell
    var entrance: Entrance
    var productionOrigin: BoardPosition?
    var productionMilliseconds = 160
    let appearedAt = ContinuousClock().now
}

/** 화면 효과 (파티클 등). EffectsLayer가 그린다 */
struct BoardEffect: Identifiable {
    enum Kind {
        case mergeContact(chain: ItemChain, offset: CGSize)
        /** 고철 더미가 부서짐 */
        case scrap
        /** 생성기에서 뿅 */
        case spawn(chain: ItemChain)
        case capsule(credits: Int, energy: Int)
    }

    let id: Int
    let kind: Kind
    let position: BoardPosition
    let start: Date

    var isCapsuleReward: Bool {
        if case .capsule = kind { return true }
        return false
    }

    var duration: TimeInterval {
        switch kind {
        case .mergeContact: 0.12
        case .scrap: 0.9
        case .spawn: 0.5
        case .capsule: 0.55
        }
    }
}

/** O6: 하트가 오르거나 입주했을 때 띄우는 알림 */
struct AffinityNotice: Identifiable, Equatable {
    let id = UUID()
    let species: GuestSpecies
    let hearts: Int
    let movedIn: Bool
}

struct ItemSaleQuote: Equatable {
    let position: BoardPosition
    let pieceID: Int
    let selectionRevision: Int
    let saleQuoteRevision: Int
    let cell: Cell
    let price: Int
    let neededForOrder: Bool
    let boardCount: Int
    let orders: [SupplyOrder]
    let credits: Int
}

struct KitchenRequirement: Identifiable {
    let cell: Cell
    var quantity: Int
    var id: Cell { cell }
}

/** 머지 화면 상태. 게임 규칙은 MergeOrbitCore.MergeGame이 갖고, 여기서는 화면용 상태, 연출, 저장을 맡는다 */
@MainActor
@Observable
final class GameStore {
    private(set) var game: MergeGame
    private(set) var player = PlayerProfile(id: UUID(), nickname: nil)

    static var needsStartChoice: Bool {
        if case .missing = StoredGame.load(from: defaultSaveURL) { return true }
        return false
    }

    static func existingProgress(_ data: Data) -> (PlayerProfile?, MergeGame)? {
        guard isRestorableSave(data), let save = try? JSONDecoder().decode(StoredGame.self, from: data)
        else { return nil }
        return (save.player, save.game)
    }

    /// A title-screen restore must never replace a file created while authentication was in progress.
    static func installFirstSave(_ data: Data) throws {
        guard needsStartChoice, isRestorableSave(data) else { throw IdentityFailure.changed }
        let url = defaultSaveURL
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try data.write(to: temporary, options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
        try FileManager.default.moveItem(at: temporary, to: url)
    }

    func rename(_ input: String) -> Bool {
        guard let name = PlayerProfile.validated(input), !isSaveBlocked else { return false }
        let previous = player
        player.nickname = name
        guard writeSave() else { player = previous; return false }
        return true
    }
    private(set) var localAlerts: LocalGameAlerts?
    private(set) var now: Date
    var gameplayTime: Date { gameplayClock.now }
    private(set) var restoreRevision = 0
    private var upgradeInteractionRevision = 0
    var upgradeRevision: UpgradeSave.Revision {
        .init(restore: restoreRevision, interaction: upgradeInteractionRevision)
    }
    private var armedEnergyPieceID: Int?
    private(set) var selectionRevision = 0
    /** 더블 터치 첫 탭 기록. 선택 변경, 드래그 시작, 보드 저장, 모달·비활성·이탈 때 비운다 */
    private var doubleTouchInput = DoubleTouchInput()
    private var keepsDoubleTouchInput = false
    var selected: BoardPosition? {
        didSet {
            if selected != oldValue {
                if !keepsDoubleTouchInput { doubleTouchInput.reset() }
                selectionRevision += 1
                upgradeInteractionRevision += 1
                processingBubble = nil
                selectedMergePieceID = nil
                armedEnergyPieceID = nil
            }
        }
    }
    private(set) var toast: String?
    private var hasAnnouncedRanchPlacement = false
    var hasRanchPlacementNotice: Bool { !hasAnnouncedRanchPlacement && game.ranchPosition != nil }
    struct DiscoveryAnchor: Equatable {
        let position: BoardPosition
        let pieceID: Int
        let cell: Cell
        let restoreRevision: Int
    }

    struct DiscoveryNotice: Equatable {
        let id: String
        let name: String
        let artKey: String
        let legacyItem: Item?
        let anchor: DiscoveryAnchor?

        var level: Int? { legacyItem?.level }

        var announcement: String {
            if let level { return "도감에 추가, \(name), 레벨 \(level)" }
            return "도감에 추가, \(name)"
        }
    }

    private(set) var discoveryNotice: DiscoveryNotice?
    var discoveryBanner: Item? { discoveryNotice?.legacyItem }

    func discoveryOutputPosition(for notice: DiscoveryNotice) -> BoardPosition? {
        guard notice == discoveryNotice, let anchor = notice.anchor, anchor.restoreRevision == restoreRevision,
              let piece = pieces[anchor.pieceID], piece.position == anchor.position, piece.cell == anchor.cell,
              game.board[anchor.position] == anchor.cell else { return nil }
        return anchor.position
    }
    var isStorageOpen = false
    var isEnergyPanelOpen = false
    var starlightLensPosition: BoardPosition?
    /** O3: 납품 보상 연출이 끝난 뒤 띄운다 */
    var levelUp: LevelUpNotice? {
        didSet {
            if oldValue != nil { cancelOrderContactIfAffinityOpened() }
        }
    }
    /** O6: 레벨업 창이 닫힌 뒤 차례로 띄운다 */
    private(set) var affinityNotices: [AffinityNotice] = [] {
        didSet {
            if oldValue.isEmpty { cancelOrderContactIfAffinityOpened() }
        }
    }
    var affinityNotice: AffinityNotice? { levelUp == nil ? affinityNotices.first : nil }
    static let affinityNoticeDidOpen = Notification.Name("MergeOrbit.affinityNoticeDidOpen")

    private func cancelOrderContactIfAffinityOpened() {
        guard affinityNotice != nil else { return }
        // Cancel UIKit contacts before the SwiftUI overlay update.
        NotificationCenter.default.post(name: Self.affinityNoticeDidOpen, object: self)
    }
    /** O5: 재생할 컷신. 건설 완료 창(O4)을 닫으면 이어서 튼다 */
    var cutscene: Cutscene?
    private var pendingCutscene: Cutscene?
    private var pendingStoryScene: PendingStoryScene?
    private(set) var firstGateFollowUp: FirstGateFollowUp?
    private var firstGateRepairReset: Date?
    private var resumedDockingOrder: DockingOrderReveal?
    private var levelUpTask: Task<Void, Never>?
    private var pendingLevelUp: LevelUpNotice?
    static let introSeenKey = "story.introSeen"

    // 연출 상태
    private(set) var pieces: [Int: Piece] = [:]
    private(set) var selectedMergePieceID: Int?
    private(set) var effects: [BoardEffect] = []
    /** 말별 찌그러짐(생성기 탭) / 흔들림(실패) 트리거 */
    private(set) var squishTokens: [Int: Int] = [:]
    private(set) var shakeTokens: [Int: Int] = [:]
    /** 위 줄, 아래 줄 아이콘 튕김 */
    private(set) var energyBumpToken = 0
    private(set) var storageBumpToken = 0
    private(set) var sortToken = 0
    /** 정리 직후: 말들이 파도처럼 시차를 두고 움직인다 */
    private(set) var isSorting = false
    /** 연속 합치기 콤보 */
    private(set) var combo = 0
    private var lastMergeAt: ContinuousClock.Instant?
    static let comboWindow: TimeInterval = 2.0

    private var nextID = 0
    private var toastTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private var discoveryTimeRemaining: Duration = .seconds(2)
    @ObservationIgnored private var discoveryDeadline: ContinuousClock.Instant?
    @ObservationIgnored private var discoveryHasAppeared = false
    enum PlayLocation: String, Codable {
        case board, village
    }

    private(set) var playLocation: PlayLocation = .board
    private var celebratedVillageArrivals: Set<Int> = []
    private let saveURL: URL
    @ObservationIgnored private(set) var cloudLoadedSave: Data?
    @ObservationIgnored private(set) var cloudSavedProgress: Data?
    @ObservationIgnored var cloudSaveDidChange: ((LocalCloudSaveChange) -> Void)?
    private let gameplayClock: GameplayClock
    private static let localSeasonLaunch: Date? = nil
    private let confirmedSeasonStartsAt: Date?

    var displayedSeasonPass: SeasonPass? {
        confirmedSeasonStartsAt == nil ? game.seasonPass : game.recordedSeasonPass
    }
    private(set) var isSaveBlocked: Bool
    @ObservationIgnored private var saveRetryTask: Task<Void, Never>?
    private var retrySaveAfter: ContinuousClock.Instant?
    var isRetryingLocalSave: Bool { retrySaveAfter != nil }
    private(set) var openedWithoutPriorSave = false
    /** 알림 구독 토큰. 스토어가 사라질 때 해제한다 */
    @ObservationIgnored nonisolated(unsafe) private var observers: [NSObjectProtocol] = []
    /** 실광고·결제 연동 전까지 본앱은 미연동 기본값을 쓰고, 테스트에서만 주입한다 */
    private let adRewards: any AdRewardProviding
    private let supplyEligibility: any SupplyEligibilityProviding
    /** 광고 시청을 기다리는 충전 수단. 대기 중에는 같은 요청을 다시 받지 않는다 */
    private(set) var pendingEnergyRefill: EnergyRefillSource?
    private(set) var pendingRefillID: UUID?

    init(
        saveURL: URL = GameStore.defaultSaveURL,
        startingProfile: PlayerProfile? = nil,
        clock: GameplayClock? = nil,
        confirmedSeasonStartsAt: Date? = GameStore.localSeasonLaunch,
        adRewards: any AdRewardProviding = UnavailableAdRewards(),
        supplyEligibility: any SupplyEligibilityProviding = UnverifiedSupply()
    ) {
        let gameplayClock = clock ?? GameplayClock(localAnchorURL: saveURL.appendingPathExtension("clock"))
        let now = gameplayClock.now
        self.gameplayClock = gameplayClock
        self.confirmedSeasonStartsAt = confirmedSeasonStartsAt
        self.now = now
        self.saveURL = saveURL
        self.adRewards = adRewards
        self.supplyEligibility = supplyEligibility
        switch StoredGame.load(from: saveURL) {
        case .loaded(let saved, let bytes):
            cloudLoadedSave = bytes
            cloudSavedProgress = bytes
            isSaveBlocked = false
            game = saved.game
            player = saved.player ?? player
            hasAnnouncedRanchPlacement = saved.hasAnnouncedRanchPlacement
            celebratedVillageArrivals = saved.celebratedVillageArrivals
            pendingStoryScene = saved.pendingStoryScene
            firstGateFollowUp = saved.firstGateFollowUp
            firstGateRepairReset = saved.firstGateRepairReset
            cutscene = pendingStoryScene?.cutscene
            if pendingStoryScene != .intro { playLocation = saved.playLocation }
            game.resume(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
            if firstGateFollowUp != nil, playLocation == .village,
               firstGateRepairReset == game.station.nextReset {
                resumedDockingOrder = dockingOrderReveal()
            }
            // 금화 이행 표식과 환산 잔액을 같은 스냅샷에 기록한다.
            writeSave()
        case .missing:
            openedWithoutPriorSave = startingProfile == nil && UserDefaults.standard.bool(forKey: Self.introSeenKey)
            isSaveBlocked = false
            game = .newGame(now: now, guided: true, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
            if let startingProfile { player = startingProfile }
            // 튜토리얼 0단계: 첫 실행에만 할머니 편지와 도착 장면
            if startingProfile != nil || !UserDefaults.standard.bool(forKey: Self.introSeenKey) {
                pendingStoryScene = .intro
                writeSave()
                cutscene = .intro
            }
        case .unreadable:
            isSaveBlocked = true
            game = .newGame(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        }
        if !game.placePendingSpecials(allowStarlightLens: true, now: now).isEmpty {
            writeSave()
        }
        Appearance.shared.update(game.station.wardrobe)
        for position in BoardLayout.allPositions where game.board[position].isMovable {
            addPiece(at: position, entrance: .none)
        }
        // 백그라운드에서 돌아오면 자리를 비운 동안의 회복과 05시 갱신을 바로 반영한다
        observers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
        })
        if saveURL == Self.defaultSaveURL {
            localAlerts = LocalGameAlerts(confirmedSeasonStartsAt: confirmedSeasonStartsAt, gameplayClock: gameplayClock)
            refreshLocalAlerts()
            for event in [UIApplication.didBecomeActiveNotification,
                          UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange] {
                observers.append(NotificationCenter.default.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refreshLocalAlerts() }
                })
            }
        }
    }

    deinit {
        for token in observers { NotificationCenter.default.removeObserver(token) }
    }

    func refreshLocalAlerts(force: Bool = true) {
        localAlerts?.update(game: isSaveBlocked ? nil : game, force: force)
    }

    var pieceList: [Piece] { pieces.values.sorted { $0.id < $1.id } }

    func pieceID(at position: BoardPosition) -> Int? {
        pieces.values.first { $0.position == position }?.id
    }

    // MARK: 화면에서 부르는 동작

    /** 에너지 회복이나 주문·유료 구매 마감 시 공통 갱신을 적용한다. */
    func tick() {
        now = gameplayClock.now
        localAlerts?.checkDue(at: .now)
        var energy = game.energy
        energy.regenerate(now: now)
        // 이전 저장을 읽을 때 회복 기준만 보정된 경우도 저장한다
        let energyChanged = energy.current != game.energy.current
            || (!energy.isFull && energy.lastRegenAt != game.energy.lastRegenAt)
        let seasonChanged = confirmedSeasonStartsAt != nil
            && game.startSeasonIfNeeded(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        let previousReset = game.station.nextReset
        if energyChanged || now >= previousReset || game.station.isEnergyPurchaseResetDue(now: now) {
            game.regenerateEnergy(now: now)
            game.refreshDay(now: now)
            save(retryFailedWrite: game.station.nextReset != previousReset)
        } else if seasonChanged {
            save()
        } else if retrySaveAfter != nil, canAttemptRecoverySave {
            writeSave()
        }
    }

    /** `doubleTouch`가 false면(VoiceOver 기본 활성화 등) 선택만 하고 변환은 하지 않는다 */
    func tap(_ position: BoardPosition, revision: Int, doubleTouch: Bool = true,
             time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard revision == restoreRevision else { return }
        let cell = game.board[position]
        let isIngredient: Bool
        switch cell {
        case .item, .processed, .converted, .kitchen: isIngredient = true
        default: isIngredient = false
        }
        if doubleTouch && isIngredient {
            // 선택 상태는 이 탭을 처리하기 전 값이다. 두 번째 탭이 요청이 되면 선택은 그대로 둔다.
            if let request = doubleTouchInput.tap(at: position, cell: cell, wasSelected: selected == position,
                                                  time: time) {
                performDoubleTouch(at: request.position, expected: request.expected)
                return
            }
        } else {
            doubleTouchInput.reset()
        }
        // 이 탭이 만든 첫 탭 기록은 선택 변경으로 지우지 않는다.
        keepsDoubleTouchInput = doubleTouch && isIngredient
        defer { keepsDoubleTouchInput = false }
        switch cell {
        case .energyBox:
            selected = position
            openEnergyBox(at: position)
        case .energyPiece:
            tapEnergyPiece(at: position)
        case .special(let source) where source.kind == .starlightLens:
            selected = position
            starlightLensPosition = position
        case .special:
            selected = position
            openSpecial(at: position)
        case .processingMachine(let machine):
            selected = position
            let contact = processingContact(for: machine)
            if let contact, processingJob(for: machine, at: gameplayTime).status(emptyCount: game.board.emptyCount).isReady {
                claimPreparedProcessing(contact)
            } else {
                processingBubble = contact.flatMap { canStartProcessing($0) ? $0 : nil }
            }
        case .generator, .ranch, .mill:
            selected = position
            produce(at: position)
        case .item, .processed, .converted, .kitchen:
            selected = selected == position ? nil : position
            if let id = pieceID(at: position) { bump(&squishTokens, id) }
        case .sealed:
            selected = nil
            showToast("옆의 잠긴 재료에 같은 재료를 합치면 이 칸의 재료가 보여요")
        case .lockedKitchen(let item):
            selected = nil
            showToast("같은 \(item.displayName)을 이 칸에 끌어와 합치세요")
        case .locked(let item):
            selected = nil
            showToast("같은 \(item.name)을 이 칸에 끌어와 합치세요")
        case .empty, .scrap:
            selected = nil
        }
    }

    func beginBoardPickup(at position: BoardPosition) {
        doubleTouchInput.reset()
        processingBubble = nil
        guard let id = pieceID(at: position) else { return }
        finishEntrance(for: id)
        effects.removeAll { !$0.isCapsuleReward }
    }

    func dismissBoardMotion(revision: Int) {
        guard restoreRevision == revision else { return }
        for piece in pieceList {
            if piece.productionOrigin != nil {
                finishEntrance(for: piece.id)
            } else if case .merge = piece.entrance {
                finishEntrance(for: piece.id)
            }
        }
        effects.removeAll {
            switch $0.kind {
            case .mergeContact, .scrap: true
            case .spawn, .capsule: false
            }
        }
    }

    private func finishEntrance(for id: Int) {
        pieces[id]?.entrance = Piece.Entrance.none
        pieces[id]?.productionOrigin = nil
    }

    /** 반환값: 실제로 무언가 바뀌었는지 (아니면 말이 제자리로 돌아감) */
    @discardableResult
    func drag(from: BoardPosition, to: BoardPosition, releaseOffset: CGSize = .zero) -> Bool {
        guard from != to else { return false }
        let input = game.board[from]
        let targetCell = game.board[to]
        let before = MergeGame.merge(input, targetCell).map { _ in catalogDiscoveryIDs }
        let sourceID = pieceID(at: from)
        let targetID = pieceID(at: to)
        let displayedRecipe = if selected == to, case .processingMachine(let machine) = targetCell {
            processingSelectedRecipe(for: machine)
        } else {
            nil as String?
        }

        let result = game.drag(from: from, to: to)
        if result != .none { upgradeInteractionRevision += 1 }
        switch result {
        case .stagedForProcessing:
            removePiece(sourceID)
            selected = to
            if case .processingMachine(let machine) = game.board[to] {
                if let displayedRecipe, game.processingRecipeCandidates(for: machine).contains(displayedRecipe) {
                    stagedProcessingRecipes[machine] = displayedRecipe
                } else {
                    stagedProcessingRecipes[machine] = processingSelectedRecipe(for: machine)
                }
                updateProcessingContact(for: machine)
            }
            save(retryFailedWrite: true)
            Haptics.drop()
            return true

        case .merged(let cell, let position, let cleared):
            removePiece(sourceID)
            removePiece(targetID)
            let mergedPieceID = addPiece(
                at: position, entrance: .merge(input: input, target: targetCell, offset: releaseOffset)
            )
            for spot in cleared {
                addEffect(.scrap, at: spot)
            }
            if !cleared.isEmpty { Haptics.scrapBreak() }
            selected = position
            selectedMergePieceID = mergedPieceID

            if case .energyPiece = cell {
                armedEnergyPieceID = nil
                Haptics.merge(level: 1, combo: 1)
                save()
                return true
            }

            let (chain, level) = Self.chainAndTier(of: cell)
            let mergedAt = ContinuousClock().now
            combo = lastMergeAt.map { $0.duration(to: mergedAt) < .seconds(Self.comboWindow) } == true
                ? combo + 1 : 1
            lastMergeAt = mergedAt
            addEffect(.mergeContact(chain: chain, offset: releaseOffset), at: position)
            Haptics.merge(level: level, combo: combo)
            if let before { showNewCatalogDiscovery(at: position, pieceID: mergedPieceID, before: before) }
            if case .item = cell {
                save(retryFailedWrite: true)
                return true
            }

        case .moved:
            if let sourceID { pieces[sourceID]?.position = to }
            if selected == from { selected = to }
            Haptics.drop()
            if case .item = input {
                save(retryFailedWrite: true)
                return true
            }

        case .swapped:
            if let sourceID { pieces[sourceID]?.position = to }
            if let targetID {
                finishEntrance(for: targetID)
                pieces[targetID]?.position = from
            }
            if selected == from {
                selected = to
            } else if selected == to {
                // The selected slot stayed put, but its previous piece and contacts did not.
                selectionRevision += 1
            }
            Haptics.drop()
            if case .item = input, case .item = game.board[from] {
                save(retryFailedWrite: true)
                return true
            }

        case .none:
            Haptics.bounceBack()
            return false
        }
        save()
        return true
    }

    private var saleQuoteRevision = 0

    var selectedSaleQuote: ItemSaleQuote? {
        guard let position = selected, BoardLayout.contains(position) else { return nil }
        let cell = game.board[position]
        guard let price = MergeGame.salePrice(for: cell),
              let id = pieceID(at: position), pieces[id]?.cell == cell else { return nil }
        return ItemSaleQuote(
            position: position, pieceID: id, selectionRevision: selectionRevision,
            saleQuoteRevision: saleQuoteRevision, cell: cell, price: price,
            neededForOrder: game.saleNeedsWarning(for: cell),
            boardCount: BoardLayout.allPositions.filter { game.board[$0] == cell }.count,
            orders: game.station.orders, credits: game.station.credits
        )
    }

    func sellSelected(_ quote: ItemSaleQuote) -> Bool {
        guard UIApplication.shared.applicationState == .active, selectedSaleQuote == quote,
              game.sell(at: quote.position, expected: quote.cell, pieceID: quote.pieceID) else { return false }
        removePiece(quote.pieceID)
        selected = nil
        save(retryFailedWrite: true)
        return true
    }

    func undoSale(_ receipt: MergeGame.SaleReceipt) -> Bool {
        guard UIApplication.shared.applicationState == .active,
              pieces[receipt.pieceID] == nil, pieceID(at: receipt.position) == nil,
              game.undoSale(receipt) else { return false }
        pieces[receipt.pieceID] = Piece(id: receipt.pieceID, position: receipt.position,
                                        cell: receipt.cell, entrance: .pop)
        selected = receipt.position
        saleQuoteRevision += 1
        save(retryFailedWrite: true)
        return true
    }

    func store(from position: BoardPosition) {
        let cell = game.board[position]
        let id = pieceID(at: position)
        switch game.store(from: position) {
        case .success:
            removePiece(id)
            if selected == position { selected = nil }
            storageBumpToken += 1
            Haptics.drop()
            save(retryFailedWrite: true)
        case .storageFull:
            Haptics.error()
            showToast("창고가 꽉 찼어요")
        case .notStorable:
            Haptics.error()
            if case .processed = cell {
                showToast("가공품은 보드에서 납품할 수 있어요")
            } else if case .converted = cell {
                showToast("가공 재료는 창고에 넣을 수 없어요")
            } else if case .kitchen = cell {
                showToast("주방 재료는 창고에 넣을 수 없어요")
            } else if case .processingMachine(let machine) = cell {
                let name = machine.displayName
                let last = name.precomposedStringWithCanonicalMapping.unicodeScalars.last?.value ?? 0
                let hasFinalConsonant = (0xAC00...0xD7A3).contains(last) && (last - 0xAC00) % 28 != 0
                showToast("\(name)\(hasFinalConsonant ? "은" : "는") 창고에 넣을 수 없어요")
            } else {
                showToast("생성기는 창고에 넣을 수 없어요")
            }
        case .boardFull, .invalidSlot:
            break
        }
    }

    @discardableResult
    func retrieve(slot: Int) -> Int? {
        guard game.storage.indices.contains(slot),
              let landed = game.retrievalPosition(slot: slot),
              game.retrieve(slot: slot, to: landed) == .success else { return nil }
        let id = addPiece(at: landed, entrance: .pop)
        storageBumpToken += 1
        Haptics.drop()
        save(retryFailedWrite: true)
        return id
    }

    // MARK: 가공

    struct ProcessingJobContact: Hashable {
        fileprivate let machine: ProcessingMachine
        fileprivate let restoreRevision: Int
        fileprivate let jobRevision: Int
    }

    private var processingJobRevisions: [ProcessingMachine: Int] = [:]

    struct ProcessingContact: Hashable {
        let machine: ProcessingMachine
        let position: BoardPosition
        let outputID: String
        fileprivate let job: ProcessingJobContact
        fileprivate let selectionRevision: Int
        fileprivate let pieceID: Int
    }

    private var chosenProcessingRecipes: [ProcessingMachine: String] = [:]
    private var stagedProcessingRecipes: [ProcessingMachine: String] = [:]
    private(set) var processingBubble: ProcessingContact?

    @discardableResult
    func claimItemReward(expectedID: Int? = nil, revision: Int? = nil) -> ItemCardClaimResult {
        guard revision == nil || revision == restoreRevision else { return .stale }
        let before = game.discovered
        let result = game.claimItemReward(expectedID: expectedID, now: gameplayClock.now)
        switch result {
        case .placed(let position):
            saleQuoteRevision += 1
            let pieceID = addPiece(at: position, entrance: .pop)
            if case .item(let item) = game.board[position], !before.contains(item) {
                showDiscovery(item, anchor: discoveryAnchor(at: position, pieceID: pieceID))
            }
            save(retryFailedWrite: true)
            Haptics.drop()
        case .boardFull:
            showToast("보드에 빈 칸을 만들면 아이템을 받을 수 있어요.")
        case .empty, .stale:
            break
        }
        return result
    }

    func processingSelectedRecipe(for machine: ProcessingMachine) -> String? {
        if let active = game.kitchenProcessingOutputID(for: machine)
            ?? game.processingItem(for: machine)?.rawValue {
            return active
        }
        let candidates = game.processingRecipeCandidates(for: machine)
        if let chosen = chosenProcessingRecipes[machine], candidates.contains(chosen) { return chosen }
        let prepared = game.preparedProcessingIngredients(for: machine)
        if !prepared.isEmpty, let staged = stagedProcessingRecipes[machine], candidates.contains(staged) {
            return staged
        }
        let available = Dictionary(grouping: BoardLayout.allPositions.map { game.board[$0] } + prepared,
                                   by: { $0 }).mapValues(\.count)
        return candidates.first { game.canStartPreparedProcessing($0, on: machine) }
            ?? candidates.first {
                guard let ingredients = game.processingIngredients(for: $0) else { return false }
                let counts = Dictionary(grouping: ingredients, by: { $0 }).mapValues(\.count)
                return counts.allSatisfy { cell, count in
                    available[cell, default: 0] >= count
                }
            }
            ?? candidates.first
    }

    func processingContact(for machine: ProcessingMachine) -> ProcessingContact? {
        guard let position = selected, game.processingMachinePosition(for: machine) == position,
              let id = pieceID(at: position),
              let outputID = processingSelectedRecipe(for: machine) else { return nil }
        return ProcessingContact(machine: machine, position: position, outputID: outputID,
                                 job: processingJobContact(for: machine),
                                 selectionRevision: selectionRevision, pieceID: id)
    }

    func isCurrentProcessingContact(_ contact: ProcessingContact) -> Bool {
        processingContact(for: contact.machine) == contact
    }

    func chooseProcessingRecipe(_ outputID: String, contact: ProcessingContact) {
        guard isCurrentProcessingContact(contact),
              game.processingRecipeCandidates(for: contact.machine).contains(outputID),
              processingJob(for: contact.machine, at: gameplayTime) == .idle else { return }
        chosenProcessingRecipes[contact.machine] = outputID
        updateProcessingContact(for: contact.machine)
    }

    private func updateProcessingContact(for machine: ProcessingMachine) {
        processingBubble = nil
        processingJobRevisions[machine, default: 0] += 1
        upgradeInteractionRevision += 1
    }

    func hideProcessingBubble() { processingBubble = nil }

    @discardableResult
    func loadProcessingIngredient(_ cell: Cell, contact: ProcessingContact) -> Bool {
        guard isCurrentProcessingContact(contact),
              let ingredients = game.processingIngredients(for: contact.outputID),
              ingredients.filter({ $0 == cell }).count >
                game.preparedProcessingIngredients(for: contact.machine).filter({ $0 == cell }).count,
              let source = BoardLayout.allPositions.first(where: { game.board[$0] == cell }) else { return false }
        return drag(from: source, to: contact.position)
    }

    @discardableResult
    func returnProcessingIngredient(at index: Int, expected: Cell, contact: ProcessingContact) -> Bool {
        guard isCurrentProcessingContact(contact) else { return false }
        guard let position = game.board.nearestEmpty(to: contact.position) else {
            showToast("보드에 빈 칸을 만들면 재료를 돌려받을 수 있어요.")
            return false
        }
        guard game.returnProcessingIngredient(at: index, expected: expected, from: contact.machine) else { return false }
        let machine = contact.machine
        if game.preparedProcessingIngredients(for: machine).isEmpty {
            stagedProcessingRecipes.removeValue(forKey: machine)
        } else {
            let candidates = game.processingRecipeCandidates(for: machine)
            if chosenProcessingRecipes[machine].map(candidates.contains) != true,
               let ready = candidates.first(where: { game.canStartPreparedProcessing($0, on: machine) }) {
                stagedProcessingRecipes[machine] = ready
            }
        }
        updateProcessingContact(for: machine)
        addPiece(at: position, entrance: .pop)
        save(retryFailedWrite: true)
        Haptics.drop()
        return true
    }

    func canStartProcessing(_ contact: ProcessingContact) -> Bool {
        isCurrentProcessingContact(contact)
            && game.canStartPreparedProcessing(contact.outputID, on: contact.machine)
    }

    @discardableResult
    func startPreparedProcessing(_ contact: ProcessingContact) -> Bool {
        guard canStartProcessing(contact),
              game.startPreparedProcessing(contact.outputID, on: contact.machine, now: gameplayClock.now) else { return false }
        stagedProcessingRecipes.removeValue(forKey: contact.machine)
        updateProcessingContact(for: contact.machine)
        save(retryFailedWrite: true)
        Haptics.drop()
        return true
    }

    func claimPreparedProcessing(_ contact: ProcessingContact) {
        guard isCurrentProcessingContact(contact) else { return }
        let result: ProcessingClaimResult
        if let item = ProcessedItem(rawValue: contact.outputID) {
            result = claimProcessing(item, contact: contact.job)
        } else {
            result = claimKitchenProcessing(contact.outputID, contact: contact.job)
        }
        if case .boardFull = result {
            showToast(Self.processingClaimBoardFullToast)
        }
    }

    func cancelPreparedProcessing(_ contact: ProcessingContact) {
        guard isCurrentProcessingContact(contact) else { return }
        let cancelled: Bool
        if let item = ProcessedItem(rawValue: contact.outputID) {
            cancelled = cancelProcessing(item, contact: contact.job)
        } else {
            cancelled = cancelKitchenProcessing(contact.outputID, contact: contact.job)
        }
        if !cancelled, processingJob(for: contact.machine, at: gameplayTime).status(emptyCount: game.board.emptyCount).isReady == false {
            showToast("재료를 돌려받을 보드나 창고 공간이 부족해요.")
        }
    }

    func processingJobContact(for machine: ProcessingMachine) -> ProcessingJobContact {
        ProcessingJobContact(machine: machine, restoreRevision: restoreRevision,
                               jobRevision: processingJobRevisions[machine, default: 0])
    }

    func processingPhase(for machine: ProcessingMachine, at timestamp: Date) -> Processing.Phase {
        var snapshot = game
        return snapshot.processingPhase(for: machine, now: timestamp)
    }

    @discardableResult
    func startProcessing(_ item: ProcessedItem) -> Bool {
        guard let contact = processingContact(for: item.machine), contact.outputID == item.rawValue else { return false }
        return startPreparedProcessing(contact)
    }

    @discardableResult
    func cancelProcessing(_ item: ProcessedItem, contact: ProcessingJobContact) -> Bool {
        guard let position = selected, game.processingMachinePosition(for: item.machine) == position,
              contact == processingJobContact(for: item.machine),
              game.processingItem(for: item.machine) == item else { return false }
        let emptyBefore = BoardLayout.allPositions.filter { game.board[$0] == .empty }
        let storedBefore = game.storage.count
        guard game.cancelProcessing(for: item.machine, now: gameplayClock.now) else { return false }
        updateProcessingContact(for: item.machine)
        for position in emptyBefore where game.board[position] != .empty {
            addPiece(at: position, entrance: .pop)
        }
        if storedBefore != game.storage.count { storageBumpToken += 1 }
        save(retryFailedWrite: true)
        Haptics.drop()
        return true
    }

    @discardableResult
    func claimProcessing(_ item: ProcessedItem, contact: ProcessingJobContact) -> ProcessingClaimResult {
        guard let position = selected, game.processingMachinePosition(for: item.machine) == position,
              contact == processingJobContact(for: item.machine),
              game.processingItem(for: item.machine) == item else { return .notReady }
        let origin = game.processingMachinePosition(for: item.machine)
        let before = catalogDiscoveryIDs
        let result = game.claimProcessing(for: item.machine, now: gameplayClock.now)
        if case .claimed(let position) = result {
            updateProcessingContact(for: item.machine)
            let pieceID = addPiece(at: position, entrance: .none, productionOrigin: origin, productionMilliseconds: 220)
            showNewCatalogDiscovery(at: position, pieceID: pieceID, before: before)
            save(retryFailedWrite: true)
            Haptics.drop()
        }
        return result
    }

    // MARK: 주방 가공

    /// 뷰를 그리는 동안 실제 게임 상태를 바꾸지 않는다.
    func processingJob(for machine: ProcessingMachine, at timestamp: Date) -> ProcessingJob {
        var snapshot = game
        if let phase = snapshot.kitchenProcessingPhase(for: machine, now: timestamp) {
            return .kitchen(phase.outputID, phase)
        }
        if let item = game.processingItem(for: machine) {
            return .legacy(item, snapshot.processingPhase(for: machine, now: timestamp))
        }
        return .idle
    }

    func boardCount(of cell: Cell) -> Int {
        switch cell {
        case .item(let item): game.board.count(of: item)
        case .processed(let item): game.board.count(of: item)
        case .converted(let item): game.board.count(of: item)
        case .kitchen(let item): game.board.count(of: item)
        default: 0
        }
    }

    /// 조합이 요구하는 칸을 종류별 수량으로 묶는다. 조합표 순서.
    func kitchenRequirements(for outputID: String) -> [KitchenRequirement] {
        var groups: [KitchenRequirement] = []
        for cell in KitchenInputs.requiredCells(for: outputID) ?? [] {
            if let index = groups.firstIndex(where: { $0.cell == cell }) {
                groups[index].quantity += 1
            } else {
                groups.append(KitchenRequirement(cell: cell, quantity: 1))
            }
        }
        return groups
    }

    func kitchenInputs(for outputID: String) -> [BoardPosition] {
        var inputs: [BoardPosition] = []
        for cell in KitchenInputs.requiredCells(for: outputID) ?? [] {
            guard let position = BoardLayout.allPositions.first(where: {
                !inputs.contains($0) && game.board[$0] == cell
            }) else { return [] }
            inputs.append(position)
        }
        return inputs
    }

    @discardableResult
    func startKitchenProcessing(_ outputID: String) -> Bool {
        guard let machine = ProcessingMachine.kitchenMachine(for: outputID),
              let contact = processingContact(for: machine), contact.outputID == outputID else { return false }
        return startPreparedProcessing(contact)
    }

    @discardableResult
    func cancelKitchenProcessing(_ outputID: String, contact: ProcessingJobContact) -> Bool {
        guard let machine = ProcessingMachine.kitchenMachine(for: outputID),
              let position = selected, game.processingMachinePosition(for: machine) == position,
              contact == processingJobContact(for: machine),
              game.kitchenProcessingOutputID(for: machine) == outputID else { return false }
        let emptyBefore = BoardLayout.allPositions.filter { game.board[$0] == .empty }
        let storedBefore = game.storage.count
        guard game.cancelProcessing(for: machine, now: gameplayClock.now) else { return false }
        updateProcessingContact(for: machine)
        for position in emptyBefore where game.board[position] != .empty {
            addPiece(at: position, entrance: .pop)
        }
        if storedBefore != game.storage.count { storageBumpToken += 1 }
        save()
        Haptics.drop()
        return true
    }

    @discardableResult
    func claimKitchenProcessing(_ outputID: String, contact: ProcessingJobContact) -> ProcessingClaimResult {
        guard let machine = ProcessingMachine.kitchenMachine(for: outputID),
              let position = selected, game.processingMachinePosition(for: machine) == position,
              contact == processingJobContact(for: machine),
              game.kitchenProcessingOutputID(for: machine) == outputID else { return .notReady }
        let origin = game.processingMachinePosition(for: machine)
        let before = catalogDiscoveryIDs
        let result = game.claimProcessing(for: machine, now: gameplayClock.now)
        if case .claimed(let position) = result {
            updateProcessingContact(for: machine)
            let pieceID = addPiece(at: position, entrance: .none, productionOrigin: origin, productionMilliseconds: 220)
            showNewCatalogDiscovery(at: position, pieceID: pieceID, before: before)
            save(retryFailedWrite: true)
            Haptics.drop()
        }
        return result
    }

    @discardableResult
    func deliver(_ order: SupplyOrder) -> (delivery: Delivery, settledAt: Date)? {
        let energyBefore = game.energy.current
        let levelBefore = game.station.level
        let settledAt = gameplayClock.now
        now = settledAt
        // Expiry changes the reward at settlement, not the identity of the order.
        guard game.station.orders.contains(order) else { return nil }
        let previousReset = game.station.nextReset
        guard let result = game.deliver(orderID: order.id, now: settledAt,
                                        confirmedSeasonStartsAt: confirmedSeasonStartsAt) else {
            // Core may roll over the daily order before rejecting the old card.
            if game.station.nextReset != previousReset {
                writeSave(retryFailedWrite: true)
                refreshLocalAlerts(force: false)
            }
            return nil
        }
        if let level = result.newLevel {
            let credits = result.credits - result.reward.credits - (result.completedOrderBatch?.bonusCredits ?? 0)
            let darkMatter = result.darkMatter - result.reward.darkMatter
            let pending = pendingLevelUp
            pendingLevelUp = LevelUpNotice(
                level: level, energy: game.energy.current,
                energyFilled: energyBefore < 100 || pending?.energyFilled == true,
                credits: credits + (pending?.credits ?? 0),
                darkMatter: darkMatter + (pending?.darkMatter ?? 0),
                capsules: level - levelBefore + (pending?.capsules ?? 0),
                orderSummaries: (pending?.orderSummaries ?? []) + [result.orderAccessibilitySummary]
            )
            // 카드가 날아가고 보상 숫자가 오른 다음에 띄운다
            levelUpTask?.cancel()
            levelUpTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1_300))
                guard !Task.isCancelled, let self else { return }
                let notice = self.pendingLevelUp
                self.pendingLevelUp = nil
                self.levelUp = notice
            }
        }
        if let change = result.affinity, change.heartRaised || change.movedIn {
            let notice = AffinityNotice(species: change.species, hearts: change.heartsAfter, movedIn: change.movedIn)
            let revision = restoreRevision
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1_300))
                guard let self, self.restoreRevision == revision else { return }
                self.affinityNotices.append(notice)
            }
        }
        for position in result.positions {
            removePiece(pieceID(at: position))
            if selected == position { selected = nil }
        }
        if result.leveledUp { energyBumpToken += 1 }
        save(retryFailedWrite: true)
        Haptics.drop()
        return (result, settledAt)
    }

    @discardableResult
    func expandStorage(quotedCapacity: Int) -> Bool {
        guard game.expandStorage(quotedCapacity: quotedCapacity) else { return false }
        storageBumpToken += 1
        save(retryFailedWrite: true)
        return true
    }

    // MARK: 생성기 구매

    func buyGenerator(
        quoted: GeneratorPurchaseQuote, revision: Int
    ) -> Result<BoardPosition, GeneratorPurchaseFailure> {
        guard revision == restoreRevision else { return .failure(.quoteChanged) }
        let result = game.buyGenerator(quoted: quoted)
        if case .success(let position) = result {
            upgradeInteractionRevision += 1
            addPiece(at: position, entrance: .pop)
            Haptics.drop()
            save()
        }
        return result
    }

    // MARK: 생성기·가공기 업그레이드

    func selectFreeGeneratorTarget(_ chain: ItemChain, revision: UpgradeSave.Revision) -> Bool {
        commitUpgrade(revision: revision) { $0.selectFreeGeneratorTarget(chain) ? true : nil } == true
    }

    func claimFreeGeneratorPartner(_ quote: FreeGeneratorPartnerQuote, revision: UpgradeSave.Revision) -> Bool {
        guard let position = commitUpgrade(revision: revision, change: { $0.claimFreeGeneratorPartner(quote) })
        else { return false }
        addPiece(at: position, entrance: .pop)
        Haptics.drop()
        return true
    }

    func upgradeProcessingMachine(_ quote: ProcessingUpgradeQuote, revision: UpgradeSave.Revision) -> Bool {
        guard commitUpgrade(revision: revision, change: { $0.upgradeProcessingMachine(quote) ? true : nil }) == true
        else { return false }
        updateProcessingContact(for: quote.machine)
        Haptics.drop()
        return true
    }

    private func commitUpgrade<Value>(
        revision: UpgradeSave.Revision, change: (inout MergeGame) -> Value?
    ) -> Value? {
        guard !isSaveBlocked else { return nil }
        do {
            guard let saved = try UpgradeSave.commit(game, expected: revision, currentRevision: upgradeRevision,
                                                     change: change, persist: { candidate in
                let bytes = try encodeCurrentSave(game: candidate)
                try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try bytes.write(to: saveURL, options: .atomic)
                return bytes
            }) else { return nil }
            game = saved.game
            upgradeInteractionRevision += 1
            clearSaveRetry()
            doubleTouchInput.reset()
            cloudSavedProgress = saved.bytes
            cloudSaveDidChange?(.written(saved.bytes))
            refreshLocalAlerts(force: false)
            return saved.value
        } catch {
            return nil
        }
    }

    // MARK: 꾸미기

    /// 확인창에서 보여 준 가격으로만 산다. 결제 권유 없이, 모자라면 버튼이 회색이라 여기까지 오지 않는다.
    @discardableResult
    func buyCosmetic(_ item: CosmeticItem) -> Bool {
        guard let price = item.price else { return false }
        switch game.buyCosmetic(id: item.id, quoted: price) {
        case .purchased:
            Haptics.drop()
            save()
            return true
        case .notEnough:
            showToast(price.currency == .credits ? "금화가 부족해요" : "다이아가 부족해요")
        case .alreadyOwned, .notForSale, .priceChanged:
            break
        }
        return false
    }

    func equipCosmetic(_ id: String) {
        guard game.equipCosmetic(id: id) else { return }
        Appearance.shared.update(game.station.wardrobe)
        Haptics.pickup()
        save(retryFailedWrite: true)
    }

    func selectProfilePortrait(_ portrait: ProfilePortrait) {
        guard game.selectProfilePortrait(portrait) else { return }
        writeSave(retryFailedWrite: true)
    }

    func claimCatalogReward(_ offer: CatalogRewardOffer, revision: Int) -> CatalogIndividualClaimResult {
        guard revision == restoreRevision else { return .unavailable }
        now = gameplayClock.now
        let result = game.claimCatalogReward(offer, now: now)
        if case .claimed(let amount) = result {
            if amount.energy > 0 { energyBumpToken += 1 }
            writeSave(retryFailedWrite: true)
        }
        return result
    }

    // MARK: 시즌 패스

    /** 무료 트랙 보상 받기. 캡슐은 저장할 때 빈칸에 놓인다 */
    @discardableResult
    func claimSeasonReward(tier: Int, season: Int, revision: Int) -> SeasonReward? {
        guard revision == restoreRevision else { return nil }
        now = gameplayClock.now
        let seasonChanged = game.startSeasonIfNeeded(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        guard case .claimed(let reward) = game.claimSeasonReward(
            tier: tier, now: now, season: season, confirmedSeasonStartsAt: confirmedSeasonStartsAt
        ) else {
            if seasonChanged { save() }
            return nil
        }
        if case .energy = reward { energyBumpToken += 1 }
        Haptics.drop()
        save(retryFailedWrite: true)
        return reward
    }

    #if DEBUG
    /** 스크린샷용 */
    func showAffinityNotice(_ notice: AffinityNotice) { affinityNotices.append(notice) }
    #endif

    struct AffinityPresentation: Hashable {
        let id: UUID
        let revision: Int
        let host: PlayLocation
    }

    func affinityPresentation(at host: PlayLocation) -> AffinityPresentation? {
        guard playLocation == host, let notice = affinityNotice else { return nil }
        return AffinityPresentation(id: notice.id, revision: restoreRevision, host: host)
    }

    func dismissAffinityNotice(_ presentation: AffinityPresentation) -> Bool {
        guard affinityPresentation(at: presentation.host) == presentation else { return false }
        affinityNotices.removeFirst()
        return true
    }

    @discardableResult
    func build(_ building: Building) -> Bool {
        let residentsBefore = game.station.residents
        let storageCount = game.storage.count
        let finishesFirstGate = game.guidesGate && building.id == 11
        guard game.build(building, now: gameplayClock.now) else {
            if game.board.emptyCount == 0 && game.buildings.contains(building) && building.isUnlocked,
               let cost = building.cost, game.station.credits >= cost {
                showToast("생성기를 놓을 빈칸이 필요해요")
            }
            return false
        }
        for piece in pieceList where !game.board[piece.position].isMovable {
            removePiece(piece.id)
            if selected == piece.position { selected = nil }
        }
        if game.storage.count != storageCount { storageBumpToken += 1 }
        for position in BoardLayout.allPositions where game.board[position].isMovable
            && game.board[position] != .ranch && game.board[position] != .mill {
            if let id = pieceID(at: position) {
                if pieces[id]?.cell != game.board[position] { pieces[id]?.cell = game.board[position] }
            } else {
                addPiece(at: position, entrance: .pop)
            }
        }
        // 나무 위 숙소 완성: 이미 하트 5개인 종족이 한꺼번에 입주한다
        for species in game.station.residents where !residentsBefore.contains(species) {
            affinityNotices.append(AffinityNotice(species: species, hearts: Affinity.maxHearts, movedIn: true))
        }
        if finishesFirstGate {
            firstGateFollowUp = .reply
            firstGateRepairReset = game.station.nextReset
        } else if !game.guidesGreenhouse {
            firstGateFollowUp = nil
            firstGateRepairReset = nil
        }
        // 챕터 마지막 스토리 건물을 다 지으면 그 챕터 컷신
        let chapter = building.id / 10
        if building.id % 10 == 6, building.stage + 1 == building.maxStage, let scene = Cutscene.chapter(chapter) {
            pendingCutscene = scene
            pendingStoryScene = .chapter(chapter)
        }
        save(retryFailedWrite: true)
        return true
    }

    func takeResumedDockingOrder() -> DockingOrderReveal? {
        defer { resumedDockingOrder = nil }
        return resumedDockingOrder
    }

    func dockingOrderReveal() -> DockingOrderReveal? {
        guard game.chapter == 1, gameplayTime < game.station.nextReset,
              let order = game.station.displayOrders.first(where: { $0.item.chain == .hydrofarm }) else { return nil }
        return DockingOrderReveal(id: order.id, revision: restoreRevision, reset: game.station.nextReset)
    }

    func acknowledgeFirstGateReply() -> Bool {
        guard firstGateFollowUp == .reply else { return false }
        firstGateFollowUp = .greenhouse
        if writeSave() { return true }
        firstGateFollowUp = .reply
        return false
    }

    func finishFirstGateHandoff() {
        guard firstGateFollowUp == .greenhouse else { return }
        firstGateFollowUp = nil
        firstGateRepairReset = nil
        writeSave(retryFailedWrite: true)
    }

    func playPendingCutscene() {
        cutscene = pendingCutscene
        pendingCutscene = nil
    }

    func finishCutscene(_ scene: Cutscene) {
        guard cutscene?.id == scene.id else { return }
        if let pending = pendingStoryScene, pending.cutscene?.id == scene.id {
            pendingStoryScene = nil
            writeSave()
            if pending == .intro { UserDefaults.standard.set(true, forKey: Self.introSeenKey) }
        }
        cutscene = nil
    }

    func sortBoard() {
        // 정리 전후 보드를 비교해 값이 바뀐 칸만 다시 배정한다. 고정 칸과 제자리 말은 ID와 토큰을 그대로 둔다.
        let before = game.board
        game.sortBoard()
        let changed = BoardLayout.allPositions.filter { before[$0] != game.board[$0] }
        let changedSet = Set(changed)
        var idAt: [BoardPosition: Int] = [:]
        for piece in pieceList where changedSet.contains(piece.position) && piece.cell != .empty {
            idAt[piece.position] = piece.id
        }
        // 같은 값의 말은 기존 칸 순서대로 새 위치에 배정한다.
        var pool: [Cell: [Int]] = [:]
        for position in changed {
            if let id = idAt[position] { pool[before[position], default: []].append(id) }
        }
        for position in changed {
            let cell = game.board[position]
            guard cell != .empty, var ids = pool[cell], !ids.isEmpty else { continue }
            let id = ids.removeFirst()
            pool[cell] = ids
            pieces[id]?.position = position
        }
        selected = nil
        sortToken += 1
        isSorting = true
        Haptics.sort()
        save(retryFailedWrite: !changed.isEmpty)
        let revision = restoreRevision
        let token = sortToken
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard restoreRevision == revision, sortToken == token else { return }
            isSorting = false
        }
    }

    func cycleMultiplier() {
        game.cycleMultiplier()
        Haptics.pickup()
        save(retryFailedWrite: true)
    }

    // MARK: O1 에너지 충전

    /** 앱 재개: 회복(100까지)과 05시 갱신을 반영한다 */
    func resume() {
        now = gameplayClock.now
        game.resume(now: now, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        save(deferWrite: !canAttemptRecoverySave)
        refreshLocalAlerts()
    }

    /** store.now 기준으로 회복과 05시 갱신을 가정한 수단별 상태. 1초 틱마다 다시 읽으면 된다 */
    func energyRefillStatus(_ source: EnergyRefillSource) -> EnergyRefillStatus {
        game.energyRefillStatus(
            source, now: now,
            adsAvailable: adRewards.isAvailable,
            supplyVerified: supplyEligibility.isEligible(now: now)
        )
    }

    /// 사용자가 확인한 뒤에만 부른다. quote와 revision은 다이아 확인창을 열 때 기록한다.
    /// 지급 직전에 회복과 날짜 변경을 다시 반영하고, 실패하면 아무것도 차감하지 않는다.
    func refillEnergy(_ source: EnergyRefillSource, quote: EnergyPurchaseQuote?, revision: Int) async -> Result<EnergyRefillResult, EnergyRefillBlock> {
        guard source != .supply || revision == restoreRevision else { return .failure(.cancelled) }
        guard pendingEnergyRefill == nil else { return .failure(.inProgress) }
        now = gameplayClock.now
        if let block = energyRefillStatus(source).block { return .failure(block) }
        let result: Result<EnergyRefillResult, EnergyRefillBlock>
        switch source {
        case .darkMatter:
            guard revision == restoreRevision else { return .failure(.cancelled) }
            guard let quote else { return .failure(.costChanged) }
            result = game.refillEnergy(.darkMatter, now: now, authorization: .darkMatterQuote(quote))
        case .supply:
            result = game.refillEnergy(.supply, now: now,
                                       authorization: .supply(verified: supplyEligibility.isEligible(now: now)))
        case .ad:
            let id = UUID()
            pendingEnergyRefill = .ad
            pendingRefillID = id
            let outcome = await adRewards.requestEnergyReward()
            // 대기 중 취소했으면 늦게 온 보상은 버린다
            guard pendingRefillID == id else { return .failure(.cancelled) }
            pendingEnergyRefill = nil
            pendingRefillID = nil
            now = gameplayClock.now
            result = game.claimAdRefill(outcome, now: now)
        }
        if case .success = result {
            energyBumpToken += 1
            Haptics.drop()
            save(retryFailedWrite: true)
        }
        return result
    }

    /** 광고 대기 취소. 진행 중이던 refillEnergy는 .cancelled로 끝난다 */
    func cancelEnergyRefill() {
        pendingEnergyRefill = nil
        pendingRefillID = nil
    }

    var energyBoxQuote: EnergyPurchaseQuote { game.energyBoxPurchaseQuote(now: now) }

    func buyEnergyBox(quote: EnergyPurchaseQuote) -> Result<BoardPosition, EnergyRefillBlock> {
        now = gameplayClock.now
        let result = game.buyEnergyBox(quoted: quote, now: now)
        if case .success(let position) = result {
            addPiece(at: position, entrance: .pop)
            selected = position
            Haptics.drop()
            save(retryFailedWrite: true)
        }
        return result
    }

    private func openEnergyBox(at position: BoardPosition) {
        let id = pieceID(at: position)
        switch game.tapEnergyBox(at: position) {
        case .produced(_, let target):
            if case .energyBox = game.board[position] {
                if let id {
                    pieces[id]?.cell = game.board[position]
                    bump(&squishTokens, id)
                }
            } else {
                removePiece(id)
                selected = nil
            }
            addPiece(at: target, entrance: target == position ? .pop : .fly(from: position))
            Haptics.produce()
            save()
        case .boardFull:
            if let id { bump(&shakeTokens, id) }
            Haptics.error()
            showToast("에너지 조각을 놓을 빈칸이 필요해요")
        case .notAnEnergyBox:
            break
        }
    }

    var isEnergyPieceArmed: Bool {
        guard let selected, let id = armedEnergyPieceID else { return false }
        return pieceID(at: selected) == id
    }

    private func tapEnergyPiece(at position: BoardPosition) {
        guard let id = pieceID(at: position) else { return }
        guard selected == position, armedEnergyPieceID == id else {
            selected = position
            armedEnergyPieceID = id
            bump(&squishTokens, id)
            return
        }
        now = gameplayClock.now
        switch game.collectEnergyPiece(at: position, now: now) {
        case .collected(let amount):
            removePiece(id)
            selected = nil
            energyBumpToken += 1
            Haptics.drop()
            showToast("에너지 +\(amount)")
            save()
        case .capacityExceeded:
            Haptics.error()
            bump(&shakeTokens, id)
            showToast("에너지를 지급할 수 없어요")
        case .notAnEnergyPiece:
            break
        }
    }

    func removeExpiredEffects() {
        let now = Date.now
        effects.removeAll { !$0.isCapsuleReward && now.timeIntervalSince($0.start) >= $0.duration }
    }

    // MARK: 별빛 렌즈

    @discardableResult
    func startStarlightFusion(_ quote: StarlightFusionQuote, slot: Int, revision: Int) -> Bool {
        guard revision == restoreRevision,
              game.startStarlightFusion(quote, slot: slot, now: gameplayClock.now) else { return false }
        removePiece(pieceID(at: quote.first))
        removePiece(pieceID(at: quote.second))
        if selected == quote.first || selected == quote.second { selected = nil }
        save(retryFailedWrite: true)
        return true
    }

    @discardableResult
    func claimStarlightFusion(slot: Int, lens: BoardPosition, expectedFusion: StarlightFusion,
                              revision: Int) -> StarlightClaimResult {
        guard revision == restoreRevision, game.starlightSlots.indices.contains(slot),
              game.starlightSlots[slot] == expectedFusion else { return .unavailable }
        let discovered = game.discovered
        let result = game.claimStarlightFusion(slot: slot, lens: lens, now: gameplayClock.now)
        let item: Item
        let anchor: DiscoveryAnchor?
        switch result {
        case .board(let claimed, let position):
            item = claimed
            let pieceID = addPiece(at: position, entrance: .pop)
            anchor = discoveryAnchor(at: position, pieceID: pieceID)
        case .storage(let claimed):
            item = claimed
            anchor = nil
            storageBumpToken += 1
            showToast("창고에 보관했어요")
        case .full:
            showToast("보드가 꽉 찼어요")
            return result
        case .unavailable, .waiting:
            return result
        }
        if !discovered.contains(item) { showDiscovery(item, anchor: anchor) }
        save(retryFailedWrite: true)
        return result
    }

    @discardableResult
    func skipStarlightFusion(slot: Int, lens: BoardPosition, expectedFusion: StarlightFusion,
                             quotedCost: Int, at timestamp: Date, revision: Int) -> Bool {
        guard revision == restoreRevision, game.starlightSlots.indices.contains(slot),
              game.starlightSlots[slot] == expectedFusion,
              let cost = expectedFusion.skipCost(at: timestamp),
              cost == quotedCost else { return false }
        guard game.station.darkMatter >= cost else {
            showToast("다이아가 부족해요")
            return false
        }
        guard game.skipStarlightFusion(slot: slot, lens: lens, now: timestamp, maxCost: quotedCost) else { return false }
        save(retryFailedWrite: true)
        return true
    }

    // MARK: 내부

    private func openSpecial(at position: BoardPosition) {
        let before = game.discovered
        let creditsBefore = game.station.credits
        let matterBefore = game.station.darkMatter
        let id = pieceID(at: position)
        let result = game.openSpecial(at: position, now: gameplayClock.now)
        guard result != .notSpecial else { return }
        removePiece(id)
        selected = nil
        switch result {
        case .crate(let placements, _):
            for placement in placements {
                addPiece(at: placement.position, entrance: placement.position == position ? .pop : .fly(from: position))
            }
            if let first = placements.first {
                addEffect(.spawn(chain: first.item.chain), at: position)
            }
            if let discovery = placements.first(where: { !before.contains($0.item) }) {
                showDiscovery(discovery.item)
            }
        case .capsule(let rewards):
            let credits = game.station.credits - creditsBefore
            let matter = game.station.darkMatter - matterBefore
            let energy = rewards.reduce(0) { total, reward in
                if case .energy(let amount) = reward { return total + amount }
                return total
            }
            presentCapsuleRewards(credits: credits, energy: energy, matter: matter, at: position)
        case .notSpecial:
            return
        }
        Haptics.produce()
        save(retryFailedWrite: true)
    }

    // Currency is persisted with consumption. This hold only affects the board HUD.
    var capsuleHUDHold: (credits: Int, energy: Int) {
        effects.reduce(into: (credits: 0, energy: 0)) { total, effect in
            if case .capsule(let credits, let energy) = effect.kind {
                total.credits += credits
                total.energy += energy
            }
        }
    }

    private func presentCapsuleRewards(credits: Int, energy: Int, matter: Int, at position: BoardPosition) {
        let message = [
            credits > 0 ? "금화 +\(credits)" : nil,
            energy > 0 ? "에너지 +\(energy)" : nil,
            matter > 0 ? "다이아 +\(matter)" : nil
        ].compactMap { $0 }.joined(separator: ", ")
        guard !message.isEmpty else { return }
        if UIAccessibility.isReduceMotionEnabled || (credits == 0 && energy == 0) {
            if energy > 0 { energyBumpToken += 1 }
            showToast(message)
            return
        }
        addEffect(.capsule(credits: credits, energy: energy), at: position)
        let id = nextID
        let revision = restoreRevision
        let duration = effects.last?.duration ?? 0
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard let self, self.restoreRevision == revision else { return }
            self.effects.removeAll { $0.id == id }
            if energy > 0 { self.energyBumpToken += 1 }
            self.showToast(message)
        }
    }

    private func produce(at position: BoardPosition) {
        let before = game.discovered
        let generatorID = pieceID(at: position)
        switch game.tapGeneratorCell(at: position, now: gameplayClock.now) {
        case .produced(let cell, let target):
            addPiece(at: target, entrance: .none, productionOrigin: position)
            if let generatorID { bump(&squishTokens, generatorID) }
            energyBumpToken += 1
            Haptics.produce()
            // 도감·발견 연출은 기존 Item만 대상이다. 신규 셀(채소·과일 등)은 건너뛴다.
            if case .item(let item) = cell, !before.contains(item) { showDiscovery(item) }
            save(retryFailedWrite: true)
        case .boardFull:
            if let generatorID { bump(&shakeTokens, generatorID) }
            Haptics.error()
            if toast != "보드가 꽉 찼어요" { showToast("보드가 꽉 찼어요") }
        case .notEnoughEnergy:
            if let generatorID { bump(&shakeTokens, generatorID) }
            Haptics.error()
            // 막힌 순간에 결제를 권하지 않는다 (화면 설계서 0. 공통 원칙)
            showToast("에너지가 부족해요")
        case .notAGenerator:
            break
        }
    }

    private func removePiece(_ id: Int?) {
        guard let id else { return }
        pieces[id] = nil
        squishTokens[id] = nil
        shakeTokens[id] = nil
    }

    @discardableResult
    private func addPiece(
        at position: BoardPosition, entrance: Piece.Entrance, productionOrigin: BoardPosition? = nil,
        productionMilliseconds: Int = 160
    ) -> Int {
        nextID += 1
        pieces[nextID] = Piece(id: nextID, position: position, cell: game.board[position],
                               entrance: entrance, productionOrigin: productionOrigin,
                               productionMilliseconds: productionMilliseconds)
        return nextID
    }

    private func addEffect(_ kind: BoardEffect.Kind, at position: BoardPosition) {
        nextID += 1
        effects.append(BoardEffect(id: nextID, kind: kind, position: position, start: .now))
        if case .capsule = kind { return }
        let duration = effects.last?.duration ?? 0
        let revision = restoreRevision
        Task {
            try? await Task.sleep(for: .seconds(duration))
            guard restoreRevision == revision else { return }
            removeExpiredEffects()
        }
    }

    private func bump(_ tokens: inout [Int: Int], _ id: Int) {
        tokens[id, default: 0] += 1
    }

    private static func chainAndTier(of cell: Cell) -> (ItemChain, Int) {
        switch cell {
        case .item(let item): (item.chain, item.level)
        // 생성기 레벨업은 고단계 아이템만큼 화려하게
        case .generator(let generator): (generator.chain, min(generator.chain.maximumLevel, generator.level + 4))
        case .special(let source): (.relic, source.level + 3)
        // 접지 효과는 기존 색을 쓰고, 효과음과 진동에는 결과 재료의 단계를 쓴다.
        case .converted(let ingredient): (.miner, convertedIngredientTiers[ingredient] ?? 1)
        case .kitchen(let item): (.miner, item.production?.level ?? 1)
        case .empty, .scrap, .sealed, .locked, .lockedKitchen, .processed, .energyBox, .energyPiece, .ranch, .mill, .processingMachine: (.miner, 1)
        }
    }

    private static let convertedIngredientTiers: [ConvertedIngredient: Int] = {
        var tiers: [ConvertedIngredient: Int] = [:]
        for source in DoubleTouchIngredient.allCases {
            // 더블터치 결과를 1단계로 두고 기존 변환 계열을 따라간다.
            var ingredient = source.result
            var tier = 1
            while let next = ingredient.merged {
                tiers[ingredient] = tier
                ingredient = next
                tier += 1
            }
            tiers[ingredient] = tier
        }
        return tiers
    }()

    // MARK: 더블 터치 변환

    /** 사용 중인 더블 터치 첫 탭 기록을 비운다. 모달, 비활성, 화면 이탈 때 화면이 부른다 */
    func resetDoubleTouch() {
        doubleTouchInput.reset()
        upgradeInteractionRevision += 1
    }

    /// 변환 재료를 실제로 소비하는 주방 조합의 결과 ID를 모은다.
    private static let kitchenOutputsByConversion = KitchenInputs.supportedOutputIDs.reduce(
        into: [ConvertedIngredient: Set<String>]()
    ) { outputs, outputID in
        for case .converted(let ingredient) in KitchenInputs.requiredCells(for: outputID) ?? [] {
            outputs[ingredient, default: []].insert(outputID)
        }
    }

    /// 활성 주문 또는 해금된 제작법에서 소비할 수 있는 변환을 연결한다.
    func isDoubleTouchConnected(_ result: ConvertedIngredient) -> Bool {
        var current: ConvertedIngredient? = result
        while let ingredient = current {
            if game.station.orders.contains(where: { $0.requiredCells.contains(.converted(ingredient)) }) { return true }
            if Self.kitchenOutputsByConversion[ingredient]?.contains(where: { outputID in
                guard game.isKitchenProcessingUnlocked(outputID) else { return false }
                // ABC 음료는 기존처럼 사과와 당근이 준비되면 비트 변환을 안내한다.
                guard outputID == "dish-mixer-021" || outputID == "dish-mixer-022" else { return true }
                return kitchenRequirements(for: outputID).allSatisfy { group in
                    guard case .kitchen(let input) = group.cell, input.production != nil else { return true }
                    return boardCount(of: group.cell) > 0
                }
            }) == true { return true }
            current = ingredient.merged
        }
        return false
    }

    /** 이 칸이 선택돼 있고 연결된 변환 대상이면 변환 결과. VoiceOver 변환 액션의 노출 조건이다 */
    func accessibilityDoubleTouchResult(at position: BoardPosition) -> ConvertedIngredient? {
        guard selected == position, let result = game.board[position].doubleTouchResult,
              isDoubleTouchConnected(result) else { return nil }
        return result
    }

    /** VoiceOver의 명시적 변환 액션. 노출 당시의 원본 칸을 넘기며 터치와 같은 실행 경로를 쓴다 */
    func convertWithAccessibility(at position: BoardPosition, expected: Cell) {
        performDoubleTouch(at: position, expected: expected)
    }

    private func performDoubleTouch(at position: BoardPosition, expected: Cell) {
        doubleTouchInput.reset()
        // 선택·칸·원본이 모두 맞을 때만 진행한다. 어긋나면 아무것도 바꾸지 않는다.
        guard selected == position, game.board[position] == expected,
              let result = expected.doubleTouchResult else { return }
        let id = pieceID(at: position)
        // 소비처가 없는 재료는 에너지도 보드도 건드리지 않고 선택을 유지한다.
        guard isDoubleTouchConnected(result) else {
            if toast != "아직 사용할 수 없는 재료예요" { showToast("아직 사용할 수 없는 재료예요") }
            return
        }
        let before = catalogDiscoveryIDs
        switch game.doubleTouch(at: position, expected: expected, now: gameplayClock.now) {
        case .converted(_, _, let convertedAt):
            if let id {
                pieces[id]?.cell = game.board[convertedAt]
                bump(&squishTokens, id)
            }
            showNewCatalogDiscovery(at: convertedAt, pieceID: id, before: before)
            energyBumpToken += 1
            Haptics.produce()
            save()
        case .notEnoughEnergy:
            if let id { bump(&shakeTokens, id) }
            Haptics.error()
            showToast("에너지가 부족해요")
        case .invalidPosition, .staleInput, .alreadyConverted, .notConvertible:
            break
        }
    }

    private static let processingClaimBoardFullToast = "보드에 빈 칸을 만들면 가공품을 받을 수 있어요."

    func showToast(_ message: String, duration: Duration = .seconds(1.6)) {
        toast = message
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            toast = nil
        }
    }

    private var catalogDiscoveryIDs: Set<String> {
        Set(game.catalogCollection.items.map(\.id))
    }

    private func discoveryAnchor(at position: BoardPosition, pieceID: Int) -> DiscoveryAnchor {
        DiscoveryAnchor(position: position, pieceID: pieceID, cell: game.board[position], restoreRevision: restoreRevision)
    }

    private func showNewCatalogDiscovery(at position: BoardPosition, pieceID: Int?, before: Set<String>) {
        let cell = game.board[position]
        let id: String
        let legacyItem: Item?
        switch cell {
        case .item(let item):
            id = ProductionCatalog.id(forLegacy: item) ?? item.assetName
            legacyItem = item
        case .processed(let item):
            id = item.rawValue
            legacyItem = nil
        case .converted(let item):
            id = item.rawValue
            legacyItem = nil
        case .kitchen(let item):
            id = item.id
            legacyItem = nil
        default:
            return
        }
        guard !before.contains(id), let entry = game.catalogCollection.items.first(where: { $0.id == id }) else { return }
        let anchor = pieceID.map { discoveryAnchor(at: position, pieceID: $0) }
        showDiscovery(DiscoveryNotice(id: id, name: entry.name, artKey: entry.artKey, legacyItem: legacyItem, anchor: anchor))
    }

    private func showDiscovery(_ item: Item, anchor: DiscoveryAnchor? = nil) {
        showDiscovery(DiscoveryNotice(id: ProductionCatalog.id(forLegacy: item) ?? item.assetName,
                                      name: item.name, artKey: item.assetName, legacyItem: item, anchor: anchor))
    }

    private func showDiscovery(_ notice: DiscoveryNotice) {
        resetDiscoveryExposure()
        discoveryNotice = notice
    }

    func updateDiscoveryVisibility(_ visibleNotice: DiscoveryNotice?) -> String? {
        let clock = ContinuousClock()
        guard let visibleNotice else {
            if let deadline = discoveryDeadline {
                discoveryTimeRemaining = max(.zero, clock.now.duration(to: deadline))
                discoveryDeadline = nil
                bannerTask?.cancel()
                bannerTask = nil
                if discoveryTimeRemaining == .zero { clearDiscovery() }
            }
            return nil
        }
        guard visibleNotice == discoveryNotice, discoveryDeadline == nil else { return nil }

        let deadline = clock.now.advanced(by: discoveryTimeRemaining)
        discoveryDeadline = deadline
        bannerTask = Task { [weak self] in
            do {
                try await clock.sleep(until: deadline)
                try Task.checkCancellation()
                guard let self, self.discoveryDeadline == deadline else { return }
                self.clearDiscovery()
            } catch {}
        }
        guard !discoveryHasAppeared else { return nil }
        discoveryHasAppeared = true
        return visibleNotice.announcement
    }

    private func resetDiscoveryExposure() {
        bannerTask?.cancel()
        bannerTask = nil
        discoveryDeadline = nil
        discoveryTimeRemaining = .seconds(2)
        discoveryHasAppeared = false
    }

    private func clearDiscovery() {
        resetDiscoveryExposure()
        discoveryNotice = nil
    }

    private func save(retryFailedWrite: Bool = false, deferWrite: Bool = false) {
        doubleTouchInput.reset()
        // 이동·소비 연출을 반영한 뒤, 같은 조작에서 코어가 지급한 생성기를 추가한다.
        for position in BoardLayout.allPositions {
            let cell = game.board[position]
            switch cell {
            case .ranch, .mill: break
            case .generator(let generator) where generator.chain == .sporeFarm || generator.chain == .cargoDock: break
            default: continue
            }
            let id = pieceID(at: position)
            guard id.flatMap({ pieces[$0]?.cell }) != cell else { continue }
            if let id {
                removePiece(id)
                if selected == position { selected = nil }
            }
            addPiece(at: position, entrance: .none)
        }
        // Core reserves this automatic path for the starlight lens.
        if !game.pendingSpecials.isEmpty {
            for position in game.placePendingSpecials(allowStarlightLens: true, now: gameplayClock.now) {
                addPiece(at: position, entrance: .pop)
            }
        }
        if toast == Self.processingClaimBoardFullToast, game.board.emptyCount > 0 {
            toastTask?.cancel()
            toastTask = nil
            toast = nil
        }
        if !deferWrite { writeSave(retryFailedWrite: retryFailedWrite) }
        refreshLocalAlerts(force: false)
    }

    func presentRanchPlacementNotice() {
        guard hasRanchPlacementNotice, toast == nil else { return }
        guard writeSave(markingRanchPlacementAnnounced: true) else { return }
        hasAnnouncedRanchPlacement = true
        showToast("별빛 목장을 보드에 놓았어요", duration: .seconds(3))
    }

    func setPlayLocation(_ location: PlayLocation) {
        guard playLocation != location else { return }
        playLocation = location
        writeSave(retryFailedWrite: true)
    }

    func claimVillageArrival(chapter: Int) -> Bool {
        guard (1...7).contains(chapter), chapter == game.chapter,
              celebratedVillageArrivals.insert(chapter).inserted else { return false }
        writeSave(retryFailedWrite: true)
        return true
    }

    private var canAttemptRecoverySave: Bool {
        guard let retrySaveAfter else { return true }
        return saveRetryTask == nil && ContinuousClock.now >= retrySaveAfter
    }

    private func clearSaveRetry() {
        saveRetryTask?.cancel()
        saveRetryTask = nil
        retrySaveAfter = nil
    }

    @discardableResult
    private func writeSave(markingRanchPlacementAnnounced: Bool = false, retryFailedWrite: Bool = false) -> Bool {
        guard !isSaveBlocked else { return false }
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try encodeCurrentSave(markingRanchPlacementAnnounced: markingRanchPlacementAnnounced)
            try bytes.write(to: saveURL, options: .atomic)
            clearSaveRetry()
            cloudSavedProgress = bytes
            cloudSaveDidChange?(.written(bytes))
            return true
        } catch {
            // 정상 틱이나 앱 재개에서 최신 진행을 다시 기록할 시각.
            retrySaveAfter = ContinuousClock.now.advanced(by: .seconds(1))
            // 경로가 섞일 수 있는 오류 문구 대신 분류만 남긴다
            let code = (error as NSError)
            print("저장 실패: \(code.domain) \(code.code)")
            if retryFailedWrite {
                // 보상은 이미 반영됐다. 스냅샷 쓰기만 한 번 더 시도한다.
                saveRetryTask?.cancel()
                saveRetryTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                    self?.saveRetryTask = nil
                    self?.writeSave()
                }
            }
            return false
        }
    }

    #if MERGE_ORBIT_SANDBOX
    /// 기존 저장을 백업하고 새 게임을 기록한 뒤에만 현재 보드를 교체한다.
    func restartSandboxGame() -> Bool {
        guard Bundle.main.bundleIdentifier == "com.mergeorbit.app.sandbox" else { return false }
        let fresh = MergeGame.newGame(now: gameplayClock.now, guided: true,
                                      confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        var save = StoredGame(game: fresh, pendingStoryScene: .intro, firstGateFollowUp: nil,
                              firstGateRepairReset: nil, playLocation: .board, celebratedVillageArrivals: [],
                              hasAnnouncedRanchPlacement: false)
        save.player = player
        guard let data = try? JSONEncoder().encode(save), restoreSave(from: data, sandboxReset: true) else { return false }
        UserDefaults.standard.removeObject(forKey: Self.introSeenKey)
        return true
    }
    #endif

    // MARK: - 서버 저장 연동

    /// 서버에 올릴 현재 저장 바이트. 기기 저장 파일과 같은 JSON이다.
    func exportSaveData() -> Data? {
        guard !isSaveBlocked else { return nil }
        return try? encodeCurrentSave()
    }

    private func encodeCurrentSave(game candidate: MergeGame? = nil,
                                   markingRanchPlacementAnnounced: Bool = false) throws -> Data {
        var stored = StoredGame(game: candidate ?? game, pendingStoryScene: pendingStoryScene,
                                firstGateFollowUp: firstGateFollowUp, firstGateRepairReset: firstGateRepairReset,
                                playLocation: playLocation,
                                celebratedVillageArrivals: celebratedVillageArrivals,
                                hasAnnouncedRanchPlacement: hasAnnouncedRanchPlacement || markingRanchPlacementAnnounced)
        stored.player = player
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(stored)
    }

    private func writeRestoreBackup(in folder: URL, candidates: [URL]) throws -> (url: URL, identity: Data?) {
        let snapshot: Data
        if isSaveBlocked {
            // 손상된 저장으로 시작했다면 임시 게임 대신 복구 가능한 원본 바이트를 남긴다.
            // 복원 재시도 사이에 같은 경로의 파일 종류가 바뀔 수 있다.
            var currentSaveURL = saveURL
            currentSaveURL.removeCachedResourceValue(forKey: .isRegularFileKey)
            let values = try currentSaveURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { throw CocoaError(.fileReadUnknown) }
            snapshot = try Data(contentsOf: saveURL)
        } else {
            snapshot = try encodeCurrentSave()
        }
        let identity = Self.restoreBackupIdentity(snapshot)
        if let identity, let existing = candidates.first(where: { file in
            guard let data = try? Data(contentsOf: file) else { return false }
            return Self.restoreBackupIdentity(data) == identity
        }) {
            return (existing, identity)
        }
        let milliseconds = Int64(Date().timeIntervalSince1970 * 1000)
        let stamp = String(format: "%015lld", milliseconds)
        let backup = folder.appending(path: "merge-game.backup-\(stamp)-\(UUID().uuidString).json")
        try snapshot.write(to: backup, options: .atomic)
        return (backup, identity)
    }

    private static func restoreBackupIdentity(_ data: Data) -> Data? {
        guard (try? JSONDecoder().decode(StoredGame.self, from: data)) != nil,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }

        // 저장 순서에 의미가 없는 Set 필드만 정렬한다. 주문과 보드 등은 원래 순서를 유지한다.
        let setPaths: Set<[String]> = [
            ["discovered"], ["celebratedVillageArrivals"],
            ["catalogRewardClaims", "items"], ["catalogRewardClaims", "sections"],
            ["catalogDiscoveryState", "productionDiscoveries"], ["catalogDiscoveryState", "productionClaims"],
            ["catalogDiscoveryState", "seriesClaims"], ["catalogDiscoveryState", "inheritedSections"],
            ["station", "wardrobeState", "owned"]
        ]
        func normalize(_ object: [String: Any], path: [String]) throws -> [String: Any] {
            var normalized = object
            for (key, value) in object {
                let field = path + [key]
                if let nested = value as? [String: Any] {
                    normalized[key] = try normalize(nested, path: field)
                } else if setPaths.contains(field) || path == ["upgrades", "claimedPartnerLevels"],
                          let items = value as? [Any] {
                    let ordered = try items.map {
                        try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed])
                    }.sorted { $0.lexicographicallyPrecedes($1) }
                    normalized[key] = try ordered.map {
                        try JSONSerialization.jsonObject(with: $0, options: .fragmentsAllowed)
                    }
                }
            }
            return normalized
        }
        return try? JSONSerialization.data(withJSONObject: normalize(object, path: []), options: .sortedKeys)
    }

    private func restoreBackups(in folder: URL) -> [URL] {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .creationDateKey, .contentModificationDateKey]
        guard let files = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys)) else {
            return []
        }
        let currentName = /merge-game\.backup-([0-9]{15})-[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\.json/
        // 짧은 ID의 구형 백업은 계정 복원 정리에서 제외해 복구 데이터를 보존한다.
        return files.compactMap { file -> (url: URL, date: Date, created: Date)? in
            let name = file.lastPathComponent
            guard let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink == false else { return nil }
            let created = values.creationDate ?? values.contentModificationDate ?? .distantPast
            if let match = name.wholeMatch(of: currentName), let milliseconds = Int64(match.1) {
                return (file, Date(timeIntervalSince1970: Double(milliseconds) / 1000), created)
            }
            return nil
        }.sorted {
            ($0.date, $0.created, $0.url.lastPathComponent) > ($1.date, $1.created, $1.url.lastPathComponent)
        }.map(\.url)
    }

    private func pruneRestoreBackups(_ candidates: [URL], keeping backup: (url: URL, identity: Data?)) {
        var retained = Set<Data>()
        if let identity = backup.identity { retained.insert(identity) }
        for file in candidates where file.lastPathComponent != backup.url.lastPathComponent {
            guard let data = try? Data(contentsOf: file) else { continue }
            if retained.count < 3, let identity = Self.restoreBackupIdentity(data),
               retained.insert(identity).inserted { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// 크기와 형식이 맞아 이 앱이 읽을 수 있는 저장인지 확인한다.
    nonisolated static func isRestorableSave(_ data: Data) -> Bool {
        guard !data.isEmpty, data.count <= CloudSaveClient.maxSaveBytes else { return false }
        return (try? JSONDecoder().decode(StoredGame.self, from: data)) != nil
    }

    /// 현재 진행을 백업하고, 받은 저장이 기록된 뒤에 화면 상태를 바꾼다.
    func restoreSave(from data: Data) -> Bool {
        restoreSave(from: data, sandboxReset: false)
    }

    private func restoreSave(from data: Data, sandboxReset: Bool) -> Bool {
        guard Self.isRestorableSave(data),
              var saved = try? JSONDecoder().decode(StoredGame.self, from: data) else { return false }
        let restoredAt = gameplayClock.now
        if saved.player == nil { saved.player = PlayerProfile(id: UUID(), nickname: nil) }
        saved.game.resume(now: restoredAt, confirmedSeasonStartsAt: confirmedSeasonStartsAt)
        _ = saved.game.placePendingSpecials(allowStarlightLens: true, now: restoredAt)
        guard let normalized = try? JSONEncoder().encode(saved) else { return false }
        let manager = FileManager.default
        let folder = saveURL.deletingLastPathComponent()
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            if sandboxReset {
                // 저장 재시도 중에도 화면의 최신 진행을 보존한다. 손상된 파일은 원본을 복사한다.
                let snapshot = isSaveBlocked ? nil : try encodeCurrentSave()
                try SaveReplacement.replace(normalized, at: saveURL, snapshot: snapshot)
            } else {
                let candidates = restoreBackups(in: folder)
                let backup = try writeRestoreBackup(in: folder, candidates: candidates)
                try normalized.write(to: saveURL, options: .atomic)
                pruneRestoreBackups(candidates, keeping: backup)
            }
        } catch {
            return false
        }
        cloudSaveDidChange?(.replacing)
        clearSaveRetry()
        restoreRevision += 1
        saleQuoteRevision += 1
        chosenProcessingRecipes.removeAll()
        stagedProcessingRecipes.removeAll()
        processingBubble = nil
        resumedDockingOrder = nil
        toastTask?.cancel()
        levelUpTask?.cancel()
        toast = nil
        clearDiscovery()
        resetDoubleTouch()
        cancelEnergyRefill()
        isSorting = false
        lastMergeAt = nil
        isSaveBlocked = false
        openedWithoutPriorSave = false
        for id in Array(pieces.keys) { removePiece(id) }
        selected = nil
        effects = []
        combo = 0
        levelUp = nil
        pendingLevelUp = nil
        affinityNotices = []
        pendingCutscene = nil
        starlightLensPosition = nil
        isStorageOpen = false
        isEnergyPanelOpen = false
        game = saved.game
        player = saved.player ?? PlayerProfile(id: UUID(), nickname: nil)
        hasAnnouncedRanchPlacement = saved.hasAnnouncedRanchPlacement
        celebratedVillageArrivals = saved.celebratedVillageArrivals
        pendingStoryScene = saved.pendingStoryScene
        firstGateFollowUp = saved.firstGateFollowUp
        firstGateRepairReset = saved.firstGateRepairReset
        cutscene = pendingStoryScene?.cutscene
        playLocation = pendingStoryScene == .intro ? .board : saved.playLocation
        now = restoredAt
        Appearance.shared.update(game.station.wardrobe)
        for position in BoardLayout.allPositions where game.board[position].isMovable {
            addPiece(at: position, entrance: .none)
        }
        refreshLocalAlerts()
        cloudSavedProgress = normalized
        cloudSaveDidChange?(.replaced(normalized))
        return true
    }

    nonisolated static var defaultSaveURL: URL {
        URL.applicationSupportDirectory.appending(path: "merge-game.json")
    }
}

@MainActor
@Observable
final class LocalGameAlerts {
    typealias Kind = NotificationPolicy.Plan.Kind

    enum Authorization: Equatable, Sendable {
        case checking, notDetermined, allowed, blocked
    }

    private struct Reservation: Codable, Equatable {
        let token: UUID
        let kind: String
        let candidateAt: Date
        let fireAt: Date
        let expiresAt: Date

        var isValid: Bool {
            Kind(rawValue: kind) != nil && LocalGameAlerts.validDate(candidateAt)
                && candidateAt <= fireAt && fireAt.timeIntervalSince(candidateAt) < 1
                && LocalGameAlerts.validDate(expiresAt) && fireAt < expiresAt
        }

        func matches(_ plan: NotificationPolicy.Plan) -> Bool {
            kind == plan.kind.rawValue && abs(candidateAt.timeIntervalSince(plan.fireAt)) < 0.001
                && expiresAt == plan.expiresAt
        }
    }

    private struct History: Codable, Equatable {
        var consent = NotificationConsent()
        var reservation: Reservation?
        var lastDeliveredAt: Date?
        var lastUnconfirmedAt: Date?
        var schedulingFailed: Bool?

        var isValid: Bool {
            (reservation?.isValid ?? true)
                && (lastDeliveredAt.map(LocalGameAlerts.validDate) ?? true)
                && (lastUnconfirmedAt.map(LocalGameAlerts.validDate) ?? true)
        }
    }

    private static let requestID = "merge-orbit.local.game-alert"
    private static let historyKey = "settings.localGameAlerts.v1"
    private let center = UNUserNotificationCenter.current()
    private var history: History
    private var candidates: NotificationCandidates?
    private var revision = 0
    private var needsSync = false
    private var isSyncing = false
    private var cancellationPending = false
    private(set) var authorization: Authorization = .checking
    private(set) var requestingKind: Kind?
    private(set) var permissionCheckFailed = false
    private(set) var permissionProblem: PermissionProblem?
    var schedulingFailed: Bool { history.schedulingFailed == true }

    struct PermissionProblem: Equatable {
        let id = UUID()
        let message: String
    }

    let confirmedSeasonStartsAt: Date?
    private let gameplayClock: GameplayClock

    init(confirmedSeasonStartsAt: Date?, gameplayClock: GameplayClock) {
        self.confirmedSeasonStartsAt = confirmedSeasonStartsAt
        self.gameplayClock = gameplayClock
        let stored = UserDefaults.standard.object(forKey: Self.historyKey)
        if let data = stored as? Data,
           var decoded = try? JSONDecoder().decode(History.self, from: data), decoded.isValid {
            let hadCapsuleConsent = decoded.consent.specialGeneratorReady
            decoded.consent.specialGeneratorReady = false
            if decoded.consent == NotificationConsent() { decoded.schedulingFailed = nil }
            history = decoded
            if hadCapsuleConsent { persist(decoded) }
        } else {
            history = History(lastUnconfirmedAt: stored == nil ? nil : .now)
            if stored != nil { persist(history) }
        }
    }

    func isEnabled(_ kind: Kind) -> Bool {
        history.consent[keyPath: consentKey(for: kind)]
    }

    func setEnabled(_ enabled: Bool, for kind: Kind) {
        guard enabled != isEnabled(kind) else { return }
        let key = consentKey(for: kind)
        if !enabled {
            var updated = history
            updated.consent[keyPath: key] = false
            if updated.consent == NotificationConsent() { updated.schedulingFailed = nil }
            persist(updated)
            if history.reservation?.kind == kind.rawValue { cancelPending() }
            invalidate()
            return
        }

        guard requestingKind == nil else { return }
        requestingKind = kind
        permissionCheckFailed = false
        invalidate()
        Task {
            var access = await readAuthorization()
            if access == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
                access = await readAuthorization()
            }
            authorization = access
            permissionCheckFailed = access == .notDetermined
            if access == .allowed {
                var updated = history
                updated.consent[keyPath: key] = true
                persist(updated)
            } else if access == .blocked {
                permissionProblem = PermissionProblem(message: "기기에서 알림이 차단됐어요.")
            } else {
                permissionProblem = PermissionProblem(message: "알림 권한을 확인하지 못했어요.")
            }
            requestingKind = nil
            invalidate()
        }
    }

    func retryScheduling() {
        guard schedulingFailed else { return }
        var updated = history
        updated.schedulingFailed = nil
        persist(updated)
        invalidate()
    }

    func update(game: MergeGame?, force: Bool) {
        let updated = game?.notificationCandidates(now: .now)
        guard force || updated != candidates else { return }
        candidates = updated
        // 권한을 확인한 뒤 최신 후보와 기존 OS 예약을 함께 대조한다.
        invalidate()
    }

    func checkDue(at now: Date) {
        guard !isSyncing, cancellationPending || history.reservation.map({ $0.fireAt <= now }) == true
        else { return }
        invalidate()
    }

    private func consentKey(for kind: Kind) -> WritableKeyPath<NotificationConsent, Bool> {
        switch kind {
        case .energyFull: \.energyFull
        case .specialGeneratorReady: \.specialGeneratorReady
        case .seasonStart: \.seasonStart
        }
    }

    private nonisolated static func validDate(_ date: Date) -> Bool {
        let seconds = date.timeIntervalSince1970
        return seconds >= 0 && seconds <= 32_503_680_000
    }

    private func persist(_ updated: History) {
        guard let data = try? JSONEncoder().encode(updated) else { return }
        UserDefaults.standard.set(data, forKey: Self.historyKey)
        history = updated
    }

    private func invalidate() {
        revision &+= 1
        needsSync = true
        guard !isSyncing else { return }
        isSyncing = true
        Task {
            while needsSync {
                needsSync = false
                await reconcile(revision: revision)
            }
            isSyncing = false
        }
    }

    private func readAuthorization() async -> Authorization {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                let access: Authorization
                switch settings.authorizationStatus {
                case .notDetermined: access = .notDetermined
                case .authorized where settings.alertSetting == .enabled
                    || settings.notificationCenterSetting == .enabled:
                    access = .allowed
                case .provisional where settings.notificationCenterSetting == .enabled,
                     .ephemeral where settings.notificationCenterSetting == .enabled:
                    access = .allowed
                default: access = .blocked
                }
                continuation.resume(returning: access)
            }
        }
    }

    private struct Pending: Sendable {
        let token: UUID?
        let fireAt: Date?
    }

    private func pendingRequest() async -> Pending? {
        let id = Self.requestID
        return await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                let pending = requests.first { $0.identifier == id }.map { request in
                    Pending(
                        token: (request.content.userInfo["reservation"] as? String).flatMap(UUID.init(uuidString:)),
                        fireAt: (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                    )
                }
                continuation.resume(returning: pending)
            }
        }
    }

    private struct Delivery: Sendable {
        let date: Date
        let token: UUID?
    }

    private func deliveredAlerts() async -> [Delivery] {
        let id = Self.requestID
        return await withCheckedContinuation { continuation in
            center.getDeliveredNotifications { notifications in
                let deliveries = notifications.compactMap { notification -> Delivery? in
                    guard notification.request.identifier == id,
                          Self.validDate(notification.date) else { return nil }
                    let token = (notification.request.content.userInfo["reservation"] as? String)
                        .flatMap(UUID.init(uuidString:))
                    return Delivery(date: notification.date, token: token)
                }
                continuation.resume(returning: deliveries)
            }
        }
    }

    private func cancelPending() {
        cancellationPending = true
        center.removePendingNotificationRequests(withIdentifiers: [Self.requestID])
    }

    private func reconcile(revision started: Int) async {
        let access = await readAuthorization()
        guard started == revision else { return }
        if requestingKind == nil { authorization = access }

        let pending = await pendingRequest()
        let deliveries = await deliveredAlerts()
        guard started == revision else { return }

        let now = Date.now
        let timeZone = TimeZone.current
        var updated = history
        for delivery in deliveries where updated.lastDeliveredAt.map({ $0 < delivery.date }) ?? true {
            updated.lastDeliveredAt = delivery.date
        }

        if let pending, pending.token == nil || pending.token != updated.reservation?.token {
            // 예약 원장과 연결할 수 없는 앱 소유 요청을 발견하면 오늘은 보수적으로 막는다.
            updated.lastUnconfirmedAt = max(updated.lastUnconfirmedAt ?? now, now)
            persist(updated)
            await cancelAndRecheck(revision: started)
            return
        }

        if pending == nil {
            cancellationPending = false
            if let reservation = updated.reservation {
                if reservation.fireAt <= now && !deliveries.contains(where: { $0.token == reservation.token }) {
                    let previous = updated.lastUnconfirmedAt ?? reservation.fireAt
                    updated.lastUnconfirmedAt = max(previous, reservation.fireAt)
                }
                updated.reservation = nil
            }
        } else if let reservation = updated.reservation, reservation.fireAt <= now,
                  !deliveries.contains(where: { $0.token == reservation.token }) {
            // 기한이 지난 요청이 아직 OS에 남아 있으면 취소와 지연 발송이 겹칠 수 있다.
            updated.lastUnconfirmedAt = max(updated.lastUnconfirmedAt ?? now, now)
        }
        if updated != history { persist(updated) }

        let plan = nextPlan(access: access, now: now, timeZone: timeZone)
        if let pending {
            if !cancellationPending, let plan, let reservation = history.reservation,
               reservation.matches(plan), reservation.fireAt == pending.fireAt,
               reservation.fireAt > now, reservation.expiresAt > now {
                return
            }
            await cancelAndRecheck(revision: started)
            return
        }

        guard let plan, !schedulingFailed else { return }
        await schedule(plan, now: now, revision: started)
    }

    private func cancelAndRecheck(revision started: Int) async {
        cancelPending()
        if await pendingRequest() == nil, started == revision {
            needsSync = true
        }
    }

    private func stillMatches(_ reservation: Reservation) -> Bool {
        guard let plan = nextPlan(access: authorization, now: .now, timeZone: .current)
        else { return false }
        return reservation.matches(plan)
    }

    private func nextPlan(access: Authorization, now: Date, timeZone: TimeZone) -> NotificationPolicy.Plan? {
        guard let candidates else { return nil }
        // 시즌 진입은 게임 시계를 따르고, 알림 예약은 시스템 시각으로 변환한다.
        let seasonClockOffset = gameplayClock.now.timeIntervalSince(Date.now).rounded(.down)
        return NotificationPolicy.nextSchedulablePlan(
            candidates: candidates,
            confirmedSeasonStartsAt: confirmedSeasonStartsAt,
            consent: history.consent,
            osAllowsNotifications: access == .allowed,
            lastDeliveredAt: history.lastDeliveredAt,
            lastUnconfirmedAt: history.lastUnconfirmedAt,
            now: now,
            timeZone: timeZone,
            seasonClockOffset: seasonClockOffset
        )
    }

    private func schedule(_ plan: NotificationPolicy.Plan, now: Date, revision started: Int) async {
        let fireAt = NotificationPolicy.roundedFireDate(for: plan)
        guard fireAt < plan.expiresAt, fireAt > now else { return }
        let reservation = Reservation(token: UUID(), kind: plan.kind.rawValue, candidateAt: plan.fireAt,
                                      fireAt: fireAt, expiresAt: plan.expiresAt)
        guard reservation.isValid else { return }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var date = calendar.dateComponents(fields, from: fireAt)
        date.calendar = calendar
        date.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
        guard trigger.nextTriggerDate() == fireAt else { return }

        let content = UNMutableNotificationContent()
        content.title = "머지 오빗"
        switch plan.kind {
        case .energyFull: content.body = "에너지가 가득 찼어요."
        case .specialGeneratorReady: content.body = "특수 생성기를 다시 사용할 수 있어요."
        case .seasonStart: content.body = "새 시즌이 시작됐어요."
        }
        content.sound = .default
        content.userInfo = ["reservation": reservation.token.uuidString]

        var updated = history
        updated.reservation = reservation
        persist(updated)
        guard history.reservation == reservation else { return }
        let request = UNNotificationRequest(identifier: Self.requestID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            if cancellationPending || (started != revision && !stillMatches(reservation)) { cancelPending() }
        } catch {
            guard history.reservation?.token == reservation.token else { return }
            var updated = history
            updated.reservation = nil
            // 취소되거나 교체된 예약의 실패가 최신 계획을 막지 않게 한다.
            if !cancellationPending, started == revision || stillMatches(reservation) {
                updated.schedulingFailed = updated.consent == NotificationConsent() ? nil : true
            }
            persist(updated)
        }
    }
}

private enum PendingStoryScene: Equatable {
    case intro
    case chapter(Int)

    var cutscene: Cutscene? {
        switch self {
        case .intro: .intro
        case .chapter(let chapter): Cutscene.chapter(chapter)
        }
    }
}

struct DockingOrderReveal: Equatable {
    let id: Int
    let revision: Int
    let reset: Date
}

enum FirstGateFollowUp: String, Codable {
    case reply, greenhouse
}

/// 진행도와 컷신 대기 상태를 같은 원자적 저장에 기록한다. 이전 저장의 게임 키는 그대로 둔다.
private struct StoredGame: Codable {
    enum LoadResult {
        case loaded(StoredGame, Data)
        case missing
        case unreadable
    }

    static func load(from url: URL) -> LoadResult {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == NSFileReadNoSuchFileError {
            // A dangling symlink also fails to read, but still occupies the save path.
            let isMissing = url.withUnsafeFileSystemRepresentation { path in
                guard let path else { return false }
                var info = stat()
                return lstat(path, &info) == -1 && errno == ENOENT
            }
            return isMissing ? .missing : .unreadable
        } catch {
            return .unreadable
        }
        do {
            return .loaded(try JSONDecoder().decode(Self.self, from: data), data)
        } catch {
            return .unreadable
        }
    }

    var game: MergeGame
    var player: PlayerProfile?
    let pendingStoryScene: PendingStoryScene?
    let firstGateFollowUp: FirstGateFollowUp?
    let firstGateRepairReset: Date?

    let playLocation: GameStore.PlayLocation
    let celebratedVillageArrivals: Set<Int>
    let hasAnnouncedRanchPlacement: Bool

    private enum CodingKeys: String, CodingKey {
        case player, pendingChapterOneScene, pendingChapterCutscene, playLocation, celebratedVillageArrivals
        case hasAnnouncedRanchPlacement, firstGateFollowUp, firstGateRepairReset
    }

    init(game: MergeGame, pendingStoryScene: PendingStoryScene?, firstGateFollowUp: FirstGateFollowUp?,
         firstGateRepairReset: Date?, playLocation: GameStore.PlayLocation,
         celebratedVillageArrivals: Set<Int>, hasAnnouncedRanchPlacement: Bool) {
        self.game = game
        self.pendingStoryScene = pendingStoryScene
        self.firstGateFollowUp = firstGateFollowUp
        self.firstGateRepairReset = firstGateRepairReset
        self.playLocation = playLocation
        self.celebratedVillageArrivals = celebratedVillageArrivals
        self.hasAnnouncedRanchPlacement = hasAnnouncedRanchPlacement
    }

    init(from decoder: Decoder) throws {
        game = try MergeGame(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        player = try values.decodeIfPresent(PlayerProfile.self, forKey: .player)
        if let name = player?.nickname { player?.nickname = PlayerProfile.validated(name) }
        playLocation = (try? values.decode(GameStore.PlayLocation.self, forKey: .playLocation)) ?? .board
        let arrivals = (try? values.decode([Int].self, forKey: .celebratedVillageArrivals)) ?? []
        celebratedVillageArrivals = Set(arrivals.filter { (1...7).contains($0) })
        hasAnnouncedRanchPlacement = (try? values.decode(Bool.self, forKey: .hasAnnouncedRanchPlacement)) ?? false
        firstGateFollowUp = game.guidesGreenhouse
            ? (try? values.decode(FirstGateFollowUp.self, forKey: .firstGateFollowUp)) : nil
        firstGateRepairReset = firstGateFollowUp == nil
            ? nil : (try? values.decode(Date.self, forKey: .firstGateRepairReset))
        // 1장 저장 키와 값은 그대로 읽는다.
        switch try values.decodeIfPresent(String.self, forKey: .pendingChapterOneScene) {
        case "intro": pendingStoryScene = .intro
        case "attic": pendingStoryScene = .chapter(1)
        default:
            if let chapter = try? values.decode(Int.self, forKey: .pendingChapterCutscene), (2...7).contains(chapter) {
                pendingStoryScene = .chapter(chapter)
            } else {
                pendingStoryScene = nil
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        try game.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(player, forKey: .player)
        try values.encode(playLocation, forKey: .playLocation)
        try values.encodeIfPresent(firstGateFollowUp, forKey: .firstGateFollowUp)
        try values.encodeIfPresent(firstGateRepairReset, forKey: .firstGateRepairReset)
        if !celebratedVillageArrivals.isEmpty {
            try values.encode(celebratedVillageArrivals.sorted(), forKey: .celebratedVillageArrivals)
        }
        if hasAnnouncedRanchPlacement {
            try values.encode(true, forKey: .hasAnnouncedRanchPlacement)
        }
        switch pendingStoryScene {
        case .intro:
            try values.encode("intro", forKey: .pendingChapterOneScene)
        case .chapter(1):
            try values.encode("attic", forKey: .pendingChapterOneScene)
        case .chapter(let chapter):
            try values.encode(chapter, forKey: .pendingChapterCutscene)
        case nil:
            break
        }
    }
}

extension Cell {
    /// 같은 칸 둘을 합쳤을 때의 결과 이름. 합치기 가능 여부와 결과는 `MergeGame.merge` 하나만 기준으로 한다.
    var selfMergeResultName: String? {
        switch MergeGame.merge(self, self) {
        case .item(let item): item.name
        case .kitchen(let item): item.displayName
        case .converted(let item): BoardIngredient.converted(item).displayName
        default: nil
        }
    }
}
