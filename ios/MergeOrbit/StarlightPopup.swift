import SwiftUI
import UIKit
import MergeOrbitCore

struct StarlightLensPopup: View {
    let store: GameStore
    let lens: BoardPosition
    let revision: Int
    let isPresentationCurrent: () -> Bool
    let close: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var titleFocused: Bool
    @AccessibilityFocusState private var slotFocus: Int?
    @State private var inputSuspended = false
    @State private var choosingSlot: Int?
    @State private var first: BoardPosition?
    @State private var quote: StarlightFusionQuote?
    @State private var startConfirmation: ClayConfirmation<StartOffer>?
    @State private var acceleration: ClayConfirmation<Acceleration>?
    @State private var requestedFocus: FocusRequest? = .title
    @State private var message: String?

    private enum FocusRequest: Equatable {
        case title
        case slot(Int)
    }

    private struct StartOffer {
        let slot: Int
        let quote: StarlightFusionQuote
    }

    private struct Acceleration: Equatable {
        let slot: Int
        let fusion: StarlightFusion
        let cost: Int
        let balance: Int
    }

    private var isCurrentLens: Bool {
        isPresentationCurrent() && store.starlightLensPosition == lens
    }

    private var acceptsInput: Bool {
        isCurrentLens && !inputSuspended && scenePhase == .active
            && UIApplication.shared.applicationState == .active
    }

    private var availableFocusRequest: FocusRequest? { acceptsInput ? requestedFocus : nil }

