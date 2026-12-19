import Foundation
import Security
import Observation
import CryptoKit

/// 복구키 보관. 키체인에만 두고 로그·화면 기본 표시에는 쓰지 않는다.
enum RecoveryKeyVault {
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

    init(baseURL: URL, anchorDER: Data? = nil) {
        self.baseURL = baseURL
        self.anchorDER = anchorDER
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

    func createAccount() async throws -> String {
        let (data, status) = try await send("POST", "accounts", key: nil, body: nil)
        guard status == 201 else { throw Self.error(for: status) }
        guard let token = (try? JSONDecoder().decode(TokenBody.self, from: data))?.token,
              Self.isValidKey(token) else { throw CloudSaveError.invalidResponse }
        return token
    }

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

    func upload(_ payload: Data, revision: Int, key: String) async throws -> Int {
        guard payload.count <= Self.maxSaveBytes else { throw CloudSaveError.tooLarge }
        let body = try JSONEncoder().encode(SaveBody(revision: revision, payload: payload.base64EncodedString()))
        let (data, status) = try await send("PUT", "save", key: key, body: body)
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
    enum Confirmation: Equatable {
        case overwriteServer(revision: Int, accountFingerprint: String)
        case replaceLocal(revision: Int)
    }

    private(set) var isLinked: Bool
    private(set) var isBusy = false
    private(set) var message: String?
    private(set) var messageIsError = false
    private(set) var revealedKey: String?
    var confirmation: Confirmation?

    private let client: CloudSaveClient?
    private var pendingPayload: Data?
    private let scope: String?
    private var syncedKey: String { scope.map { "cloud.syncedRevision.\($0)" } ?? "cloud.syncedRevision" }

    init(client: CloudSaveClient? = .configured()) {
        self.client = client
        scope = client?.scope
        isLinked = RecoveryKeyVault.load(scope: client?.scope) != nil
    }

    var isAvailable: Bool { client != nil }
    /// 마지막으로 서버와 맞춘 리비전. 계정(키 해시)이 다르면 없는 것으로 본다.
    private func syncedRevision(for key: String) -> Int? {
        guard let text = UserDefaults.standard.string(forKey: syncedKey) else { return nil }
        let parts = text.split(separator: ":")
        guard parts.count == 2, parts[0] == Self.fingerprint(key), let revision = Int(parts[1]) else { return nil }
        return revision
    }

    private func markSynced(_ revision: Int, key: String) {
        UserDefaults.standard.set("\(Self.fingerprint(key)):\(revision)", forKey: syncedKey)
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
        case .tooLarge: "저장이 서버 한도(1MiB)보다 커서 올리지 못했어요."
        default: "서버 응답이 올바르지 않아요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    private func run(_ work: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do { try await work() } catch is CancellationError {} catch { report(text(for: error), error: true) }
    }

    func createAccount() async {
        guard let client, !isLinked else { return }
        await run {
            let key = try await client.createAccount()
            guard RecoveryKeyVault.save(key, scope: scope) else {
                report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
                return
            }
            UserDefaults.standard.removeObject(forKey: syncedKey)
            isLinked = true
            report("계정을 만들었어요. 복구키는 꼭 따로 적어 두세요.")
        }
    }

    /// 입력한 키가 서버에서 통하는지 확인만 하고 연결한다. 저장은 바꾸지 않는다.
    func connect(existingKey input: String) async -> Bool {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client, !isLinked else { return false }
        guard CloudSaveClient.isValidKey(key) else {
            report("복구키 형식이 맞지 않아요. 43자를 다시 확인해 주세요.", error: true)
            return false
        }
        var linked = false
        await run {
            _ = try await client.fetch(key: key)
            guard RecoveryKeyVault.save(key, scope: scope) else {
                report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
                return
            }
            UserDefaults.standard.removeObject(forKey: syncedKey)
            isLinked = true
            linked = true
            report("계정을 연결했어요. 저장은 바뀌지 않았어요.")
        }
        return linked
    }

    func disconnect() {
        RecoveryKeyVault.delete(scope: scope)
        UserDefaults.standard.removeObject(forKey: syncedKey)
        isLinked = false
        revealedKey = nil
        confirmation = nil
        pendingPayload = nil
        report("연결을 해제했어요. 기기 진행과 서버 저장은 그대로예요.")
    }

    func revealKey() { revealedKey = RecoveryKeyVault.load(scope: scope) }
    func hideKey() { revealedKey = nil }

    func cancelConfirmation() {
        confirmation = nil
        pendingPayload = nil
    }

    /// 서버에 저장. 서버에 다른 기기의 저장이 있으면 덮어쓰기 전에 확인한다.
    func save(store: GameStore) async {
        guard let client, let key = RecoveryKeyVault.load(scope: scope) else { return }
        await run {
            let remote = try await client.fetch(key: key)
            if remote.payload != nil, remote.revision != syncedRevision(for: key) {
                confirmation = .overwriteServer(revision: remote.revision, accountFingerprint: Self.fingerprint(key))
                return
            }
            try await upload(store: store, client: client, key: key, revision: remote.revision)
        }
    }

    func confirmOverwriteServer(store: GameStore) {
        guard case .overwriteServer(let revision, let accountFingerprint) = confirmation else { return }
        cancelConfirmation()
        guard let client, let key = RecoveryKeyVault.load(scope: scope),
              Self.fingerprint(key) == accountFingerprint else { return }
        Task {
            guard RecoveryKeyVault.load(scope: scope) == key else { return }
            await run {
                // 사용자가 확인한 리비전으로만 올린다. 그 사이 다른 기기가 저장했다면 409로 멈춘다.
                try await upload(store: store, client: client, key: key, revision: revision)
            }
        }
    }

    private func upload(store: GameStore, client: CloudSaveClient, key: String, revision: Int) async throws {
        guard let data = store.exportSaveData(), GameStore.isRestorableSave(data) else {
            report("저장 데이터를 만들지 못했어요.", error: true)
            return
        }
        let next = try await client.upload(data, revision: revision, key: key)
        markSynced(next, key: key)
        report("서버에 저장했어요.")
    }

    /// 서버 저장을 받아 검증한 뒤, 바꾸기 전에 사용자 확인을 요청한다.
    func prepareLoad() async {
        guard let client, let key = RecoveryKeyVault.load(scope: scope) else { return }
        await run {
            let remote = try await client.fetch(key: key)
            guard let payload = remote.payload else {
                report("서버에 저장된 진행이 아직 없어요.", error: true)
                return
            }
            guard GameStore.isRestorableSave(payload) else {
                report("서버 저장이 이 앱에서 읽을 수 없는 형식이라 불러오지 않았어요.", error: true)
                return
            }
            pendingPayload = payload
            confirmation = .replaceLocal(revision: remote.revision)
        }
    }

    func confirmReplaceLocal(store: GameStore) {
        guard case .replaceLocal(let revision) = confirmation, let payload = pendingPayload else { return }
        cancelConfirmation()
        if store.restoreSave(from: payload) {
            if let key = RecoveryKeyVault.load(scope: scope) { markSynced(revision, key: key) }
            report("서버 저장을 불러왔어요. 이전 진행은 기기에 백업했어요.")
        } else {
            report("불러오지 못했어요. 이 기기의 진행은 그대로예요.", error: true)
        }
    }
}
