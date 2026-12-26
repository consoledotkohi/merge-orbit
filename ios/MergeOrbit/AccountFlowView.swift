import SwiftUI
import CryptoKit
import MergeOrbitCore

enum AccountPalette {
    static let ink = Color(red: 0.22, green: 0.15, blue: 0.34)
    static let violet = Color(red: 0.51, green: 0.40, blue: 0.75)
    static let tile = Color(red: 0.93, green: 0.90, blue: 0.99)
    static let cream = Color(red: 1, green: 0.94, blue: 0.75)
    static let dim = Color(red: 0.13, green: 0.10, blue: 0.26).opacity(0.61)
    static let danger = Color(red: 0.63, green: 0.10, blue: 0.21)
}

struct AccountHeading: View {
    @Environment(\.dynamicTypeSize) private var size
    let title: String
    var close: (() -> Void)?
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        Text(title)
            .font(size > .large ? .title.weight(.black) : Moonlight.heading)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, close == nil ? 12 : 56)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(LinearGradient(colors: [Color(red: 0.95, green: 0.90, blue: 1),
                                               Color(red: 0.87, green: 0.88, blue: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focused)
            .task(id: title) { await Task.yield(); focused = true }
            .overlay(alignment: .trailing) {
                if let close {
                    BoundedButton(actionID: title, style: ClayPressStyle(), requiresSingleContact: true,
                                  accountTransition: true, action: close) {
                        Image(systemName: "xmark").font(.title3.bold())
                            .frame(width: 44, height: 44).accountSurface(.plain)
                    }
                    .accessibilityLabel("\(title) 닫기")
                    .keyboardShortcut(.cancelAction)
                    .padding(.trailing, 10)
                }
            }
    }
}

extension View {
    func accountPaper() -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return self
            .foregroundStyle(AccountPalette.ink)
            .background(LinearGradient(colors: [Color(red: 1, green: 0.98, blue: 0.99),
                                                Color(red: 0.96, green: 0.93, blue: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(shape)
            .background(shape.fill(Color(red: 0.73, green: 0.64, blue: 0.89)).offset(y: 4))
            .shadow(color: .black.opacity(0.22), radius: 14, y: 10)
            .frame(maxWidth: 404)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .environment(\.colorScheme, .light)
    }

    func accountSurface(_ tone: AccountAction.Tone) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15)
        return background(LinearGradient(colors: tone.colors, startPoint: .top, endPoint: .bottom), in: shape)
            .background(shape.fill(tone.base).offset(y: 3))
    }

    func accountTile(_ fill: Color = AccountPalette.tile) -> some View {
        padding(12).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Keep the header outside the viewport, even while the keyboard changes the available height.
struct AccountPanel<Content: View>: View {
    let title: String
    var close: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @State private var measured: CGFloat = .infinity

    var body: some View {
        VStack(spacing: 0) {
            AccountHeading(title: title, close: close)
            ScrollView {
                VStack(spacing: 14, content: content)
                    .font(.body.weight(.heavy))
                    .frame(maxWidth: .infinity)
                    .padding(19)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { measured = $0 }
            }
            .frame(maxHeight: measured)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .accountPaper()
    }
}

struct AccountAction: View {
    enum Tone {
        case plain, gold, apple, google, danger
        var base: Color {
            switch self {
            case .apple: Color(red: 0.06, green: 0.05, blue: 0.11)
            case .gold: Color(red: 0.89, green: 0.57, blue: 0.23)
            default: Color(red: 0.74, green: 0.65, blue: 0.87)
            }
        }

        var colors: [Color] {
            switch self {
            case .plain: [.white, AccountPalette.tile, Color(red: 0.90, green: 0.84, blue: 1)]
            case .gold: [Color(red: 1, green: 0.98, blue: 0.78), Color(red: 1, green: 0.91, blue: 0.55), Color(red: 1, green: 0.84, blue: 0.46)]
            case .apple: [Color(red: 0.224, green: 0.196, blue: 0.267), Color(red: 0.098, green: 0.09, blue: 0.137)]
            case .google: [.white, .white]
            case .danger: [.white, Color(red: 1, green: 0.81, blue: 0.86)]
            }
        }
    }

    let title: String
    var tone: Tone = .gold
    var compact = false
    let perform: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        BoundedButton(actionID: title, style: ClayPressStyle(), requiresSingleContact: true,
                      accountTransition: true, action: perform) {
            HStack(spacing: 7) {
                if tone == .apple { Image(systemName: "apple.logo").accessibilityHidden(true) }
                if tone == .google { Image(decorative: "AccountR4Google").resizable().frame(width: 21, height: 21) }
                Text(title).fixedSize(horizontal: false, vertical: true)
            }
            .font(size > .large ? .headline.weight(.black) : .system(size: compact ? 16 : 18, weight: .black, design: .rounded))
            .foregroundStyle(tone == .apple ? .white : tone == .danger ? AccountPalette.danger : tone == .gold ? Color(red: 0.40, green: 0.23, blue: 0.09) : AccountPalette.ink)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: compact ? 46 : 54)
            .accountSurface(tone)
            .opacity(enabled ? 1 : 0.60)
        }
    }
}

struct NicknameEditor: View {
    @State private var draft: String
    @State private var failed = false
    @State private var submitted = false
    @FocusState private var typing: Bool
    let editing: Bool
    let save: (String) -> Bool
    let cancel: () -> Void

    init(initial: String, editing: Bool, save: @escaping (String) -> Bool, cancel: @escaping () -> Void) {
        _draft = State(initialValue: initial)
        self.editing = editing
        self.save = save
        self.cancel = cancel
    }

    private func submit() {
        guard !submitted, let name = PlayerProfile.validated(draft) else { return }
        typing = false
        submitted = save(name)
        failed = !submitted
    }

    var body: some View {
        AccountPanel(title: editing ? "닉네임 변경" : "어떻게 부를까요?") {
            if !typing {
                Image(decorative: "clay-yuri-default").resizable().scaledToFit().frame(height: 124)
                if !editing { Text("오빗 7호에 오신 걸 환영해요!").font(.title3.bold()) }
            }
            VStack(spacing: 6) {
                HStack { Text("닉네임"); Spacer(); Text("\(draft.count) / 10").monospacedDigit() }
                    .font(.footnote.bold())
                TextField("닉네임", text: $draft)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .textFieldStyle(.plain).multilineTextAlignment(.center)
                    .font(.title3.bold()).focused($typing).submitLabel(.done)
                    .onSubmit(submit)
                    .padding(.horizontal, 12).frame(minHeight: 50)
                    .background(.white, in: RoundedRectangle(cornerRadius: 13))
                    .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(AccountPalette.violet, lineWidth: 1.5) }
                    .accessibilityIdentifier("nickname.input")
                    .onChange(of: draft) { failed = false }
            }
            Text("한글·영문·숫자 2~10자 · 개인정보 제외\n같은 이름도 괜찮아요. 고유 ID로 구분해요.")
                .font(.footnote).multilineTextAlignment(.center)
            if failed || (!draft.isEmpty && PlayerProfile.validated(draft) == nil) {
                Text(failed ? "저장하지 못했어요. 다시 확인해 주세요." : "사용할 수 없는 이름이에요. 다른 이름을 골라 주세요.")
                    .font(.subheadline.bold()).foregroundStyle(AccountPalette.danger)
            }
            AccountAction(title: "✦ 랜덤 추천", tone: .plain) {
                if let next = PlayerProfile.suggestion(excluding: draft) { draft = next }
            }
            HStack {
                AccountAction(title: "취소", tone: .plain, perform: cancel)
                AccountAction(title: editing ? "변경하기" : "시작하기", perform: submit)
                    .disabled(PlayerProfile.validated(draft) == nil || submitted)
            }
        }
        .accessibilityAction(.escape, cancel)
    }
}

private struct LoginAttempt {
    let provider: IdentityProvider
    let exchange: IdentityExchange
    let result: IdentityComparison
    let local: Data?
    let recovering: Bool

    // The server exposes no stable provider account ID. Only match a verified remote record.
    var refusal: ReaderRefusal? {
        let remote: String
        if let bytes = result.account?.payload {
            remote = ReaderRefusal.player(in: bytes)?.uuidString ?? Data(SHA256.hash(data: bytes)).base64EncodedString()
        } else if let bytes = result.guest?.payload {
            // With no account progress, the guest save is the only record that can fail the reader check.
            remote = "guest." + (ReaderRefusal.player(in: bytes)?.uuidString ?? Data(SHA256.hash(data: bytes)).base64EncodedString())
        } else {
            return nil
        }
        return ReaderRefusal(.confirmation, client: exchange.client, player: ReaderRefusal.player(in: local),
                             record: provider.rawValue + "." + remote)
    }
}

private struct LoginSession: Codable {
    let token: String
    let player: UUID
    let expires: Date
    var revision: Int
    var provider: IdentityProvider?

    func refusal(_ client: CloudSaveClient) -> ReaderRefusal {
        ReaderRefusal(.session, client: client, player: player, record: token)
    }

    static func scope(_ client: CloudSaveClient) -> String {
        "identity.session." + (client.scope ?? "local")
    }

    @MainActor func save(_ client: CloudSaveClient) throws {
        let encoded = try JSONEncoder().encode(self).base64EncodedString()
        guard RecoveryKeyVault.save(encoded, scope: Self.scope(client)) else { throw IdentityFailure.invalid }
    }

    @MainActor static func load(_ client: CloudSaveClient, player: UUID) -> Self? {
        guard let string = RecoveryKeyVault.load(scope: scope(client)),
              let bytes = Data(base64Encoded: string),
              let session = try? JSONDecoder().decode(Self.self, from: bytes),
              session.player == player, session.expires > Date.now, session.token.hasPrefix("s_"),
              CloudSaveClient.isValidKey(String(session.token.dropFirst(2))) else { return nil }
        return session
    }
}

struct AccountFlowView: View {
    let store: GameStore?
    var gameCenter: AchievementProvider?
    var playGames: AchievementProvider?
    let enter: (GameStore) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var pending: LoginAttempt?
    @State private var choice: IdentityChoice?
    @State private var work: Task<Void, Never>?
    @State private var message: String?
    @State private var session: LoginSession?
    @State private var committing = false
    @State private var cancelling = false
    @State private var confirmationBlocked = false
    @State private var updateAlert: SyncIssue?
    @State private var linked: GameStore?
    private let client = CloudSaveClient.configured()

    private enum Page { case home, guest, auth, cancelled, offline, logout, platform, withdraw, delete, deleted, backup, title }
    // Scoped to this presentation and the verified session. No second copy of a save is written.
    private struct Preserved {
        let owner: UUID
        let revision: Int
        let title: String
        let bytes: Data
        let timestamp: String?
    }
    @State private var preserved: Preserved?
    @State private var page = Page.home
    @State private var provider = IdentityProvider.apple
    @State private var newGame = false
    @Environment(\.dynamicTypeSize) private var titleSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var providerName: String { provider == .apple ? "Apple" : "Google" }

    var body: some View {
        ZStack {
            if store == nil || page == .title { ClaySky().ignoresSafeArea() }
            else { AccountPalette.dim.ignoresSafeArea() }
            flowContent
        }
        .accountTextScale()
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: page)
        .presentationBackground(.clear)
        .environment(\.colorScheme, .light)
        .multilineTextAlignment(.center)
        .onChange(of: message) { if let message { AccessibilityNotification.Announcement(message).post() } }
        .syncUpdateAlert($updateAlert)
        .onAppear {
            guard let client, let store else { return }
            session = LoginSession.load(client, player: store.player.id)
            if let session, session.refusal(client).unresolved {
                showUpdate(.session)
            } else if guestRefusal(client)?.unresolved == true {
                showUpdate(.guest)
            }
        }
        .onChange(of: store?.restoreRevision) {
            if let preserved, store?.restoreRevision != preserved.revision { self.preserved = nil }
        }
        .onDisappear {
            preserved = nil
            work?.cancel()
            CloudSaveModel.shared.finishIdentity(requiresComparison: committing)
        }
        .interactiveDismissDisabled()
        .accessibilityAction(.escape, cancel)
    }

    private var homeClose: (() -> Void)? {
        guard page == .home else { return nil }
        return { cancel() }
    }

    @ViewBuilder private var flowContent: some View {
        if naming {
            NicknameEditor(initial: "", editing: false) { name in
                guard GameStore.needsStartChoice else { return false }
                let player = PlayerProfile(id: UUID(), nickname: name)
                newGame = true
                if let pending {
                    confirm(pending, choice: .account, newPlayer: player)
                } else {
                    let local = GameStore(startingProfile: player)
                    guard local.cloudSavedProgress != nil else { return false }
                    linked = local
                }
                naming = false
                return true
            } cancel: { naming = false; cancel() }
        } else if let linked {
            AccountPanel(title: newGame ? "첫 운송을 떠나요" : store == nil ? "다시 오신 걸 환영해요" : "연동 완료") {
                hero(store == nil ? "vivo-joy" : "clay-check")
                record(linked)
                if store != nil {
                    AccountAction(title: "계정 관리", tone: .plain) {
                        self.linked = nil
                        page = .home
                    }
                }
                AccountAction(title: newGame ? "편지 열기" : "이어서 플레이") { enter(linked) }
            }
        } else if work != nil {
            AccountPanel(title: committing ? "진행 확인 중" : "연결 확인 중") {
                ProgressView().accessibilityLabel("진행 확인 중")
                if !committing && !cancelling { AccountAction(title: "취소", tone: .plain, perform: cancel) }
            }
        } else if let pending {
            AccountPanel(title: choice == nil ? "어디서 이어 할까요?" : "선택한 진행 확인") {
                if !confirmationBlocked { comparison(pending) }
                if let message { Text(message).font(.footnote) }
                AccountAction(title: "취소", tone: .plain, perform: cancel)
            }
            .id(choice?.rawValue)
        } else if page == .title || (page == .home && store == nil) {
            titleScreen
        } else {
            AccountPanel(title: pageTitle, close: homeClose) {
                actions
                if let message { Text(message).font(.footnote).fixedSize(horizontal: false, vertical: true) }
            }
            .id(page)
        }
    }

    private func showUpdate(_ issue: SyncIssue) {
        updateAlert = issue
        message = "앱 업데이트 필요 · " + issue.reason + " 진행은 그대로예요."
    }

    private func guestRefusal(_ client: CloudSaveClient) -> ReaderRefusal? {
        guard let store else { return nil }
        return ReaderRefusal(.guest, client: client, player: store.player.id, record: "local")
    }

    private var titleScreen: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let canvas = min(956, proxy.size.height + insets.top + insets.bottom)
            let compact = canvas <= 730 || proxy.size.width <= 350
            let gap: CGFloat = compact ? 10 : 14
            // Center the artwork on the full sky, keeping the planet clear below the buttons.
            let lowerMargin = (compact ? 28 : 34) + insets.top - insets.bottom
            ScrollView {
                VStack(spacing: gap) {
                    Image("logo").resizable().scaledToFit()
                        .frame(width: proxy.size.width * 0.75, height: compact ? canvas * 0.25 : min(266, canvas * 0.29))
                        .padding(.bottom, compact ? 0 : -canvas * 0.04)
                        .accessibilityLabel("Merge Orbit")
                    Text("달빛 모찌")
                        .font(titleSize > .large ? .title2.weight(.black) : .system(size: compact ? 19 : 23, weight: .black))
                        .tracking(compact ? 2.85 : 3.45).foregroundStyle(Color(red: 0.32, green: 0.18, blue: 0.46))
                        .shadow(color: .white, radius: 0, y: 2)
                        .frame(minHeight: compact ? 27 : 33)
                    Image(decorative: "vivo-joy").resizable().scaledToFit()
                        .frame(height: compact ? canvas * 0.16 : min(180, canvas * 0.19))
                        .padding(.bottom, compact ? 0 : canvas * 0.03)
                    VStack(spacing: gap) {
                        if let store {
                            AccountAction(title: "이어서 플레이", compact: compact) { enter(store) }
                            AccountAction(title: "계정 관리", tone: .plain, compact: compact, perform: cancel)
                        } else {
                            providers(compact: compact)
                            AccountAction(title: "게스트로 시작", compact: compact) { message = nil; page = .guest }
                        }
                    }
                    .frame(width: proxy.size.width * 0.82)
                    if let message { Text(message).font(.footnote.bold()).foregroundStyle(AccountPalette.danger) }
                }
                .padding(.vertical, 8)
                .padding(.bottom, max(0, lowerMargin))
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: 440)
    }

    private func providers(compact: Bool = false) -> some View {
        ForEach(IdentityProvider.allCases, id: \.self) { item in
            let name = item == .apple ? "Apple" : "Google"
            AccountAction(title: name + (store == nil ? "로 로그인" : " 연동"), tone: item == .apple ? .apple : .google, compact: compact) {
                provider = item
                newGame = false
                message = nil
                page = .auth
            }
        }
    }

    private var pageTitle: String {
        switch page {
        case .home: "계정 관리"
        case .guest: "게스트로 시작"
        case .auth: providerName + (store == nil ? " 로그인" : " 연동")
        case .offline: "연결을 확인해 주세요"
        case .cancelled: store == nil ? "로그인 취소" : "연동 취소"
        case .logout: "로그아웃할까요?"
        case .platform: "플랫폼 연동"
        case .withdraw: "회원 탈퇴"
        case .delete: "정말 탈퇴할까요?"
        case .deleted: "탈퇴 시연 완료"
        case .title: "Merge Orbit"
        case .backup: "보관한 진행"
        }
    }

    private func hero(_ asset: String) -> some View {
        Image(decorative: asset).resizable().scaledToFit().frame(height: 134)
    }

    private func record(_ current: GameStore) -> some View {
        let kind: String = switch session?.provider {
        case .apple: "Apple"
        case .google: "Google"
        case nil: session == nil ? "게스트" : "연결 계정"
        }
        return AccountRecordCard(kind: kind, profile: current.player, game: current.game, savedBytes: current.cloudSavedProgress)
    }

    private func pair(_ title: String, perform: @escaping () -> Void) -> some View {
        HStack {
            AccountAction(title: "취소", tone: .plain, perform: cancel)
            AccountAction(title: title, perform: perform)
        }
    }

    @ViewBuilder private var actions: some View {
        switch page {
        case .home:
            if let store {
                record(store)
                if session != nil {
                    if preserved != nil {
                        AccountAction(title: "보관한 진행", tone: .plain) { page = .backup }
                    }
                    AccountAction(title: "연결한 계정에 저장") { upload() }
                    AccountAction(title: "로그아웃", tone: .plain) { page = .logout }
                    AccountAction(title: "회원 탈퇴", tone: .danger) { page = .withdraw }
                } else {
                    Text("기기 변경 전에 진행을 연동해 주세요.").font(.subheadline.weight(.heavy))
                        .foregroundStyle(Color(red: 0.42, green: 0.24, blue: 0.08))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).accountTile(AccountPalette.cream)
                }
                providers()
                AccountAction(title: "플랫폼 연동", tone: .plain) { page = .platform }
                AccountAction(title: "설정으로", perform: cancel)
            }
        case .guest:
            hero("vivo-joy")
            Text("계정을 연결하기 전에는 이 기기에서만 이어 할 수 있어요.")
            pair("계속") { naming = true }
        case .auth:
            if let store {
                record(store)
                Text("이 진행을 \(providerName)에 연결할까요?")
                Text("비교를 위해 지금 진행을 서버에 따로 백업해요. 기존 복구키와 기기 진행은 유지돼요.").font(.footnote)
            } else {
                hero("clay-lock")
                Text("저장된 진행을 확인해요. 새 계정은 닉네임을 정한 뒤 시작해요.")
            }
            pair(store == nil ? "계속" : "연동하기") { start(provider) }
        case .offline:
            hero("clay-vivo-default")
            pair("다시 시도") { start(provider) }
        case .cancelled:
            hero("clay-vivo-default")
            Text("진행을 변경하지 않았어요.")
            AccountAction(title: "돌아가기", perform: cancel)
        case .backup:
            if let preserved, let store, let client, let session, session.expires > .now,
               preserved.owner == store.player.id, preserved.revision == store.restoreRevision,
               session.player == preserved.owner,
               LoginSession.load(client, player: preserved.owner)?.token == session.token {
                summary(preserved.title, bytes: preserved.bytes, time: preserved.timestamp)
                Text("연동할 때 선택하지 않은 진행은 별도로 보관돼요.").font(.footnote)
            } else {
                Text("현재 계정의 보관 기록을 확인할 수 없어요.")
            }
            AccountAction(title: "계정 관리", perform: cancel)
        case .platform:
            hero("clay-settings")
            Text("업적용 연동이에요. 로그인과 진행 저장에는 영향을 주지 않아요.").font(.footnote)
            AchievementRow(name: "Game Center", provider: gameCenter)
            AchievementRow(name: "Play Games", provider: playGames)
            AccountAction(title: "계정 관리", perform: cancel)
        case .logout:
            if let store { record(store) }
            Text("이 기기에 저장된 진행은 유지돼요.")
            pair("로그아웃") {
                guard let client, RecoveryKeyVault.delete(scope: LoginSession.scope(client)) else {
                    message = "세션을 삭제하지 못했어요."
                    return
                }
                session = nil
                preserved = nil
                page = .home
                message = "이 기기의 진행은 그대로 두고 로그아웃했어요."
            }
        case .title:
            EmptyView()
        case .deleted:
            hero("clay-check")
            Text("실제 삭제 없이 시연을 마쳤어요.")
            AccountAction(title: "타이틀로") { page = .title }
        case .withdraw, .delete:
            if page == .withdraw { hero("clay-lock") }
            if let store { record(store) }
            if page == .withdraw {
                Text("탈퇴하면 이 계정의 진행과 보유 아이템을 복구할 수 없어요.").accountTile(AccountPalette.cream)
                AccountAction(title: "계정 유지", tone: .plain, perform: cancel)
                Text("현재는 탈퇴 절차만 확인할 수 있어요. 실제 삭제는 지원하지 않아요.").font(.footnote)
                AccountAction(title: "탈퇴 절차 확인", tone: .danger) { page = .delete }
            } else {
                Text("절차 미리보기 · 계정과 진행은 삭제되지 않아요.")
                AccountAction(title: "취소", tone: .plain, perform: cancel)
                AccountAction(title: "안내 마치기", tone: .plain) { page = .deleted }
            }
        }
    }

    @ViewBuilder private func comparison(_ attempt: LoginAttempt) -> some View {
        if attempt.recovering { Text("이전 요청의 처리 결과를 다시 확인해요.") }
        if choice == nil {
            if attempt.result.guest != nil && attempt.result.account?.payload != nil {
                Text("두 진행은 합쳐지지 않아요. 이어 할 기록을 고르세요.").font(.footnote)
            } else {
                Text("이어 할 진행을 확인해 주세요.").font(.footnote)
            }
        }
        if let local = attempt.local, choice != .account {
            summary("이 기기", bytes: local, time: attempt.result.guest?.updatedAt)
            if choice == nil && attempt.result.guest != nil {
                AccountAction(title: "기기 진행 선택", tone: .plain) { choice = .guest }
            }
        }
        if let account = attempt.result.account, let data = account.payload, choice != .guest {
            summary(providerName, bytes: data, time: account.updatedAt)
            if choice == nil { AccountAction(title: "계정 진행 선택", tone: .plain) { choice = .account } }
        }
        if attempt.result.guest != nil && attempt.result.account?.payload != nil {
            Text("선택하지 않은 기록도 따로 보관해요.").font(.footnote).accountTile(AccountPalette.cream)
        }
        if let choice {
            Text(choice == .guest ? "이 기기의 진행을 계정에 저장할까요?" : "계정 진행을 이 기기에 불러올까요?")
                .accountTile(AccountPalette.cream)
            AccountAction(title: "다시 선택", tone: .plain) { self.choice = nil }
            AccountAction(title: "선택 확정") { confirm(attempt, choice: choice) }
        }
    }

    @ViewBuilder private func summary(_ title: String, bytes: Data, time: String?) -> some View {
        if let (profile, game) = GameStore.existingProgress(bytes) {
            AccountRecordCard(kind: title, profile: profile, game: game, serverDate: time)
        }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard work == nil else { return }
        message = nil
        work = Task { @MainActor in
            defer {
                if pending == nil { CloudSaveModel.shared.finishIdentity(requiresComparison: committing) }
                work = nil
                committing = false
                cancelling = false
            }
            do { try await operation() }
            catch CloudSaveError.updateRequired {
                // A rejected confirm leaves the ticket live. Only explicit cancellation remains available.
                choice = nil
                confirmationBlocked = pending != nil
                if let pending {
                    pending.refusal?.block()
                    showUpdate(.confirmation)
                } else if let client {
                    guestRefusal(client)?.block()
                    showUpdate(.guest)
                }
            } catch {
                pending = nil
                choice = nil
                if Task.isCancelled || error is CancellationError {
                    page = .cancelled
                    return
                }
                if page == .auth { page = .offline }
                switch error {
                case CloudSaveError.unauthorized, IdentityFailure.expired:
                    session = nil
                    message = "인증이 만료됐어요. 다시 로그인해 주세요."
                case IdentityFailure.changed, CloudSaveError.conflict:
                    session = nil
                    message = "진행이 바뀌었어요. 다시 로그인해 두 기록을 비교해 주세요."
                case IdentityFailure.incompatible:
                    message = "서버 진행을 읽을 수 없어요. 앱 업데이트를 확인해 주세요. 두 기록은 그대로예요."
                case IdentityFailure.unavailable:
                    message = "이 기기에서 해당 로그인을 사용할 수 없어요. 기기 진행은 유지돼요."
                case IdentityFailure.rateLimited:
                    message = "요청이 많아요. 잠시 후 다시 시도해 주세요."
                default:
                    message = "연결 결과를 확인하지 못했어요. 같은 방식으로 다시 로그인해 주세요."
                }
            }
        }
    }

    private func cancel() {
        guard !committing, !cancelling else { return }
        if let linked { enter(linked); return }
        if let work { work.cancel(); return }
        naming = false
        if let attempt = pending {
            confirmationBlocked = false
            pending = nil
            choice = nil
            page = .home
            cancelling = true
            run { try await attempt.exchange.cancel(attempt.result) }
        } else if page != .home {
            message = nil
            page = .home
        } else if store != nil { dismiss() }
    }

    private func recoveryScope(_ provider: IdentityProvider, _ client: CloudSaveClient) -> String {
        "identity.pending.\(client.scope ?? "local").\(provider.rawValue)"
    }

    private func start(_ provider: IdentityProvider) {
        preserved = nil
        page = .auth
        run {
            guard let client, client.baseURL.scheme == "https", let platform = PlatformLogin(provider: provider)
            else { throw IdentityFailure.unavailable }
            guard CloudSaveModel.shared.pauseForIdentity() else { throw IdentityFailure.changed }
            let snapshot = store?.exportSaveData()
            guard store == nil || snapshot != nil else { throw IdentityFailure.invalid }
            let recovery = RecoveryKeyVault.load(scope: recoveryScope(provider, client))
            var key: String?
            if let recovery {
                if CloudSaveClient.isValidKey(recovery) { _ = try await client.fetch(key: recovery) }
            } else if let snapshot {
                guard GameStore.isRestorableSave(snapshot) else { throw IdentityFailure.invalid }
                let digest = SHA256.hash(data: snapshot).map { String(format: "%02x", $0) }.joined()
                let scope = "identity.guest.\(client.scope ?? "local").\(digest)"
                if let prior = RecoveryKeyVault.load(scope: scope) {
                    guard CloudSaveClient.isValidKey(prior) else { throw IdentityFailure.invalid }
                    let read = try await client.fetch(key: prior)
                    if read.revision == 0 && read.payload == nil {
                        _ = try await IdentityExchange.verifiedUpload(snapshot, key: prior, revision: 0, client: client)
                    } else if read.payload != snapshot { throw IdentityFailure.changed }
                    key = prior
                } else {
                    let backup = try await client.createAccount()
                    guard RecoveryKeyVault.save(backup, scope: scope) else { throw IdentityFailure.invalid }
                    _ = try await IdentityExchange.verifiedUpload(snapshot, key: backup, revision: 0, client: client)
                    key = backup
                }
            }
            if key != nil { guestRefusal(client)?.resolve() }
            let exchange = IdentityExchange(client: client, guestKey: key)
            let comparison = try await exchange.compare(provider, expectedGuest: key == nil ? nil : snapshot) {
                try await platform.token(nonce: $0)
            }
            try Task.checkCancellation()
            guard snapshot == store?.exportSaveData() else { throw IdentityFailure.changed }
            if recovery != nil && comparison.account == nil {
                _ = RecoveryKeyVault.delete(scope: recoveryScope(provider, client))
                try await exchange.cancel(comparison)
                throw IdentityFailure.changed
            }
            page = .home
            choice = nil
            pending = LoginAttempt(provider: provider, exchange: exchange, result: comparison,
                                   local: snapshot, recovering: recovery != nil)
            if pending?.refusal?.unresolved == true { showUpdate(.confirmation) }
            naming = snapshot == nil && comparison.account?.payload == nil && recovery == nil
            if recovery != nil && comparison.account?.payload == nil {
                _ = RecoveryKeyVault.delete(scope: recoveryScope(provider, client))
                message = "계정에 저장된 진행이 없어요. 취소 후 다시 확인해 주세요."
            }
        }
    }

    private func confirm(_ attempt: LoginAttempt, choice: IdentityChoice, newPlayer: PlayerProfile? = nil) {
        guard work == nil, !confirmationBlocked, pending?.result.ticket == attempt.result.ticket else { return }
        committing = true
        run {
            let client = attempt.exchange.client
            let scope = recoveryScope(attempt.provider, client)
            guard attempt.local == store?.exportSaveData(), store != nil || GameStore.needsStartChoice,
                  RecoveryKeyVault.save(attempt.exchange.guestKey ?? "login", scope: scope)
            else { throw IdentityFailure.changed }
            let login: IdentityLogin
            do {
                login = try await attempt.exchange.confirm(attempt.result, choice: choice, local: attempt.local) {
                    store?.exportSaveData()
                }
            } catch CloudSaveError.updateRequired {
                // Unlike a lost reply, 412 is a definitive refusal. Keep any earlier unresolved recovery.
                if !attempt.recovering { _ = RecoveryKeyVault.delete(scope: scope) }
                throw CloudSaveError.updateRequired
            }
            attempt.refusal?.resolve()
            let active: GameStore
            if let store {
                if choice == .account {
                    guard let bytes = attempt.result.account?.payload, store.restoreSave(from: bytes)
                    else { throw IdentityFailure.invalid }
                }
                active = store
            } else if let bytes = attempt.result.account?.payload {
                try GameStore.installFirstSave(bytes)
                active = GameStore()
            } else {
                guard let newPlayer, GameStore.needsStartChoice else { throw IdentityFailure.changed }
                active = GameStore(startingProfile: newPlayer)
                guard active.cloudSavedProgress != nil else { throw IdentityFailure.invalid }
            }
            var current = LoginSession(token: login.token, player: active.player.id,
                                       expires: Date.now + 3600, revision: login.revision, provider: attempt.provider)
            // A confirmed new account has no server progress yet. A failed first backup
            // must leave a playable local save and must never auto-retry a stale revision.
            if newPlayer != nil, login.revision == 0, let bytes = active.cloudSavedProgress {
                do {
                    current.revision = try await IdentityExchange.verifiedUpload(
                        bytes, key: login.token, revision: 0, client: client)
                } catch CloudSaveError.updateRequired {
                    current.refusal(client).block()
                    showUpdate(.session)
                } catch {
                    active.showToast("기기에 저장했어요. 계정 저장은 설정에서 다시 확인해 주세요.")
                }
            }
            do {
                try current.save(client)
                session = current
                if let guest = attempt.result.guest?.payload, let account = attempt.result.account?.payload,
                   guest != account, guest == attempt.local {
                    let other = choice == .account ? attempt.result.guest : attempt.result.account
                    preserved = Preserved(owner: active.player.id, revision: active.restoreRevision,
                                          title: choice == .account ? "이전 기기 기록" : "이전 " + providerName + " 기록",
                                          bytes: choice == .account ? guest : account, timestamp: other?.updatedAt)
                }
                _ = RecoveryKeyVault.delete(scope: scope)
            } catch {
                session = nil
                active.showToast("로그인 상태를 저장하지 못했어요. 다시 로그인해 주세요.")
            }
            CloudSaveModel.shared.finishIdentity(requiresComparison: true)
            pending = nil
            linked = active
        }
    }

    private func upload() {
        guard let client, var current = session, let store else { return }
        run {
            guard current.player == store.player.id, current.expires > Date.now,
                  let snapshot = store.exportSaveData(), GameStore.isRestorableSave(snapshot)
            else { throw IdentityFailure.expired }
            do {
                current.revision = try await IdentityExchange.verifiedUpload(snapshot, key: current.token,
                                                                            revision: current.revision, client: client)
            } catch CloudSaveError.updateRequired {
                current.refusal(client).block()
                showUpdate(.session)
                return
            }
            current.refusal(client).resolve()
            try current.save(client)
            session = current
            message = "계정에 저장했어요."
        }
    }
}