    var body: some View {
        StarlightPanel(title: panelTitle, close: dismiss, showsClose: acceleration == nil,
                       titleFocus: $titleFocused, fusionConfirmationID: startConfirmation?.id,
                       usesAccelerationConsole: acceleration != nil) { width in
            if let acceleration {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let timestamp = store.gameplayTime
                    accelerationContent(acceleration, at: timestamp)
                }
            } else if let startConfirmation {
                confirmation(startConfirmation, width: width)
            } else if choosingSlot != nil {
                materials
            } else {
                lensSummary
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let timestamp = store.gameplayTime
                    let hasClaimSpace = hasSpaceForClaim
                    VStack(spacing: Theme.Spacing.small) {
                        HStack(alignment: .top, spacing: Theme.Spacing.small) {
                            ForEach(store.game.starlightSlots.indices, id: \.self) { index in
                                slot(index, at: timestamp, hasClaimSpace: hasClaimSpace)
                            }
                        }
                        if !hasClaimSpace && store.game.starlightSlots.contains(where: {
                            $0?.remaining(at: timestamp) == 0
                        }) {
                            Text("보드와 창고가 모두 꽉 찼어요. 둘 중 한 곳에 한 칸을 비우면 받을 수 있어요.")
                                .font(.footnote.bold())
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            if let message {
                Text(message)
                    .font(.footnote.bold())
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .task(id: availableFocusRequest) { [availableFocusRequest] in
            await Task.yield()
            guard !Task.isCancelled, acceptsInput, let request = availableFocusRequest,
                  requestedFocus == request else { return }
            requestedFocus = nil
            if case .slot(let index) = request, canFocusSlot(index) {
                titleFocused = false
                slotFocus = index
            } else {
                slotFocus = nil
                titleFocused = true
            }
        }
        .onKeyPress(.escape) {
            guard acceptsInput else { return .ignored }
            dismiss()
            return .handled
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            suspendInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScene.willDeactivateNotification)) { _ in
            suspendInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            inputSuspended = scenePhase != .active
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                inputSuspended = false
            } else {
                suspendInput()
            }
        }
        .onChange(of: startConfirmation.map { isCurrent($0.value) }) { _, current in
            guard isCurrentLens, current == false, let startConfirmation else { return }
            returnToSlots(startConfirmation.value.slot)
            message = "재료나 슬롯이 달라졌어요. 다시 골라 주세요."
        }
    }

    private var panelTitle: String {
        if acceleration != nil { return "융합을 가속할까요?" }
        if choosingSlot != nil { return "재료 선택" }
        return startConfirmation == nil ? "별빛 렌즈" : "융합 확인"
    }

    private func dismiss() {
        guard acceptsInput else { return }
        if let acceleration {
            returnToSlots(acceleration.value.slot)
        } else if let startConfirmation {
            returnToSlots(startConfirmation.value.slot)
        } else if let choosingSlot {
            returnToSlots(choosingSlot)
        } else {
            close()
        }
    }

    private func suspendInput() {
        inputSuspended = true
        if let acceleration {
            returnToSlots(acceleration.value.slot)
        } else if let startConfirmation {
            returnToSlots(startConfirmation.value.slot)
        } else if let choosingSlot {
            returnToSlots(choosingSlot)
        }
    }

    private func returnToSlots(_ index: Int) {
        requestedFocus = .slot(index)
        choosingSlot = nil
        first = nil
        quote = nil
        startConfirmation = nil
        acceleration = nil
    }

    private func canFocusSlot(_ index: Int) -> Bool {
        let slots = store.game.starlightSlots
        guard choosingSlot == nil, startConfirmation == nil, acceleration == nil,
              slots.indices.contains(index) else { return false }
        let ready = slots[index].map { $0.remaining(at: store.gameplayTime) <= 0 } ?? false
        return !ready || hasSpaceForClaim
    }

    private var lensSummary: some View {
        HStack(spacing: Theme.Spacing.regular) {
            artwork("starlight-lens", side: 86)
                .background { StarlightGlow(radius: 57) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                Text("별빛 융합").font(.jua(23))
                Text("서로 다른 계열의 같은 단계\n재료를 골라 주세요.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Inset.compact)
    }

    private var hasSpaceForClaim: Bool {
        store.game.board.nearestEmpty(to: lens) != nil || store.game.storage.count < store.game.storageCapacity
    }

    private func slot(_ index: Int, at now: Date, hasClaimSpace: Bool) -> some View {
        let fusion = store.game.starlightSlots[index]
        let remaining = fusion?.remaining(at: now) ?? 0
        let ready = fusion != nil && remaining <= 0
        let title: LocalizedStringKey = fusion == nil ? "재료 선택" : ready ? "수령" : "가속"
        return VStack(spacing: 7) {
            Text(fusion == nil ? "빈 슬롯" : ready ? "완료" : "융합 중")
                .font(.jua(.callout))
            StarlightDisplayBay(asset: fusion?.output.assetName, size: 62, luminous: fusion != nil)
            Text(slotDetail(fusion, remaining: remaining))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityLabel(fusion.map { remaining > 0 ? "\($0.output.name), \(slotDetail($0, remaining: remaining))" : $0.output.name } ?? "재료 2개")
            if let fusion, !ready {
                ProgressView(value: max(0, 1 - remaining / fusion.duration))
                    .tint(ToyPlanetSurface.ink)
                    .accessibilityLabel("융합 진행")
            } else {
                Color.clear.frame(height: 4).accessibilityHidden(true)
            }
            BoundedClayAction(
                actionID: SlotAction(jobID: fusion?.jobID, readyAt: fusion?.readyAt, ready: ready),
                style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: fusion == nil ? .cream : .mint),
                isCurrent: {
                    acceptsInput && store.game.starlightSlots[index] == fusion
                        && (fusion.map { $0.remaining(at: store.gameplayTime) <= 0 } ?? false) == ready
                        && (!ready || hasSpaceForClaim)
                }
            ) {
                message = nil
                if let fusion {
                    if ready {
                        switch store.claimStarlightFusion(slot: index, lens: lens,
                                                          expectedFusion: fusion, revision: revision) {
                        case .storage: message = "창고에 보관했어요"
                        case .board: message = "\(fusion.output.name) 수령 완료"
                        case .full, .waiting, .unavailable: break
                        }
                    } else if let offer = accelerationOffer(slot: index, fusion: fusion, at: store.gameplayTime) {
                        acceleration = ClayConfirmation(value: offer)
                        requestedFocus = .title
                    }
                } else {
                    first = nil
                    quote = nil
                    choosingSlot = index
                    requestedFocus = nil
                }
            } label: {
                Text(title)
            }
            .disabled(ready && !hasClaimSpace)
            .accessibilityIdentifier("starlight-slot-\(index)")
            .accessibilityFocused($slotFocus, equals: index)
        }
        .padding(.horizontal, Theme.Inset.compact)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: Theme.Radius.insetCard, tone: fusion == nil ? .gold : ready ? .mint : .violet) }
    }

    private struct SlotAction: Hashable {
        let jobID: UUID?
        let readyAt: Date?
        let ready: Bool
    }

    private func slotDetail(_ fusion: StarlightFusion?, remaining: TimeInterval) -> String {
        guard let fusion else { return "재료 2개" }
        guard remaining > 0 else { return fusion.output.name }
        let seconds = Int(ceil(remaining))
        return String(format: "%02d:%02d 남음", seconds / 60, seconds % 60)
    }

    private var firstItem: Item? {
        guard let first, case .item(let item) = store.game.board[first] else { return nil }
        return item
    }

    private var candidates: [BoardPosition] {
        let board = store.game.board
        return BoardLayout.allPositions.filter { position in
            if let first {
                return store.game.starlightFusionQuote(lens: lens, first: first, second: position) != nil
            }
            guard case .item(let item) = board[position] else { return false }
            return item.chain != .starlight && (3...7).contains(item.level)
        }
    }

    private var materials: some View {
        VStack(spacing: Theme.Spacing.regular) {
            Text(firstItem.map { "다른 계열의 \($0.level)단계 재료를 하나 더 골라요." }
                 ?? "보드에서 3~7단계 재료를 골라요.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            HStack(spacing: Theme.Spacing.small) {
                materialWell(firstItem, empty: "첫 번째 재료", tone: firstItem == nil ? .locked : .mint, size: 76)
                materialWell(quote?.inputs.last, empty: "두 번째 재료", tone: quote == nil ? .locked : .mint, size: 76)
            }
            if candidates.isEmpty {
                Text("고를 수 있는 재료가 없어요.")
                    .font(.footnote)
                    .padding(.vertical, Theme.Inset.small)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Theme.Spacing.small) {
                    ForEach(candidates, id: \.self) { position in
                        if case .item(let item) = store.game.board[position] {
                            let selected = quote?.second == position
                            Button {
                                guard acceptsInput else { return }
                                if let first {
                                    quote = store.game.starlightFusionQuote(lens: lens, first: first, second: position)
                                } else {
                                    first = position
                                }
                            } label: {
                                RecipeMaterialCard(title: item.name, height: 48,
                                                   surfaceTone: selected ? .mint : .cream,
                                                   artSize: 43, spacing: 4, inset: 0,
                                                   titleFont: Theme.Typography.compactLabel, titleLineLimit: 2) {
                                    artwork(item.assetName, side: 43)
                                }
                            }
                            .buttonStyle(ClayPressStyle())
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("starlight-input-\(position.column)-\(position.row)")
                        }
                    }
                }
            }
            HStack(spacing: Theme.Spacing.small) {
                let selectedQuote = quote
                let slot = choosingSlot
                BoundedClayAction(actionID: SelectionAction.reset(slot), style: .init(tone: .grey, height: 52),
                                  isCurrent: { acceptsInput && choosingSlot == slot }) {
                    first = nil
                    quote = nil
                } label: {
                    StarlightActionLabel(title: "다시 선택", icon: "arrow.uturn.backward")
                }
                let reviewID = SelectionAction.review(slot, first, selectedQuote?.second, selectedQuote?.inputs ?? [])
                BoundedClayAction(actionID: reviewID, style: .init(tone: .gold, height: 52), isCurrent: {
                    guard let slot, let selectedQuote else { return false }
                    return acceptsInput && choosingSlot == slot && quote == selectedQuote
                        && isCurrent(StartOffer(slot: slot, quote: selectedQuote))
                }) {
                    guard let slot, let selectedQuote else { return }
                    startConfirmation = ClayConfirmation(value: StartOffer(slot: slot, quote: selectedQuote))
                    requestedFocus = .title
                    choosingSlot = nil
                } label: {
                    StarlightActionLabel(title: "융합 확인", icon: "sparkles")
                }
                .disabled(selectedQuote == nil)
            }
        }
    }

    private enum SelectionAction: Hashable {
        case reset(Int?)
        case review(Int?, BoardPosition?, BoardPosition?, [Item])
    }

    private func materialWell(_ item: Item?, empty: String, tone: ClaySurface.Tone,
                              size: CGFloat, isResult: Bool = false) -> some View {
        VStack(spacing: Theme.Spacing.tight) {
            StarlightDisplayBay(asset: item?.assetName, size: size, luminous: isResult, isResult: isResult)
            Text(item?.name ?? empty)
                .font(Theme.Typography.compactLabel)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(5)
        .background { ClaySurface(radius: Theme.Radius.tile, tone: tone, elevation: .low) }
    }

    private func confirmation(_ current: ClayConfirmation<StartOffer>, width: CGFloat) -> some View {
        let offer = current.value
        let quote = offer.quote
        let badgeWidth: CGFloat = 18
        let cardGap: CGFloat = 4
        let tileWidth = max(0, (width - badgeWidth * 2 - cardGap * 4) / 3)
        let artSize = min(108, max(0, tileWidth - 8))
        var confirmStyle = ConsoleModalPlate.actionStyle()
        confirmStyle.height = 48
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: cardGap) {
                confirmationItem(quote.inputs[0], width: tileWidth, artSize: artSize)
                fusionSymbol("plus", width: badgeWidth, artSize: artSize)
                confirmationItem(quote.inputs[1], width: tileWidth, artSize: artSize)
                fusionSymbol("arrow.right", width: badgeWidth, artSize: artSize)
                confirmationItem(quote.output, width: tileWidth, artSize: artSize, isResult: true)
            }
            Text("\(Int(quote.duration / 60))분 · 시작하면 재료 \(quote.inputs.count)개가 소모돼요.")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let notice = finaleReadinessNotice(for: quote) {
                Text(notice)
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ClayConfirmationActions(
                id: current.id, spacing: 8,
                cancelStyle: .init(tone: .grey, height: 48, surfaceTone: .locked,
                                   labelFont: .subheadline.weight(.semibold), labelColor: ConsoleModalPlate.ink),
                confirmStyle: confirmStyle,
                isCurrent: { acceptsInput && startConfirmation?.id == current.id && isCurrent(offer) },
                cancel: {
                    guard acceptsInput, startConfirmation?.id == current.id else { return }
                    first = nil
                    self.quote = nil
                    choosingSlot = offer.slot
                    requestedFocus = nil
                    startConfirmation = nil
                },
                confirm: {
                    guard acceptsInput, startConfirmation?.id == current.id, isCurrent(offer) else { return }
                    let started = store.startStarlightFusion(quote, slot: offer.slot, revision: revision)
                    returnToSlots(offer.slot)
                    message = started ? nil : "재료나 슬롯이 달라졌어요. 다시 골라 주세요."
                }
            ) {
                Text("다시 선택")
            } confirmLabel: {
                Text("융합 시작")
            }
        }
    }

    private func finaleReadinessNotice(for quote: StarlightFusionQuote) -> String? {
        let game = store.game
        guard let finale = game.displayOrders.first(where: \.isFinale) else { return nil }
        let requirements = Dictionary(grouping: finale.items.filter { $0 != .lighthouseEmber }, by: { $0 })
        var remainingBoard = game.board
        remainingBoard[quote.first] = .empty
        remainingBoard[quote.second] = .empty
        let shortages = quote.inputs.compactMap { item -> String? in
            guard let required = requirements[item]?.count,
                  game.board.count(of: item) >= required,
                  remainingBoard.count(of: item) < required else { return nil }
            return item.name
        }
        guard !shortages.isEmpty else { return nil }
        return "융합 후 피날레에 필요한 \(shortages.joined(separator: ", ")) 수량이 부족해요."
    }

    private func confirmationItem(_ item: Item, width: CGFloat, artSize: CGFloat,
                                  isResult: Bool = false) -> some View {
        VStack(spacing: 4) {
            StarlightDisplayBay(asset: item.assetName, size: artSize, luminous: isResult, isResult: isResult)
            Text(item.name)
                .font(.system(size: 12, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(4)
        .frame(width: width)
        .foregroundStyle(isResult ? Color.white : ConsoleModalPlate.ink)
        .background {
            ClaySurface(radius: Theme.Radius.tile,
                        tone: isResult ? .custom(top: ConsoleModalPlate.navy, bottom: ConsoleModalPlate.ink) : .locked,
                        elevation: .low)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isResult ? "결과, \(item.name)" : "재료, \(item.name)")
    }

    private func fusionSymbol(_ name: String, width: CGFloat, artSize: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: width, height: width)
            .background(ConsoleModalPlate.navy, in: Circle())
            .frame(height: artSize + 8)
            .accessibilityHidden(true)
    }

    private func isCurrent(_ offer: StartOffer) -> Bool {
        let game = store.game
        return game.starlightSlots[offer.slot] == nil
            && game.starlightFusionQuote(lens: lens, first: offer.quote.first, second: offer.quote.second) == offer.quote
    }

    private func accelerationOffer(slot: Int, fusion: StarlightFusion, at now: Date) -> Acceleration? {
        let game = store.game
        guard case .special(let source) = game.board[lens], source.kind == .starlightLens,
              game.starlightSlots[slot] == fusion, let cost = fusion.skipCost(at: now) else { return nil }
        return Acceleration(slot: slot, fusion: fusion, cost: cost, balance: game.station.darkMatter)
    }

    private func accelerationMessage(for output: Item) -> String {
        if hasSpaceForClaim {
            return "\(output.name)을 바로 수령할 수 있어요."
        }
        return "융합은 바로 끝나요. 받으려면 판이나 창고에 한 칸을 비워 주세요."
    }

    private func accelerationContent(_ current: ClayConfirmation<Acceleration>, at now: Date) -> some View {
        let offer = current.value
        let latest = accelerationOffer(slot: offer.slot, fusion: offer.fusion, at: now)
        let message = accelerationMessage(for: offer.fusion.output)
        return VStack(spacing: Theme.Spacing.regular) {
            Text(message.replacingOccurrences(of: "한 칸", with: "한\u{00A0}칸"))
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(message)
            ClayConfirmationActions(
                id: current.id, spacing: 8,
                cancelStyle: ConsoleModalPlate.actionStyle(cancel: true),
                confirmStyle: ConsoleModalPlate.actionStyle(),
                isCurrent: {
                    acceptsInput && acceleration?.id == current.id
                        && accelerationOffer(slot: offer.slot, fusion: offer.fusion, at: store.gameplayTime) == offer
                },
                cancel: {
                    guard acceptsInput, acceleration?.id == current.id else { return }
                    returnToSlots(offer.slot)
                },
                confirm: { accelerate(current) }
            ) {
                Text("취소")
            } confirmLabel: {
                Text("다이아 \(offer.cost)개 사용")
                    .monospacedDigit()
            }
        }
        .onChange(of: latest, initial: true) { _, latest in
            guard isCurrentLens, acceleration?.id == current.id else { return }
            refreshAcceleration(offer, latest: latest)
        }
    }

    private func refreshAcceleration(_ offer: Acceleration, latest: Acceleration?) {
        guard let latest else {
            returnToSlots(offer.slot)
            return
        }
        guard latest.balance >= latest.cost else {
            returnToSlots(offer.slot)
            message = "다이아가 부족해요"
            return
        }
        if latest != offer {
            acceleration = ClayConfirmation(value: latest)
        }
    }

    private func accelerate(_ current: ClayConfirmation<Acceleration>) {
        let offer = current.value
        guard acceptsInput, acceleration?.id == current.id else { return }
        let timestamp = store.gameplayTime
        let latest = accelerationOffer(slot: offer.slot, fusion: offer.fusion, at: timestamp)
        guard latest == offer, offer.balance >= offer.cost else {
            refreshAcceleration(offer, latest: latest)
            return
        }
        let skipped = store.skipStarlightFusion(slot: offer.slot, lens: lens, expectedFusion: offer.fusion,
                                                quotedCost: offer.cost, at: timestamp, revision: revision)
        returnToSlots(offer.slot)
        if !skipped { message = "융합 상태가 바뀌었어요" }
    }

    private func artwork(_ asset: String, side: CGFloat) -> some View {
        ItemArt(name: asset).frame(width: side, height: side)
    }
}

struct LighthouseLightingPopup: View {
    let game: MergeGame
    let building: Building
    let close: () -> Void
    let light: () -> Void

    var body: some View {
        LastLightPanel(close: close) { width in
            LastLightIllustration(lit: false, width: width)
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                Text("등대 점등").font(Theme.Typography.featureTitle).accessibilityAddTraits(.isHeader)
                if game.finaleDelivered {
                    Label("피날레 주문 완료", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text("점등 비용").font(.jua(.callout))
                    if let cost = building.cost {
                        HStack(spacing: Theme.Spacing.compact) {
                            CurrencyIcon(currency: .credits, size: 24).accessibilityHidden(true)
                            Text("금화 \(cost.formatted()) · 보유 \(game.station.credits.formatted())")
                        }
                    }
                    HStack(spacing: Theme.Spacing.compact) {
                        ItemArt(name: Item.lighthouseEmber.assetName)
                            .frame(width: 24, height: 24)
                            .accessibilityHidden(true)
                        Text("등대의 불씨 1개 · \(game.hasLighthouseEmber ? "보유" : "부족")")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StarlightAction(title: "등대 점등", icon: "light.beacon.max", tone: .gold, action: light)
                .accessibilityIdentifier("lighthouse-confirm")
                .disabled(!game.canBuild(building))
        }
    }
}

struct LastLightPanel<Content: View>: View {
    var closeLabel = "닫기"
    let close: () -> Void
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        StarlightPanel(title: "라스트 라이트", close: close, showsBoard: false, closeLabel: closeLabel, content: content)
    }
}

struct LastLightIllustration: View {
    let lit: Bool
    let width: CGFloat

    var body: some View {
        let height = width * 0.83
        ZStack {
            Image(decorative: "last-light-background")
                .resizable().scaledToFill()
                .frame(width: width, height: height)
            Image(decorative: "last-light-lighthouse-top-3")
                .resizable().scaledToFit()
                .frame(width: height * 0.56, height: height * 0.56)
                .position(x: width * 0.5, y: height * 0.39)
            if lit {
                RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.60),
                                        Color.orange.opacity(0.46), .clear],
                               center: .center, startRadius: 1, endRadius: 38)
                    .frame(width: 76, height: 76)
                    .position(x: width * 0.5, y: height * 0.23)
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .clipShape(.rect(cornerRadius: 18))
        .accessibilityHidden(true)
    }
}

private struct StarlightPanel<Content: View>: View {
    let title: String
    let close: () -> Void
    var showsBoard = true
    var closeLabel = "닫기"
    var showsClose = true
    var titleFocus: AccessibilityFocusState<Bool>.Binding?
    var fusionConfirmationID: UUID?
    var usesAccelerationConsole = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder let content: (CGFloat) -> Content

    private var usesConsole: Bool { fusionConfirmationID != nil || usesAccelerationConsole }

    var body: some View {
        GeometryReader { proxy in
            let margin = usesConsole ? Theme.Inset.screen : Theme.Inset.popupBody
            let maximumWidth: CGFloat = usesConsole ? 340 : 430
            let panelWidth = min(maximumWidth, max(0, proxy.size.width - 2 * margin))
            let contentWidth = max(0, panelWidth - 2 * Theme.Inset.popupBody)
            VStack(spacing: 0) {
                if let fusionConfirmationID {
                    ConsoleModalTitle(title: title, emblem: "starlight-lens", closeLabel: closeLabel, close: close) { label in
                        if let titleFocus {
                            label.accessibilityFocused(titleFocus)
                        } else {
                            label
                        }
                    }
                    .id(fusionConfirmationID)
                    .padding(.horizontal, Theme.Inset.small)
                    .padding(.top, Theme.Inset.popupBody)
                    .padding(.bottom, 12)
                } else if usesAccelerationConsole {
                    accelerationHeading
                        .padding(.horizontal, Theme.Inset.popupBody)
                        .padding(.top, Theme.Inset.popupBody)
                        .padding(.bottom, Theme.Spacing.regular)
                } else {
                    heading
                        .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum)
                        .padding(.horizontal, showsClose ? Theme.Touch.minimum : 0)
                        .overlay(alignment: .trailing) {
                            if showsClose {
                                CloseButton(label: closeLabel, action: close)
                            }
                        }
                        .padding([.horizontal, .top], Theme.Inset.popupBody)
                        .padding(.bottom, 10)
                }
                ViewThatFits(in: .vertical) {
                    bodyContent(width: contentWidth)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        bodyContent(width: contentWidth)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(width: panelWidth)
            .foregroundStyle(usesConsole ? ConsoleModalPlate.ink : ToyPlanetSurface.ink)
            .background {
                if usesConsole {
                    ConsoleModalPlate()
                } else {
                    ClayPopupSurface(radius: Theme.Radius.framedPopup)
                    RoundedRectangle(cornerRadius: Theme.Radius.framedPopup)
                        .fill(.radialGradient(colors: [Color(red: 1, green: 0.91, blue: 0.65).opacity(0.6), .clear],
                                              center: .topLeading, startRadius: 5, endRadius: 205))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Theme.Inset.small)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background {
            StarlightNightSky()
                .opacity(showsBoard && !reduceTransparency ? 0.73 : 1)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.light)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var accelerationHeading: some View {
        focusedHeading(Text(title).font(.title3.weight(.heavy)))
            .foregroundStyle(MergeConsoleFrame.cream)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Inset.small)
            .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum)
            .background {
                let band = RoundedRectangle(cornerRadius: Theme.Radius.insetCard)
                band.fill(.linearGradient(colors: [ConsoleModalPlate.navy, ConsoleModalPlate.ink],
                                          startPoint: .top, endPoint: .bottom))
                    .overlay { band.strokeBorder(ConsoleModalPlate.metal, lineWidth: 3) }
                    .accessibilityHidden(true)
            }
    }

    private var heading: some View {
        focusedHeading(ClayTitle(title: title, font: .jua(27)))
    }

    @ViewBuilder
    private func focusedHeading<Heading: View>(_ view: Heading) -> some View {
        if let titleFocus {
            view.accessibilityAddTraits(.isHeader).accessibilityFocused(titleFocus)
        } else {
            view
        }
    }

    private func bodyContent(width: CGFloat) -> some View {
        VStack(spacing: 11) { content(width) }
            .padding(.horizontal, Theme.Inset.popupBody)
            .padding(.bottom, Theme.Inset.panel)
    }
}

private struct StarlightNightSky: View {
    var body: some View {
        Canvas { context, size in
            for index in 0..<84 {
                let x = CGFloat((index * 379) % 997) / 997 * size.width
                let y = CGFloat((index * index * 17 + 83) % 991) / 991 * size.height
                let side: CGFloat = index.isMultiple(of: 13) ? 2.4 : 1.1
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: side, height: side)),
                             with: .color(Color(red: 1, green: 0.86, blue: 0.68).opacity(0.54)))
            }
        }
        .background {
            RadialGradient(colors: [Color(red: 0.29, green: 0.19, blue: 0.44),
                                    Color(red: 0.06, green: 0.055, blue: 0.145)],
                           center: .topTrailing, startRadius: 0, endRadius: 620)
        }
        .accessibilityHidden(true)
    }
}

private struct StarlightGlow: View {
    let radius: CGFloat

    var body: some View {
        RadialGradient(colors: [Color(red: 1, green: 0.78, blue: 0.39).opacity(0.74), .clear],
                       center: .center, startRadius: 0, endRadius: radius)
    }
}

private struct StarlightDisplayBay: View {
    let asset: String?
    let size: CGFloat
    var luminous = false
    var isResult = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if luminous {
                StarlightGlow(radius: size * 0.58)
            } else {
                RadialGradient(colors: [.white, .clear], center: .center, startRadius: 0, endRadius: size * 0.58)
            }
            if !isResult {
                Ellipse()
                    .fill(.linearGradient(colors: [.white, Color(red: 0.93, green: 0.79, blue: 0.69)],
                                          startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.86, height: size * 0.19)
                    .shadow(color: ToyPlanetSurface.ink.opacity(0.20), radius: 2, y: 2)
            }
            if let asset {
                if isResult && asset == "starlight-1" {
                    dustCloseUp
                } else {
                    ItemArt(name: asset)
                        .frame(width: size * 0.91, height: size * 0.91)
                        .shadow(color: ToyPlanetSurface.ink.opacity(0.22), radius: 4, y: 3)
                        .padding(.bottom, Theme.Inset.chip)
                }
            } else {
                Image(systemName: "plus")
                    .font(.system(size: size * 0.31, weight: .semibold))
                    .frame(height: size * 0.74)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: size)
        .accessibilityHidden(true)
    }

    private var dustCloseUp: some View {
        // The 240-pixel source includes transparent space above the dust and its sparks.
        let scale = max(0, size - 17) / 110
        return Image(decorative: "starlight-1")
            .resizable().scaledToFit()
            .frame(width: 240 * scale, height: 240 * scale)
            .offset(y: -43 * scale)
            .frame(width: 110 * scale, height: 104 * scale)
            .clipped()
            .frame(height: size)
    }
}

struct StarlightAction: View {
    let title: String
    var icon: String? = nil
    let tone: ClayActionStyle.Tone
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            StarlightActionLabel(title: title, icon: icon)
        }
        .buttonStyle(ClayActionStyle(tone: tone, height: 52))
    }
}

private struct StarlightActionLabel: View {
    let title: String
    var icon: String? = nil

    var body: some View {
        VStack(spacing: Theme.Spacing.hairline) {
            if let icon { Image(systemName: icon).accessibilityHidden(true) }
            Text(title).font(.jua(.callout))
        }
        .frame(maxWidth: .infinity)
    }
}
