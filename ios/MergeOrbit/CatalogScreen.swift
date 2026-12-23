import SwiftUI
import MergeOrbitCore
import UIKit

struct CatalogPendingDot: View {
    var body: some View {
        Circle()
            .fill(
                LinearGradient(stops: [
                    .init(color: Color(red: 1, green: 124 / 255, blue: 112 / 255), location: 0),
                    .init(color: Color(red: 239 / 255, green: 64 / 255, blue: 81 / 255), location: 0.49),
                    .init(color: Color(red: 186 / 255, green: 35 / 255, blue: 60 / 255), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                Circle().strokeBorder(Color(red: 1, green: 243 / 255, blue: 223 / 255), lineWidth: 0.8)
            }
            .overlay {
                Ellipse()
                    .fill(Color(red: 1, green: 239 / 255, blue: 220 / 255).opacity(0.90))
                    .frame(width: 3.05, height: 1.55)
                    .rotationEffect(.degrees(-21))
                    .offset(x: -1.3, y: -2.75)
            }
            .frame(width: 10, height: 10)
            .shadow(color: Color(red: 99 / 255, green: 32 / 255, blue: 52 / 255).opacity(0.31),
                    radius: 1, y: 0.65)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct CatalogScreen: View {
    let store: GameStore
    var onNormalClose: (() -> Void)? = nil

    private struct Session: Equatable {
        let id = UUID()
        let revision: Int
    }

    private struct ScrollRequest: Equatable {
        let id = UUID()
        let target: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focus: String?
    @State private var session: Session?
    @State private var selected: String?
    @State private var scrollRequest: ScrollRequest?
    @State private var showsFooter = false
    @State private var measuredHeight: CGFloat?
    @State private var claimAvailableAfter: ContinuousClock.Instant?
    @State private var claimMessage: String?

    private static let titleID = "catalog-title"

    var body: some View {
        let visibleSession = session
        let revision = store.restoreRevision
        GeometryReader { geometry in
            let compact = geometry.size.width < 350
            let panelWidth = min(390, max(0, geometry.size.width - 32))
            let book = store.game.catalogCollection
            let showCompletion = book.offers[CatalogRewardOffer.completionID] != nil
                || selected == CatalogRewardOffer.completionID
            let ids = book.items.map(\.id) + (showCompletion ? [CatalogRewardOffer.completionID] : [])

            VStack(spacing: 10) {
                header(session: visibleSession)
                Text("수집 \(book.items.count) / \(CatalogDiscovery.entries.count)")
                    .font(.jua(.subheadline))
                    .accessibilityLabel("전체 \(CatalogDiscovery.entries.count)종 중 \(book.items.count)종 발견")
                bodyGrid(book: book, showCompletion: showCompletion, compact: compact, session: visibleSession)
                if showsFooter, let visibleSession {
                    footer(book: book, orderedIDs: ids, session: visibleSession)
                }
            }
            .padding(14)
            .frame(width: panelWidth)
            .frame(maxHeight: max(0, geometry.size.height - 32))
            .background { ClayPopupSurface(radius: 30) }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ModalBackdrop() }
            .onAppear {
                guard session == nil, revision == store.restoreRevision else { return }
                session = Session(revision: revision)
                showsFooter = book.hasPending
                if let first = ids.first(where: { book.offers[$0] != nil }) { select(first) }
                else { focus = Self.titleID }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .presentationBackground(.clear)
        .preferredColorScheme(.light)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close(visibleSession) }
        .onKeyPress(.escape) {
            close(visibleSession)
            return .handled
        }
        .onChange(of: store.restoreRevision) {
            invalidateSession()
            dismiss()
        }
        .onDisappear(perform: invalidateSession)
    }

    private func header(session: Session?) -> some View {
        ClayPopupHeader(spacing: Theme.Spacing.small, pushesClose: false,
                        close: CloseButton(label: "도감 닫기", size: .standard,
                                           tone: .custom(top: Color(red: 1, green: 0.65, blue: 0.71),
                                                         bottom: Color(red: 0.97, green: 0.39, blue: 0.52)),
                                           tint: .white, action: { close(session) })) {
            Color.clear.frame(width: Theme.Touch.minimum, height: Theme.Touch.minimum)
                .accessibilityHidden(true)
            Text("도감")
                .font(.jua(.title2))
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: Self.titleID)
        }
    }

    private func bodyGrid(book: CatalogCollection, showCompletion: Bool, compact: Bool, session: Session?) -> some View {
        let request = scrollRequest
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    if book.items.isEmpty {
                        Text("아직 발견한 아이템이 없어요")
                            .font(.jua(.callout))
                            .padding(.vertical, 24)
                    } else {
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: compact ? 3 : 4)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(book.items) { item in
                                tile(id: item.id, name: item.name, art: item.artKey,
                                     pending: book.offers[item.id] != nil, artSize: compact ? 72 : 78, session: session)
                            }
                        }
                    }
                    if showCompletion {
                        tile(id: CatalogRewardOffer.completionID, name: "기존 총완성 보상",
                             art: "toy-planet-hud-bolt",
                             pending: book.offers[CatalogRewardOffer.completionID] != nil, artSize: 42, session: session)
                    }
                }
                .padding(.vertical, 4)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { measuredHeight = $0 }
            }
            .frame(maxHeight: measuredHeight ?? .infinity)
            .scrollBounceBehavior(.basedOnSize)
            .task(id: request) {
                guard let request, canMove(request, in: session) else { return }
                await Task.yield()
                guard canMove(request, in: session) else { return }
                if reduceMotion { reader.scrollTo(request.target, anchor: .center) }
                else {
                    withAnimation(.easeOut(duration: 0.18)) {
                        reader.scrollTo(request.target, anchor: .center)
                    }
                    try? await Task.sleep(for: .milliseconds(180))
                }
                guard canMove(request, in: session) else { return }
                focus = request.target
            }
        }
    }

