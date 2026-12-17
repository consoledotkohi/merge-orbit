import SwiftUI
import MergeOrbitCore

struct StarlightLensPopup: View {
    let store: GameStore
    let lens: BoardPosition
    let close: () -> Void

    @State private var choosingSlot: Int?
    @State private var first: BoardPosition?
    @State private var confirmationSlot: Int?
    @State private var quote: StarlightFusionQuote?
    @State private var message: String?
    @State private var acceleration: Acceleration?

    private struct Acceleration {
        let slot: Int
        let fusion: StarlightFusion
        let cost: Int
    }

    var body: some View {
        StarlightPanel(title: panelTitle, close: dismiss) { width in
            if choosingSlot != nil {
                materials
            } else if let quote {
                confirmation(quote, width: width)
            } else {
                lensSummary
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(store.game.starlightSlots.indices, id: \.self) { index in
                            slot(index, at: clock.date)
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
        .alert("융합을 가속할까요?", isPresented: Binding(
            get: { acceleration != nil },
            set: { if !$0 { acceleration = nil } }
        ), presenting: acceleration) { offer in
            Button("다이아 \(offer.cost)개 사용") { accelerate(offer) }
            Button("취소", role: .cancel) {}
        } message: { offer in
            Text("\(offer.fusion.output.name)을 바로 수령할 수 있어요.")
        }
    }

    private var panelTitle: String {
        if choosingSlot != nil { return "재료 선택" }
        return quote == nil ? "별빛 렌즈" : "별빛 융합"
    }

    private func dismiss() {
        if choosingSlot != nil || quote != nil {
            choosingSlot = nil
            confirmationSlot = nil
            first = nil
            quote = nil
        } else {
            close()
        }
    }

    private var lensSummary: some View {
        HStack(spacing: 12) {
            artwork("starlight-lens", side: 86)
                .background { StarlightGlow(radius: 57) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("별빛 융합").font(.jua(23))
                Text("서로 다른 계열의 같은 단계\n재료를 골라 주세요.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private func slot(_ index: Int, at now: Date) -> some View {
        let fusion = store.game.starlightSlots[index]
        let remaining = fusion?.remaining(at: now) ?? 0
        let ready = fusion != nil && remaining <= 0
        let title: LocalizedStringKey = fusion == nil ? "재료 선택" : ready ? "수령" : "가속"
        return VStack(spacing: 7) {
            Text(fusion == nil ? "빈 슬롯" : ready ? "완료" : "융합 중")
                .font(.jua(16))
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
                actionID: SlotAction(readyAt: fusion?.readyAt, ready: ready),
                style: ClayActionStyle(tone: .action, height: 44, surfaceTone: fusion == nil ? .cream : .mint)
            ) {
                message = nil
                if let fusion {
                    if ready {
                        switch store.claimStarlightFusion(slot: index, lens: lens) {
                        case .full: message = "보드가 꽉 찼어요"
                        case .storage: message = "창고에 보관했어요"
                        case .board: message = "\(fusion.output.name) 수령 완료"
                        case .waiting, .unavailable: break
                        }
                    } else if let cost = fusion.skipCost(at: .now) {
                        acceleration = Acceleration(slot: index, fusion: fusion, cost: cost)
                    }
                } else {
                    first = nil
                    quote = nil
                    choosingSlot = index
                }
            } label: {
                Text(title)
            }
            .accessibilityIdentifier("starlight-slot-\(index)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: 16, tone: fusion == nil ? .gold : ready ? .mint : .violet) }
    }

    private struct SlotAction: Hashable {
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
        VStack(spacing: 12) {
            Text(firstItem.map { "다른 계열의 \($0.level)단계 재료를 하나 더 골라요." }
                 ?? "보드에서 3~7단계 재료를 골라요.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                materialWell(firstItem, empty: "첫 번째 재료", tone: firstItem == nil ? .locked : .mint, size: 76)
                materialWell(quote?.inputs.last, empty: "두 번째 재료", tone: quote == nil ? .locked : .mint, size: 76)
            }
            if candidates.isEmpty {
                Text("고를 수 있는 재료가 없어요.")
                    .font(.footnote)
                    .padding(.vertical, 8)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(candidates, id: \.self) { position in
                        if case .item(let item) = store.game.board[position] {
                            let selected = quote?.second == position
                            Button {
                                if let first {
                                    quote = store.game.starlightFusionQuote(lens: lens, first: first, second: position)
                                } else {
                                    first = position
                                }
                            } label: {
                                RecipeMaterialCard(title: item.name, height: 48,
                                                   surfaceTone: selected ? .mint : .cream,
                                                   artSize: 43, spacing: 4, inset: 0,
                                                   titleFont: .jua(14), titleLineLimit: 2) {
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
            HStack(spacing: 8) {
                StarlightAction(title: "다시 선택", icon: "arrow.uturn.backward", tone: .grey) {
                    first = nil
                    quote = nil
                }
                StarlightAction(title: "융합 확인", icon: "sparkles", tone: .gold) {
                    confirmationSlot = choosingSlot
                    choosingSlot = nil
                }
                .disabled(quote == nil)
            }
        }
    }

    private func materialWell(_ item: Item?, empty: String, tone: ClaySurface.Tone,
                              size: CGFloat, isResult: Bool = false) -> some View {
        VStack(spacing: 4) {
            StarlightDisplayBay(asset: item?.assetName, size: size, luminous: isResult, isResult: isResult)
            Text(item?.name ?? empty)
                .font(.jua(14))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(5)
        .background { ClaySurface(radius: 14, tone: tone, elevation: .low) }
    }

    private func confirmation(_ quote: StarlightFusionQuote, width: CGFloat) -> some View {
        let size = min(105, (width - 68) / 3)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 4) {
                materialWell(quote.inputs[0], empty: "", tone: .cream, size: size)
                fusionSymbol("plus", height: size)
                materialWell(quote.inputs[1], empty: "", tone: .cream, size: size)
                fusionSymbol("arrow.right", height: size)
                materialWell(quote.output, empty: "", tone: .gold, size: size, isResult: true)
            }
            Text("\(Int(quote.duration / 60))분 · 시작하면 재료 2개가 소모돼요.")
                .font(.footnote)
            HStack(spacing: 8) {
                StarlightAction(title: "다시 선택", tone: .grey) {
                    first = nil
                    self.quote = nil
                    choosingSlot = confirmationSlot
                }
                StarlightAction(title: "융합 시작", icon: "sparkles", tone: .gold) {
                    if let confirmationSlot, store.startStarlightFusion(quote, slot: confirmationSlot) {
                        message = nil
                    } else {
                        message = "재료나 슬롯이 달라졌어요. 다시 골라 주세요."
                    }
                    first = nil
                    self.quote = nil
                    confirmationSlot = nil
                }
            }
        }
    }

    private func fusionSymbol(_ name: String, height: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: 11, weight: .bold))
            .frame(width: 12, height: height)
            .accessibilityHidden(true)
    }

    private func accelerate(_ offer: Acceleration) {
        guard store.game.starlightSlots[offer.slot] == offer.fusion else { return }
        if !store.skipStarlightFusion(slot: offer.slot, lens: lens, maxCost: offer.cost) {
            message = store.game.station.darkMatter < offer.cost ? "다이아가 부족해요" : "융합 상태가 바뀌었어요"
        }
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
            VStack(alignment: .leading, spacing: 8) {
                Text("등대 점등").font(.jua(26)).accessibilityAddTraits(.isHeader)
                if game.finaleDelivered {
                    Label("피날레 주문 완료", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("점등 비용").font(.jua(16))
                    if let cost = building.cost {
                        HStack(spacing: 6) {
                            CurrencyIcon(currency: .credits, size: 24).accessibilityHidden(true)
                            Text("금화 \(cost.formatted()) · 보유 \(game.station.credits.formatted())")
                        }
                    }
                    HStack(spacing: 6) {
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { proxy in
            let panelWidth = min(430, max(0, proxy.size.width - 28))
            let contentWidth = max(0, panelWidth - 26)
            VStack(spacing: 0) {
                ClayTitle(title: title, font: .jua(27))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 44)
                    .overlay(alignment: .trailing) { CloseButton(label: closeLabel, action: close) }
                    .padding([.horizontal, .top], 13)
                    .padding(.bottom, 10)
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
            .foregroundStyle(ToyPlanetSurface.ink)
            .background {
                ClayPopupSurface(radius: 26)
                RoundedRectangle(cornerRadius: 26)
                    .fill(.radialGradient(colors: [Color(red: 1, green: 0.91, blue: 0.65).opacity(0.6), .clear],
                                          center: .topLeading, startRadius: 5, endRadius: 205))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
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

    private func bodyContent(width: CGFloat) -> some View {
        VStack(spacing: 11) { content(width) }
            .padding(.horizontal, 13)
            .padding(.bottom, 16)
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
                        .padding(.bottom, 4)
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
            VStack(spacing: 2) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(title).font(.jua(16))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ClayActionStyle(tone: tone, height: 52))
    }
}
