import Foundation
import Security
import Observation
import CryptoKit

/// 복구키 보관. 키체인에만 두고 로그·화면 기본 표시에는 쓰지 않는다.
enum RecoveryKeyVault {
    private static let service = "com.mergeorbit.app.recovery"
    private static let account = "recovery-key"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func load() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    static func delete() -> Bool {
        let status = SecItemDelete(query as CFDictionary)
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

    /// 서버 저장 한도(1MiB)와 같다. 올리기와 불러오기 모두 이 크기까지만 다룬다.
    static let maxSaveBytes = 1_048_576
    static let maxResponseBytes = 2_000_000

    static let simulatorURL = URL(string: "http://127.0.0.1:18080")!

    /// 기본은 시뮬레이터 로컬 서버. 실기는 Info.plist의 MergeOrbitServerURL(HTTPS)만 쓴다.
    static func configured() -> CloudSaveClient? {
        let text = Bundle.main.object(forInfoDictionaryKey: "MergeOrbitServerURL") as? String
        guard let text, !text.isEmpty else {
            #if targetEnvironment(simulator)
            return CloudSaveClient(baseURL: simulatorURL)
            #else
            return nil
            #endif
        }
        guard let url = URL(string: text), isAllowed(url) else { return nil }
        return CloudSaveClient(baseURL: url)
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
        do {
            let (data, response) = try await session.data(for: request, delegate: RefuseRedirect())
            guard let http = response as? HTTPURLResponse, data.count <= CloudSaveClient.maxResponseBytes else {
                throw CloudSaveError.invalidResponse
            }
            return (data, http.statusCode)
        } catch let error as CloudSaveError {
            throw error
        } catch {
            if (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw CloudSaveError.offline
        }
    }
}

/// 인증 헤더가 다른 주소로 따라가지 않게 리다이렉트를 막는다.
private final class RefuseRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

/// 설정 화면의 계정 연결 상태와 동작. 연결만으로는 저장을 바꾸지 않는다.
@MainActor
@Observable
final class CloudSaveModel {
    enum Confirmation: Equatable {
        case overwriteServer(revision: Int)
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
    private static let syncedKey = "cloud.syncedRevision"

    init(client: CloudSaveClient? = .configured()) {
        self.client = client
        isLinked = RecoveryKeyVault.load() != nil
    }

    var isAvailable: Bool { client != nil }
    /// 마지막으로 서버와 맞춘 리비전. 계정(키 해시)이 다르면 없는 것으로 본다.
    private func syncedRevision(for key: String) -> Int? {
        guard let text = UserDefaults.standard.string(forKey: Self.syncedKey) else { return nil }
        let parts = text.split(separator: ":")
        guard parts.count == 2, parts[0] == Self.fingerprint(key), let revision = Int(parts[1]) else { return nil }
        return revision
    }

    private func markSynced(_ revision: Int, key: String) {
        UserDefaults.standard.set("\(Self.fingerprint(key)):\(revision)", forKey: Self.syncedKey)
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
            guard RecoveryKeyVault.save(key) else {
                report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
                return
            }
            UserDefaults.standard.removeObject(forKey: Self.syncedKey)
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
            guard RecoveryKeyVault.save(key) else {
                report("복구키를 기기에 보관하지 못했어요. 다시 시도해 주세요.", error: true)
                return
            }
            UserDefaults.standard.removeObject(forKey: Self.syncedKey)
            isLinked = true
            linked = true
            report("계정을 연결했어요. 저장은 바뀌지 않았어요.")
        }
        return linked
    }

    func disconnect() {
        RecoveryKeyVault.delete()
        UserDefaults.standard.removeObject(forKey: Self.syncedKey)
        isLinked = false
        revealedKey = nil
        confirmation = nil
        pendingPayload = nil
        report("연결을 해제했어요. 기기 진행과 서버 저장은 그대로예요.")
    }

    func revealKey() { revealedKey = RecoveryKeyVault.load() }
    func hideKey() { revealedKey = nil }

    func cancelConfirmation() {
        confirmation = nil
        pendingPayload = nil
    }

    /// 서버에 저장. 서버에 다른 기기의 저장이 있으면 덮어쓰기 전에 확인한다.
    func save(store: GameStore) async {
        guard let client, let key = RecoveryKeyVault.load() else { return }
        await run {
            let remote = try await client.fetch(key: key)
            if remote.payload != nil, remote.revision != syncedRevision(for: key) {
                confirmation = .overwriteServer(revision: remote.revision)
                return
            }
            try await upload(store: store, client: client, key: key, revision: remote.revision)
        }
    }

    func confirmOverwriteServer(store: GameStore) async {
        guard case .overwriteServer(let confirmed) = confirmation, let client,
              let key = RecoveryKeyVault.load() else { return }
        confirmation = nil
        await run {
            // 사용자가 확인한 리비전으로만 올린다. 그 사이 다른 기기가 저장했다면 409로 멈춘다.
            try await upload(store: store, client: client, key: key, revision: confirmed)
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
        guard let client, let key = RecoveryKeyVault.load() else { return }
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
            if let key = RecoveryKeyVault.load() { markSynced(revision, key: key) }
            report("서버 저장을 불러왔어요. 이전 진행은 기기에 백업했어요.")
        } else {
            report("불러오지 못했어요. 이 기기의 진행은 그대로예요.", error: true)
        }
    }
}
