import Foundation

// The model must reach this boundary before a local save or backup can change.
@MainActor
final class GameStore {
    var save = Data("local".utf8)
    private(set) var backups: [Data] = []

    func exportSaveData() -> Data? { save }
    static func isRestorableSave(_ data: Data) -> Bool { !data.isEmpty }
    func restoreSave(from data: Data) -> Bool {
        backups.append(save)
        save = data
        return true
    }
}

@MainActor
private enum MemoryVault: RecoveryKeyStorage {
    static var key: String?
    static func load(scope: String?) -> String? { key }
    static func save(_ key: String, scope: String?) -> Bool { self.key = key; return true }
    static func delete(scope: String?) -> Bool { key = nil; return true }
}

@MainActor
private final class DelayedTransport {
    struct Call {
        let request: URLRequest
        let reply: CheckedContinuation<(Data, Int), Never>

        func finish(_ status: Int = 200, _ body: [String: Any] = [:]) {
            reply.resume(returning: (try! JSONSerialization.data(withJSONObject: body), status))
        }

        func save(revision: Int, payload: Data? = nil) {
            var body: [String: Any] = ["revision": revision]
            body["payload"] = payload?.base64EncodedString()
            finish(200, body)
        }
    }

    private var calls: [Call] = []
    private var waiting: CheckedContinuation<Call, Never>?
    private(set) var sentPUTs = 0

    // Deliberately delivers replies even after the request task has been cancelled.
    func send(_ request: URLRequest) async -> (Data, Int) {
        await withCheckedContinuation { continuation in
            if request.httpMethod == "PUT" { sentPUTs += 1 }
            let call = Call(request: request, reply: continuation)
            if let waiting {
                self.waiting = nil
                waiting.resume(returning: call)
            } else {
                calls.append(call)
            }
        }
    }

    func expect(_ method: String, key: String?, revision: Int? = nil) async -> Call {
        let call = if calls.isEmpty {
            await withCheckedContinuation { waiting = $0 }
        } else {
            calls.removeFirst()
        }
        precondition(call.request.httpMethod == method)
        precondition(call.request.value(forHTTPHeaderField: "Authorization") == key.map { "Bearer \($0)" })
        if let revision {
            let json = try! JSONSerialization.jsonObject(with: call.request.httpBody!) as! [String: Any]
            precondition(json["revision"] as? Int == revision)
        }
        return call
    }
}

@MainActor
private struct Fixture {
    static let a = String(repeating: "A", count: 43)
    static let b = String(repeating: "B", count: 43)
    let server = DelayedTransport()
    let store = GameStore()
    let model: CloudSaveModel
    let suite = "cloud-save-lifecycle.\(UUID())"
    let defaults: UserDefaults
    let revisionKey: String

    var synced: String? { defaults.string(forKey: revisionKey) }

    init(key: String? = Self.a) {
        MemoryVault.key = key
        let server = self.server
        let client = CloudSaveClient(baseURL: URL(string: "https://cloud-save.invalid")!) {
            await server.send($0)
        }
        defaults = UserDefaults(suiteName: suite)!
        revisionKey = "cloud.syncedRevision.\(client.scope!)"
        model = CloudSaveModel(client: client, vault: MemoryVault.self, defaults: defaults)
    }

    func connect(_ key: String, in owner: UUID) async {
        let task = model.connect(existingKey: key, in: owner)!
        await server.expect("GET", key: key).save(revision: 0)
        await task.value
        precondition(model.isLinked && MemoryVault.key == key)
    }

    func clean() { defaults.removePersistentDomain(forName: suite) }
}

@main
struct Lifecycle {
    @MainActor
    static func main() async {
        let timeout = Task.detached {
            try await Task.sleep(for: .seconds(10))
            fatalError("Timed out waiting for a synthetic request or completion")
        }
        defer { timeout.cancel() }
        await lateGET(reconnect: nil, reopen: false)
        await lateGET(reconnect: Fixture.b, reopen: false)
        await lateGET(reconnect: Fixture.a, reopen: false)
        await lateGET(reconnect: nil, reopen: true)
        await staleRestoreAndPUT(reconnect: Fixture.b)
        await staleRestoreAndPUT(reconnect: Fixture.a)
        await staleRestoreAndPUT(reconnect: nil)
        await staleLink()
        await savesRestoreAndConflict()
        print("9 lifecycle scenarios passed (synthetic transport, no server)")
    }

    @MainActor
    private static func lateGET(reconnect: String?, reopen: Bool) async {
        let f = Fixture()
        defer { f.clean() }
        let owner = f.model.open()
        let save = f.model.save(store: f.store, in: owner)!
        let staleSave = await f.server.expect("GET", key: Fixture.a)
        let current: UUID
        if reopen {
            f.model.close(owner)
            current = f.model.open()
        } else {
            f.model.disconnect(in: owner)
            current = owner
            if let reconnect { await f.connect(reconnect, in: current) }
        }
        let expected = f.model.message
        staleSave.save(revision: 0)
        await save.value
        precondition(f.server.sentPUTs == 0 && f.model.confirmation == nil)
        precondition(f.model.message == expected && f.synced == nil)

        // A nonempty response can prompt an overwrite or restore but must never
        // produce either confirmation once the request owner has left.
        guard f.model.isLinked else { return }
        let overwrite = f.model.save(store: f.store, in: current)!
        let staleOverwrite = await f.server.expect("GET", key: reconnect ?? Fixture.a)
        f.model.close(current)
        let next = f.model.open()
        staleOverwrite.save(revision: 7, payload: Data("remote".utf8))
        await overwrite.value
        precondition(f.model.confirmation == nil && f.server.sentPUTs == 0)
        let load = f.model.prepareLoad(in: next)!
        let staleLoad = await f.server.expect("GET", key: reconnect ?? Fixture.a)
        f.model.close(next)
        staleLoad.save(revision: 7, payload: Data("remote".utf8))
        await load.value
        precondition(f.model.confirmation == nil && f.store.backups.isEmpty)
    }