/// A provider supplies both operations together. The app has no achievement SDK or entitlement yet.
struct AchievementProvider {
    let connected: @MainActor () async throws -> Bool
    let setConnected: @MainActor (Bool) async throws -> Void
}

private struct AchievementRow: View {
    let name: String
    let provider: AchievementProvider?
    @State private var connected: Bool?
    @State private var request: Task<Void, Never>?
    @State private var status: String?

    var body: some View {
        if let provider {
            VStack(spacing: 8) {
                if request != nil {
                    ProgressView("\(name) · 연동 확인 중")
                    AccountAction(title: "취소", tone: .plain) { request?.cancel() }
                } else {
                    let action = connected.map { $0 ? "해제" : "연결" } ?? "상태 확인"
                    AccountAction(title: name + " · " + action, tone: connected == true ? .gold : .plain) {
                        run(provider, target: connected.map { !$0 })
                    }
                }
                if let status { Text(status).font(.footnote) }
            }
            .onAppear { run(provider, target: nil) }
            .onDisappear { request?.cancel() }
            .onChange(of: status) { if let status { AccessibilityNotification.Announcement(status).post() } }
        } else {
            Text(name + " · 지원하지 않음")
                .accountTile()
                .accessibilityLabel(name + " 업적 연동, 지원하지 않음")
        }
    }

