import Foundation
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
        SecItemDelete(query(scope) as CFDictionary)
        var item = query(scope)
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func delete(scope: String? = nil) -> Bool {
        let status = SecItemDelete(query(scope) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

enum CloudSaveError: Error, Equatable {
    case tooLarge, offline, unauthorized, conflict, server, invalidResponse, insecureAddress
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
        guard let text = body.payload else { return RemoteSave(revision: body.revision, payload: nil) }
        guard let bytes = Data(base64Encoded: text), bytes.count <= Self.maxSaveBytes else { throw CloudSaveError.invalidResponse }
        return RemoteSave(revision: body.revision, payload: bytes)
    }

    @MainActor
    func upload(_ payload: Data, revision: Int, key: String) async throws -> Int {
        guard payload.count <= Self.maxSaveBytes else { throw CloudSaveError.tooLarge }
        let body = try JSONEncoder().encode(SaveBody(revision: revision, payload: payload.base64EncodedString()))
        let (data, status) = try await send("PUT", "save", key: key, body: body)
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

    @MainActor
    private func send(_ method: String, _ path: String, key: String?, body: Data?) async throws -> (Data, Int) {
        guard Self.isAllowed(baseURL) else { throw CloudSaveError.insecureAddress }
        var request = URLRequest(url: baseURL.appending(path: "api/v1").appending(path: path))
        request.httpMethod = method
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
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let delegate = PinnedTrustDelegate(host: baseURL.host(), anchorDER: anchorDER)
        do {
            let (data, response) = try await session.data(for: request, delegate: delegate)
            guard let http = response as? HTTPURLResponse, data.count <= CloudSaveClient.maxResponseBytes else {
                throw CloudSaveError.invalidResponse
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
    }

    private(set) var isLinked = false
    var isBusy: Bool { request != nil }
    private(set) var message: String?
    private(set) var messageIsError = false
    private(set) var revealedKey: String?
    private(set) var confirmation: Confirmation?

    private let client: CloudSaveClient?
    private let vault: any RecoveryKeyStorage.Type
    private let defaults: UserDefaults
    private var presentation: UUID?
    private var request: Task<Void, Never>?
    private var requestID: UUID?
    private var scope: String? { client?.scope }
    private var syncedKey: String { scope.map { "cloud.syncedRevision.\($0)" } ?? "cloud.syncedRevision" }

    init(client: CloudSaveClient? = .configured(), vault: any RecoveryKeyStorage.Type = RecoveryKeyVault.self,
         defaults: UserDefaults = .standard) {
        self.client = client
        self.vault = vault
        self.defaults = defaults
    }

    var isAvailable: Bool { client != nil }

    func open() -> UUID {
        invalidate()
        let id = UUID()
        presentation = id
        isLinked = vault.load(scope: scope) != nil
        message = nil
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
    }

    private static func fingerprint(_ key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private func report(_ text: String, error: Bool = false) {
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
        let id = UUID()
        requestID = id
        let task = Task {
            defer {
                if requestID == id {
                    request = nil
                    requestID = nil
                }
            }
            do {
                try Task.checkCancellation()
                try await work()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                report(text(for: error), error: true)
            }
        }
        request = task
        return task
    }

    @discardableResult
    func createAccount(in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, !isLinked else { return nil }
        return run { [self] in
            let key = try await client.createAccount()
            try Task.checkCancellation()
            link(key, message: "계정을 만들었어요. 복구키는 꼭 따로 적어 두세요.")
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
            link(key, message: "계정을 연결했어요. 저장은 바뀌지 않았어요.")
        }
    }

    func cancelConnection(in owner: UUID?) {
        guard owns(owner), !isLinked else { return }
        cancelRequest()
    }

    private func link(_ key: String, message: String) {
        guard vault.save(key, scope: scope) else {
            report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
            return
        }
        defaults.removeObject(forKey: syncedKey)
        isLinked = true
        report(message)
    }

    func disconnect(in owner: UUID?) {
        guard owns(owner) else { return }
        invalidate()
        guard vault.delete(scope: scope) else {
            report("복구키를 기기에서 지우지 못했어요. 다시 시도해 주세요.", error: true)
            return
        }
        defaults.removeObject(forKey: syncedKey)
        isLinked = false
        report("연결을 해제했어요. 기기 진행과 서버 저장은 그대로예요.")
    }

    func revealKey(in owner: UUID?) {
        guard owns(owner) else { return }
        revealedKey = vault.load(scope: scope)
    }

    func hideKey(in owner: UUID?) {
        guard owns(owner) else { return }
        revealedKey = nil
    }

    func cancelConfirmation(_ id: UUID, in owner: UUID?) {
        guard owns(owner), confirmation?.id == id else { return }
        confirmation = nil
    }

    /// 서버에 저장. 서버에 다른 기기의 저장이 있으면 덮어쓰기 전에 확인한다.
    @discardableResult
    func save(store: GameStore, in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, let key = vault.load(scope: scope) else { return nil }
        return run { [self] in
            let remote = try await client.fetch(key: key)
            try Task.checkCancellation()
            if remote.payload != nil, remote.revision != syncedRevision(for: key) {
                confirmation = Confirmation(action: .overwriteServer(revision: remote.revision))
                return
            }
            try await upload(store: store, client: client, key: key, revision: remote.revision)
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
            try await upload(store: store, client: client, key: key, revision: revision)
        }
    }

    private func upload(store: GameStore, client: CloudSaveClient, key: String, revision: Int) async throws {
        let data = store.exportSaveData()
        if let data, data.count > CloudSaveClient.maxSaveBytes { throw CloudSaveError.tooLarge }
        guard let data, GameStore.isRestorableSave(data) else {
            report("저장 데이터를 만들지 못했어요.", error: true)
            return
        }
        let next = try await client.upload(data, revision: revision, key: key)
        try Task.checkCancellation()
        markSynced(next, key: key)
        report("서버에 저장했어요.")
    }

    /// 서버 저장을 받아 검증한 뒤, 바꾸기 전에 사용자 확인을 요청한다.
    @discardableResult
    func prepareLoad(in owner: UUID?) -> Task<Void, Never>? {
        guard owns(owner), let client, let key = vault.load(scope: scope) else { return nil }
        return run { [self] in
            let remote = try await client.fetch(key: key)
            try Task.checkCancellation()
            guard let payload = remote.payload else {
                report("서버에 저장된 진행이 아직 없어요.", error: true)
                return
            }
            guard GameStore.isRestorableSave(payload) else {
                report("서버 저장이 이 앱에서 읽을 수 없는 형식이라 불러오지 않았어요.", error: true)
                return
            }
            confirmation = Confirmation(action: .replaceLocal(revision: remote.revision, payload: payload))
        }
    }

    func confirmReplaceLocal(_ id: UUID, store: GameStore, in owner: UUID?) {
        guard owns(owner), let confirmation, confirmation.id == id,
              case .replaceLocal(let revision, let payload) = confirmation.action,
              let key = vault.load(scope: scope) else { return }
        self.confirmation = nil
        if store.restoreSave(from: payload) {
            markSynced(revision, key: key)
            report("서버 저장을 불러왔어요. 이전 진행은 기기에 백업했어요.")
        } else {
            report("불러오지 못했어요. 이 기기의 진행은 그대로예요.", error: true)
        }
    }
}
