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
    @State private var buildingPulse = 0
    @AccessibilityFocusState(for: .voiceOver) private var menuFocus: VillageNavigationBar.Item?
    @AccessibilityFocusState(for: .voiceOver) private var balanceFocus: ShopScreen.Tab?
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
    @State private var wardrobeOriginRevision: Int?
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
    @AccessibilityFocusState(for: .voiceOver) private var focusesWarpHeader: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduced

    private static let dockingGateID = 11
    private struct CompletedVillage {
        let chapter: Int
        let total: Int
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
        let buildings = completedVillage == nil ? revisitedBuildings ?? game.buildings : []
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
        let fullSize = CGSize(width: size.width, height: size.height + safeArea.top + safeArea.bottom)
        let bottom: CGFloat = 10
        let rail = VillageNavigationBar.inset(for: size.width)
        let headerSpacing = Theme.Spacing.medium
        let headerHeight = 4 + size.width * 0.15 + Theme.Touch.minimum + headerSpacing
        let viewport = CGRect(x: rail, y: headerHeight, width: max(1, size.width - rail),
                              height: max(1, size.height - headerHeight - bottom))
        let landscapeInsets = EdgeInsets(top: safeArea.top + headerHeight - 102, leading: safeArea.leading + rail,
                                        bottom: safeArea.bottom, trailing: safeArea.trailing)

        let baseFrame = art.map {
            RestorationLandscape<EmptyView>.paintingFrame(in: fullSize, safeArea: landscapeInsets, art: $0)
                .offsetBy(dx: 0, dy: -safeArea.top)
        } ?? .zero
        let targets = dockingGuide == nil
            ? restorationTargets(buildings, selectedID: selectedBuildingID)
            : [Self.dockingGateID]
        let repairCamera = RestorationCamera.restorationFraming(targets.compactMap { id in
            art?.sites.first { $0.id == id }
        }, in: baseFrame, viewport: viewport)
        let stroll = art?.isPortrait == true && selectedSite == nil && dockingGuide == nil
        let repairSite = targets.first.flatMap { id in art?.sites.first { $0.id == id } }
        let focusSite = isRevisiting || isComplete ? nil : repairSite
        let entrance = focusSite?.entrance
        let meetingPoint = entrance.map { door in
            CGPoint(x: min(0.83, max(0.16, door.x + 0.03)), y: min(0.97, door.y + 0.073))
        } ?? CGPoint(x: 0.48, y: 0.569)
        let automatic = stroll
            ? RestorationCamera.promenade(site: focusSite, in: baseFrame, viewport: viewport, width: size.width)
            : repairCamera
        let restingCamera = villageCamera(automatic: automatic, overviewOnly: !stroll && (isRevisiting || isComplete))
            .bounded(in: baseFrame)
        let camera = cameraGesture ?? restingCamera
        let frame = camera.frame(for: baseFrame)

        let content = ZStack {
            if let art {
                let visibleSites = viewport.offsetBy(dx: -frame.minX, dy: -frame.minY)
                let headerCenter = safeArea.top + headerHeight - Theme.Touch.minimum / 2
                RestorationLandscape(art: art, complete: isComplete,
                                     backgroundFrame: baseFrame.offsetBy(dx: 0, dy: safeArea.top),
                                     frame: frame.offsetBy(dx: 0, dy: safeArea.top),
                                     headerCenter: headerCenter,
                                     headerBottom: headerCenter + VillageWarpHeader.surfaceHeight / 2,
                                     buildings: buildings) { scale, progress in
                    RestorationVillageScene(art: art, buildings: buildings, selectedID: selectedBuildingID,
                                            pulse: buildingPulse, progress: progress, complete: isComplete,
                                            visibleSites: visibleSites, selectBuilding: selectBuilding) {
                        Decorations(items: game.station.wardrobe.ownedItems.filter { $0.kind == .decor }, scale: scale, art: art)
                        Residents(guests: villageResidents(game: game, chapter: chapter), scale: scale,
                                  art: art, reduced: reduced)
                        if celebration == nil {
                            VillageYuriWalker(store: store, chapter: chapter, portraitRoute: art.portraitRoute,
                                              scalesWithMap: true,
                                              performs: acceptsNavigationButtons && strollingAutomatically && stroll
                                                  && dockingGuest == nil && store.firstGateFollowUp == nil,
                                              destination: walkingSite?.entrance ?? (art.isPortrait ? meetingPoint : nil),
                                              approach: walkingSite?.approach ?? focusSite?.approach ?? [],
                                              dockingGuest: dockingGuest,
                                              onDockingArrival: {
                                                  dockingGuestDidArrive(revision: dockingRevision)
                                              })
                                .id(chapter)
                        }
                    }
                }
                .animation(reduced ? nil : .easeInOut(duration: 0.24), value: cameraTransition)
                .contentShape(Rectangle())
                .overlay {
                    VillageMapInput(camera: camera, frame: baseFrame, top: safeArea.top,
                                    enabled: acceptsNavigation, restoreRevision: dockingRevision,
                                    isCurrent: { dockingRevision == store.restoreRevision },
                                    change: { next in
                        cameraGesture = next
                        if let next, acceptsNavigation {
                            selectedBuildingID = nil
                            cameraMode = .manual(next)
                        }
                    }, tap: { point in
                        guard viewport.contains(point) else { return }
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

                if cameraGesture == nil, let site = selectedSite,
                   let building = buildings.first(where: { $0.id == site.id }) {
                    let bounds = site.outline.boundingRect.applying(RestorationCamera.siteTransform(in: frame))
                    let showAbove = bounds.midY > viewport.midY
                    VillageBubbleLayout(target: bounds, above: showAbove, bottomInset: bottom, rail: rail) {
                        buildingCard(building, isRevisiting: isRevisiting)
                        VillageBubbleTail(pointsDown: showAbove)
                            .fill(ToyPlanetSurface.cream)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                }

            }
            VStack(spacing: headerSpacing) {
                if !isRevisiting {
                    VillageHUD(store: store, width: size.width, profileFocus: $profileFocused,
                               current: { acceptsNavigationButtons }, profile: {
                                   guard acceptsNavigationButtons else { return }
                                   profileFocused = false
                                   showsProfile = true
                               }, shop: { tab in
                                   guard acceptsNavigationButtons, dockingRevision == store.restoreRevision else { return }
                                   if tab == .convenience {
                                       balanceFocus = nil
                                       refillSession = UUID()
                                   } else {
                                       openShop(tab, fromBalance: true)
                                   }
                               }, balanceFocus: $balanceFocus)
                } else {
                    BoundedButton(actionID: "village.return.\(warpEntryRevision).\(isWarpEntryCurrent())",
                                  style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum, surfaceTone: .cream),
                                  isCurrent: isWarpEntryCurrent, action: {
                        returnToProgressVillage(revision: warpEntryRevision)
                    }) {
                        Label("현재 마을로", systemImage: "chevron.left")
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                let showsMarketShortcut = !isRevisiting && chapter > 2
                VillageWarpHeader(name: Self.planets[chapter - 1], done: done, total: total, width: size.width,
                                  revision: warpEntryRevision, isCurrent: isWarpEntryCurrent) {
                    openWarpMap(revision: warpEntryRevision)
                }
                .accessibilityFocused($focusesWarpHeader)
                .accessibilityValue(art == nil ? "" : Double(camera.scale).formatted(.percent.precision(.fractionLength(0))))
                .accessibilityActions {
                    if let art, acceptsNavigation {
                        cameraActions(art: art, buildings: buildings, hasTargets: !targets.isEmpty && !isRevisiting,
                                      camera: camera, frame: baseFrame, viewport: viewport)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .overlay(alignment: .leading) {
                    HStack(spacing: Theme.Spacing.tight) {
                        clueButton(building: nil)
                            .frame(width: showsMarketShortcut ? 68 : 88)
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
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, size.width * 0.03)
            .padding(.top, 4)

            VillageNavigationBar(size: size, wardrobeRevision: dockingRevision, hasCatalogReward: game.catalogCollection.hasPending,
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
                case .wardrobe:
                    guard wardrobeOriginRevision == nil, dockingRevision == store.restoreRevision else { return }
                    wardrobeOriginRevision = dockingRevision
                    showsWardrobe = true
                case .guests:
                    guestsFocused = false
                    showsGuests = true
                }
            }
            .disabled(!acceptsNavigationButtons)
            .padding(.top, size.height * 0.06)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .foregroundStyle(ToyPlanetPanels.panelInk)
        .onAppear {
            if let resumed = store.takeResumedDockingOrder(), store.firstGateFollowUp != nil,
               !dockingRevealObscured, resumed == store.dockingOrderReveal() {
                dockingOrderReveal = resumed
            }
            recoverFirstGateFollowUp()
            guard store.firstGateFollowUp == nil, !isRevisiting, selectedBuildingID == nil else { return }
            guard strollingAutomatically else { return }
            if game.guidesGate { selectBuilding(Self.dockingGateID) }
            else if game.guidesGreenhouse { selectBuilding(12) }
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
            wardrobeOriginRevision = nil
            showsWardrobe = false
            if menuFocus == .catalog || menuFocus == .wardrobe { menuFocus = nil }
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

        return content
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
                    if store.pendingEnergyRefill != nil { store.cancelEnergyRefill() }
                    refillSession = nil
                    if voiceOver && acceptsNavigationButtons { balanceFocus = .convenience }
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
                        requestWarpHeaderFocus(revision: revision)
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
        .fullScreenCover(isPresented: $showsWardrobe, onDismiss: restoreWardrobeFocus) {
            if wardrobeOriginRevision == store.restoreRevision {
                WardrobeScreen(store: store)
                    .dynamicTypeSize(MergeOrbitApp.gameTextSize)
            }
        }
        .fullScreenCover(item: $lightingQuote, onDismiss: {
            if voiceOver, acceptsNavigationButtons, selectedBuildingID != nil {
                focusesBuildingCard = true
            }
        }) { quote in
            LighthouseLightingPopup(game: store.game, building: quote.building, close: {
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
        .sheet(item: $reading, onDismiss: restoreClueFocus) { request in
            if request.revision == store.restoreRevision, reading?.id == request.id {
                FirstLightReader(clues: FirstLight.clues(in: store.game, buildingID: request.building)) {
                    guard reading?.id == request.id, request.revision == store.restoreRevision else { return }
                    reading = nil
                }
                .presentationDetents([.large])
                .presentationBackground(ToyPlanetSurface.cream)
            }
        }
        .sheet(isPresented: $showsPenguinMarket) {
            PenguinMarketSheet(store: store)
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
        balanceFocus = nil
        shopTab = tab
        shopOriginRevision = store.restoreRevision
        shopFocused = false
        showsShop = true
    }

    private func restoreWardrobeFocus() {
        guard !showsWardrobe, let revision = wardrobeOriginRevision else { return }
        wardrobeOriginRevision = nil
        guard revision == store.restoreRevision, voiceOver, acceptsNavigationButtons,
              UIApplication.shared.applicationState == .active else { return }
        menuFocus = .wardrobe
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
        if let balanceOrigin { balanceFocus = balanceOrigin } else { shopFocused = true }
        balanceOrigin = nil
    }

    private func clueButton(building: Int?) -> some View {
        let revision = store.restoreRevision
        let source = building ?? 0
        let current = { canReadClues(building: building, revision: revision) }
        return BoundedClayAction(actionID: "clue.\(source).\(revision)",
                                 style: ClayActionStyle(tone: .sky, height: Theme.Touch.minimum, surfaceTone: .cream),
                                 isCurrent: current, requiresSingleContact: true) {
            guard current() else { return }
            let request = Reading(revision: revision, building: building)
            canReturnToRestoredVillage = canRestoreClueFocus
            restoredClueFocusRevision = nil
            readingOrigin = request
            reading = request
        } label: {
            Text("지난 단서").font(.jua(.subheadline)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .disabled(!current())
        .accessibilityLabel(building == nil ? "오빗 7호 지난 단서" : "이 건물의 지난 단서")
        .accessibilityFocused($clueFocus, equals: source)
    }

    private func canReadClues(building: Int?, revision: Int) -> Bool {
        revision == store.restoreRevision && acceptsNavigationButtons && dockingGuide == nil
            && (building == nil || selectedBuildingID == building)
            && !FirstLight.clues(in: store.game, buildingID: building).isEmpty
    }

    private func restoreClueFocus() {
        guard reading == nil, let origin = readingOrigin else { return }
        readingOrigin = nil
        let revision = store.restoreRevision
        if origin.revision == revision {
            guard voiceOver, acceptsNavigationButtons else { return }
            clueFocus = origin.building == selectedBuildingID ? origin.building ?? 0 : 0
        } else if revision == origin.revision + 1, canReturnToRestoredVillage, canRestoreClueFocus {
            restoredClueFocusRevision = revision
        }
    }

    private func restorationTargets(_ buildings: [Building], selectedID: Int?) -> [Int] {
        let unfinished = buildings.filter { !$0.isComplete }
        let current = unfinished.first { $0.id == selectedID }
            ?? unfinished.first { $0.isUnlocked && $0.stage > 0 }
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
    private func cameraActions(art: RestorationVillageArt, buildings: [Building], hasTargets: Bool,
                               camera: RestorationCamera, frame: CGRect, viewport: CGRect) -> some View {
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
                Button("\(building.name), \(buildingStatus(building))") {
                    guard acceptsNavigation else { return }
                    let destination = RestorationCamera.framing([site.outline.boundingRect], in: frame, viewport: viewport)
                    moveCamera(to: .manual(destination))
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
        selectedBuildingID = id
        buildingPulse += 1
    }

    private func buildingCard(_ building: Building, isRevisiting: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: Theme.Spacing.tight) {
                VStack(alignment: .leading, spacing: Theme.Spacing.hairline) {
                    Text(building.name)
                        .font(.jua(.subheadline))
                        .accessibilityAddTraits(.isHeader)
                    Text(buildingStatus(building))
                        .font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityFocused($focusesBuildingCard)
                Spacer(minLength: 0)
                CloseButton(label: "건물 카드 닫기", size: .compact) {
                    if acceptsNavigationButtons { selectedBuildingID = nil }
                }
            }
            if !FirstLight.clues(in: store.game, buildingID: building.id).isEmpty {
                clueButton(building: building.id)
            }
            if !isRevisiting {
                if let cost = building.cost, building.isUnlocked {
                    let rewards = completionRewardPreview(for: building)
                    if !rewards.isEmpty {
                        completionRewards(rewards)
                    }
                    if building.requiresLighthouseEmber {
                        lightingEntry(building, cost: cost)
                    } else {
                        upgradeButton(building, cost: cost)
                    }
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
            }
        }
        .padding(7)
        .background { ClaySurface(radius: 18, tone: .cream) }
        .accessibilityElement(children: .contain)
        .task(id: building.id) { focusesBuildingCard = true }
    }

    private func completionRewardPreview(for building: Building) -> [ItemCardReward] {
        var rewards = store.game.rewards(for: building)
        guard building.id == ProcessingMachine.counter.unlockBuildingID,
              let counterIndex = rewards.firstIndex(of: .processingMachine(.counter)),
              counterIndex > 0 else { return rewards }
        let counter = rewards.remove(at: counterIndex)
        rewards.insert(counter, at: 0)
        return rewards
    }

    private func completionRewards(_ rewards: [ItemCardReward]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            Text("완공 보상")
                .font(.jua(.caption))
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Theme.Spacing.small) {
                    ForEach(rewards, id: \.self) { reward in
                        VStack(spacing: Theme.Spacing.hairline) {
                            completionRewardArt(reward)
                            Text(completionRewardName(reward))
                                .font(.jua(.caption))
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)

                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    ForEach(rewards, id: \.self) { reward in
                        HStack(spacing: Theme.Spacing.tight) {
                            completionRewardArt(reward)
                            Text(completionRewardName(reward))
                                .font(.jua(.caption))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(Theme.Spacing.small)
        .background(Theme.Palette.sky.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }

    private func completionRewardArt(_ reward: ItemCardReward) -> some View {
        Group {
            switch reward {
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
                .font(.jua(.subheadline))
                .buttonStyle(ClayActionStyle(tone: .action, height: Theme.Touch.minimum))
            } else {
                if game.pendingSpecials.contains(where: { $0.kind == .starlightLens }) {
                    lightingHint("보드에 한 칸을 비워 별빛 렌즈를 놓아요")
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        lightingHint(lightingLensHint(at: store.gameplayTime))
                    }
                }
                Button("보드로 가기") {
                    guard acceptsNavigationButtons, store.game.buildings.contains(building),
                          !store.game.hasLighthouseEmber else { return }
                    isLeaving = true
                    onClose()
                }
                .font(.jua(.subheadline))
                .buttonStyle(ClayActionStyle(tone: .action, height: Theme.Touch.minimum))
                .accessibilityHint("보드에서 별빛 렌즈를 열어요")
            }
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

    private func buildingStatus(_ building: Building) -> String {
        if building.id == Self.dockingGateID && store.game.guidesGate {
            return "할머니의 오빗 7호 · 첫 수리로 \(building.maxStage)단계까지 완공해요"
        }
        if building.id == Self.dockingGateID && building.isComplete {
            return "완성 · \(buildingReward(building)) · 먼 항로에서 ‘어서 와’라는 긴 불빛이 돌아왔어요."
        }
        if building.id == 12 && !building.isComplete {
            if showsArrivalLine && store.game.guidesGreenhouse { return FirstLight.arrival }
            if store.game.buildings.contains(where: { $0.id == Self.dockingGateID && $0.isComplete }) {
                return "긴 불빛이 온 곳은? · 온실을 완성하면 믹서가 열려요."
            }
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
        let unlock = VillageSite.unlock(for: building.name)
        let game = store.game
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

    private func upgradeButton(_ building: Building, cost: Int) -> some View {
        let shortfall = max(0, cost - store.game.station.credits)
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
        return VStack(spacing: 3) {
            BoundedClayAction(actionID: quote,
                              style: ClayActionStyle(tone: .action, height: Theme.Touch.minimum,
                                                     insets: EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8),
                                                     disabledTone: .gray),
                              isCurrent: isCurrent, requiresSingleContact: true) {
                build(building)
            } label: {
                HStack(spacing: Theme.Spacing.compact) {
                    Text("업그레이드").font(.jua(.subheadline))
                    CurrencyAmount(currency: .credits, amount: cost, iconSize: 18)
                        .font(.subheadline.bold())
                }
            }
            .disabled(!store.game.canBuild(building))
            .accessibilityLabel("업그레이드, 금화 \(cost.formatted())")
            .accessibilityValue([
                shortfall > 0 ? "금화 \(shortfall.formatted()) 부족" : "",
                needsRoom ? "생성기를 놓을 보드 빈칸 필요" : ""
            ].filter { !$0.isEmpty }.joined(separator: ", "))

            if building.requiresFinaleDelivery && !store.game.finaleDelivered {
                Text("피날레 주문을 먼저 완료해요")
                    .font(.caption.weight(.semibold))
            }
            if shortfall > 0 {
                Text("금화 \(shortfall.formatted()) 부족")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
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
        guard notice == nil, store.build(building) else { return }
        showsArrivalLine = false
        let stage = store.game.buildings.first { $0.id == building.id }?.stage ?? building.stage + 1
        let finishes = stage == building.maxStage
        let finishesVillage = finishes && buildings.allSatisfy { $0.id == building.id || $0.isComplete }
        if finishesVillage {
            completedVillage = CompletedVillage(chapter: chapter, total: buildings.reduce(0) { $0 + $1.maxStage })
        }
        if chapter == 1, building.id == Self.dockingGateID, building.stage == 0 {
            let orders = store.game.station.displayOrders
            let plantOrder = orders.first { $0.item.chain == .hydrofarm }
            pendingDockingGuest = plantOrder?.guest ?? orders.first?.guest
            dockingOrderReveal = store.dockingOrderReveal()
        }
        let reward = finishes ? buildingReward(building) : ""
        notice = BuildNotice(restoreRevision: store.restoreRevision,
                             chapter: chapter, buildingID: building.id, name: building.name,
                             fromStage: building.stage, stage: stage, maxStage: building.maxStage, unlock: reward.isEmpty ? nil : reward)
    }
}

// UIKit supplies raw touch membership on iOS 17. The layer sits over the painting only.
// Keep the original site buttons for VoiceOver and use their exact paths for pointer input.
private struct VillageMapInput: UIViewRepresentable {
    let camera: RestorationCamera
    let frame: CGRect
    let top: CGFloat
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
            return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 - (input?.top ?? 0))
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
            rebase()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let input, input.enabled, input.isCurrent(), let initial,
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
            guard contacts.isEmpty else { rebase(); return }
            if !moved, !hadMultipleContacts, let input, input.enabled, input.isCurrent() {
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
        }
    }
}

private struct VillageNavigationBar: View {
    enum Item: String, CaseIterable {
        case catalog = "도감", shop = "상점", merge = "머지", wardrobe = "옷장", guests = "손님"

        func artwork(compact: Bool) -> (scale: CGFloat, dx: CGFloat, dy: CGFloat) {
            switch self {
            case .catalog: (0.96, 0.0008, compact ? -0.09 : 0.32)
            case .shop: (1.06, -0.0005, compact ? -0.24 : 0.09)
            case .merge: (0.84, 0, compact ? 2.15 : 2.7)
            case .wardrobe: (1.015, 0, compact ? 0.15 : 1.32)
            case .guests: (0.94, -0.0007, compact ? -2.29 : -2.8)
            }
        }

        var asset: String {
            switch self {
            case .catalog: "clay-catalog"
            case .shop: "toy-planet-hud-shop-bag"
            case .merge: "clay-merge"
            case .wardrobe: "clay-wardrobe"
            case .guests: "porong-face"
            }
        }
    }

    let size: CGSize
    let wardrobeRevision: Int
    let hasCatalogReward: Bool
    let isCurrent: () -> Bool
    let shopFocused: AccessibilityFocusState<Bool>.Binding
    let guestsFocused: AccessibilityFocusState<Bool>.Binding
    let menuFocus: AccessibilityFocusState<Item?>.Binding
    let select: (Item) -> Void

    static func inset(for width: CGFloat) -> CGFloat { min(98, max(70, width * 0.21)) }

    var body: some View {
        let side = min(76, max(46, min(size.width * 0.17, (size.height - 225) / 5)))
        VStack(spacing: min(16, max(8, size.height * 0.018))) {
            ForEach(Item.allCases, id: \.self) { item in
                let primary = item == .merge
                let width = side
                let cornerRadius = width * 0.33
                let art = item.artwork(compact: size.width < 400)
                let button = BoundedButton(actionID: item, style: ClayPressStyle(),
                                           isCurrent: isCurrent, requiresSingleContact: true, action: { select(item) }) {
                    VStack(spacing: 0) {
                        Group {
                            if item == .wardrobe, UIImage(named: item.asset) == nil {
                                Image(systemName: "hanger").resizable()
                            } else {
                                Image(decorative: item.asset).resizable()
                            }
                        }
                            .scaledToFit()
                            .frame(width: width * 0.706, height: width * 0.706)
                            .scaleEffect(art.scale)
                            .offset(x: art.dx * size.width, y: art.dy)
                        Text(item.rawValue).font(.jua(width * 0.244))
                            .frame(height: width * 0.265)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(.top, width * 0.029)
                    .frame(width: width, height: width * 1.153, alignment: .top)
                    .background { VillageNavigationDecoration.surface(radius: cornerRadius, honey: primary) }
                    .contentShape(Rectangle())
                }
                .overlay {
                    if item == .catalog && hasCatalogReward {
                        VillageNavigationDecoration.catalogBadge(radius: cornerRadius)
                    }
                }
                .accessibilityLabel(Text(item == .catalog && hasCatalogReward
                                         ? "도감, 받을 보상 있음" : item.rawValue))
                if item == .shop {
                    button.accessibilityFocused(shopFocused)
                } else if item == .guests {
                    button.accessibilityFocused(guestsFocused)
                } else if item == .wardrobe {
                    button.id(wardrobeRevision).accessibilityFocused(menuFocus, equals: item)
                } else {
                    button.accessibilityFocused(menuFocus, equals: item)
                }
            }
        }
        .foregroundStyle(ToyPlanetSurface.ink)
        .frame(width: Self.inset(for: size.width))
    }
}

private enum VillageNavigationDecoration {
    static func surface(radius: CGFloat, honey: Bool = false) -> some View {
        let top = honey ? Color(red: 1, green: 233 / 255, blue: 131 / 255)
                        : Color(red: 1, green: 253 / 255, blue: 245 / 255)
        let bottom = honey ? Color(red: 1, green: 179 / 255, blue: 63 / 255)
                           : Color(red: 1, green: 230 / 255, blue: 206 / 255)
        let lilac = Color(red: 0.66, green: 0.52, blue: 0.78)
        return ClaySurface(radius: radius, tone: .custom(top: top, bottom: bottom),
                           shadowTint: lilac.opacity(0.42), elevation: .toolbar)
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(.linearGradient(stops: [
                        .init(color: .clear, location: 0.75),
                        .init(color: ToyPlanetSurface.ink.opacity(0.16), location: 1)
                    ], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    static func catalogBadge(radius: CGFloat) -> some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let outline = UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius,
                                                bottomTrailingRadius: radius, topTrailingRadius: radius)
                .path(in: bounds)
            CatalogPendingDot()
                .position(topRightContour(of: outline, in: bounds, radius: radius))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static func topRightContour(of outline: Path, in bounds: CGRect, radius: CGFloat) -> CGPoint {
        // The badge center follows the actual rounded surface along the corner diagonal.
        var outside: CGFloat = 0
        var inside = radius
        for _ in 0..<8 {
            let inset = (outside + inside) / 2
            if outline.contains(CGPoint(x: bounds.maxX - inset, y: bounds.minY + inset)) {
                inside = inset
            } else {
                outside = inset
            }
        }
        let inset = (outside + inside) / 2
        return CGPoint(x: bounds.maxX - inset, y: bounds.minY + inset)
    }

    static var progressRecess: some View {
        let shape = Capsule()
        return shape.fill(.linearGradient(colors: [
            Color(red: 237 / 255, green: 225 / 255, blue: 1),
            Color(red: 246 / 255, green: 238 / 255, blue: 1)
        ], startPoint: .top, endPoint: .bottom))
        .overlay {
            shape.strokeBorder(.linearGradient(colors: [ToyPlanetSurface.ink.opacity(0.20), .white.opacity(0.80)],
                                               startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    static var groove: some View {
        Capsule()
            .fill(ToyPlanetSurface.ink.opacity(0.16))
            .frame(width: 1.5, height: 18)
            .shadow(color: .white.opacity(0.85), radius: 0, x: 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    static func chevron(size: CGFloat) -> some View {
        Image(systemName: "chevron.right")
            .font(.system(size: size, weight: .heavy))
            .frame(width: size)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

private struct VillageBubbleLayout: Layout {
    let target: CGRect
    let above: Bool
    let bottomInset: CGFloat
    let rail: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }

        let inset: CGFloat = 14
        let width = min(238, max(0, bounds.width - rail - 2 * inset))
        let card = subviews[0]
        let pointer = subviews[1]
        let height = card.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let targetX = bounds.minX + target.midX
        let x = min(max(targetX - width / 2, bounds.minX + rail + inset), bounds.maxX - inset - width)
        let top = bounds.minY + 128
        let bottom = max(top + height, bounds.maxY - bottomInset)
        let gap: CGFloat = 12
        let targetY = bounds.minY + (above ? target.minY : target.maxY)
        let y = min(max(above ? targetY - gap - height : targetY + gap, top), bottom - height)
        let pointerX = min(max(targetX, x + 20), x + width - 20)
        let pointerY = above ? y + height - 2 : y - gap + 2

        pointer.place(at: CGPoint(x: pointerX, y: pointerY), anchor: .top,
                      proposal: ProposedViewSize(width: 16, height: gap))
        card.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                   proposal: ProposedViewSize(width: width, height: height))
    }
}

private struct VillageBubbleTail: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        let base = pointsDown ? rect.minY : rect.maxY
        let tip = pointsDown ? rect.maxY : rect.minY
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: base))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: tip),
                              control: CGPoint(x: rect.midX - 1, y: tip))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: base),
                              control: CGPoint(x: rect.midX + 1, y: tip))
            path.closeSubpath()
        }
    }
}

private struct PenguinMarketSheet: View {
    let store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: PurchaseConfirmation?

    private struct PurchaseConfirmation {
        let quote: GeneratorPurchaseQuote
        let revision: Int
    }
    @State private var notice: String?

    private var market: Building? { store.game.buildings.first { $0.id == penguinMarketID } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: Theme.Spacing.regular) {
                ClayTitle(title: "펭귄 마켓")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: Theme.Touch.minimum, alignment: .leading)
                CloseButton(label: "펭귄 마켓 닫기", size: .compact) { dismiss() }
            }
            .padding(Theme.Inset.panel)
            .background(ToyPlanetSurface.cream)

            ScrollView {
                VStack(spacing: Theme.Spacing.regular) {
                    if store.game.generatorPurchaseQuote(for: .miner) == .failure(.marketLocked) {
                        lockedMarket
                    } else {
                        marketSummary
                        if let notice {
                            marketCard {
                                Text(notice).font(.subheadline.bold())
                            }
                        }
                        let chains = store.game.board.generatorChains
                        ForEach(ItemChain.allCases.filter { chains.contains($0) }, id: \.self) { chain in
                            offer(for: chain)
                        }
                    }
                }
                .padding(Theme.Inset.panel)
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(ToyPlanetPanels.lavender.ignoresSafeArea())
        .foregroundStyle(ToyPlanetSurface.ink)
        .preferredColorScheme(.light)
        .onChange(of: store.restoreRevision) { _, revision in
            if confirmation?.revision != revision { confirmation = nil }
            notice = nil
        }
        .alert("추가 생성기 구매", isPresented: Binding(
            get: { confirmation != nil },
            set: { if !$0 { confirmation = nil } }
        ), presenting: confirmation) { request in
            Button("구매", role: nil) { purchase(request) }
            Button("취소", role: .cancel) {}
        } message: { request in
            let quote = request.quote
            Text("\(quote.generator.name) Lv\(quote.generator.level)\n금화 \(quote.price.amount.formatted())")
        }
    }

    private var marketSummary: some View {
        marketCard {
            VStack(spacing: Theme.Spacing.small) {
                if let art = RestorationVillageArt.chapter(2),
                   let site = art.sites.first(where: { $0.id == penguinMarketID }) {
                    RestorationThumbnail(art: art, site: site, stage: 3, maximum: 3)
                        .frame(width: 86, height: 70)
                        .accessibilityHidden(true)
                }
                PenguinMarketBalance(credits: store.game.station.credits)
                Text("같은 레벨의 생성기끼리 합치면 강화돼요.")
                    .font(.subheadline)
            }
        }
    }

    private var lockedMarket: some View {
        marketCard {
            VStack(spacing: Theme.Spacing.small) {
                VillageClayIcon("clay-lock", symbol: "lock.fill")
                    .frame(width: 32, height: 32)
                Text("펭귄 마켓을 완공하면 생성기를 살 수 있어요")
                    .font(.headline)
                if let market {
                    Text("건설 \(market.stage)/\(market.maxStage)단계").font(.subheadline)
                }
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
        // 구매할 수 없는 행에도 기획 가격을 표시한다. 실제 구매에는 현재 생성기 견적을 사용한다.
        let previewPrices = [1: 800, 2: 2_000, 3: 5_000, 4: 12_000]
        let price = quote?.price.amount ?? level.flatMap { previewPrices[$0] }
        return marketCard {
            VStack(spacing: Theme.Spacing.small) {
                ItemArt(name: "base-\(chain.rawValue)")
                    .frame(width: 72, height: 72)
                    .background(ToyPlanetPanels.lavender, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                Text(chain.generatorName)
                    .font(.jua(.headline))
                    .accessibilityAddTraits(.isHeader)
                if let level {
                    if price != nil {
                        ViewThatFits(in: .horizontal) {
                            Text("현재 Lv\(level) → 합치면 Lv\(level + 1)")
                                .fixedSize(horizontal: true, vertical: true)
                            VStack(spacing: Theme.Spacing.hairline) {
                                Text("현재 Lv\(level)")
                                Text("합치면 Lv\(level + 1)")
                            }
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("현재 레벨 \(level), 합치면 레벨 \(level + 1)")
                    } else {
                        Text("현재 Lv\(level)").font(.subheadline)
                    }
                }
                if case .failure(let failure) = outcome {
                    Text(message(for: failure)).font(.subheadline.bold())
                }
                if let price {
                    Button {
                        guard let quote, revision == store.restoreRevision else { return }
                        confirmation = PurchaseConfirmation(quote: quote, revision: revision)
                    } label: {
                        VStack(spacing: Theme.Spacing.tight) {
                            Text("구매").font(.jua(.subheadline))
                            CurrencyAmount(currency: .credits, amount: price, iconSize: 24)
                        }
                    }
                    .buttonStyle(ClayActionStyle(tone: .currencyPrice, height: 56, disabledTone: .gray))
                    .disabled(quote == nil)
                    .accessibilityLabel("\(chain.generatorName) 구매, 금화 \(price.formatted())")
                }
            }
        }
    }

    private func marketCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Theme.Inset.panel)
            .frame(maxWidth: .infinity)
            .background { ClaySurface(radius: 20) }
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
        let label = Text("보유 금화").font(.subheadline.bold())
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
    let width: CGFloat
    let revision: Int
    let isCurrent: () -> Bool
    let action: () -> Void

    var body: some View {
        let h: CGFloat = width < 400 ? 34 : 37
        let side = h * 1.19
        BoundedButton(actionID: "village.warp.\(revision).\(isCurrent())", style: ClayPressStyle(depth: 0),
                      isCurrent: isCurrent, requiresSingleContact: true, action: action) {
            ZStack(alignment: .leading) {
                VillageHUDStrip(colors: [Color(red: 1, green: 0.996, blue: 0.96),
                                         Color(red: 1, green: 0.92, blue: 0.8)], start: 0.42, slant: -0.19)
                Image(decorative: "toy-planet-hud-star").resizable().scaledToFit()
                    .frame(width: side, height: side)
                    .offset(x: h * 0.42 - side / 2)
                HStack(spacing: 6) {
                    Text(name).font(.jua(width * 0.041)).lineLimit(1).minimumScaleFactor(0.72)
                    Spacer(minLength: 0)
                    VillageNavigationDecoration.chevron(size: Theme.Spacing.medium)
                }
                .padding(.leading, h * 1.04).padding(.trailing, 12)
            }
            .foregroundStyle(ToyPlanetSurface.ink)
            .frame(width: min(width * 0.33, 150), height: h)
            .compositingGroup()
            .shadow(color: .purple.opacity(0.18), radius: 3, y: 3)
            .frame(height: Self.surfaceHeight)
            .contentShape(Rectangle())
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
        "도킹 게이트": ("gate", back, "손님 입장, 주문판"), "온실": ("greenhouse", left, "하이드로팜, 믹서기"),
        "창고": ("storage", right, "창고 4칸, 조리대, 보급 상자 Lv.1"), "손님 라운지": ("lounge", front, "종족 호감도"),
        "비보의 관제실": ("control", frontRight, "일일 주문"), "할머니의 다락방": ("attic", frontLeft, "첫 편지, 워프"),
        "얼음 부두": ("ice-dock", back, "펭글라, 별빛 목장"), "혜성 채굴장": ("comet-mine", left, "혜성 얼음 탱크"),
        "오로라 온천": ("aurora-spa", right, "프로스, 포자 농장"), "얼음 동굴": ("ice-cave", frontLeft, "문양 발견"),
        "보일러실": ("boiler-room", front, "에너지 x2"), "펭귄 마켓": ("penguin-market", frontRight, "생성기 추가 구매"),
        "버섯 착륙장": ("mushroom-pad", back, "무리무리, 화물 도크"), "포자 농장": ("spore-farm", left, "프라이팬"),
        "상단 캠프": ("caravan-camp", right, "꾸물 상단, 선호 보너스"), "할머니의 오두막": ("grandma-hut", frontLeft, "보급 상자 Lv2"),
        "나무 위 숙소": ("treehouse", front, "주민 입주"), "빛버섯 정원": ("glow-garden", frontRight, "별가루 제분소"),
        "구름 부두": ("cloud-pier", back, "옥토 선장"), "화물 도킹베이": ("cargo-bay", left, ""),
        "고래 정박지": ("whale-mooring", right, "루미웨일"), "상인 길드": ("merchant-guild", frontLeft, "급행 주문"),
        "터빈 발전탑": ("turbine-tower", front, "에너지 x4"), "하이퍼링크 사 지점": ("hyperlink-branch", frontRight, "라이벌, 창고 +1"),
        "피뢰침 착륙장": ("rod-pad", back, "스파키"), "플라즈마 발전소": ("plasma-plant", left, "플라즈마 발전기"),
        "도마뱀 공방": ("lizard-workshop", right, "렙토, 대량 주문"), "번개 레일": ("lightning-rail", frontLeft, "이전 행성 방문, 일일 주문 4"),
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
