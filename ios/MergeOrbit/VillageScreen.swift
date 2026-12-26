import SwiftUI
import MergeOrbitCore
import UIKit

private let penguinMarketID = 25

/** S2 마을 화면 */
struct VillageScreen: View {
    let store: GameStore
    let onFirstDockingRepair: (Int?) -> Void
    let onClose: () -> Void
    private struct Reading: Identifiable {
        let id = UUID()
        let revision: Int
        let building: Int?
    }

    @State private var reading: Reading?
    @State private var readingOrigin: Reading?
    @State private var canReturnToRestoredVillage = false
    @State private var restoredClueFocusRevision: Int?
    @AccessibilityFocusState(for: .voiceOver) private var clueFocus: Int?
    private struct WarpPresentation: Identifiable {
        let id = UUID()
        let revision: Int
        var isClosing = false
        var destination: Int?
    }

    private struct WarpHeaderFocus: Equatable {
        let id = UUID()
        let revision: Int
    }

    @State private var warpPresentation: WarpPresentation?
    @State private var warpHeaderFocus: WarpHeaderFocus?
    @State private var visitingChapter: Int?
    @State private var shopTab: ShopScreen.Tab = .cosmetic
    @State private var showsShop = false
    @State private var shopOriginRevision: Int?
    @AccessibilityFocusState(for: .voiceOver) private var shopFocused: Bool
    @State private var showsPenguinMarket = false
    @State private var notice: BuildNotice?
    @State private var affinityFocusReturn: Int?
    @Environment(\.villageAffinityEntryRevision) private var affinityEntryRevision
    @State private var dockingGuest: GuestSpecies?
    @State private var dockingGuide: DockingGuide?
    @State private var showsArrivalLine = false
    @State private var pendingDockingGuest: GuestSpecies?
    @State private var dockingOrderReveal: DockingOrderReveal?
    @State private var selectedBuildingID: Int?
    @Namespace private var mapCoordinateSpace
    @State private var mapCardFrame: MapCardFrame?
    @State private var buildingPulse = 0
    @AccessibilityFocusState(for: .voiceOver) private var menuFocus: VillageNavigationBar.Item?
    @AccessibilityFocusState(for: .voiceOver) private var energyFocus: CooldownFocus?
    @AccessibilityFocusState(for: .voiceOver) private var creditsFocus: CreditsFocus?
    @AccessibilityFocusState(for: .voiceOver) private var diamondsFocus: ShopEntryFocus?
    @State private var refillSession: UUID?
    @State private var balanceOrigin: ShopScreen.Tab?
    @State private var showsCatalog = false
    @State private var catalogOriginRevision: Int?
    @State private var catalogClosedNormally = false
    @State private var showsProfile = false
    @State private var showsGuests = false
    @AccessibilityFocusState(for: .voiceOver) private var profileFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var guestsFocused: Bool
    @State private var showsWardrobe = false
    @State private var lightingQuote: LightingQuote?
    @State private var cameraMode = CameraMode.automatic
    @State private var cameraTransition = 0
    @State private var cameraGesture: RestorationCamera?
    @State private var celebration: VillageCelebrationKind?
    @State private var firstArrival: FirstArrival?

    private struct FirstArrival: Equatable {
        let chapter: Int
        let revision: Int
    }
    @State private var completedVillage: CompletedVillage?
    @State private var isLeaving = false
    @AccessibilityFocusState private var focusesBuildingCard: Bool
    @AccessibilityFocusState private var focusedSite: Int?
    @AccessibilityFocusState(for: .voiceOver) private var focusesWarpHeader: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced

    private static let dockingGateID = 11
    private static let hyperlinkBranchID = 46
    // Bright turbine hub in the approved 1024 × 1536 completed Nebula portrait.
    private static let nebulaFootlight = CGRect(x: 484.0 / 1024, y: 1064.0 / 1536,
                                              width: 49.0 / 1024, height: 50.0 / 1536)
    private struct CompletedVillage {
        let chapter: Int
        let total: Int
        let buildings: [Building]
    }

    private struct LightingQuote: Identifiable {
        let building: Building
        let revision: Int
        let id = UUID()
    }

    private enum DockingGuide {
        case arriving
        case arrived
    }

    private enum CameraMode {
        case automatic
        case manual(RestorationCamera)
    }


