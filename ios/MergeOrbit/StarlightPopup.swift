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
        StarlightPanel(title: choosingSlot == nil ? "별빛 렌즈" : "재료 선택", close: dismiss) {
            if choosingSlot != nil {
                materials
            } else {
                lensSummary
                TimelineView(.periodic(from: .now, by: 1)) { clock in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(store.game.starlightSlots.indices, id: \.self) { index in
                            slot(index, at: clock.date)
                        }
                    }
                }
                if let quote {
                    confirmation(quote)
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

    private func dismiss() {
        if choosingSlot != nil {
            choosingSlot = nil
            first = nil
            quote = nil
        } else {
            close()
        }
    }

    private var lensSummary: some View {
        HStack(spacing: 12) {
            artwork("starlight-lens", side: 76)
            VStack(alignment: .leading, spacing: 4) {
                Text("별빛 융합").font(.jua(23))
                Text("서로 다른 계열의 같은 단계\n재료를 골라 주세요.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .clayCard(tone: .cushion)
    }

    private func slot(_ index: Int, at now: Date) -> some View {
        let fusion = store.game.starlightSlots[index]
        let remaining = fusion?.remaining(at: now) ?? 0
        let ready = fusion != nil && remaining <= 0
        return VStack(spacing: 7) {
            Text(fusion == nil ? "빈 슬롯" : ready ? "완료" : "융합 중")
                .font(.jua(16))
            if let fusion {
                artwork(fusion.output.assetName, side: 50)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "plus")
                    .frame(width: 50, height: 50)
                    .background(.white.opacity(0.4), in: Circle())
                    .accessibilityHidden(true)
            }
            Text(slotDetail(fusion, remaining: remaining))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityLabel(fusion.map { remaining > 0 ? "\($0.output.name), \(slotDetail($0, remaining: remaining))" : $0.output.name } ?? "재료 2개")
            if let fusion, !ready {
                ProgressView(value: 1 - remaining / fusion.duration)
                    .tint(ToyPlanetSurface.ink)
                    .accessibilityLabel("융합 진행")
            } else {
                Color.clear.frame(height: 4).accessibilityHidden(true)
            }
            Button(fusion == nil ? "재료 선택" : ready ? "수령" : "가속") {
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
            }
            .buttonStyle(ClayActionStyle(tone: .action, height: 44))
            .accessibilityIdentifier("starlight-slot-\(index)")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background { ClaySurface(radius: 16, tone: fusion == nil ? .gold : ready ? .mint : .violet) }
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
                materialWell(firstItem, empty: "첫 번째 재료", tone: firstItem == nil ? .locked : .mint)
                materialWell(quote?.inputs.last, empty: "두 번째 재료", tone: quote == nil ? .locked : .mint)
            }
            if candidates.isEmpty {
                Text("고를 수 있는 재료가 없어요.")
                    .font(.footnote)
                    .padding(.vertical, 8)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(candidates, id: \.self) { position in
                        if case .item(let item) = store.game.board[position] {
                            Button {
                                if let first {
                                    quote = store.game.starlightFusionQuote(lens: lens, first: first, second: position)
                                } else {
                                    first = position
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    artwork(item.assetName, side: 37).accessibilityHidden(true)
                                    Text(item.name).font(.jua(14)).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background { ClaySurface(radius: 14, tone: .cushion, elevation: .low) }
                            }
                            .buttonStyle(ClayPressStyle())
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

    private func materialWell(_ item: Item?, empty: String, tone: ClaySurface.Tone) -> some View {
        VStack(spacing: 5) {
            if let item {
                artwork(item.assetName, side: 48).accessibilityHidden(true)
            } else {
                Image(systemName: "plus").frame(height: 48).accessibilityHidden(true)
            }
            Text(item?.name ?? empty).font(.jua(14))
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background { ClaySurface(radius: 15, tone: tone, elevation: .low) }
    }

    private func confirmation(_ quote: StarlightFusionQuote) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("융합 시작").font(.jua(22))
            HStack(spacing: 3) {
                materialWell(quote.inputs[0], empty: "", tone: .cushion)
                Image(systemName: "plus").accessibilityHidden(true)
                materialWell(quote.inputs[1], empty: "", tone: .cushion)
                Image(systemName: "arrow.right").accessibilityHidden(true)
                materialWell(quote.output, empty: "", tone: .gold)
            }
            Text("\(Int(quote.duration / 60))분 · 시작하면 재료 2개가 소모돼요.")
                .font(.footnote)
            HStack(spacing: 8) {
                StarlightAction(title: "다시 선택", icon: "arrow.uturn.backward", tone: .grey) {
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
        .clayCard(tone: .cushion)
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
        StarlightPanel(title: "라스트 라이트", close: close) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                Image(decorative: "last-light-background")
                    .resizable().scaledToFill()
                    .frame(width: width, height: height)
                    .overlay {
                        Image(decorative: "last-light-lighthouse-top-3")
                            .resizable().scaledToFit()
                            .frame(height: height * 0.55)
                            .position(x: width / 2, y: height * 0.36)
                    }
                    .clipped()
            }
            .aspectRatio(1.12, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 16))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("등대 점등").font(.jua(27))
                Label("피날레 주문 납품 완료", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Text("등대에 불을 밝혀 새 항로를 찾아요.").font(.subheadline)
                if let cost = building.cost {
                    HStack(spacing: 6) {
                        CurrencyAmount(currency: .credits, amount: cost, iconSize: 22)
                            .font(.headline)
                        Text("· 보유 \(game.station.credits.formatted())")
                            .font(.footnote)
                    }
                    .accessibilityElement(children: .combine)
                }
                HStack(spacing: 6) {
                    ItemArt(name: "starlight-5").frame(width: 27, height: 27).accessibilityHidden(true)
                    Text("등대의 불씨 1개 · \(game.hasLighthouseEmber ? "보유" : "부족")").font(.footnote.bold())
                }
                StarlightAction(title: "등대 점등", icon: "light.beacon.max", tone: .gold, action: light)
                    .disabled(!game.canBuild(building))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct StarlightPanel<Content: View>: View {
    let title: String
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                Text(title)
                    .font(.jua(27))
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(alignment: .trailing) { CloseButton(action: close) }
                    .padding([.horizontal, .top], 14)
                    .padding(.bottom, 10)
                ViewThatFits(in: .vertical) {
                    bodyContent
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        bodyContent
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(maxWidth: 430)
            .foregroundStyle(ToyPlanetSurface.ink)
            .background { ClaySurface(radius: 28) }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background { Color.black.opacity(0.40).ignoresSafeArea() }
        .preferredColorScheme(.light)
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        .accessibilityAction(.escape, close)
    }

    private var bodyContent: some View {
        VStack(spacing: 14, content: content)
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
    }
}

private struct StarlightAction: View {
    let title: String
    let icon: String
    let tone: ClayActionStyle.Tone
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).accessibilityHidden(true)
                Text(title).font(.jua(16))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ClayActionStyle(tone: tone, height: 52))
    }
}