    private func tile(id: String, name: String, art: String, pending: Bool, artSize: CGFloat,
                      session: Session?) -> some View {
        Button {
            guard isCurrent(session) else { return }
            scrollRequest = nil
            selected = id
            claimMessage = nil
        } label: {
            VStack(spacing: 4) {
                ItemArt(name: art)
                    .frame(height: artSize)
                    .accessibilityHidden(true)
                Text(name)
                    .font(.jua(.subheadline))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum)
            .padding(.vertical, 3)
            .background {
                if id == selected {
                    RoundedRectangle(cornerRadius: 12).fill(ToyPlanetPanels.lavender.opacity(0.67))
                }
            }
            .overlay(alignment: .topTrailing) {
                if pending { CatalogPendingDot().padding(3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pending ? "\(name), 받을 보상 있음" : name)
        .accessibilityAddTraits(id == selected ? .isSelected : [])
        .accessibilityFocused($focus, equals: id)
        .id(id)
    }

    private func footer(book: CatalogCollection, orderedIDs: [String], session: Session) -> some View {
        VStack(spacing: 4) {
            if let selected, let offer = book.offers[selected] {
                BoundedButton(actionID: offer,
                              style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, expands: false),
                              isCurrent: { isCurrent(session) && selected == self.selected },
                              requiresSingleContact: true, action: {
                    claim(offer, session: session, orderedIDs: orderedIDs)
                }) {
                    HStack(spacing: 7) {
                        if offer.amount.energy > 0 {
                            EnergyIcon(size: 19).accessibilityHidden(true)
                            Text("+\(offer.amount.energy)")
                        }
                        if offer.amount.gold > 0 {
                            Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit()
                                .frame(width: 19, height: 19)
                            Text("+\(offer.amount.gold)")
                        }
                        Text("받기")
                    }
                    .font(.jua(.body))
                    .fixedSize(horizontal: true, vertical: false)
                }
                .accessibilityLabel("\(book.items.first(where: { $0.id == selected })?.name ?? "기존 총완성") 보상 받기")
                .accessibilityValue("에너지 \(offer.amount.energy), 금화 \(offer.amount.gold)")
                .accessibilityIdentifier("catalog-claim")
                .id(session.id)
            }
            if let claimMessage {
                Text(claimMessage).font(.footnote)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 48)
    }

    private func select(_ id: String) {
        claimMessage = nil
        selected = id
        focus = nil
        scrollRequest = ScrollRequest(target: id)
    }

    private func claim(_ offer: CatalogRewardOffer, session: Session, orderedIDs: [String]) {
        let now = ContinuousClock().now
        guard isCurrent(session), selected == offer.id,
              scenePhase == .active, UIApplication.shared.applicationState == .active,
              claimAvailableAfter.map({ now >= $0 }) ?? true else { return }

        switch store.claimCatalogReward(offer, revision: session.revision) {
        case .claimed(let amount):
            claimAvailableAfter = now + .milliseconds(450)
            claimMessage = nil
            AccessibilityNotification.Announcement("에너지 \(amount.energy)개, 금화 \(amount.gold)개 받았어요").post()
            let remaining = store.game.catalogCollection.offers
            let after = orderedIDs.firstIndex(of: offer.id).map { orderedIDs.suffix(from: orderedIDs.index(after: $0)) }
            if let next = after?.first(where: { remaining[$0] != nil })
                        ?? orderedIDs.first(where: { remaining[$0] != nil }) {
                select(next)
            } else {
                scrollRequest = nil
                focus = offer.id
            }
        case .wouldExceedEnergyCapacity:
            claimMessage = "에너지를 사용해 받을 공간을 확보해요."
        case .wouldExceedGoldCapacity:
            claimMessage = "금화를 사용해 받을 공간을 확보해요."
        case .unavailable:
            break
        }
    }

    private func isCurrent(_ candidate: Session?) -> Bool {
        guard let candidate else { return false }
        return candidate == session && candidate.revision == store.restoreRevision
    }

    private func canMove(_ request: ScrollRequest, in session: Session?) -> Bool {
        !Task.isCancelled && isCurrent(session) && request == scrollRequest && request.target == selected
    }

    private func invalidateSession() {
        session = nil
        scrollRequest = nil
        selected = nil
        focus = nil
        showsFooter = false
        claimAvailableAfter = nil
        claimMessage = nil
    }

    private func close(_ candidate: Session?) {
        guard isCurrent(candidate) else { return }
        invalidateSession()
        onNormalClose?()
        dismiss()
    }
}