    private func run(_ provider: AchievementProvider, target: Bool?) {
        guard request == nil else { return }
        status = nil
        request = Task { @MainActor in
            defer { request = nil }
            do {
                if let target { try await provider.setConnected(target) }
                try Task.checkCancellation()
                let result = try await provider.connected()
                try Task.checkCancellation()
                connected = result
                status = name + (result ? " 연결됨" : " 연결 안 됨")
            } catch {
                connected = nil
                status = Task.isCancelled || error is CancellationError
                    ? name + " 요청을 취소했어요. 연결 상태를 다시 확인해 주세요."
                    : name + " 연결 상태를 확인할 수 없어요."
            }
        }
    }
}

/// The game board fixes the text category. Sheets also need to respond to changes while open.
private struct AccountTextScale: ViewModifier {
    @State private var size: DynamicTypeSize?

    func body(content: Content) -> some View {
        content
            .dynamicTypeSize(size ?? .large)
            .onAppear(perform: update)
            .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { _ in
                update()
            }
    }

    private func update() {
        size = DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory)
    }
}

extension View {
    func accountTextScale() -> some View { modifier(AccountTextScale()) }
}

private struct AccountRecordCard: View {
    let kind: String
    let profile: PlayerProfile?
    let game: MergeGame
    var serverDate: String?
    var savedBytes: Data?
    @State private var localDate: Date?
    @State private var expanded = false
    @Environment(\.dynamicTypeSize) private var textSize