    private static let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]

    var body: some View {
        GeometryReader { proxy in
            village(size: proxy.size, safeArea: proxy.safeAreaInsets)
        }
        .dynamicTypeSize(MergeOrbitApp.gameTextSize)
    }

    private func village(size: CGSize, safeArea: EdgeInsets) -> some View {
        let warpEntryRevision = store.restoreRevision
        let isWarpEntryCurrent = {
            warpEntryRevision == store.restoreRevision && acceptsNavigationButtons
        }
        let game = store.game
        let affinityPresentation = villageAffinityPresentation
        let affinityFocusRevision = acceptsNavigationButtons ? affinityFocusReturn : nil
        let clueFocusRevision = restoredClueFocusRevision
        let headerFocus = acceptsNavigationButtons && shopOriginRevision == nil ? warpHeaderFocus : nil
        let epilogue = store.cutscene.flatMap { $0.id == "ch7" ? $0 : nil }
        let revisitedBuildings = visitingChapter.flatMap { game.revisitBuildings(in: $0) }
        let chapter = completedVillage?.chapter ?? (revisitedBuildings == nil ? game.chapter : visitingChapter ?? game.chapter)
        let buildings = completedVillage?.buildings ?? revisitedBuildings ?? game.buildings
        let isRevisiting = revisitedBuildings != nil
        let done = completedVillage?.total ?? buildings.reduce(0) { $0 + $1.stage }
        let total = completedVillage?.total ?? buildings.reduce(0) { $0 + $1.maxStage }
        let isComplete = completedVillage != nil || (!buildings.isEmpty && buildings.allSatisfy(\.isComplete))
        let arrivalCandidate = !isRevisiting && !isComplete && done == 0 && acceptsNavigation
            ? FirstArrival(chapter: chapter, revision: store.restoreRevision) : nil
        let art = RestorationVillageArt.scene(chapter: chapter)
        let selectedSite = art?.sites.first(where: { $0.id == selectedBuildingID })
        let dockingRevision = store.restoreRevision
        let walkingSite = dockingGuest == nil ? selectedSite : art?.sites.first(where: { $0.id == Self.dockingGateID })
        let bottom: CGFloat = 10
        let screenHeight = size.height + safeArea.top + safeArea.bottom
        let short = screenHeight <= 730
        let headerSpacing: CGFloat = short ? 21 : max(12, size.height * 0.075 - 8)
        let headerHeight = 4 + size.width * 0.15 + 56 + headerSpacing
        let navigation = VillageNavigationBar.Layout(screen: size)
        let controlsTop = navigation.top - Theme.Spacing.small
        // The sheet sits above the navigation tiles, measured from the full display.
        let cardBottom = min(controlsTop, screenHeight * 0.83 - safeArea.top)
        let viewport = CGRect(x: 0, y: headerHeight, width: size.width,
                              height: max(1, controlsTop - headerHeight))
        let selectionBounds = CGRect(x: 0, y: headerHeight, width: size.width,
                                     height: max(0, size.height - headerHeight - bottom))
        let cardBuilding = selectedSite.flatMap { site in buildings.first { $0.id == site.id } }
        let needsEmber = cardBuilding.map { building in
            !isRevisiting && building.isUnlocked && building.requiresLighthouseEmber
                && game.finaleDelivered && !game.hasLighthouseEmber
                && building.cost.map { game.station.credits >= $0 } == true
        } == true && celebration == nil && notice == nil && cameraGesture == nil
        let showsCard = cameraGesture == nil && cardBuilding != nil && !needsEmber
        let measuredCard = mapCardFrame.flatMap { measurement in
            showsCard && measurement.id == cardBuilding?.id && measurement.size == size
                && measurement.revision == dockingRevision ? measurement.bounds : nil
        }
        let cardIsReady = !showsCard || measuredCard != nil
        let targets = restorationTargets(buildings)
        let islandWidth = size.width * (short ? 1.13 : 1.2)
        let islandHeight = islandWidth * 320 / 390
        let baseFrame = CGRect(x: (size.width - islandWidth) / 2,
                               y: viewport.midY - islandHeight * 0.5 + (short ? 0 : 8), width: islandWidth, height: islandHeight)
        let restingCamera = villageCamera(automatic: .overview, overviewOnly: false).bounded(in: baseFrame)
        let camera = cameraGesture ?? restingCamera
        let sceneSpace = mapCoordinateSpace
        // Use the island framing until the measured sheet would cover the selected site.
        let frame: CGRect = {
            guard showsCard, let selectedSite else { return camera.frame(for: baseFrame) }
            let cardTop = measuredCard?.minY ?? cardBottom - min(short ? 221 : 277, viewport.height * 0.6)
            let targetY = baseFrame.minY + selectedSite.center.y / 320 * islandHeight
            let clearance = max(44, islandHeight * 0.13)
            let preferred = -islandHeight * (short ? 0.08 : 0.14)
            let shift = min(0, max(viewport.minY + clearance - targetY,
                                   min(preferred, cardTop - clearance - targetY)))
            return baseFrame.offsetBy(dx: 0, dy: shift)
        }()
        let selectionArea = VillageMapSelectionArea(
            bounds: selectionBounds.intersection(frame),
            covered: navigation.occlusions + [measuredCard].compactMap { $0 }
        )

        // Bound the generic depth and stack space of the modifier chain on cold village entry.
        // Each boundary always wraps the same concrete view, preserving its identity across updates.
        let map = ZStack {
            if let art {
                let localArea = selectionArea.translated(dx: -frame.minX, dy: -frame.minY)
                let exposed = localArea.exposedRects().map { CGPath(rect: $0, transform: nil) }
                let visibleIDs: Set<Int> = Set(cardIsReady && celebration == nil ? art.sites.compactMap { site in
                    let target = site.hitPath(in: frame.size).cgPath
                    return exposed.contains { target.intersects($0) } ? site.id : nil
                } : [])
                let visibleSites = localArea.bounds
                ZStack {
                    VillageSky(chapter: chapter)
                    ZStack {
                        VillageIsland(art: art, buildings: buildings, selection: selectedBuildingID, complete: isComplete)
                            .opacity(showsCard && !cardIsReady ? 0.94 : 1)
                        RestorationVillageScene(art: art, buildings: buildings.filter { visibleIDs.contains($0.id) },
                                                selectedID: selectedBuildingID, pulse: buildingPulse,
                                                progress: [], complete: isComplete, focusedSite: $focusedSite,
                                                visibleSites: visibleSites, selectBuilding: selectBuilding) {
                            let scale = frame.width / 390
                            Decorations(items: game.station.wardrobe.ownedItems.filter { $0.kind == .decor },
                                        scale: scale, art: art)
                            Residents(guests: villageResidents(game: game, chapter: chapter), scale: scale,
                                      art: art, reduced: reduced)
                            if celebration == nil {
                                VillageYuriWalker(store: store, chapter: chapter, scalesWithMap: true,
                                                  motionVisible: acceptsNavigation,
                                                  destination: walkingSite?.entrance ?? CGPoint(x: 0.5, y: 0.655),
                                                  dockingGuest: dockingGuest,
                                                  onDockingArrival: { dockingGuestDidArrive(revision: dockingRevision) })
                                    .id(chapter)
                                    .transition(.identity)
                            }
                        }
                    }
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX + safeArea.leading, y: frame.midY + safeArea.top)
                    .animation(reduced ? nil : .easeInOut(duration: 0.24), value: selectedBuildingID)
                    .animation(reduced ? nil : .easeInOut(duration: 0.24), value: cameraTransition)
                }
                .contentShape(Rectangle())
                .overlay {
                    VillageMapInput(camera: camera, frame: baseFrame,
                                    originInSurface: CGPoint(x: safeArea.leading, y: safeArea.top),
                                    area: cardIsReady ? selectionArea : .empty, enabled: acceptsNavigation,
                                    restoreRevision: dockingRevision,
                                    isCurrent: { dockingRevision == store.restoreRevision },
                                    change: { next in
                        cameraGesture = next
                        if let next, acceptsNavigation {
                            selectedBuildingID = nil
                            cameraMode = .manual(next)
                        }
                    }, tap: { point in
                        guard cardIsReady, selectionArea.contains(point) else { return }
                        let local = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
                        if let site = art.sites.reversed().first(where: { site in
                            buildings.contains { $0.id == site.id } && site.hitPath(in: frame.size).contains(local)
                        }) {
                            selectBuilding(site.id)
                        }
                    }, reset: {
                        moveCamera(to: camera.scale > 1.01 ? .manual(.overview) : .automatic)
                    })
                    .accessibilityHidden(true)
                }
                .ignoresSafeArea()

                if showsCard, celebration == nil, notice == nil, let building = cardBuilding {
                    ViewThatFits(in: .vertical) {
                        buildingCard(building, isRevisiting: isRevisiting, short: short)
                            .fixedSize(horizontal: false, vertical: true)
                        buildingCard(building, isRevisiting: isRevisiting, short: short, scrolls: true)
                    }
                    .frame(width: size.width * 0.89)
                    .onGeometryChange(for: MapCardFrame.self) { geometry in
                        MapCardFrame(id: building.id, size: size, revision: dockingRevision,
                                     bounds: geometry.frame(in: .named(sceneSpace)))
                    } action: { mapCardFrame = $0 }
                    .frame(maxHeight: min(max(120, cardBottom - viewport.minY - max(88, islandHeight * 0.26)),
                                          size.height * 0.50), alignment: .bottom)
                    .padding(.bottom, size.height - cardBottom)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                } else if celebration == nil && notice == nil && camera.scale > 1.01 {
                    Button("축소") { moveCamera(to: .automatic) }
                        .buttonStyle(ClayActionStyle(tone: .gold, height: 44, expands: false))
                        .padding(.trailing, 14).padding(.top, headerHeight + 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            // Keep only the full-screen skip action in the hierarchy during a celebration.
            if celebration == nil {
                VStack(spacing: headerSpacing) {
                    consoleHUD(width: size.width, revision: dockingRevision)
                    let showsMarketShortcut = !isRevisiting && chapter > 2
                    HStack(spacing: size.width < 360 ? 4 : 9) {
                        VillageWarpHeader(name: Self.planets[chapter - 1], done: done, total: total,
                                          revision: warpEntryRevision, isCurrent: isWarpEntryCurrent) {
                            openWarpMap(revision: warpEntryRevision)
                        }
                        .accessibilityFocused($focusesWarpHeader)
                        .accessibilityValue(art == nil ? "" : Double(camera.scale).formatted(.percent.precision(.fractionLength(0))))
                        .accessibilityActions {
                            if let art, acceptsNavigation {
                                cameraActions(art: art, buildings: buildings, isRevisiting: isRevisiting,
                                              hasTargets: !targets.isEmpty && !isRevisiting, camera: camera, frame: baseFrame, viewport: viewport)
                            }
                        }

                        if showsMarketShortcut {
                            BoundedButton(actionID: acceptsNavigationButtons ? "village.market" : "village.market.inactive",
                                          style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .cream),
                                          isCurrent: { acceptsNavigationButtons }, action: {
                                guard acceptsNavigationButtons else { return }
                                showsPenguinMarket = true
                            }) {
                                Image(systemName: "building.2.fill")
                                    .font(.system(size: 17, weight: .bold))
                            }
                            .frame(width: Theme.Touch.minimum)
                            .accessibilityLabel("펭귄 마켓")
                        }
                        if isRevisiting {
                            BoundedButton(actionID: "village.return.\(warpEntryRevision)",
                                          style: ClayPressStyle(depth: 0), isCurrent: isWarpEntryCurrent,
                                          requiresSingleContact: true, action: {
                                returnToProgressVillage(revision: warpEntryRevision)
                            }) {
                                Text("현재 마을로").font(.headline.bold())
                                    .padding(.horizontal, 12).frame(minHeight: 48)
                                    .background { VillageMoonSurface(gold: true) }
                            }
                        } else { clueButton(building: nil) }
                    }
                    .environment(\.villageCompactHeader, short || size.width < 360 || showsMarketShortcut || isRevisiting)
                    Spacer(minLength: 0)
                }
                .overlay(alignment: .top) {
                    if showsArrivalLine && game.guidesGreenhouse && selectedBuildingID == 12 && viewport.height > 390 {
                        HStack {
                            Image(decorative: "clay-vivo-default").resizable().scaledToFit().frame(width: 44, height: 44)
                            Text(FirstLight.arrival).font(.footnote.bold()).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(9).frame(maxWidth: .infinity)
                        .background(Color(red: 1, green: 0.98, blue: 0.87), in: RoundedRectangle(cornerRadius: 14))
                        .padding(.top, headerHeight + 12)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, VillageNavigationBar.Layout.sideInset)
                .padding(.top, 4)

                VillageNavigationBar(revisiting: isRevisiting, layout: navigation, hasCatalogReward: game.catalogCollection.hasPending,
                                     isCurrent: { acceptsNavigationButtons },
                                     shopFocused: $shopFocused, guestsFocused: $guestsFocused, menuFocus: $menuFocus) { item in
                    guard acceptsNavigationButtons else { return }
                    menuFocus = nil
                    switch item {
                    case .catalog:
                        guard catalogOriginRevision == nil, dockingRevision == store.restoreRevision else { return }
                        catalogOriginRevision = dockingRevision
                        catalogClosedNormally = false
                        showsCatalog = true
                    case .shop: openShop()
                    case .merge:
                        closeToBoard()
                    case .wardrobe: showsWardrobe = true
                    case .guests:
                        guestsFocused = false
                        showsGuests = true
                    }
                }
                .disabled(!acceptsNavigationButtons)
                .padding(.bottom, VillageNavigationBar.Layout.bottomInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .disabled(needsEmber)
        .allowsHitTesting(!needsEmber)
        .accessibilityHidden(needsEmber)
        .overlay {
            if needsEmber, let building = cardBuilding {
                missingEmberPanel(building, revision: dockingRevision)
            }
        }
        .coordinateSpace(name: sceneSpace)
        .foregroundStyle(ToyPlanetPanels.panelInk)

        let content = AnyView(map)
        .onAppear {
            if let resumed = store.takeResumedDockingOrder(), store.firstGateFollowUp != nil,
               !dockingRevealObscured, resumed == store.dockingOrderReveal() {
                dockingOrderReveal = resumed
            }
            recoverFirstGateFollowUp()
            if store.firstGateFollowUp == nil, !isRevisiting, selectedBuildingID == nil, strollingAutomatically {
                if game.guidesGate { selectedBuildingID = Self.dockingGateID }
                else if game.guidesGreenhouse { selectedBuildingID = 12 }
            }
        }
        .onChange(of: chapter) {
            dockingOrderReveal = nil
            selectedBuildingID = nil
            cameraGesture = nil
            cameraMode = .automatic
            dockingGuide = nil
            dockingGuest = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                cameraGesture = nil
                shopOriginRevision = nil
                dockingOrderReveal = nil
            }
        }
        .onChange(of: store.restoreRevision) {
            catalogOriginRevision = nil
            catalogClosedNormally = false
            showsCatalog = false
            if menuFocus == .catalog { menuFocus = nil }
            cameraGesture = nil
            cameraMode = .automatic
            showsProfile = false
            refillSession = nil
            balanceOrigin = nil
            showsGuests = false
            dockingOrderReveal = nil
            // Keep the reader origin until onDismiss also finishes a close already in flight.
            if !canRestoreClueFocus { canReturnToRestoredVillage = false }
            if warpPresentation?.revision != store.restoreRevision {
                warpPresentation?.isClosing = true
            }
            if warpHeaderFocus?.revision != store.restoreRevision { warpHeaderFocus = nil }
            shopOriginRevision = nil
            shopFocused = false
            if restoredClueFocusRevision != store.restoreRevision { restoredClueFocusRevision = nil }
            reading = nil
            clueFocus = nil
            visitingChapter = nil
            notice = nil
            pendingDockingGuest = nil
            showsArrivalLine = false
            completedVillage = nil
            if celebration != .firstArrival || firstArrival?.revision != store.restoreRevision {
                celebration = nil
                firstArrival = nil
            }
            selectedBuildingID = nil
            dockingGuide = nil
            dockingGuest = nil
            lightingQuote = nil
            recoverFirstGateFollowUp()
        }
        .onChange(of: acceptsNavigation) { _, enabled in
            if !enabled { cameraGesture = nil }
        }
        .onChange(of: acceptsNavigationButtons) { _, acceptsNavigation in
            if acceptsNavigation {
                recoverFirstGateFollowUp()
            } else if dockingGuide != nil {
                dockingGuide = nil
                dockingGuest = nil
            }
        }
        .onChange(of: dockingRevealObscured) { _, obscured in
            if obscured { dockingOrderReveal = nil }
        }
        .onChange(of: canRestoreClueFocus) { _, available in
            if !available {
                canReturnToRestoredVillage = false
                restoredClueFocusRevision = nil
            }
        }
        .onDisappear {
            dockingGuide = nil
            canReturnToRestoredVillage = false
            restoredClueFocusRevision = nil
        }
        .task(id: dockingGuide) {
            await showGreenhouseAfterDockingArrival()
        }
        .onChange(of: arrivalCandidate, initial: true) { _, candidate in
            guard let candidate, candidate.revision == store.restoreRevision,
                  VillageCelebrationKind.firstArrival.claim(chapter: candidate.chapter, in: store) else { return }
            firstArrival = candidate
            celebration = .firstArrival
        }
        .disabled(affinityPresentation != nil)
        .allowsHitTesting(notice == nil && celebration == nil && epilogue == nil && readingOrigin == nil && affinityPresentation == nil)
        .accessibilityHidden(notice != nil || celebration != nil || epilogue != nil || readingOrigin != nil || affinityPresentation != nil)

        let panels = AnyView(content)
        .allowsHitTesting(!showsProfile && refillSession == nil)
        .accessibilityHidden(showsProfile || refillSession != nil)
        .overlay {
            if let session = refillSession {
                ModalBackdrop()
                EnergyPanel(store: store, isCurrent: {
                    refillSession == session && dockingRevision == store.restoreRevision
                        && store.cutscene == nil && store.affinityNotice == nil
                }, onClose: {
                    guard refillSession == session, dockingRevision == store.restoreRevision else { return }
                    refillSession = nil
                    if voiceOver && acceptsNavigationButtons { focusBalance(.convenience) }
                })
                .id(session)
                .padding(.horizontal, 12)
            }
        }
        .overlay {
            if showsProfile {
                ProfilePopup(store: store) {
                    guard dockingRevision == store.restoreRevision else { return }
                    showsProfile = false
                    Task { @MainActor in
                        await Task.yield()
                        if acceptsNavigationButtons && voiceOver { profileFocused = true }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showsGuests, onDismiss: {
            if voiceOver && acceptsNavigationButtons { guestsFocused = true }
        }) {
            GuestDirectory(store: store).dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .overlay {
            if let notice, notice.restoreRevision == store.restoreRevision {
                BuildCompleteOverlay(notice: notice) {
                    guard self.notice?.id == notice.id, notice.restoreRevision == store.restoreRevision,
                          !notice.answers || scenePhase == .active else { return }
                    if notice.answers, store.firstGateFollowUp == .reply,
                       !store.acknowledgeFirstGateReply() { return }
                    self.notice = nil
                    if completedVillage != nil,
                       VillageCelebrationKind.completion.claim(chapter: notice.chapter, in: store) {
                        selectedBuildingID = nil
                        celebration = .completion
                    } else {
                        continueAfterBuildNotice()
                        if notice.buildingID == Self.dockingGateID && store.game.guidesGreenhouse {
                            continueFirstGateHandoff()
                        }
                    }
                }
                .id(notice.id)
                .transition(.opacity)
            }
        }
        .overlay {
            // 숙소 완성으로 입주하면 건설 완료 창을 닫은 뒤 띄운다. 이미 마을이라 이동 버튼은 없다
            if let presentation = affinityPresentation, let affinity = store.affinityNotice {
                let isCurrent = {
                    scenePhase == .active && UIApplication.shared.applicationState == .active
                        && villageAffinityPresentation == presentation
                }
                AffinityOverlay(notice: affinity, goToVillage: nil, isCurrent: isCurrent) {
                    guard isCurrent(), store.dismissAffinityNotice(presentation) else { return }
                    if store.affinityNotice == nil { affinityFocusReturn = presentation.revision }
                }
                .id(presentation)
                .transition(.opacity)
            }
        }
        .onChange(of: affinityEntryRevision, initial: true) { _, revision in
            if revision == store.restoreRevision, store.affinityNotice == nil {
                affinityFocusReturn = revision
            }
        }
        .onChange(of: affinityPresentation, initial: true) { previous, current in
            if current != nil {
                affinityFocusReturn = nil
                focusesWarpHeader = false
            } else if let previous, previous.revision != store.restoreRevision {
                affinityFocusReturn = store.restoreRevision
            }
        }
        .task(id: affinityFocusRevision) {
            guard let affinityFocusRevision else { return }
            await Task.yield()
            guard !Task.isCancelled, affinityFocusReturn == affinityFocusRevision,
                  affinityFocusRevision == store.restoreRevision, acceptsNavigationButtons,
                  store.playLocation == .village, UIApplication.shared.applicationState == .active else { return }
            affinityFocusReturn = nil
            if voiceOver { focusesWarpHeader = true }
        }

        let overlays = AnyView(panels)
        .overlay {
            if let celebration {
                let revision = store.restoreRevision
                let arrival = firstArrival
                if celebration != .firstArrival || arrival?.revision == revision {
                    VillageCelebration(kind: celebration, store: store) {
                        if celebration == .firstArrival {
                            guard self.celebration == .firstArrival, firstArrival == arrival,
                                  revision == store.restoreRevision else { return }
                            firstArrival = nil
                        }
                        // A mounted facility card requests its own heading focus.
                        if !showsCard { requestWarpHeaderFocus(revision: revision) }
                        self.celebration = nil
                        switch celebration {
                        case .firstArrival: cameraTransition += 1
                        case .completion: continueAfterBuildNotice()
                        }
                    }
                    .id(celebration == .firstArrival ? arrival?.revision : nil)
                }
            }
        }
        .overlay {
            if let epilogue {
                let revision = store.restoreRevision
                CutscenePlayer(scene: epilogue, hidesStatusBar: false) {
                    guard store.cutscene?.id == epilogue.id else { return }
                    requestWarpHeaderFocus(revision: revision)
                    store.finishCutscene(epilogue)
                }
                .id(epilogue.id)
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: notice)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.affinityNotice)
        .allowsHitTesting(warpPresentation == nil)
        .accessibilityHidden(warpPresentation != nil)
        .task(id: headerFocus) {
            guard let headerFocus else { return }
            await Task.yield()
            guard !Task.isCancelled, acceptsNavigationButtons, shopOriginRevision == nil,
                  warpHeaderFocus == headerFocus else { return }
            warpHeaderFocus = nil
            if voiceOver, headerFocus.revision == store.restoreRevision { focusesWarpHeader = true }
        }
        .task(id: clueFocusRevision) {
            guard let revision = clueFocusRevision else { return }
            await Task.yield()
            guard !Task.isCancelled, restoredClueFocusRevision == revision else { return }
            restoredClueFocusRevision = nil
            guard revision == store.restoreRevision, canRestoreClueFocus, readingOrigin == nil else { return }
            if canReadClues(building: nil, revision: revision) {
                clueFocus = 0
            } else {
                focusesWarpHeader = true
            }
        }
        .overlay {
            if let presentation = warpPresentation {
                warpMapPresenter(presentation)
                    .id(presentation.id)
            }
        }

        return AnyView(overlays)
        .fullScreenCover(isPresented: $showsShop, onDismiss: restoreShopFocus) {
            ShopScreen(store: store, tab: shopTab)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(isPresented: $showsCatalog, onDismiss: restoreCatalogFocus) {
            CatalogScreen(store: store, onNormalClose: {
                guard showsCatalog, catalogOriginRevision == store.restoreRevision else { return }
                catalogClosedNormally = true
            })
        }
        .fullScreenCover(isPresented: $showsWardrobe, onDismiss: {
            if voiceOver && acceptsNavigationButtons && dockingRevision == store.restoreRevision { menuFocus = .wardrobe }
        }) {
            WardrobeScreen(store: store)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $lightingQuote, onDismiss: {
            if voiceOver, acceptsNavigationButtons, selectedBuildingID != nil {
                focusesBuildingCard = true
            }
        }) { quote in
            VillageLightConfirmation(game: store.game, building: quote.building, close: {
                if lightingQuote?.id == quote.id { lightingQuote = nil }
            }) {
                guard lightingQuote?.id == quote.id, quote.revision == store.restoreRevision,
                      scenePhase == .active, UIApplication.shared.applicationState == .active,
                      store.game.canBuild(quote.building) else { return }
                lightingQuote = nil
                build(quote.building)
            }
            .presentationBackground(.clear)
            .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: $reading, onDismiss: restoreClueFocus) { request in
            if request.revision == store.restoreRevision, reading?.id == request.id {
                FirstLightReader(clues: FirstLight.clues(in: store.game, buildingID: request.building),
                                 gate: (store.game.revisitBuildings(in: 1) ?? store.game.buildings).first { $0.id == Self.dockingGateID }) {
                    guard reading?.id == request.id, request.revision == store.restoreRevision else { return }
                    reading = nil
                }
                .presentationBackground(.clear)
            }
        }
        .fullScreenCover(isPresented: $showsPenguinMarket) {
            PenguinMarketSheet(store: store)
                .presentationBackground(.clear)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
        .fullScreenCover(item: Binding(
            get: { store.playLocation != .village || store.cutscene?.id == "ch7" ? nil : store.cutscene },
            set: { if store.cutscene?.id != "ch7" { store.cutscene = $0 } }
        )) { scene in
            CutscenePlayer(scene: scene) { store.finishCutscene(scene) }
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
        }
    }

    private var villageAffinityPresentation: GameStore.AffinityPresentation? {
        guard readingOrigin == nil, villageContentIsUncovered else { return nil }
        return store.affinityPresentation(at: .village)
    }

    private var acceptsNavigation: Bool {
        readingOrigin == nil && villageNavigationIsAvailable
    }

    private var villageNavigationIsAvailable: Bool {
        scenePhase == .active && villageContentIsUncovered && store.affinityNotice == nil
    }

    private var dockingRevealObscured: Bool {
        visitingChapter != nil || celebration != nil || lightingQuote != nil
            || readingOrigin != nil || store.cutscene != nil || store.affinityNotice != nil
            || warpPresentation != nil || showsShop || showsPenguinMarket || showsCatalog || showsWardrobe || showsProfile || showsGuests || refillSession != nil
    }

    private func closeToBoard() {
        let request = dockingOrderReveal
        dockingOrderReveal = nil
        if let request, !dockingRevealObscured, scenePhase == .active,
           UIApplication.shared.applicationState == .active,
           store.playLocation == .village, request == store.dockingOrderReveal() {
            onFirstDockingRepair(request.id)
        }
        isLeaving = true
        onClose()
    }

    private var villageContentIsUncovered: Bool {
        !isLeaving && notice == nil && celebration == nil && lightingQuote == nil && store.cutscene == nil
            && warpPresentation == nil && !showsShop && !showsPenguinMarket && !showsCatalog && !showsWardrobe && !showsProfile && !showsGuests && refillSession == nil
    }

    /// Navigation buttons wait for the map pinch to finish. The map uses its own gate to keep the pinch active.
    private var acceptsNavigationButtons: Bool { acceptsNavigation && cameraGesture == nil }

    private var canRestoreClueFocus: Bool {
        villageNavigationIsAvailable && voiceOver && store.playLocation == .village
            && UIApplication.shared.applicationState == .active && cameraGesture == nil
            && shopOriginRevision == nil && warpHeaderFocus == nil
    }

    private func warpMapPresenter(_ presentation: WarpPresentation) -> some View {
        // Keep this presenter mounted through dismissal so onDismiss belongs to this ID.
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .fullScreenCover(isPresented: Binding(
                get: { warpPresentation?.id == presentation.id && warpPresentation?.isClosing == false },
                set: { if !$0 { closeWarpMap(presentation) } }
            ), onDismiss: { finishWarpMapDismissal(presentation) }) {
                let game = store.game
                let destinations = Set(Self.planets.indices.map { $0 + 1 }.filter { game.revisitBuildings(in: $0) != nil })
                let validVisit = visitingChapter.flatMap { destinations.contains($0) ? $0 : nil }
                WarpMap(chapter: game.chapter, visitingChapter: validVisit,
                        isProgressChapterComplete: !game.buildings.isEmpty && game.buildings.allSatisfy(\.isComplete),
                        visitableChapters: destinations,
                        revisitHint: game.canRevisitPlanets
                            ? "클리어한 행성만 방문할 수 있어요"
                            : "5장 번개 레일을 완공하면 이전 행성을 방문할 수 있어요",
                        showsNewRoute: game.isLighthouseLit,
                        onClose: { closeWarpMap(presentation) },
                        onVisit: { visitFromWarpMap($0, presentation: presentation) })
                .presentationBackground(.clear)
                .dynamicTypeSize(MergeOrbitApp.gameTextSize)
            }
    }

    private func openWarpMap(revision: Int) {
        guard revision == store.restoreRevision, acceptsNavigationButtons else { return }
        warpHeaderFocus = nil
        focusesWarpHeader = false
        warpPresentation = WarpPresentation(revision: revision)
    }

    private func closeWarpMap(_ presentation: WarpPresentation) {
        guard warpPresentation?.id == presentation.id,
              presentation.revision == store.restoreRevision else { return }
        warpPresentation?.isClosing = true
    }

    private func visitFromWarpMap(_ target: Int, presentation: WarpPresentation) {
        guard warpPresentation?.id == presentation.id, warpPresentation?.isClosing == false,
              presentation.revision == store.restoreRevision, target != visitingChapter,
              store.game.revisitBuildings(in: target) != nil else { return }
        warpPresentation?.destination = target
        closeWarpMap(presentation)
    }

    private func finishWarpMapDismissal(_ presentation: WarpPresentation) {
        guard let closing = warpPresentation, closing.id == presentation.id, closing.isClosing else { return }
        warpPresentation = nil
        guard presentation.revision == store.restoreRevision else { return }
        if let target = closing.destination, store.game.revisitBuildings(in: target) != nil {
            visitingChapter = target
        }
        requestWarpHeaderFocus(revision: presentation.revision)
    }

    private func returnToProgressVillage(revision: Int) {
        guard revision == store.restoreRevision, acceptsNavigationButtons, visitingChapter != nil else { return }
        focusesWarpHeader = false
        visitingChapter = nil
        requestWarpHeaderFocus(revision: revision)
    }

    private func requestWarpHeaderFocus(revision: Int) {
        guard voiceOver, revision == store.restoreRevision, shopOriginRevision == nil, !showsShop else { return }
        warpHeaderFocus = WarpHeaderFocus(revision: revision)
    }

    private func openShop(_ tab: ShopScreen.Tab = .cosmetic, fromBalance: Bool = false) {
        guard acceptsNavigationButtons, shopOriginRevision == nil else { return }
        // The shop owns the next focus return as soon as it opens.
        warpHeaderFocus = nil
        balanceOrigin = fromBalance ? tab : nil
        focusBalance(nil)
        shopTab = tab
        shopOriginRevision = store.restoreRevision
        shopFocused = false
        showsShop = true
    }

    private func restoreCatalogFocus() {
        guard !showsCatalog, let revision = catalogOriginRevision else { return }
        let closedNormally = catalogClosedNormally
        catalogOriginRevision = nil
        catalogClosedNormally = false
        guard closedNormally, revision == store.restoreRevision, voiceOver, acceptsNavigationButtons,
              UIApplication.shared.applicationState == .active else { return }
        menuFocus = .catalog
    }

    private func restoreShopFocus() {
        guard !showsShop, let revision = shopOriginRevision else { return }
        shopOriginRevision = nil
        guard voiceOver, revision == store.restoreRevision, acceptsNavigationButtons,
              UIApplication.shared.applicationState == .active else { return }
        if let balanceOrigin { focusBalance(balanceOrigin) } else { shopFocused = true }
        balanceOrigin = nil
    }

    private func focusBalance(_ tab: ShopScreen.Tab?) {
        energyFocus = tab == .convenience ? .energyHUD : nil
        creditsFocus = tab == .cosmetic ? .chip : nil
        diamondsFocus = tab == .darkMatter ? .diamonds : nil
    }

    private func consoleHUD(width: CGFloat, revision: Int) -> some View {
        let touch = Theme.Touch.minimum
        let controlWidth = width - 20
        let isCurrent = { acceptsNavigationButtons && revision == store.restoreRevision }
        return StationHUD(store: store, width: controlWidth, usesMergeConsole: true,
                          profileFocus: $profileFocused, onProfile: {
                              guard isCurrent() else { return }
                              profileFocused = false
                              showsProfile = true
                          }, onEnergy: {
                              guard isCurrent() else { return }
                              focusBalance(nil)
                              refillSession = UUID()
                          }, onMatter: {
                              guard isCurrent() else { return }
                              openShop(.darkMatter, fromBalance: true)
                          }, isNavigationCurrent: isCurrent, onCredits: {
                              guard isCurrent() else { return }
                              openShop(.cosmetic, fromBalance: true)
                          }, isCreditsCurrent: isCurrent, creditsFocus: $creditsFocus,
                          energyReturnFocus: $energyFocus, shopEntryFocus: $diamondsFocus,
                          requiresSingleContact: true, creditsAccessibilityHint: "상점 열기")
            .frame(width: controlWidth, height: touch)
            .disabled(!isCurrent())
            .padding(.horizontal, -8)
            .frame(height: width * 0.15, alignment: .top)
    }

    private func clueButton(building: Int?) -> some View {
        let revision = store.restoreRevision
        let source = building ?? 0
        let current = { canReadClues(building: building, revision: revision) }
        let open = {
            guard current() else { return }
            let request = Reading(revision: revision, building: building)
            canReturnToRestoredVillage = canRestoreClueFocus
            readingOrigin = request
            reading = request
        }
        return Group {
            if building == nil {
                BoundedButton(actionID: "clue.\(source).\(revision)", style: ClayPressStyle(depth: 0),
                              isCurrent: current, requiresSingleContact: true, action: open) {
                    VillageConsoleAction(title: "지난 단서", icon: .letter, showsChevron: false)
                        .opacity(current() ? 1 : 0.72)
                }
            } else {
                BoundedClayAction(actionID: "clue.\(source).\(revision)",
                                 style: ClayActionStyle(tone: .sky, height: Theme.Touch.minimum, surfaceTone: .cream),
                                 isCurrent: current, requiresSingleContact: true, action: open) {
                    Text("지난 단서").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
        }
        .disabled(!current())
        .accessibilityLabel(building == nil ? "오빗 7호 지난 단서" : "이 건물의 지난 단서")
        .accessibilityFocused($clueFocus, equals: source)
    }

    private func hasDistinctBuildingClues(_ building: Int) -> Bool {
        let localClues = FirstLight.clues(in: store.game, buildingID: building)
        return !localClues.isEmpty && localClues != FirstLight.clues(in: store.game)
    }

    private func canReadClues(building: Int?, revision: Int) -> Bool {
        guard revision == store.restoreRevision, acceptsNavigationButtons, dockingGuide == nil else { return false }
        if let building {
            return selectedBuildingID == building && hasDistinctBuildingClues(building)
        }
        return !FirstLight.clues(in: store.game).isEmpty
    }

    private func restoreClueFocus() {
        guard reading == nil, let origin = readingOrigin else { return }
        readingOrigin = nil
        let revision = store.restoreRevision
        if origin.revision == revision {
            guard voiceOver, acceptsNavigationButtons else { return }
            if let building = origin.building, canReadClues(building: building, revision: revision) {
                clueFocus = building
            } else {
                clueFocus = 0
            }
        } else if revision == origin.revision + 1, canReturnToRestoredVillage, canRestoreClueFocus {
            restoredClueFocusRevision = revision
        }
    }

    private func restorationTargets(_ buildings: [Building]) -> [Int] {
        let unfinished = buildings.filter { !$0.isComplete }
        let current = unfinished.first { $0.isUnlocked && $0.stage > 0 }
            ?? unfinished.first { $0.isUnlocked }
            ?? unfinished.first
        guard let current else { return [] }
        // Construction returns sites in chapter order even when several are unlocked.
        let next = unfinished.first { $0.id > current.id }
            ?? unfinished.first { $0.id != current.id }
        return [current.id] + (next.map { [$0.id] } ?? [])
    }

    private var strollingAutomatically: Bool {
        if case .automatic = cameraMode { return true }
        return false
    }

    private func villageCamera(automatic: RestorationCamera, overviewOnly: Bool) -> RestorationCamera {
        if celebration != nil || completedVillage != nil { return .overview }
        switch cameraMode {
        case .automatic: return overviewOnly ? .overview : automatic
        case .manual(let camera): return camera
        }
    }

    private func moveCamera(to mode: CameraMode) {
        guard acceptsNavigation else { return }
        selectedBuildingID = nil
        dockingGuide = nil
        cameraMode = mode
        cameraTransition += 1
    }

    @ViewBuilder
    private func cameraActions(art: RestorationVillageArt, buildings: [Building], isRevisiting: Bool,
                               hasTargets: Bool, camera: RestorationCamera, frame: CGRect, viewport: CGRect) -> some View {
        let anchor = CGPoint(x: viewport.midX, y: viewport.midY)
        if camera.scale < RestorationCamera.maximumScale {
            Button("마을 확대") { moveCamera(to: .manual(camera.zoomed(by: 1.25, at: anchor, in: frame))) }
        }
        if camera.scale > 1 {
            Button("마을 축소") { moveCamera(to: .manual(camera.zoomed(by: 0.8, at: anchor, in: frame))) }
        }
        Button("마을 전체 보기") { moveCamera(to: .manual(.overview)) }
        if hasTargets {
            Button("복구 지점 자동 보기") { moveCamera(to: .automatic) }
        }
        ForEach(buildings) { building in
            if let site = art.sites.first(where: { $0.id == building.id }) {
                Button("\(building.name), \(buildingStatus(building, isRevisiting: isRevisiting))") {
                    guard acceptsNavigation else { return }
                    let center = site.center.applying(RestorationCamera.siteTransform(in: camera.frame(for: frame)))
                    if !viewport.contains(center) {
                        let destination = RestorationCamera.framing([site.outline.boundingRect], in: frame, viewport: viewport)
                        moveCamera(to: .manual(destination))
                    }
                    selectBuilding(building.id)
                }
            }
        }
    }

    private func continueAfterBuildNotice() {
        completedVillage = nil
        dockingGuest = pendingDockingGuest
        pendingDockingGuest = nil
        store.playPendingCutscene()
    }

    private func recoverFirstGateFollowUp() {
        guard acceptsNavigationButtons, visitingChapter == nil, dockingGuide == nil,
              store.playLocation == .village,
              let followUp = store.firstGateFollowUp, store.game.guidesGreenhouse else { return }
        switch followUp {
        case .reply:
            guard let gate = store.game.buildings.first(where: { $0.id == Self.dockingGateID }) else { return }
            notice = BuildNotice(restoreRevision: store.restoreRevision, resumesFirstGate: true,
                                 chapter: 1, buildingID: gate.id, name: gate.name,
                                 fromStage: 0, stage: gate.stage, maxStage: gate.maxStage,
                                 unlock: buildingReward(gate))
        case .greenhouse:
            showFirstGateGreenhouse()
        }
    }

    private func continueFirstGateHandoff() {
        guard acceptsNavigationButtons else { return }
        if dockingGuest == nil {
            showFirstGateGreenhouse()
        } else {
            dockingGuide = .arriving
        }
    }

    private func showFirstGateGreenhouse() {
        warpHeaderFocus = nil
        affinityFocusReturn = nil
        restoredClueFocusRevision = nil
        if RestorationVillageArt.scene(chapter: store.game.chapter)?.sites.contains(where: { $0.id == 12 }) == true {
            selectBuilding(12)
            showsArrivalLine = true
        } else {
            dockingGuest = nil
            requestWarpHeaderFocus(revision: store.restoreRevision)
        }
        store.finishFirstGateHandoff()
    }

    private func dockingGuestDidArrive(revision: Int) {
        guard revision == store.restoreRevision, dockingGuide == .arriving,
              acceptsNavigationButtons else { return }
        dockingGuide = .arrived
        // The focused greenhouse card speaks the arrival and next goal together.
    }

    private func showGreenhouseAfterDockingArrival() async {
        guard dockingGuide == .arrived else { return }
        let revision = store.restoreRevision
        try? await Task.sleep(for: .milliseconds(reduced ? 900 : 700))
        guard !Task.isCancelled, dockingGuide == .arrived else { return }
        dockingGuide = nil
        guard acceptsNavigationButtons, revision == store.restoreRevision,
              store.game.guidesGreenhouse else { return }
        showFirstGateGreenhouse()
    }

    private func selectBuilding(_ id: Int) {
        guard acceptsNavigationButtons else { return }
        dockingGuide = nil
        showsArrivalLine = false
        if id != Self.dockingGateID { dockingGuest = nil }
        focusesBuildingCard = false
        focusedSite = nil
        cameraMode = .automatic
        selectedBuildingID = id
        buildingPulse += 1
    }

    private func buildingCard(_ building: Building, isRevisiting: Bool, short: Bool, scrolls: Bool = false) -> some View {
        let status = buildingStatus(building, isRevisiting: isRevisiting)
        let canRepair = building.isUnlocked && !building.isComplete && !isRevisiting
        let chapter = building.id / 10
        let next = building.id == Self.dockingGateID && store.game.guidesGate
            ? building.maxStage : min(building.stage + 1, building.maxStage)
        let inset: CGFloat = short ? 11 : 18
        let imageSide: CGFloat = short ? 50 : 69
        let content = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if let model = VillageSite.site(for: building.name) {
                    buildingImage(model.art(chapter: chapter, stage: building.stage), side: imageSide)
                    if canRepair {
                        Image(systemName: "arrow.right").font(.caption.bold()).accessibilityHidden(true)
                        buildingImage(model.art(chapter: chapter, stage: next), side: imageSide)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    if canRepair {
                        Text("\(building.stage) / \(building.maxStage)단계")
                            .villageFont(short ? 15 : 17, black: true)
                    }
                    Text(isRevisiting ? "완공한 시설이에요." : status)
                        .villageFont(short ? 13 : 14)
                        .foregroundStyle(Color(red: 0.40, green: 0.30, blue: 0.56))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if canRepair {
                Capsule()
                    .fill(Color(red: 0.83, green: 0.76, blue: 0.93))
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule().fill(Moonlight.gold)
                                .frame(width: geometry.size.width * CGFloat(building.stage) / CGFloat(building.maxStage))
                        }
                    }
                    .overlay { Capsule().strokeBorder(.purple.opacity(0.10), lineWidth: 1) }
                    .frame(height: 14)
                    .padding(.top, short ? 15 : 21)
                    .padding(.bottom, short ? 18 : 26)
                    .accessibilityHidden(true)
            }
            buildingCardDetails(building, isRevisiting: isRevisiting, short: short)
                .padding(.top, canRepair ? 0 : 10)
        }
        .padding(.horizontal, inset)
        .padding(.bottom, short ? 13 : 19)
        return VStack(spacing: inset) {
            ConsoleModalTitle(title: building.name, emblem: "", closeLabel: "건물 카드 닫기", headingSize: 20,
                              close: { closeBuildingCard(building.id) }) {
                $0.accessibilityFocused($focusesBuildingCard)
            }
            .padding(.horizontal, 5)
            .frame(minHeight: 54)
            .background(Moonlight.header)
            if scrolls {
                ScrollView { content }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                content
            }
        }
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .monospacedDigit()
        .background(Moonlight.panel)
        .clipShape(.rect(cornerRadius: 26))
        .shadow(color: Color(red: 0.73, green: 0.63, blue: 0.89), radius: 0, y: 4)
        .shadow(color: .indigo.opacity(0.28), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { closeBuildingCard(building.id) }
        .task(id: building.id) {
            await Task.yield()
            guard !Task.isCancelled, celebration == nil, selectedBuildingID == building.id else { return }
            focusesBuildingCard = true
        }
    }

    private func closeBuildingCard(_ id: Int) {
        guard acceptsNavigationButtons, selectedBuildingID == id else { return }
        selectedBuildingID = nil
        focusedSite = id
    }

    private func buildingImage(_ name: String, side: CGFloat) -> some View {
        Image(decorative: name).resizable().scaledToFit()
            .frame(width: side, height: side)
            .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 12))
    }

    private func buildingCardDetails(_ building: Building, isRevisiting: Bool, short: Bool) -> some View {
        let hasClues = hasDistinctBuildingClues(building.id)
        return VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            if !isRevisiting {
                if let cost = building.cost, building.isUnlocked {
                    let rewards = store.game.rewards(for: building)
                    buildingExtras(building, hasClues: hasClues, rewards: rewards)
                    if building.requiresLighthouseEmber {
                        lightingEntry(building, cost: cost)
                    } else {
                        upgradeButton(building, cost: cost, short: short)
                    }
                } else if hasClues {
                    clueButton(building: building.id)
                }
                if building.id == penguinMarketID {
                    Button {
                        guard acceptsNavigation else { return }
                        showsPenguinMarket = true
                    } label: {
                        Label("펭귄 마켓 상세", systemImage: "building.2")
                    }
                    .buttonStyle(ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .cream))
                }
            } else if hasClues {
                clueButton(building: building.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func buildingExtras(_ building: Building, hasClues: Bool, rewards: [ItemCardReward]) -> some View {
        if hasClues, rewards.count == 1, let reward = rewards.first {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.tight) {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                            Text("완공 보상").font(.caption.weight(.semibold)).accessibilityAddTraits(.isHeader)
                            Text(completionRewardName(reward)).font(Theme.Typography.captionSmall)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: Theme.Spacing.tight)
                        completionRewardArt(reward)
                    }
                    .padding(.horizontal, Theme.Spacing.compact)
                    .frame(minHeight: Theme.Touch.minimum)
                    .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))

                    clueButton(building: building.id)
                        .frame(width: 68)
                        .accessibilitySortPriority(1)
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    clueButton(building: building.id)
                    completionRewards(rewards)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            if hasClues {
                clueButton(building: building.id)
            }
            if !rewards.isEmpty {
                completionRewards(rewards)
            }
        }
    }

    private func completionRewards(_ rewards: [ItemCardReward]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            Text("완공 보상")
                .font(.caption.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Group {
                if rewards.count == 2 {
                    HStack(spacing: Theme.Spacing.small) {
                        ForEach(rewards, id: \.self) { reward in
                            rewardLabel(reward)
                        }
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: Theme.Spacing.tight) {
                            ForEach(rewards, id: \.self) { reward in
                                rewardLabel(reward)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                            ForEach(rewards, id: \.self) { reward in
                                rewardLabel(reward)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.compact)
            .padding(.vertical, Theme.Spacing.hairline)
            .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func rewardLabel(_ reward: ItemCardReward) -> some View {
        HStack(spacing: Theme.Spacing.hairline) {
            completionRewardArt(reward)
            Text(completionRewardName(reward))
                .font(Theme.Typography.captionSmall)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func completionRewardArt(_ reward: ItemCardReward) -> some View {
        Group {
            switch reward {
            case .item(let item):
                ItemArt(name: item.assetName)
            case .special(let item):
                ItemArt(name: item.assetName)
            case .processingMachine(let machine):
                ProcessingMachineArt(machine: machine)
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func completionRewardName(_ reward: ItemCardReward) -> String {
        switch reward {
        case .item(let item): item.name
        case .special(let item):
            item.kind == .crate ? "\(item.name) Lv.\(item.level)" : item.name
        case .processingMachine(let machine):
            machine.displayName
        }
    }

    private func lightingEntry(_ building: Building, cost: Int) -> some View {
        let game = store.game
        let shortfall = max(0, cost - game.station.credits)
        return VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            if !game.finaleDelivered {
                lightingHint("피날레 주문을 먼저 완료해요")
            } else if shortfall > 0 {
                lightingHint("점등 비용 \(cost.formatted())금화 · \(shortfall.formatted())금화 부족")
            } else if game.hasLighthouseEmber {
                let source = game.board.count(of: .lighthouseEmber) > 0 ? "보드" : "창고"
                lightingHint("\(cost.formatted())금화 · \(source)의 불씨 1개 사용")
                Button("등대 점등") { [revision = store.restoreRevision] in
                    guard revision == store.restoreRevision, acceptsNavigationButtons,
                          store.game.canBuild(building) else { return }
                    focusesBuildingCard = false
                    lightingQuote = LightingQuote(building: building, revision: revision)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(ClayActionStyle(tone: .action, height: Theme.Touch.minimum))
            }
        }
    }

    private func missingEmberPanel(_ building: Building, revision: Int) -> some View {
        let close = { closeBuildingCard(building.id) }
        return ZStack {
            ModalBackdrop(dismiss: nil)
            VStack(spacing: 16) {
                ConsoleModalTitle(title: building.name, emblem: "", closeLabel: "건물 카드 닫기", close: close) {
                    $0.accessibilityFocused($focusesBuildingCard)
                }
                .padding(.horizontal, -11).padding(.bottom, 10)
                LighthousePreview()
                HStack(spacing: 10) {
                    Image(decorative: "starlight-lens").resizable().scaledToFit().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("두 번째 불씨가 필요해요.").font(.headline.bold())
                        if store.game.pendingSpecials.contains(where: { $0.kind == .starlightLens }) {
                            lightingHint("보드에 한 칸을 비워 별빛 렌즈를 놓아요")
                        } else {
                            TimelineView(.periodic(from: .now, by: 1)) { _ in
                                lightingHint(lightingLensHint(at: store.gameplayTime))
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(10).background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
                let rewards = store.game.rewards(for: building)
                if !rewards.isEmpty {
                    HStack {
                        Text("완공 보상").font(.caption.bold())
                        ForEach(rewards, id: \.self) { reward in rewardLabel(reward) }
                    }
                }
                Button("보드로 가기") {
                    guard revision == store.restoreRevision, acceptsNavigationButtons, store.game.buildings.contains(building),
                          !store.game.hasLighthouseEmber else { return }
                    isLeaving = true
                    onClose()
                }
                .buttonStyle(VillageMoonSurface.action)
                .accessibilityHint("보드에서 별빛 렌즈를 열어요")
            }
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
            .frame(maxWidth: 374).background { ConsoleModalPlate() }.padding(.horizontal, 16)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
            .onAppear { focusesBuildingCard = true }
        }
    }

    private func lightingHint(_ message: String) -> some View {
        Text(message)
            .font(.caption.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func lightingLensHint(at now: Date) -> String {
        let embers = store.game.starlightSlots.compactMap { $0 }.filter { $0.output == .lighthouseEmber }
        if embers.contains(where: { $0.remaining(at: now) == 0 }) {
            return "두 번째 불씨 가공 완료 · 별빛 렌즈에서 받아요"
        }
        if !embers.isEmpty {
            return "두 번째 불씨 가공 중 · 별빛 렌즈에서 진행을 확인해요"
        }
        return "점등용 두 번째 불씨를 별빛 렌즈에서 만들어요"
    }

    private func buildingStatus(_ building: Building, isRevisiting: Bool) -> String {
        if isRevisiting && building.id == penguinMarketID && building.isComplete { return "완성" }
        if building.id == Self.dockingGateID && store.game.guidesGate {
            return "불을 켜고 손님을 맞이해요."
        }
        if building.id == Self.dockingGateID && building.isComplete {
            return "완성 · \(buildingReward(building)) · 먼 항로에서 ‘어서 와’라는 긴 불빛이 돌아왔어요."
        }
        if building.id == 13 && building.isUnlocked && !building.isComplete {
            return "완공하면 조리대와 보급 상자 Lv.1이 도착해요."
        }
        if building.id == 12 && building.isUnlocked && !building.isComplete {
            if showsArrivalLine && store.game.guidesGreenhouse { return FirstLight.arrival }
            if store.game.buildings.contains(where: { $0.id == Self.dockingGateID && $0.isComplete }) {
                return "온실을 완공하면 믹서기가 도착해요."
            }
        }
        if building.id == 12 && building.isComplete && !isRevisiting {
            let clues = FirstLight.clues(in: store.game)
            if !clues.contains(.lounge) { return "완성 · 믹서기 · 손님 라운지를 완공하면 다음 단서가 열려요." }
            if !clues.contains(.attic) { return "완성 · 믹서기 · 할머니의 다락방을 완공하면 다음 단서가 열려요." }
        }
        if building.id == 16 && !building.isComplete,
           FirstLight.clues(in: store.game, buildingID: 16).contains(.lounge) {
            let status = building.isUnlocked ? "\(building.stage)단계 → \(building.stage + 1)단계" : "잠김"
            return "\(status) · 손님이 기억한 할머니의 항로 지도"
        }
        if building.isComplete {
            let unlock = buildingReward(building)
            return unlock.isEmpty ? "완성" : "완성 · \(unlock)"
        }
        if !building.isUnlocked { return "잠김 · 다른 건물을 먼저 고쳐요" }
        return "\(building.stage)단계 → \(building.stage + 1)단계"
    }

    private func buildingReward(_ building: Building) -> String {
        let game = store.game
        if building.id == 13 {
            return "창고 \(game.storageCapacity)칸, 조리대, 보급 상자 Lv.1"
        }
        let unlock = VillageSite.unlock(for: building.name)
        let pending = (building.id == 21 && game.isRanchPending)
            || (building.id == 35 && game.isMillPending)
            || game.pendingGeneratorChains.contains { $0.generatorUnlockBuildingName == building.name }
        return pending ? "\(unlock) · 보드 빈칸 대기" : unlock
    }

    private struct RepairQuote: Hashable {
        let revision: Int
        let chapter: Int
        let buildingID: Int
        let stage: Int
        let cost: Int
    }

    private func upgradeButton(_ building: Building, cost: Int, short: Bool) -> some View {
        let shortfall = max(0, cost - store.game.station.credits)
        let shortage = shortfall > 0 ? "금화 \(shortfall.formatted())개가 더 필요해요." : ""
        let needsRoom = building.stage + 1 == building.maxStage
            && store.game.board.emptyCount == 0
            && [ItemChain.sporeFarm, .cargoDock].contains { chain in
                chain.generatorUnlockBuildingName == building.name
                    && !store.game.board.generatorChains.contains(chain)
            }
        let quote = RepairQuote(revision: store.restoreRevision, chapter: store.game.chapter,
                                buildingID: building.id, stage: building.stage, cost: cost)
        let isCurrent = {
            store.restoreRevision == quote.revision &&
            selectedBuildingID == quote.buildingID && store.game.chapter == quote.chapter
                && visitingChapter == nil && acceptsNavigation
                && store.game.canBuild(building)
        }
        return VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            if !shortage.isEmpty {
                Text(shortage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.57, green: 0.18, blue: 0.10))
                    .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            let affordable = store.game.canBuild(building)
            BoundedButton(actionID: quote, style: ClayPressStyle(depth: 0),
                          isCurrent: isCurrent, requiresSingleContact: true, action: { build(building) }) {
                HStack(spacing: 10) {
                    Text("수리")
                    CurrencyAmount(currency: .credits, amount: cost, iconSize: 23, spacing: 8)
                }
                .villageFont(short ? 16 : 20, black: true)
                .foregroundStyle(affordable ? Color(red: 0.39, green: 0.22, blue: 0.08)
                                            : ToyPlanetPanels.panelInk.opacity(0.64))
                .frame(maxWidth: .infinity, minHeight: short ? 46 : 56)
                .background {
                    if affordable { VillageMoonSurface(gold: true) }
                    else { RoundedRectangle(cornerRadius: 14).fill(Color.gray.opacity(0.15)) }
                }
                .contentShape(Rectangle())
            }
            .disabled(!affordable)
            .accessibilityLabel("수리, 금화 \(cost.formatted())")
            .accessibilityHint(building.id == Self.dockingGateID && store.game.guidesGate
                               ? "첫 수리 한 번으로 \(building.maxStage)단계까지 완공해요." : "")
            .accessibilityValue([
                shortage,
                needsRoom ? "생성기를 놓을 보드 빈칸 필요" : ""
            ].filter { !$0.isEmpty }.joined(separator: ", "))

            if building.requiresFinaleDelivery && !store.game.finaleDelivered {
                Text("피날레 주문을 먼저 완료해요")
                    .font(.caption.weight(.semibold))
            }
            if needsRoom {
                Text("생성기를 놓을 보드 빈칸이 필요해요")
                    .font(.caption.weight(.semibold))
            }
        }
    }

    private func build(_ building: Building) {
        let chapter = store.game.chapter
        let buildings = store.game.buildings
        let storageCapacityBefore = store.game.storageCapacity
        let rewards = store.game.rewards(for: building)
        let pendingBefore = Set(store.game.pendingItemRewards.map(\.id))
        guard notice == nil, store.build(building) else { return }
        let queued = store.game.pendingItemRewards.filter { !pendingBefore.contains($0.id) && rewards.contains($0.reward) }
        showsArrivalLine = false
        let stage = store.game.buildings.first { $0.id == building.id }?.stage ?? building.stage + 1
        let finishes = stage == building.maxStage
        let finishesVillage = finishes && buildings.allSatisfy { $0.id == building.id || $0.isComplete }
        if finishesVillage {
            completedVillage = CompletedVillage(chapter: chapter, total: buildings.reduce(0) { $0 + $1.maxStage }, buildings: buildings)
        }
        if chapter == 1, building.id == Self.dockingGateID, building.stage == 0 {
            let orders = store.game.station.displayOrders
            let plantOrder = orders.first { $0.item.chain == .hydrofarm }
            pendingDockingGuest = plantOrder?.guest ?? orders.first?.guest
            dockingOrderReveal = store.dockingOrderReveal()
        }
        var reward = finishes ? buildingReward(building) : ""
        if finishes, building.id == Self.hyperlinkBranchID {
            let storageCapacityAfter = store.game.storageCapacity
            if storageCapacityAfter > storageCapacityBefore {
                reward += ", 창고 +\(storageCapacityAfter - storageCapacityBefore)"
            } else if storageCapacityAfter == MergeGame.maximumStorageCapacity {
                reward += ", 창고 최대 \(MergeGame.maximumStorageCapacity)칸"
            }
        }
        if finishes && building.id == 12 {
            reward = ""
        } else if finishes && building.id == 13 {
            reward = "창고 \(store.game.storageCapacity)칸"
        }
        notice = BuildNotice(restoreRevision: store.restoreRevision, queued: queued.map(\.reward),
                             chapter: chapter, buildingID: building.id, name: building.name,
                             fromStage: building.stage, stage: stage, maxStage: building.maxStage, unlock: reward.isEmpty ? nil : reward)
    }
}

private struct MapCardFrame: Equatable {
    let id: Int
    let size: CGSize
    let revision: Int
    let bounds: CGRect
}

private struct VillageMapSelectionArea {
    let bounds: CGRect
    let covered: [CGRect]
    static let empty = Self(bounds: .null, covered: [])

    func contains(_ point: CGPoint) -> Bool {
        bounds.contains(point) && !covered.contains { $0.contains(point) }
    }

    func translated(dx: CGFloat, dy: CGFloat) -> Self {
        Self(bounds: bounds.offsetBy(dx: dx, dy: dy),
             covered: covered.map { $0.offsetBy(dx: dx, dy: dy) })
    }

    // Restrict the accessibility site list to paths that reach an uncovered part of the map.
    func exposedRects() -> [CGRect] {
        covered.reduce([bounds]) { pieces, cover in
            pieces.flatMap { rect in
                let cut = rect.intersection(cover)
                guard !cut.isNull, !cut.isEmpty else { return [rect] }
                return [
                    CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: cut.minY - rect.minY),
                    CGRect(x: rect.minX, y: cut.maxY, width: rect.width, height: rect.maxY - cut.maxY),
                    CGRect(x: rect.minX, y: cut.minY, width: cut.minX - rect.minX, height: cut.height),
                    CGRect(x: cut.maxX, y: cut.minY, width: rect.maxX - cut.maxX, height: cut.height)
                ].filter { !$0.isEmpty }
            }
        }
    }
}

// UIKit supplies raw touch membership on iOS 17. The layer sits over the painting only.
// Keep the original site buttons for VoiceOver and use their exact paths for pointer input.
private struct VillageMapInput: UIViewRepresentable {
    let camera: RestorationCamera
    let frame: CGRect
    let originInSurface: CGPoint
    let area: VillageMapSelectionArea
    let enabled: Bool
    let restoreRevision: Int
    let isCurrent: () -> Bool
    let change: (RestorationCamera?) -> Void
    let tap: (CGPoint) -> Void
    let reset: () -> Void

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        if !enabled || view.input?.restoreRevision != restoreRevision {
            view.discardContacts()
        }
        view.input = self
        view.isUserInteractionEnabled = enabled
    }

    final class Surface: UIView {
        var input: VillageMapInput?

        private func scenePoint(_ point: CGPoint) -> CGPoint {
            let origin = input?.originInSurface ?? .zero
            return CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        }

        private var rejectedContact = false
        private var contacts: [UITouch] = []
        private var initial: RestorationCamera?
        private var latest: RestorationCamera?
        private var origin = CGPoint.zero
        private var span: CGFloat = 0
        private var moved = false
        private var hadMultipleContacts = false

        private var centroid: CGPoint {
            let points = contacts.prefix(2).map { $0.location(in: self) }
            let a = points.first ?? .zero
            let b = points.last ?? a
            return scenePoint(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
        }

        private var separation: CGFloat {
            guard contacts.count >= 2 else { return 0 }
            let a = contacts[0].location(in: self)
            let b = contacts[1].location(in: self)
            return hypot(a.x - b.x, a.y - b.y)
        }

        private func rebase() {
            origin = centroid
            span = separation
            initial = latest ?? input?.camera
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let input, input.enabled, input.isCurrent() else { return }
            contacts.append(contentsOf: touches)
            if contacts.count > 1 { hadMultipleContacts = true }
            // Keep the input surface in place so a rejected touch cannot fall through to a site button.
            rejectedContact = rejectedContact || touches.contains {
                !input.area.contains(scenePoint($0.location(in: self)))
            }
            if !rejectedContact { rebase() }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !rejectedContact, let input, input.enabled, input.isCurrent(), let initial,
                  contacts.contains(where: touches.contains) else { return }
            let current = centroid
            let dx = current.x - origin.x
            let dy = current.y - origin.y
            let factor = span > 3 ? separation / span : 1
            let startsMoving = contacts.count > 1 ? (dx != 0 || dy != 0 || factor != 1) : hypot(dx, dy) > 7
            guard moved || startsMoving else { return }
            moved = true
            let scale = min(RestorationCamera.maximumScale, max(1, initial.scale * factor))
            let ratio = scale / initial.scale
            let x = origin.x - input.frame.midX
            let y = origin.y - input.frame.midY
            latest = RestorationCamera(scale: scale, offset: CGSize(
                width: x + (initial.offset.width - x) * ratio + dx,
                height: y + (initial.offset.height - y) * ratio + dy
            )).bounded(in: input.frame)
            input.change(latest)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = contacts.first(where: touches.contains) else { return }
            let point = centroid
            contacts.removeAll { touches.contains($0) }
            guard contacts.isEmpty else {
                if !rejectedContact { rebase() }
                return
            }
            if !rejectedContact, !moved, !hadMultipleContacts,
               let input, input.enabled, input.isCurrent(), input.area.contains(point) {
                if touch.tapCount == 2 { input.reset() }
                else { input.tap(point) }
            }
            clear()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard contacts.contains(where: touches.contains) else { return }
            clear()
        }

        private func clear() {
            if moved, let input, input.enabled, input.isCurrent() { input.change(nil) }
            discardContacts()
        }

        func discardContacts() {
            contacts.removeAll()
            initial = nil
            latest = nil
            moved = false
            hadMultipleContacts = false
            rejectedContact = false
        }
    }
}

private struct VillageNavigationBar: View {
    enum Item: String, CaseIterable {
        case catalog = "도감", shop = "상점", wardrobe = "옷장", merge = "머지로", guests = "손님"

        var asset: String {
            switch self {
            case .catalog: "clay-catalog"
            case .shop: "toy-planet-hud-shop-bag"
            case .merge: "clay-merge"
            case .wardrobe: "clay-wardrobe"
            case .guests: "clay-picnic"
            }
        }
    }

    let revisiting: Bool
    let layout: Layout
    let hasCatalogReward: Bool
    let isCurrent: () -> Bool
    let shopFocused: AccessibilityFocusState<Bool>.Binding
    let guestsFocused: AccessibilityFocusState<Bool>.Binding
    let menuFocus: AccessibilityFocusState<Item?>.Binding
    let select: (Item) -> Void

    struct Layout {
        let screen: CGSize
        static let bottomInset: CGFloat = 19
        static let sideInset: CGFloat = 18
        static let rim: CGFloat = 3
        var height: CGFloat { screen.height < 650 ? 69 : 88 }
        var bottom: CGFloat { screen.height - Self.bottomInset }
        var top: CGFloat { bottom - height }
        var width: CGFloat { screen.width - 2 * Self.sideInset }
        var buttonWidth: CGFloat { (width - 27) / 4.25 }
        var buttonHeight: CGFloat { height - 2 * Self.rim }

        var occlusions: [CGRect] {
            [CGRect(x: Self.sideInset, y: top, width: width, height: height)]
        }
    }

    var body: some View {
        let items: [Item] = revisiting ? [.catalog, .merge] : [.catalog, .shop, .wardrobe, .merge]
        HStack(spacing: 9) {
            ForEach(items, id: \.self) { item in
                button(item).frame(width: revisiting ? nil : layout.buttonWidth * (item == .merge ? 1.25 : 1))
            }
        }
        .frame(width: layout.width)
    }

    @ViewBuilder
    private func button(_ item: Item) -> some View {
        let primary = item == .merge
        let button = BoundedButton(actionID: item, style: ClayPressStyle(depth: 0),
                                   isCurrent: isCurrent, requiresSingleContact: true, action: { select(item) }) {
            VStack(spacing: Theme.Spacing.hairline) {
                Image(decorative: item.asset).resizable().scaledToFit()
                    .frame(width: 48, height: min(48, layout.buttonHeight - 22))
                Text(item.rawValue)
                    .villageFont(15)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(ToyPlanetPanels.panelInk)
            .frame(maxWidth: .infinity, minHeight: layout.buttonHeight)
            .background { VillageMoonSurface(gold: primary) }
            .contentShape(Rectangle())
        }
        .overlay(alignment: .topTrailing) {
            if item == .catalog && hasCatalogReward {
                CatalogPendingDot()
                    .padding(4)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(Text(item == .catalog && hasCatalogReward
                                 ? "도감, 받을 보상 있음" : item.rawValue))

        switch item {
        case .shop: button.accessibilityFocused(shopFocused)
        case .guests: button.accessibilityFocused(guestsFocused)
        default: button.accessibilityFocused(menuFocus, equals: item)
        }
    }
}

private extension EnvironmentValues {
    @Entry var villageCompactHeader = false
}

private struct VillageConsoleAction: View {
    @Environment(\.villageCompactHeader) private var compact
    enum Kind { case letter, planet }
    let title: String
    let icon: Kind
    let showsChevron: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(title).villageFont(compact ? 16 : 20).lineLimit(1).minimumScaleFactor(0.78)
            if showsChevron { Image(systemName: "chevron.down").font(.caption.bold()) }
        }
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .padding(.horizontal, compact ? 8 : 13)
        .frame(minHeight: compact ? 46 : 56)
        .background { VillageMoonSurface() }
        .contentShape(Rectangle())
    }
}

private struct LighthousePreview: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(decorative: "village-ch7-lighthouse-top-3").resizable().scaledToFit().frame(height: 147)
            Text("라스트 라이트").font(.headline.bold())
        }
        .padding(12).frame(maxWidth: .infinity).background { VillageMoonHero() }
    }
}

private struct VillageLightConfirmation: View {
    let game: MergeGame
    let building: Building
    let close: () -> Void
    let light: () -> Void
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            VStack(spacing: 14) {
                ConsoleModalTitle(title: building.name, emblem: "clay-lantern", closeLabel: "점등 취소",
                                  close: close) { $0.accessibilityFocused($focused) }
                .padding(.horizontal, -11).padding(.bottom, 10)
                LighthousePreview()
                HStack {
                    ItemArt(name: Item.lighthouseEmber.assetName).frame(width: 48, height: 48)
                    VStack(alignment: .leading) {
                        Text("등대의 불씨 ×1").font(.headline)
                        Text(game.board.count(of: .lighthouseEmber) > 0
                             ? "보드의 불씨를 사용해요." : "창고의 불씨를 사용해요.")
                            .font(.footnote)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10).background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
                Button(action: light) {
                    HStack {
                        Text("등대 점등")
                        if let cost = building.cost {
                            CurrencyAmount(currency: .credits, amount: cost, iconSize: 20)
                        }
                    }
                }
                .buttonStyle(VillageMoonSurface.action)
                .accessibilityIdentifier("lighthouse-confirm")
                .disabled(!game.canBuild(building))
            }
            .foregroundStyle(ToyPlanetPanels.panelInk)
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18).frame(maxWidth: 374)
            .background { ConsoleModalPlate() }.padding(.horizontal, 16)
        }
        .accessibilityAction(.escape, close)
        .onAppear { focused = true }
    }
}

private struct PenguinMarketSheet: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: PurchaseConfirmation?

    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focused: Bool

    private struct PurchaseConfirmation {
        let id = UUID()
        let quote: GeneratorPurchaseQuote
        let revision: Int
    }
    @State private var notice: String?

    private var market: Building? { store.game.buildings.first { $0.id == penguinMarketID } }

    var body: some View {
        ZStack {
            ModalBackdrop(dismiss: nil)
            VStack(spacing: 12) {
                ConsoleModalTitle(title: "펭귄 마켓", emblem: "clay-gift", closeLabel: "펭귄 마켓 닫기",
                                  close: { dismiss() }) { $0 }
                    .padding(.horizontal, -11).padding(.bottom, 14)
                ViewThatFits(in: .vertical) {
                    marketContent.fixedSize(horizontal: false, vertical: true)
                    ScrollView { marketContent }
                }
            }
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18).frame(maxWidth: 374)
            .background { ConsoleModalPlate() }.padding(16)
            .disabled(confirmation != nil)
            .accessibilityHidden(confirmation != nil)
            if let confirmation {
                ModalBackdrop(dismiss: nil)
                confirm(confirmation)
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .preferredColorScheme(.light)
        .accessibilityAction(.escape) {
            if confirmation != nil { confirmation = nil }
            else { dismiss() }
        }
        .onChange(of: scenePhase) { if scenePhase != .active { confirmation = nil } }
        .onChange(of: store.restoreRevision) {
            confirmation = nil
            notice = nil
        }
    }

    private var marketContent: some View {
        let locked = store.game.generatorPurchaseQuote(for: .miner) == .failure(.marketLocked)
        return VStack(spacing: 10) {
            VStack {
                Image(decorative: "village-ch2-penguin-market-3")
                    .resizable().scaledToFit().frame(height: 110)
                if locked, let market {
                    Text("건설 \(market.stage) / \(market.maxStage)단계").font(.headline.bold())
                } else {
                    PenguinMarketBalance(credits: store.game.station.credits)
                }
            }
            .padding(8).frame(maxWidth: .infinity).background { VillageMoonHero() }
            if locked {
                lockedMarket
            } else {
                Text("같은 레벨의 생성기끼리 합치면 강화돼요.").font(.footnote)
                if let notice {
                    Text(notice).font(.subheadline.bold()).padding(10).frame(maxWidth: .infinity)
                        .background(Color.yellow.opacity(0.20), in: RoundedRectangle(cornerRadius: 12))
                        .onAppear { AccessibilityNotification.Announcement(notice).post() }
                }
                let chains = store.game.board.generatorChains
                ForEach(ItemChain.allCases.filter { chains.contains($0) }, id: \.self) { chain in
                    offer(for: chain)
                }
            }
        }
    }

    private func confirm(_ request: PurchaseConfirmation) -> some View {
        let quote = request.quote
        let current = {
            confirmation?.id == request.id && request.revision == store.restoreRevision
                && scenePhase == .active && UIApplication.shared.applicationState == .active
        }
        return VStack(spacing: 14) {
            ConsoleModalTitle(title: "추가 생성기 구매", emblem: "clay-gift", closeLabel: "구매 취소",
                              close: { if current() { confirmation = nil } }) {
                $0.accessibilityFocused($focused)
            }
            .padding(.horizontal, -10).padding(.bottom, 12)
            VStack {
                ItemArt(name: "base-\(quote.generator.chain.rawValue)").frame(width: 110, height: 110)
                Text("\(quote.generator.name) Lv.\(quote.generator.level)").font(.headline.bold())
            }
            .padding(10).frame(maxWidth: .infinity).background { VillageMoonHero() }
            ShopQuotePrice(currency: .credits, amount: quote.price.amount)
            ClayConfirmationActions(id: request.id, confirmStyle: VillageMoonSurface.action,
                                    isCurrent: current,
                                    cancel: { if current() { confirmation = nil } },
                                    confirm: { if current() { purchase(request) } }) {
                Text("취소")
            } confirmLabel: {
                Text("구매")
            }
        }
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
        .frame(maxWidth: 374).background { ConsoleModalPlate() }.padding(18)
        .accessibilityAddTraits(.isModal)
        .onAppear { focused = true }
    }

    private var lockedMarket: some View {
        marketCard {
            HStack(spacing: 10) {
                VillageClayIcon("clay-lock", symbol: "lock.fill").frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("아직 잠겨 있어요.").font(.headline.bold())
                    Text("펭귄 마켓을 완공하면 생성기를 살 수 있어요.").font(.footnote)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func offer(for chain: ItemChain) -> some View {
        let revision = store.restoreRevision
        let outcome = store.game.generatorPurchaseQuote(for: chain)
        let quote = try? outcome.get()
        let level = quote?.generator.level ?? BoardLayout.allPositions.compactMap { position -> Int? in
            guard case .generator(let generator) = store.game.board[position], generator.chain == chain else { return nil }
            return generator.level
        }.max()
        let price: Int? = if case .failure(.insufficientCredits(let required)) = outcome {
            required
        } else {
            quote?.price.amount
        }
        return marketCard {
            HStack(spacing: 7) {
                ItemArt(name: "base-\(chain.rawValue)").frame(width: 46, height: 46).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(chain.generatorName).font(.subheadline.bold())
                    if case .failure(let failure) = outcome {
                        Text(message(for: failure)).font(.caption.bold())
                    } else if let level {
                        Text("현재 Lv.\(level) → 합치면 Lv.\(level + 1)").font(.caption)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let price {
                    Button {
                        guard let quote, revision == store.restoreRevision, confirmation == nil,
                              scenePhase == .active else { return }
                        confirmation = PurchaseConfirmation(quote: quote, revision: revision)
                    } label: {
                        CurrencyAmount(currency: .credits, amount: price, iconSize: 18)
                    }
                    .buttonStyle(ClayActionStyle(tone: .currencyPrice, height: 44, expands: false))
                    .disabled(quote == nil)
                    .accessibilityLabel("\(chain.generatorName) 구매, 금화 \(price.formatted())")
                } else {
                    Text("구매 불가").font(.caption.bold())
                        .frame(minWidth: 66, minHeight: 44)
                        .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func marketCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
    }

    private func purchase(_ request: PurchaseConfirmation) {
        guard request.revision == store.restoreRevision else { return }
        confirmation = nil
        let quote = request.quote
        switch store.buyGenerator(quoted: quote, revision: request.revision) {
        case .success:
            notice = "\(quote.generator.name) 구매 완료"
        case .failure(let failure):
            notice = message(for: failure)
        }
    }

    private func message(for failure: GeneratorPurchaseFailure) -> String {
        switch failure {
        case .marketLocked: "펭귄 마켓을 완공해야 해요"
        case .chainNotOwned: "이 생성기를 먼저 해금해야 해요"
        case .observatoryLocked: "5장 폭풍 관측소를 완공해야 해요"
        case .maximumLevel: "최고 레벨이에요"
        case .mergePartnerAlreadyOwned: "보드에 합칠 짝이 있어요"
        case .boardFull: "보드에 빈칸이 필요해요"
        case .insufficientCredits(let required):
            "금화가 \(max(0, required - max(0, store.game.station.credits)).formatted()) 부족해요"
        case .quoteChanged: "견적이 바뀌었어요. 가격을 다시 확인해요"
        }
    }
}

private struct PenguinMarketBalance: View {
    let credits: Int
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .headline) private var compactAmountSize = 13.0

    var body: some View {
        let formatted = credits.formatted(.number.locale(locale).attributed)
        let value = String(formatted.characters)
        let fragments = groups(in: formatted)
        let label = CurrencyIcon(currency: .credits, size: 23)
        let amount = Text(value).monospacedDigit().fixedSize()
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.small) {
                label
                amount.font(.headline)
            }
            .fixedSize()

            VStack(spacing: Theme.Spacing.tight) {
                label
                ViewThatFits(in: .horizontal) {
                    amount.font(.headline)
                    amount.font(.system(size: compactAmountSize, weight: .semibold))
                    PenguinMarketBalanceRows {
                        ForEach(fragments.indices, id: \.self) { index in
                            Text(fragments[index]).monospacedDigit().fixedSize()
                        }
                    }
                    .font(.headline)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("보유 금화, \(value)"))
    }

    private func groups(in formatted: AttributedString) -> [String] {
        var groups = [""]
        for run in formatted.runs {
            groups[groups.count - 1].append(contentsOf: formatted[run.range].characters)
            if run.numberSymbol == .groupingSeparator {
                groups.append("")
            }
        }
        return groups
    }
}

private struct PenguinMarketBalanceRows: Layout {
    private struct Row {
        let start: Int
        var size = CGSize.zero
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(within: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.map(\.size.width).max() ?? 0,
                      height: rows.reduce(0) { $0 + $1.size.height })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(within: proposal.width ?? bounds.width, subviews: subviews)
        var y = bounds.minY
        for (index, row) in rows.enumerated() {
            let end = index + 1 < rows.count ? rows[index + 1].start : subviews.count
            var x = bounds.midX - row.size.width / 2
            for group in subviews[row.start..<end] {
                let size = group.sizeThatFits(.unspecified)
                group.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .init(size))
                x += size.width
            }
            y += row.size.height
        }
    }

    private func rows(within width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row(start: 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if index > row.start && row.size.width + size.width > width {
                rows.append(row)
                row = Row(start: index)
            }
            row.size.width += size.width
            row.size.height = max(row.size.height, size.height)
        }
        if !subviews.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - 행성 전경과 주민

private func villageResidents(game: MergeGame, chapter: Int) -> [Guest] {
    let movedIn = game.station.residents.filter { $0.chapter <= chapter }
    let local = movedIn.filter { $0.chapter == chapter }
    let ordered = chapter == game.chapter ? local + movedIn.filter { $0.chapter < chapter }.reversed() : local
    return ordered.prefix(6).map(Guest.init(species:))
}

private struct VillageWarpHeader: View {
    static let surfaceHeight = Theme.Touch.minimum
    let name: String
    let done: Int
    let total: Int
    let revision: Int
    let isCurrent: () -> Bool
    let action: () -> Void

    var body: some View {
        BoundedButton(actionID: "village.warp.\(revision).\(isCurrent())", style: ClayPressStyle(depth: 0),
                      isCurrent: isCurrent, requiresSingleContact: true, action: action) {
            VillageConsoleAction(title: name, icon: .planet, showsChevron: true)
        }
        .accessibilityLabel("워프 지도 열기, \(name), 진행 \(done) / \(total)")
    }
}

struct VillageClayIcon: View {
    let name: String
    let symbol: String

    init(_ name: String, symbol: String) {
        self.name = name
        self.symbol = symbol
    }

    var body: some View {
        Group {
            if UIImage(named: name) != nil {
                Image(name).resizable().scaledToFit()
            } else {
                Image(systemName: symbol).resizable().scaledToFit()
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Decorations: View {
    let items: [CosmeticItem]
    let scale: CGFloat
    var art: RestorationVillageArt? = nil

    private let keys = ["decor-lantern", "decor-pot", "decor-flag", "decor-picnic"]
    private let legacyCenters = [CGPoint(x: 26, y: 292), CGPoint(x: 364, y: 290),
                                 CGPoint(x: 356, y: 150), CGPoint(x: 120, y: 300)]

    var body: some View {
        ForEach(items) { item in
            if let symbol = item.symbol, let index = keys.firstIndex(of: item.id) {
                let key = "clay-" + item.id.dropFirst("decor-".count)
                let side = 28 * scale
                let position = center(index: index, side: side)
                VillageClayIcon(key, symbol: symbol)
                    .foregroundStyle(Theme.credit)
                    .frame(width: side, height: side)
                    .position(position)
                    .accessibilityHidden(false)
                    .accessibilityLabel("마을 장식 \(item.name)")
            }
        }
    }

    private func center(index: Int, side: CGFloat) -> CGPoint {
        if let art {
            let foot = art.decorationFeet[index]
            let yScale = (390 * scale / art.aspectRatio) / 320
            return CGPoint(x: foot.x * scale, y: foot.y * yScale - side * 0.42)
        }
        let position = legacyCenters[index]
        return CGPoint(x: position.x * scale, y: position.y * scale)
    }
}

/** 마을 산책로를 따라 오가는 주민. 두 걸음 그림을 번갈아 보여 주고, 동작 줄이기면 제자리에 선다 */
private struct Residents: View {
    let guests: [Guest]
    let scale: CGFloat
    let art: RestorationVillageArt
    let reduced: Bool
    // 배경의 산책로 (390×320 기준)
    private let path: [CGPoint] = [CGPoint(x: 60, y: 236), CGPoint(x: 140, y: 218), CGPoint(x: 196, y: 210),
                                   CGPoint(x: 260, y: 204), CGPoint(x: 334, y: 222)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduced)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                ForEach(Array(guests.enumerated()), id: \.element.id) { index, guest in
                    let wide = guest.id == "lumiwhale"
                    let speed = wide ? 0.018 : 0.035 + Double(index % 3) * 0.008
                    // 0→1→0 왕복
                    let phase = (time * speed + Double(index) * 0.23).truncatingRemainder(dividingBy: 2)
                    let t = reduced ? 0.15 + Double(index) * 0.14 : (phase < 1 ? phase : 2 - phase)
                    let point = position(t)
                    let frame = reduced ? "idle" : (Int(time * 4 + Double(index)) % 2 == 0 ? "walk1" : "walk2")
                    let size: CGFloat = 38 * scale
                    Image("resident-\(guest.id)-\(wide ? "idle" : frame)").resizable()
                        .frame(width: size * (wide ? 2 : 1), height: size)
                        .scaleEffect(x: phase < 1 || reduced ? 1 : -1)
                        .position(x: point.x * scale, y: (point.y - (wide ? 40 : 16)) * scale)
                        .accessibilityHidden(true)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func position(_ t: Double) -> CGPoint {
        let route = art.portraitRoute?.map {
            CGPoint(x: $0.x * 390, y: $0.y * 390 / art.aspectRatio)
        } ?? path
        let segment = min(Int(t * Double(route.count - 1)), route.count - 2)
        let local = t * Double(route.count - 1) - Double(segment)
        let a = route[segment], b = route[segment + 1]
        return CGPoint(x: a.x + (b.x - a.x) * local, y: a.y + (b.y - a.y) * local)
    }
}

// MARK: - 건물 자리와 해금 내용

struct VillageSite {
    struct Slot { let x: CGFloat; let y: CGFloat; let size: CGFloat }
    let key: String
    let slot: Slot

    // design/art/src/village_kit.py SLOTS: 뒤 가운데, 왼쪽, 오른쪽, 앞 왼쪽, 앞 가운데, 앞 오른쪽
    private static let back = Slot(x: 198, y: 184, size: 142), left = Slot(x: 96, y: 204, size: 124)
    private static let right = Slot(x: 302, y: 208, size: 124), frontLeft = Slot(x: 58, y: 252, size: 112)
    private static let front = Slot(x: 160, y: 258, size: 120), frontRight = Slot(x: 262, y: 260, size: 116)

    private static let sites: [String: (String, Slot, String)] = [
        "도킹 게이트": ("gate", back, "손님을 맞이할 수 있어요"), "온실": ("greenhouse", left, "믹서기"),
        "창고": ("storage", right, "조리대, 보급 상자 Lv.1"), "손님 라운지": ("lounge", front, "종족 호감도"),
        "비보의 관제실": ("control", frontRight, "일일 주문"), "할머니의 다락방": ("attic", frontLeft, "첫 편지, 워프"),
        "얼음 부두": ("ice-dock", back, "펭글라, 별빛 목장"), "혜성 채굴장": ("comet-mine", left, "혜성 얼음 탱크"),
        "오로라 온천": ("aurora-spa", right, "프로스, 포자 농장"), "얼음 동굴": ("ice-cave", frontLeft, "문양 발견"),
        "보일러실": ("boiler-room", front, "에너지 x2"), "펭귄 마켓": ("penguin-market", frontRight, "생성기 추가 구매"),
        "버섯 착륙장": ("mushroom-pad", back, "무리무리, 화물 도크"), "포자 농장": ("spore-farm", left, "프라이팬"),
        "상단 캠프": ("caravan-camp", right, "꾸물 상단, 선호 보너스"), "할머니의 오두막": ("grandma-hut", frontLeft, "보급 상자 Lv2"),
        "나무 위 숙소": ("treehouse", front, "주민 입주"), "빛버섯 정원": ("glow-garden", frontRight, "별가루 제분소"),
        "구름 부두": ("cloud-pier", back, "옥토 선장"), "화물 도킹베이": ("cargo-bay", left, ""),
        "고래 정박지": ("whale-mooring", right, "루미웨일"), "상인 길드": ("merchant-guild", frontLeft, "급행 주문"),
        "터빈 발전탑": ("turbine-tower", front, "에너지 x4"), "하이퍼링크 사 지점": ("hyperlink-branch", frontRight, "라이벌"),
        "피뢰침 착륙장": ("rod-pad", back, "스파키"), "플라즈마 발전소": ("plasma-plant", left, "플라즈마 발전기"),
        "도마뱀 공방": ("lizard-workshop", right, "렙토, 대량 주문"), "번개 레일": ("lightning-rail", frontLeft, "이전 행성 방문 ·\u{00A0}일일\u{00A0}주문\u{00A0}하루\u{00A0}최대\u{00A0}4건"),
        "폭풍 관측소": ("storm-observatory", front, "생성기 Lv5"), "고대 기록 보관소": ("ancient-archive", frontRight, "보급 상자 Lv3"),
        "메아리 계곡 입구": ("echo-valley-gate", back, "에코링"), "유물 발굴 현장": ("dig-site", left, "유물 발굴기"),
        "부엉이 도서관": ("owl-library", right, "부엉 교수, 스토리 주문"), "봉인된 문": ("sealed-door", frontLeft, "제작자 정체"),
        "공명 탑": ("resonance-tower", front, "에너지 x8"), "메아리 광장": ("echo-plaza", frontRight, ""),
        "등대 꼭대기": ("lighthouse-top", back, "등대 점등"), "렌즈 공방": ("lens-workshop", left, "별빛 렌즈"),
        "등대 계단": ("lighthouse-stairs", right, "피날레 주문"), "할머니의 방": ("grandma-room", frontLeft, "마지막 편지"),
        "별의 아이 정원": ("star-child-garden", front, "노바"), "등대 섬 부두": ("island-pier", frontRight, "올드 루멘")
    ]

    static func site(for name: String) -> VillageSite? {
        sites[name].map { VillageSite(key: $0.0, slot: $0.1) }
    }

    func art(chapter: Int, stage: Int, isRevisiting: Bool = false) -> String {
        let prefix = Self.layeredPrefix(chapter: chapter, isRevisiting: isRevisiting) ?? "village-ch\(chapter)"
        return "\(prefix)-\(key)-\(stage)"
    }

    static func layeredPrefix(chapter: Int, isRevisiting: Bool) -> String? {
        switch chapter {
        case 1 where !isRevisiting: "orbit7"
        case 2: "frostia"
        case 3: "verdan"
        case 4: "nebula"
        case 5: "voltara"
        case 6: "echo"
        case 7: "last-light"
        default: nil
        }
    }

    static func unlock(for name: String) -> String { sites[name]?.2 ?? "" }
}
