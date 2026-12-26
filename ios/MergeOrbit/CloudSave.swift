import Foundation
import MergeOrbitCore
import Security
import Observation
import CryptoKit

protocol RecoveryKeyStorage {
    @MainActor static func load(scope: String?) -> String?
    @MainActor static func save(_ key: String, scope: String?) -> Bool
    @MainActor static func delete(scope: String?) -> Bool
}

/// 복구키 보관. 키체인에만 두고 로그·화면 기본 표시에는 쓰지 않는다.
enum RecoveryKeyVault: RecoveryKeyStorage {
    private static let service = "com.mergeorbit.app.recovery"
    private static let account = "recovery-key"

    /// scope가 없으면 로컬 개발 서버용 기존 항목. 외부 서버는 서버별 항목이라 서로의 키가 섞이거나 전송되지 않는다.
    static func account(scope: String?) -> String {
        scope.map { "\(account).\($0)" } ?? account
    }

    private static func query(_ scope: String?) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account(scope: scope)]
    }

    static func load(scope: String? = nil) -> String? {
        var request = query(scope)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String, scope: String? = nil) -> Bool {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let match = query(scope)
        let status = SecItemAdd(match.merging(attributes) { _, new in new } as CFDictionary, nil)
        if status == errSecDuplicateItem {
            return SecItemUpdate(match as CFDictionary, attributes as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }

    @discardableResult
    static func delete(scope: String? = nil) -> Bool {
        let status = SecItemDelete(query(scope) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

enum CloudSaveError: Error, Equatable {
    case tooLarge, offline, unauthorized, conflict, updateRequired, server, invalidResponse, insecureAddress

    static let updateMessage = "앱 업데이트 필요 · " + SyncIssue.backup.reason
}

enum SyncIssue: String {
    case backup, guest, session, confirmation

    var reason: String {
        switch self {
        case .backup: "저장 형식이 맞지 않아 서버 백업을 멈췄어요."
        case .guest: "저장 형식이 맞지 않아 연동 전 백업을 멈췄어요."
        case .session: "저장 형식이 맞지 않아 계정 저장을 멈췄어요."
        case .confirmation: "저장 형식이 맞지 않아 계정 선택을 적용하지 않았어요."
        }
    }
}

/// Store only the refused reader version under a digest. Neither tokens nor save bytes enter defaults.
struct ReaderRefusal {
    private let key: String
    private let defaults: UserDefaults

    init(_ issue: SyncIssue, client: CloudSaveClient, player: UUID?, record: String,
         defaults: UserDefaults = .standard) {
        let components = [client.baseURL.absoluteString, client.anchorDER?.base64EncodedString() ?? "",
                          issue.rawValue, player?.uuidString ?? "", record]
        let digest = SHA256.hash(data: Data(components.joined(separator: "\n").utf8))
        key = "cloud.readerRefusal." + Data(digest).base64EncodedString()
        self.defaults = defaults
    }

    var unresolved: Bool { unresolved(for: MergeGame.readerVersion) }
    func unresolved(for reader: Int) -> Bool { defaults.integer(forKey: key) == reader }
    func block() { defaults.set(MergeGame.readerVersion, forKey: key) }
    func resolve() { defaults.removeObject(forKey: key) }

    static func player(in data: Data?) -> UUID? {
        struct Save: Decodable {
            struct Player: Decodable { let id: UUID }
            let player: Player
        }
        guard let data else { return nil }
        return try? JSONDecoder().decode(Save.self, from: data).player.id
    }
}

struct RemoteSave: Equatable {
    let revision: Int
    let payload: Data?
}

/// Spring Boot 저장 서버 호출. 요청·응답 본문과 키는 기록하지 않는다.
struct CloudSaveClient: Sendable {
    let baseURL: URL
    /// 로컬 개발 서버용 사설 루트 CA(공개 DER). 있으면 이 앵커로만 서버 인증서를 검증한다.
    let anchorDER: Data?

    private let transport: (@MainActor @Sendable (URLRequest) async throws -> (Data, Int))?

    init(baseURL: URL, anchorDER: Data? = nil,
         transport: (@MainActor @Sendable (URLRequest) async throws -> (Data, Int))? = nil) {
        self.baseURL = baseURL
        self.anchorDER = anchorDER
        self.transport = transport
    }

    /// 복구키·동기화 리비전을 나누는 서버 구분. 로컬 개발 서버(루프백·LocalServer.plist)는 nil로 기존 항목을 그대로 쓰고,
    /// Info.plist로 지정한 외부 HTTPS 서버만 주소별로 분리한다.
    var scope: String? {
        guard anchorDER == nil, baseURL != Self.simulatorURL else { return nil }
        guard let host = baseURL.host()?.lowercased() else { return nil }
        let origin = "https://\(host):\(baseURL.port ?? 443)"
        return "ext-" + SHA256.hash(data: Data(origin.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// 서버 저장 한도(1MiB)와 같다. 올리기와 불러오기 모두 이 크기까지만 다룬다.
    static let maxSaveBytes = 1_048_576
    static let maxResponseBytes = 2_000_000

    static let simulatorURL = URL(string: "http://127.0.0.1:18080")!

    /// 우선순위: Info.plist의 MergeOrbitServerURL(HTTPS) → 로컬 개발 빌드에 포함된 LocalServer.plist → 시뮬레이터 루프백.
    static func configured(bundle: Bundle = .main) -> CloudSaveClient? {
        let text = bundle.object(forInfoDictionaryKey: "MergeOrbitServerURL") as? String
        if let text, !text.isEmpty {
            guard let url = URL(string: text), isAllowed(url) else { return nil }
            return CloudSaveClient(baseURL: url)
        }
        if let url = bundle.url(forResource: "LocalServer", withExtension: "plist") {
            // 로컬 설정이 들어 있는데 올바르지 않으면 조용히 다른 경로로 바꾸지 않고 연결을 끈다.
            return LocalServerConfig.load(from: url).map { CloudSaveClient(baseURL: $0.url, anchorDER: $0.anchorDER) }
        }
        #if targetEnvironment(simulator)
        return CloudSaveClient(baseURL: simulatorURL)
        #else
        return nil
        #endif
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard let host = url.host(), !host.isEmpty else { return false }
        if url.scheme == "https" { return true }
        #if targetEnvironment(simulator)
        return url.scheme == "http" && (host == "127.0.0.1" || host == "localhost")
        #else
        return false
        #endif
    }

    static func isValidKey(_ key: String) -> Bool {
        key.utf8.count == 43 && key.utf8.allSatisfy {
            ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 45 || $0 == 95
        }
    }

    @MainActor
    func createAccount() async throws -> String {
        let (data, status) = try await send("POST", "accounts", key: nil, body: nil)
        guard status == 201 else { throw Self.error(for: status) }
        guard let token = (try? JSONDecoder().decode(TokenBody.self, from: data))?.token,
              Self.isValidKey(token) else { throw CloudSaveError.invalidResponse }
        return token
    }

    @MainActor
    func fetch(key: String) async throws -> RemoteSave {
        let (data, status) = try await send("GET", "save", key: key, body: nil)
        guard status == 200 else { throw Self.error(for: status) }
        guard let body = try? JSONDecoder().decode(SaveBody.self, from: data), body.revision >= 0 else {
            throw CloudSaveError.invalidResponse
        }
        guard let text = body.payload else {
            guard body.revision == 0 else { throw CloudSaveError.invalidResponse }
            return RemoteSave(revision: 0, payload: nil)
        }
        guard body.revision > 0, let bytes = Data(base64Encoded: text), !bytes.isEmpty, bytes.count <= Self.maxSaveBytes else { throw CloudSaveError.invalidResponse }
        return RemoteSave(revision: body.revision, payload: bytes)
    }

    @MainActor
    func upload(_ payload: Data, revision: Int, key: String) async throws -> Int {
        guard !payload.isEmpty, revision >= 0, revision < Int.max else { throw CloudSaveError.invalidResponse }
        guard payload.count <= Self.maxSaveBytes else { throw CloudSaveError.tooLarge }
        let body = try JSONEncoder().encode(SaveBody(revision: revision, payload: payload.base64EncodedString()))
        let (data, status) = try await send("PUT", "save", key: key, body: body)
        if status == 412 { throw CloudSaveError.updateRequired }
        if status == 413 { throw CloudSaveError.tooLarge }
        guard status == 200 else { throw Self.error(for: status) }
        guard let next = (try? JSONDecoder().decode(RevisionBody.self, from: data))?.revision,
              next > revision else { throw CloudSaveError.invalidResponse }
        return next
    }

    private struct TokenBody: Decodable { let token: String }
    private struct SaveBody: Codable { let revision: Int; let payload: String? }
    private struct RevisionBody: Decodable { let revision: Int }

    private static func error(for status: Int) -> CloudSaveError {
        switch status {
        case 401: .unauthorized
        case 409: .conflict
        default: .server
        }
    }

    @MainActor private static var identityCooldown: [String: ContinuousClock.Instant] = [:]

    @MainActor
    func send(_ method: String, _ path: String, key: String?, body: Data?) async throws -> (Data, Int) {
        guard Self.isAllowed(baseURL), baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw CloudSaveError.insecureAddress }
        let identity = path.hasPrefix("identity/")
        let server = scope ?? "local"
        if identity, let until = Self.identityCooldown[server], until > .now { return (Data(), 429) }
        var request = URLRequest(url: baseURL.appending(path: "api/v1").appending(path: path))
        request.httpMethod = method
        if (method == "PUT" && path == "save") || (method == "POST" && path == "identity/confirm") {
            request.setValue(String(MergeGame.readerVersion), forHTTPHeaderField: "X-Merge-Orbit-Reader-Version")
        }
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        try Task.checkCancellation()
        if let transport { return try await transport(request) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.waitsForConnectivity = false
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let delegate = PinnedTrustDelegate(host: baseURL.host(), anchorDER: anchorDER)
        do {
            let (data, response) = try await session.data(for: request, delegate: delegate)
            guard let http = response as? HTTPURLResponse, data.count <= (path == "identity/compare" ? 3_000_000 : CloudSaveClient.maxResponseBytes) else {
                throw CloudSaveError.invalidResponse
            }
            if identity, http.statusCode == 429,
               let raw = http.value(forHTTPHeaderField: "Retry-After"), let seconds = Int(raw), seconds > 0 {
                Self.identityCooldown[server] = .now + .seconds(min(seconds, 86_400))
            }
            return (data, http.statusCode)
        } catch let error as CloudSaveError {
            throw error
        } catch {
            if (error as? URLError)?.code == .cancelled, !delegate.rejected { throw CancellationError() }
            throw CloudSaveError.offline
        }
    }
}

/// 로컬 개발 빌드에 들어 있는 공개 설정(서버 주소와 사설 루트 CA 공개 인증서). 비밀은 담지 않는다.
struct LocalServerConfig: Equatable {
    let url: URL
    let anchorDER: Data

    static func load(from fileURL: URL) -> LocalServerConfig? {
        guard let data = try? Data(contentsOf: fileURL),
              let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dict = object as? [String: Any] else { return nil }
        return make(serverURL: dict["ServerURL"] as? String, anchorDER: dict["AnchorDER"] as? Data)
    }

    static func make(serverURL: String?, anchorDER: Data?) -> LocalServerConfig? {
        guard let serverURL, let anchorDER,
              let url = URL(string: serverURL), url.scheme == "https",
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/",
              let host = url.host(), host.lowercased().hasSuffix(".local"), host.count > ".local".count,
              SecCertificateCreateWithData(nil, anchorDER as CFData) != nil else { return nil }
        return LocalServerConfig(url: url, anchorDER: anchorDER)
    }
}

/// 리다이렉트를 막고(인증 헤더가 다른 주소로 따라가지 않게), 사설 앵커가 있으면 그 앵커만으로 호스트명·체인·만료를 검증한다.
/// 시스템 신뢰 설정은 바꾸지 않으며 평가가 성공하지 않으면 연결을 취소한다.
private final class PinnedTrustDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    let host: String?
    let anchorDER: Data?
    private let rejectedFlag = NSLock()
    nonisolated(unsafe) private var rejectedValue = false

    /// 신뢰 검증 실패로 연결을 취소했는지. 취소 오류와 구분해 오프라인 오류로 다룬다.
    var rejected: Bool {
        rejectedFlag.lock(); defer { rejectedFlag.unlock() }
        return rejectedValue
    }

    private func reject() -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        rejectedFlag.lock(); rejectedValue = true; rejectedFlag.unlock()
        return (.cancelAuthenticationChallenge, nil)
    }

    init(host: String?, anchorDER: Data?) {
        self.host = host
        self.anchorDER = anchorDER
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard let anchorDER else { return (.performDefaultHandling, nil) }
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let host, space.host.lowercased() == host.lowercased(), let trust = space.serverTrust,
              Self.evaluate(trust, host: host, anchorDER: anchorDER) else {
            return reject()
        }
        return (.useCredential, URLCredential(trust: trust))
    }

    static func evaluate(_ trust: SecTrust, host: String, anchorDER: Data) -> Bool {
        guard let anchor = SecCertificateCreateWithData(nil, anchorDER as CFData) else { return false }
        let policy = SecPolicyCreateSSL(true, host as CFString)
        guard SecTrustSetPolicies(trust, policy) == errSecSuccess,
              SecTrustSetAnchorCertificates(trust, [anchor] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess else { return false }
        return SecTrustEvaluateWithError(trust, nil)
    }
}

enum LocalCloudSaveChange {
    case written(Data)
    case replacing
    case replaced(Data)
}

/// 설정 화면의 계정 연결 상태와 동작. 연결만으로는 저장을 바꾸지 않는다.
@MainActor
@Observable
final class CloudSaveModel {
    static let shared = CloudSaveModel()

    struct Confirmation {
        enum Action {
            case overwriteServer(revision: Int)
            case replaceLocal(revision: Int, payload: Data)
        }

        let id = UUID()
        let action: Action
        var comparedLocal: Data?
        var comparedRemote: Data?
    }

    enum AutomaticBackupStatus {
        case off, ready, pending, needsConfirmation, updateRequired
    }

    private struct BackupPreference: Codable {
        let account: String
        var enabled: Bool
        var revision: Int?
        var localDigest: Data?
        var pending: Bool
        var blockedReader: Int?
    }

    private(set) var backupNeedsUpdate = false
    private(set) var updateEvent: UUID?
    var settingsOpen: Bool { presentation != nil }

    private func refusal(for key: String) -> ReaderRefusal? {
        guard let client else { return nil }
        return ReaderRefusal(.backup, client: client, player: ReaderRefusal.player(in: latestDurableSave),
                             record: key, defaults: defaults)
    }

    var automaticBackupStatus: AutomaticBackupStatus {
        guard let preference = backupPreference, preference.enabled else { return .off }
        if backupNeedsUpdate { return .updateRequired }
        if preference.revision == nil { return .needsConfirmation }
        return preference.pending ? .pending : .ready
    }

    var isSavingManually: Bool { request != nil }

    private(set) var isLinked = false
    private(set) var needsFirstSave = false
    var isBusy: Bool { isSavingManually || automaticRequest != nil }
    private(set) var message: String?
    private(set) var messageIsError = false
    private(set) var repeatedErrorID: UUID?
    private(set) var revealedKey: String?
    private(set) var confirmation: Confirmation?

    private let client: CloudSaveClient?
    private let vault: any RecoveryKeyStorage.Type
    private let defaults: UserDefaults
    private var presentation: UUID?
    private var request: Task<Void, Never>?
    private var requestID: UUID?
    private var issuedKey: String?
    private let automaticDefaultsKey: String?
    private let backupDelay: Duration
    private let retryDelay: Duration
    private var localSaveAttached = false
    private var latestDurableSave: Data?
    private var backupPreference: BackupPreference?
    private var active = false
    private var automaticTimer: Task<Void, Never>?
    private var automaticRequest: Task<Void, Never>?
    private var manualRequestsInFlight = 0

    private var scope: String? { client?.scope }
    private var syncedKey: String { scope.map { "cloud.syncedRevision.\($0)" } ?? "cloud.syncedRevision" }
    private var firstSaveKey: String { scope.map { "cloud.firstSave.\($0)" } ?? "cloud.firstSave" }

    init(client: CloudSaveClient? = .configured(), vault: any RecoveryKeyStorage.Type = RecoveryKeyVault.self,
         defaults: UserDefaults = .standard, backupDelay: Duration = .seconds(2),
         retryDelay: Duration = .seconds(15)) {
        self.client = client
        self.vault = vault
        self.defaults = defaults
        self.backupDelay = backupDelay
        self.retryDelay = retryDelay
        automaticDefaultsKey = client.map {
            let origin = Data("\(Bundle.main.bundleIdentifier ?? "")\n\($0.baseURL.absoluteString)\n".utf8)
            return "cloud.automaticBackup.\(Self.digest(origin + ($0.anchorDER ?? Data())).base64EncodedString())"
        }
    }

    var isAvailable: Bool { client != nil }

    // The startup bytes precede any resume-time rewrite. A missing or different file
    // cannot inherit permission to overwrite the cloud, even if the keychain survived.
    func attachLocalSave(loaded: Data?, latest: Data?) {
        stopAutomaticWork()
        localSaveAttached = true
        latestDurableSave = latest
        backupPreference = nil
        backupNeedsUpdate = vault.load(scope: scope).flatMap { refusal(for: $0) }?.unresolved == true
        guard let automaticDefaultsKey, let stored = defaults.data(forKey: automaticDefaultsKey),
              var preference = try? JSONDecoder().decode(BackupPreference.self, from: stored),
              let key = vault.load(scope: scope), preference.account == Self.fingerprint(key) else { return }
        // Migrate the old account-only marker only when the previous local bytes also match.
        if preference.blockedReader == MergeGame.readerVersion, let loaded,
           Self.digest(loaded) == preference.localDigest {
            refusal(for: key)?.block()
            backupNeedsUpdate = true
        }
        preference.blockedReader = nil
        if backupNeedsUpdate || loaded == nil || latest == nil || loaded.map(Self.digest) != preference.localDigest {
            preference.revision = nil
            preference.pending = false
            defaults.removeObject(forKey: syncedKey)
        }
        preference.localDigest = latest.map(Self.digest)
        rememberBackup(preference)
        scheduleAutomaticBackup()
    }

    func localSaveDidChange(_ change: LocalCloudSaveChange) {
        switch change {
        case .replacing:
            invalidate()
            suspendAutomaticBackup()
        case .replaced(let data):
            latestDurableSave = data
            backupNeedsUpdate = vault.load(scope: scope).flatMap { refusal(for: $0) }?.unresolved == true
        case .written(let data):
            latestDurableSave = data
            guard var preference = backupPreference else { return }
            let digest = Self.digest(data)
            guard digest != preference.localDigest else { return }
            preference.localDigest = digest
            preference.pending = preference.revision != nil
            rememberBackup(preference)
            scheduleAutomaticBackup()
        }
    }

    func setActive(_ enabled: Bool) {
        active = enabled
        if enabled {
            scheduleAutomaticBackup()
        } else {
            invalidate()
            stopAutomaticWork()
        }
    }

    func setAutomaticBackup(_ enabled: Bool, in owner: UUID?) {
        guard owns(owner), isAvailable, isLinked, let key = vault.load(scope: scope) else { return }
        let account = Self.fingerprint(key)
        var preference = backupPreference.flatMap { $0.account == account ? $0 : nil }
            ?? BackupPreference(account: account, enabled: false, revision: nil,
                                localDigest: latestDurableSave.map(Self.digest), pending: false)
        guard enabled != preference.enabled else { return }
        preference.enabled = enabled
        rememberBackup(preference)
        if enabled {
            scheduleAutomaticBackup()
        } else {
            if automaticRequest != nil { suspendAutomaticBackup() }
            stopAutomaticWork()
        }
    }

    private func rememberBackup(_ preference: BackupPreference) {
        backupPreference = preference
        if let automaticDefaultsKey, let encoded = try? JSONEncoder().encode(preference) {
            defaults.set(encoded, forKey: automaticDefaultsKey)
        }
    }

    private func forgetAutomaticBackup() {
        stopAutomaticWork()
        backupPreference = nil
        if let automaticDefaultsKey { defaults.removeObject(forKey: automaticDefaultsKey) }
    }

    private var comparingIdentity = false

    func pauseForIdentity() -> Bool {
        guard !isBusy, manualRequestsInFlight == 0, confirmation == nil else { return false }
        comparingIdentity = true
        cancelAutomaticTimer()
        return true
    }

    func finishIdentity(requiresComparison: Bool) {
        guard comparingIdentity else { return }
        comparingIdentity = false
        if requiresComparison {
            suspendAutomaticBackup()
            defaults.removeObject(forKey: syncedKey)
        } else {
            scheduleAutomaticBackup()
        }
    }

    private func stopForUpdate(key: String) {
        guard vault.load(scope: scope) == key else { return }
        refusal(for: key)?.block()
        backupNeedsUpdate = true
        updateEvent = UUID()
        suspendAutomaticBackup()
        defaults.removeObject(forKey: syncedKey)
        report(CloudSaveError.updateMessage, error: true)
    }

    private func suspendAutomaticBackup() {
        stopAutomaticWork()
        guard var preference = backupPreference, preference.revision != nil else { return }
        preference.revision = nil
        preference.pending = false
        rememberBackup(preference)
        defaults.removeObject(forKey: syncedKey)
    }

    private func stopAutomaticWork() {
        cancelAutomaticTimer()
        automaticRequest?.cancel()
    }

    private func cancelAutomaticTimer() {
        automaticTimer?.cancel()
        automaticTimer = nil
    }

    private static func digest(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    private func scheduleAutomaticBackup(after delay: Duration? = nil) {
        guard active, !comparingIdentity, automaticTimer == nil, !isBusy, manualRequestsInFlight == 0,
              confirmation == nil, automaticBackupStatus == .pending else { return }
        automaticTimer = Task { [weak self, delay = delay ?? backupDelay] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard !Task.isCancelled, let self else { return }
            automaticTimer = nil
            startAutomaticBackup()
        }
    }

    private func startAutomaticBackup() {
        guard active, !comparingIdentity, !isBusy, manualRequestsInFlight == 0, confirmation == nil,
              let client, let preference = backupPreference, preference.enabled, preference.pending,
              let revision = preference.revision, let data = latestDurableSave,
              let key = vault.load(scope: scope), preference.account == Self.fingerprint(key) else { return }
        guard data.count <= CloudSaveClient.maxSaveBytes, GameStore.isRestorableSave(data) else {
            suspendAutomaticBackup()
            return
        }
        automaticRequest = Task { [self] in
            var nextDelay: Duration?
            defer {
                automaticRequest = nil
                scheduleAutomaticBackup(after: nextDelay)
            }
            do {
                // Use the last confirmed revision directly. A fresh GET cannot grant overwrite permission.
                let next = try await client.upload(data, revision: revision, key: key)
                try Task.checkCancellation()
                guard var current = backupPreference, current.account == preference.account,
                      current.revision == revision, vault.load(scope: scope) == key else { return }
                current.revision = next
                current.pending = current.localDigest != preference.localDigest
                rememberBackup(current)
                markSynced(next, key: key)
            } catch CloudSaveError.updateRequired {
                // A late refusal still invalidates this backup after a background transition.
                guard backupPreference?.account == preference.account,
                      backupPreference?.revision == revision else { return }
                stopForUpdate(key: key)
            } catch {
                guard !Task.isCancelled else { return }
                switch error as? CloudSaveError {
                case .conflict, .unauthorized, .tooLarge, .insecureAddress:
                    suspendAutomaticBackup()
                default:
                    nextDelay = retryDelay
                }
            }
        }
    }

    func open() -> UUID {
        invalidate()
        let id = UUID()
        presentation = id
        let key = isAvailable ? vault.load(scope: scope) : nil
        isLinked = key != nil
        backupNeedsUpdate = key.flatMap { refusal(for: $0) }?.unresolved == true
        needsFirstSave = key.map { defaults.string(forKey: firstSaveKey) == Self.fingerprint($0) } ?? false
        message = nil
        repeatedErrorID = nil
        return id
    }

    func close(_ owner: UUID?) {
        guard owns(owner) else { return }
        presentation = nil
        invalidate()
    }

    func owns(_ owner: UUID?) -> Bool {
        owner != nil && owner == presentation
    }

    // 같은 키로 돌아와도 이전 요청과 확인을 되살리지 않는다.
    private func invalidate() {
        cancelRequest()
        confirmation = nil
        revealedKey = nil
        scheduleAutomaticBackup()
    }

    private func cancelRequest() {
        request?.cancel()
        request = nil
        requestID = nil
    }

    /// 마지막으로 서버와 맞춘 리비전. 계정(키 해시)이 다르면 없는 것으로 본다.
    private func syncedRevision(for key: String) -> Int? {
        guard let text = defaults.string(forKey: syncedKey) else { return nil }
        let parts = text.split(separator: ":")
        guard parts.count == 2, parts[0] == Self.fingerprint(key), let revision = Int(parts[1]) else { return nil }
        return revision
    }

    private func markSynced(_ revision: Int, key: String) {
        defaults.set("\(Self.fingerprint(key)):\(revision)", forKey: syncedKey)
        if needsFirstSave {
            defaults.removeObject(forKey: firstSaveKey)
            needsFirstSave = false
        }
    }

    private func markManuallySynced(_ revision: Int, key: String, startingFrom local: Data?) {
        refusal(for: key)?.resolve()
        backupNeedsUpdate = false
        markSynced(revision, key: key)
        guard localSaveAttached, let local, let latestDurableSave else { return }
        let account = Self.fingerprint(key)
        let enabled = backupPreference?.account == account && backupPreference?.enabled == true
        rememberBackup(BackupPreference(account: account, enabled: enabled, revision: revision,
                                       localDigest: Self.digest(latestDurableSave),
                                       pending: local != latestDurableSave))
    }

    private static func fingerprint(_ key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private func report(_ text: String, error: Bool = false) {
        repeatedErrorID = error && messageIsError && message == text ? UUID() : nil
        message = text
        messageIsError = error
    }

    private func text(for error: Error) -> String {
        switch error as? CloudSaveError {
        case .offline: "서버에 연결하지 못했어요. 이 기기의 진행은 그대로예요."
        case .unauthorized: "복구키가 맞지 않아요. 다시 확인해 주세요."
        case .conflict: "다른 기기에서 먼저 저장했어요. 다시 확인해 주세요."
        case .insecureAddress: "서버 주소가 안전하지 않아 연결하지 않았어요."
        case .tooLarge: "저장 데이터가 서버 용량 한도(1MiB)를 넘어 서버에 저장하지 못했어요."
        default: "서버 응답이 올바르지 않아요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) -> Task<Void, Never>? {
        guard !isBusy, confirmation == nil else { return nil }
        cancelAutomaticTimer()
        let id = UUID()
        requestID = id
        manualRequestsInFlight += 1
        let task = Task {
            defer {
                if requestID == id {
                    request = nil
                    requestID = nil
                }
                manualRequestsInFlight -= 1
                scheduleAutomaticBackup()
            }
            do {
                try Task.checkCancellation()
                try await work()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? CloudSaveError) == .conflict { suspendAutomaticBackup() }
                report(text(for: error), error: true)
            }
        }
        request = task
        return task
    }

    @discardableResult
    func createAccountAndSave(store: GameStore, in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, !isLinked else { return nil }
        return run { [self] in
            guard let data = try snapshot(from: store) else { return }
            let local = latestDurableSave
            let key: String
            if let issuedKey {
                key = issuedKey
            } else {
                key = try await client.createAccount()
            }
            try Task.checkCancellation()
            issuedKey = key
            guard link(key, needsFirstSave: true) else { return }
            // New accounts start at revision zero. A concurrent write must get a 409.
            try await upload(data, client: client, key: key, revision: 0, startingFrom: local)
        }
    }

    /// 입력한 키가 서버에서 통하는지 확인만 하고 연결한다. 저장은 바꾸지 않는다.
    @discardableResult
    func connect(existingKey input: String, in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, !isLinked, !isBusy else { return nil }
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard CloudSaveClient.isValidKey(key) else {
            report("복구키 형식이 맞지 않아요. 43자를 다시 확인해 주세요.", error: true)
            return nil
        }
        return run { [self] in
            _ = try await client.fetch(key: key)
            try Task.checkCancellation()
            if link(key) { report("계정을 연결했어요. 저장은 바뀌지 않았어요.") }
        }
    }

    func cancelConnection(in owner: UUID?) {
        guard owns(owner), !isLinked else { return }
        cancelRequest()
    }

    private func link(_ key: String, needsFirstSave: Bool = false) -> Bool {
        guard vault.save(key, scope: scope) else {
            report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
            return false
        }
        issuedKey = nil
        forgetAutomaticBackup()
        defaults.removeObject(forKey: syncedKey)
        if needsFirstSave {
            defaults.set(Self.fingerprint(key), forKey: firstSaveKey)
        } else {
            defaults.removeObject(forKey: firstSaveKey)
        }
        backupNeedsUpdate = refusal(for: key)?.unresolved == true
        self.needsFirstSave = needsFirstSave
        isLinked = true
        return true
    }

    func disconnect(in owner: UUID?) {
        guard owns(owner), isAvailable, isLinked else { return }
        invalidate()
        stopAutomaticWork()
        guard vault.delete(scope: scope) else {
            report("복구키를 기기에서 지우지 못했어요. 다시 시도해 주세요.", error: true)
            return
        }
        defaults.removeObject(forKey: syncedKey)
        defaults.removeObject(forKey: firstSaveKey)
        forgetAutomaticBackup()
        needsFirstSave = false
        isLinked = false
        backupNeedsUpdate = false
        report("연결을 해제했어요. 기기 진행과 서버 저장은 그대로예요.")
    }

    func revealKey(in owner: UUID?) {
        guard owns(owner), isAvailable, isLinked else { return }
        revealedKey = vault.load(scope: scope)
    }

    func hideKey(in owner: UUID?) {
        guard owns(owner) else { return }
        revealedKey = nil
    }

    func cancelConfirmation(_ id: UUID, in owner: UUID?) {
        guard owns(owner), confirmation?.id == id else { return }
        confirmation = nil
        scheduleAutomaticBackup()
    }

    private func canReadRemote(_ data: Data) -> Bool {
        guard GameStore.isRestorableSave(data) else {
            suspendAutomaticBackup()
            defaults.removeObject(forKey: syncedKey)
            report("서버 진행을 읽을 수 없어요. 앱 업데이트를 확인해 주세요. 두 기록은 그대로예요.", error: true)
            return false
        }
        return true
    }

    /// 서버에 저장. 서버에 다른 기기의 저장이 있으면 덮어쓰기 전에 확인한다.
    @discardableResult
    func save(store: GameStore, in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, let key = vault.load(scope: scope) else { return nil }
        return run { [self] in
            guard let data = try snapshot(from: store) else { return }
            let local = latestDurableSave
            let remote = try await client.fetch(key: key)
            try Task.checkCancellation()
            if let remoteData = remote.payload, !canReadRemote(remoteData) { return }
            if let remoteData = remote.payload, remote.revision != syncedRevision(for: key) {
                suspendAutomaticBackup()
                confirmation = Confirmation(action: .overwriteServer(revision: remote.revision),
                                            comparedLocal: data, comparedRemote: remoteData)
                return
            }
            try await upload(data, client: client, key: key, revision: remote.revision, startingFrom: local)
        }
    }

    @discardableResult
    func confirmOverwriteServer(_ id: UUID, store: GameStore, in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let confirmation, confirmation.id == id,
              case .overwriteServer(let revision) = confirmation.action,
              let client, let key = vault.load(scope: scope) else { return nil }
        self.confirmation = nil
        return run { [self] in
            // 사용자가 확인한 리비전으로만 올린다. 그 사이 다른 기기가 저장했다면 409로 멈춘다.
            guard let data = try snapshot(from: store) else { return }
            guard data == confirmation.comparedLocal else { throw CloudSaveError.conflict }
            try await upload(data, client: client, key: key, revision: revision, startingFrom: latestDurableSave)
        }
    }

    private func snapshot(from store: GameStore) throws -> Data? {
        let data = store.exportSaveData()
        if let data, data.count > CloudSaveClient.maxSaveBytes { throw CloudSaveError.tooLarge }
        guard let data, GameStore.isRestorableSave(data) else {
            report("이 기기의 진행을 읽지 못해 서버에 저장하지 않았어요.", error: true)
            return nil
        }
        return data
    }

    private func upload(_ data: Data, client: CloudSaveClient, key: String, revision: Int,
                        startingFrom local: Data?) async throws {
        let firstSave = needsFirstSave
        let next: Int
        do {
            next = try await client.upload(data, revision: revision, key: key)
        } catch CloudSaveError.updateRequired {
            // Closing settings must not let a queued automatic backup retry a refused write.
            if !Task.isCancelled || (backupPreference?.account == Self.fingerprint(key)
                && backupPreference?.revision == revision) {
                stopForUpdate(key: key)
            }
            return
        }
        try Task.checkCancellation()
        if firstSave {
            let verified = try await client.fetch(key: key)
            try Task.checkCancellation()
            guard verified.revision == next else { throw CloudSaveError.conflict }
            guard verified.payload == data else { throw CloudSaveError.invalidResponse }
        }
        markManuallySynced(next, key: key, startingFrom: local)
        report(firstSave ? "첫 진행을 서버에 저장했어요. 복구키를 따로 보관해 주세요." : "서버에 저장했어요.")
    }

    /// 서버 저장을 받아 검증한 뒤, 바꾸기 전에 사용자 확인을 요청한다.
    @discardableResult
    func prepareLoad(in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, let key = vault.load(scope: scope) else { return nil }
        return run { [self] in
            let local = latestDurableSave
            let remote = try await client.fetch(key: key)
            try Task.checkCancellation()
            if let revision = backupPreference?.revision, remote.revision != revision {
                suspendAutomaticBackup()
            }
            guard let payload = remote.payload else {
                report("서버에 저장된 진행이 아직 없어요.", error: true)
                return
            }
            guard canReadRemote(payload) else { return }
            guard local == latestDurableSave else { throw CloudSaveError.conflict }
            confirmation = Confirmation(action: .replaceLocal(revision: remote.revision, payload: payload),
                                        comparedLocal: local)
        }
    }

    func confirmReplaceLocal(_ id: UUID, store: GameStore, in owner: UUID?) {
        guard owns(owner), let confirmation, confirmation.id == id,
              case .replaceLocal(let revision, let payload) = confirmation.action,
              let key = vault.load(scope: scope) else { return }
        self.confirmation = nil
        suspendAutomaticBackup()
        guard confirmation.comparedLocal == latestDurableSave else {
            report("기기 진행이 바뀌었어요. 다시 확인해 주세요.", error: true)
            return
        }
        let refused = backupNeedsUpdate
        if store.restoreSave(from: payload) {
            // A GET cannot prove the server accepts this reader on a write, even after a restore.
            if !refused {
                markManuallySynced(revision, key: key, startingFrom: latestDurableSave)
            }
            report("서버 저장을 불러왔어요. 이전 진행은 기기에 백업했어요.")
        } else {
            report("불러오지 못했어요. 이 기기의 진행은 그대로예요.", error: true)
        }
    }
}