    private var region: String {
        let planets = ["오빗 7호", "프로스티아", "버던", "네불라 하버", "볼타라", "에코", "라스트 라이트"]
        return planets.indices.contains(game.chapter - 1) ? planets[game.chapter - 1] : "\(game.chapter)장"
    }

    private var saveTime: String? {
        if let serverDate {
            let date = (try? Date(serverDate, strategy: .iso8601)) ??
                (try? Date(serverDate, strategy: .iso8601.time(includingFractionalSeconds: true)))
            return "서버 저장 " + (date?.formatted(date: .abbreviated, time: .shortened) ?? serverDate)
        }
        return localDate.map { "기기 저장 " + $0.formatted(date: .abbreviated, time: .shortened) }
    }

    private var art: String {
        switch game.station.profilePortrait {
        case .yuri: "clay-yuri-default"
        case .bibo: "clay-vivo-default"
        case .guest(let guest): "guest-" + guest.rawValue
        case .outfit(let item): item.id
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let profile {
                Button { expanded.toggle() } label: {
                    row
                }
                .buttonStyle(.plain)
                .accessibilityHint(expanded ? "고유 ID 접기" : "고유 ID 전체 보기")
                if expanded {
                    Text(profile.id.uuidString)
                        .textSelection(.enabled).font(.footnote.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else { row }
        }
        .accountTile()
        .task(id: profile?.id) {
            guard let savedBytes else { return }
            let url = GameStore.defaultSaveURL
            let modified = await Task.detached(priority: .utility) { () -> Date? in
                guard let data = try? Data(contentsOf: url), data == savedBytes else { return nil }
                return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }.value
            if !Task.isCancelled { localDate = modified }
        }
    }

    private var row: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Image(decorative: art).resizable().scaledToFit().frame(width: 64, height: 80)
            VStack(alignment: .leading, spacing: 5) {
                if let profile {
                    Text("\(kind) · ID \(profile.id.uuidString.prefix(8))…").font(.footnote.bold())
                } else {
                    Text(kind).font(.footnote.bold())
                }
                Text("\(profile?.nickname ?? "기존 진행") · Lv. \(game.station.level)").font(.headline.weight(.heavy))
                HStack(spacing: 5) {
                    Text(region)
                    Image(decorative: "toy-planet-hud-coin").resizable().scaledToFit().frame(width: 17, height: 17)
                    Text(game.station.credits.formatted()).monospacedDigit()
                        .accessibilityLabel("금화 \(game.station.credits.formatted())")
                }
                .font(.footnote.bold())
                if let saveTime { Text(saveTime).font(.caption.bold()) }
            }
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .contentShape(Rectangle())
    }
}