    @MainActor
    private static func staleRestoreAndPUT(reconnect: String?) async {
        let f = Fixture()
        defer { f.clean() }
        let owner = f.model.open()
        let payload = Data("remote".utf8)
        let load = f.model.prepareLoad(in: owner)!
        await f.server.expect("GET", key: Fixture.a).save(revision: 1, payload: payload)
        await load.value
        let staleDecision = f.model.confirmation!.id
        f.model.close(owner)
        let reopened = f.model.open()
        f.model.confirmReplaceLocal(staleDecision, store: f.store, in: owner)
        precondition(f.model.confirmation == nil && f.store.backups.isEmpty)
        let save = f.model.save(store: f.store, in: reopened)!
        await f.server.expect("GET", key: Fixture.a).save(revision: 0)
        let sentPUT = await f.server.expect("PUT", key: Fixture.a, revision: 0)

        let current: UUID
        if let reconnect {
            f.model.disconnect(in: reopened)
            current = reopened
            await f.connect(reconnect, in: current)
        } else {
            f.model.close(reopened)
            current = f.model.open()
        }

        let fresh = f.model.prepareLoad(in: current)!
        let freshGET = await f.server.expect("GET", key: reconnect ?? Fixture.a)
        sentPUT.finish(200, ["revision": 1])
        await save.value
        precondition(f.server.sentPUTs == 1 && f.model.isBusy && f.synced == nil)
        freshGET.save(revision: 4, payload: payload)
        await fresh.value
        let freshDecision = f.model.confirmation!.id
        f.model.confirmReplaceLocal(staleDecision, store: f.store, in: current)
        precondition(f.model.confirmation?.id == freshDecision)
        precondition(f.store.save == Data("local".utf8) && f.store.backups.isEmpty && f.synced == nil)
        f.model.confirmReplaceLocal(freshDecision, store: f.store, in: current)
        precondition(f.store.save == payload && f.store.backups == [Data("local".utf8)])
        precondition(f.synced?.hasSuffix(":4") == true)
    }

    @MainActor
    private static func staleLink() async {
        let f = Fixture(key: nil)
        defer { f.clean() }
        let owner = f.model.open()
        let validation = f.model.connect(existingKey: Fixture.a, in: owner)!
        let heldGET = await f.server.expect("GET", key: Fixture.a)
        f.model.cancelConnection(in: owner)
        let create = f.model.createAccount(in: owner)!
        let heldPOST = await f.server.expect("POST", key: nil)
        f.model.close(owner)
        let current = f.model.open()
        await f.connect(Fixture.b, in: current)
        let load = f.model.prepareLoad(in: current)!
        await f.server.expect("GET", key: Fixture.b).save(revision: 5, payload: Data("B".utf8))
        await load.value
        f.model.confirmReplaceLocal(f.model.confirmation!.id, store: f.store, in: current)
        let synced = f.synced
        heldGET.save(revision: 0)
        heldPOST.finish(201, ["token": Fixture.a])
        await validation.value
        await create.value
        precondition(MemoryVault.key == Fixture.b && f.synced == synced)
    }

    @MainActor
    private static func savesRestoreAndConflict() async {
        let f = Fixture()
        defer { f.clean() }
        let owner = f.model.open()
        let save = f.model.save(store: f.store, in: owner)!
        await f.server.expect("GET", key: Fixture.a).save(revision: 0)
        await f.server.expect("PUT", key: Fixture.a, revision: 0).finish(200, ["revision": 1])
        await save.value
        let synced = f.synced
        precondition(synced?.hasSuffix(":1") == true)

        let prepare = f.model.save(store: f.store, in: owner)!
        await f.server.expect("GET", key: Fixture.a).save(revision: 2, payload: Data("other".utf8))
        await prepare.value
        let overwrite = f.model.confirmOverwriteServer(f.model.confirmation!.id, store: f.store, in: owner)!
        await f.server.expect("PUT", key: Fixture.a, revision: 2).finish(409)
        await overwrite.value
        precondition(f.model.messageIsError && f.model.message?.contains("다른 기기") == true)
        precondition(f.synced == synced && f.store.backups.isEmpty)

        let retry = f.model.save(store: f.store, in: owner)!
        await f.server.expect("GET", key: Fixture.a).save(revision: 3, payload: Data("other".utf8))
        await retry.value
        let confirmed = f.model.confirmOverwriteServer(f.model.confirmation!.id, store: f.store, in: owner)!
        await f.server.expect("PUT", key: Fixture.a, revision: 3).finish(200, ["revision": 4])
        await confirmed.value
        precondition(f.synced?.hasSuffix(":4") == true && !f.model.messageIsError)
    }
}
