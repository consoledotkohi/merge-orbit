import Foundation

/// Only physical taps arm this fixed window. Accessibility and keyboard actions bypass it.
struct AccountTransitionGuard {
    static let radius: CGFloat = 24
    let point: CGPoint
    let until: ContinuousClock.Instant

    init(point: CGPoint, now: ContinuousClock.Instant) {
        self.point = point
        until = now + .milliseconds(700)
    }

    func blocks(_ location: CGPoint, at now: ContinuousClock.Instant) -> Bool {
        now < until && hypot(location.x - point.x, location.y - point.y) <= Self.radius
    }
}

struct PlayerProfile: Codable, Equatable {
    let id: UUID
    var nickname: String?

    static func validated(_ input: String) -> String? {
        guard input.utf8.count <= 128 else { return nil }
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard name.wholeMatch(of: /[가-힣a-zA-Z0-9]{2,10}/) != nil,
              name.firstMatch(of: /[0-9]{5}/) == nil else { return nil }
        let blocked = ["실명", "연락처", "욕설", "바보", "시발", "씨발", "병신", "개새끼",
                       "fuck", "shit", "관리자", "운영자", "admin"]
        let folded = name.lowercased().filter { !$0.isNumber }
        return blocked.contains(where: folded.contains) ? nil : name
    }

    static func suggestion(excluding draft: String) -> String? {
        ["달빛토끼", "새벽별", "우주모찌", "구름별", "노을푸딩", "은하수"].compactMap(validated)
            .filter { $0 != draft }.randomElement()
    }
}

enum IdentityProvider: String, Codable, CaseIterable { case apple, google }
enum ProviderConfiguration {
    static func appleEnabled(_ info: [String: Any]) -> Bool {
        info["MergeOrbitAppleSignIn"] as? String == "YES"
    }

    static func googleScheme(_ info: [String: Any]) -> String? {
        guard let client = info["GIDClientID"] as? String, client.utf8.count <= 256,
              client.wholeMatch(of: /[0-9]+-[a-z0-9_-]+\.apps\.googleusercontent\.com/) != nil,
              info["GIDServerClientID"] == nil,
              let types = info["CFBundleURLTypes"] as? [[String: Any]] else { return nil }
        let scheme = client.split(separator: ".").reversed().joined(separator: ".")
        return types.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true }
            ? scheme : nil
    }

    static func accepts(_ url: URL, pendingScheme: String?) -> Bool {
        guard let pendingScheme, url.scheme == pendingScheme, url.host == nil,
              url.user == nil, url.password == nil, url.port == nil else { return false }
        return url.path == "/oauth2callback" || url.path == "/emmcallback"
    }
}

enum IdentityChoice: String { case guest, account }
enum IdentityFailure: Error, Equatable {
    case expired, unavailable, invalid, changed, rateLimited, incompatible
}

struct IdentityProgress: Decodable {
    let revision: Int
    let payload: Data?
    let updatedAt: String?

    private enum CodingKeys: CodingKey { case revision, payload, updatedAt }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        revision = try values.decode(Int.self, forKey: .revision)
        payload = try values.decode(Data?.self, forKey: .payload)
        updatedAt = try values.decode(String?.self, forKey: .updatedAt)

        guard revision >= 0 else { throw IdentityFailure.invalid }
        if let payload {
            guard revision > 0, !payload.isEmpty, payload.count <= CloudSaveClient.maxSaveBytes,
                  let updatedAt, updatedAt.count <= 40,
                  (try? Date(updatedAt, strategy: .iso8601)) != nil ||
                    (try? Date(updatedAt, strategy: .iso8601.time(includingFractionalSeconds: true))) != nil
            else { throw IdentityFailure.invalid }
        } else if revision != 0 || updatedAt != nil { throw IdentityFailure.invalid }
    }
}

struct IdentityComparison: Decodable {
    let ticket: String
    let guest: IdentityProgress?
    let account: IdentityProgress?

    private enum CodingKeys: CodingKey { case ticket, guest, account }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ticket = try values.decode(String.self, forKey: .ticket)
        guest = try values.decode(IdentityProgress?.self, forKey: .guest)
        account = try values.decode(IdentityProgress?.self, forKey: .account)
        guard CloudSaveClient.isValidKey(ticket) else { throw IdentityFailure.invalid }
    }
}

struct IdentityLogin: Decodable {
    let token: String
    let revision: Int
    let created: Bool
}

@MainActor
struct IdentityExchange {
    let client: CloudSaveClient
    let guestKey: String?

    private func post(_ action: String, _ fields: [String: String]) async throws -> Data {
        guard client.baseURL.scheme == "https",
              guestKey.map(CloudSaveClient.isValidKey) ?? true else { throw IdentityFailure.invalid }
        let body = try JSONEncoder().encode(fields)
        guard body.count <= (action == "compare" ? 16384 : 1024) else { throw IdentityFailure.invalid }
        let (data, status) = try await client.send("POST", "identity/" + action, key: guestKey, body: body)
        try Task.checkCancellation()
        switch status {
        case 200 where action != "cancel": return data
        case 204 where action == "cancel": return data
        case 409: throw IdentityFailure.changed
        case 412 where action == "confirm": throw CloudSaveError.updateRequired
        case 401, 410: throw IdentityFailure.expired
        case 429: throw IdentityFailure.rateLimited
        case 503: throw IdentityFailure.unavailable
        default: throw IdentityFailure.invalid
        }
    }

    func compare(_ provider: IdentityProvider, expectedGuest: Data?,
                 authorize: (String) async throws -> String) async throws -> IdentityComparison {
        struct Challenge: Decodable { let nonce: String }
        let challenge = try await post("challenge", ["provider": provider.rawValue])
        let nonce = try JSONDecoder().decode(Challenge.self, from: challenge).nonce
        guard CloudSaveClient.isValidKey(nonce) else { throw IdentityFailure.invalid }
        try Task.checkCancellation()
        let token = try await authorize(nonce)
        try Task.checkCancellation()
        guard !token.isEmpty, token.utf8.count <= 16384 else { throw IdentityFailure.invalid }
        let reply = try await post("compare", ["nonce": nonce, "idToken": token])
        try Task.checkCancellation()
        let result = try JSONDecoder().decode(IdentityComparison.self, from: reply)
        guard (result.guest == nil) == (guestKey == nil), result.guest?.payload == expectedGuest else {
            throw IdentityFailure.changed
        }
        if let bytes = result.account?.payload, !GameStore.isRestorableSave(bytes) {
            try? await cancel(result)
            throw IdentityFailure.incompatible
        }
        return result
    }

    func cancel(_ comparison: IdentityComparison) async throws {
        _ = try await post("cancel", ["ticket": comparison.ticket])
    }

    func confirm(_ comparison: IdentityComparison, choice: IdentityChoice,
                 local: Data?, current: () -> Data?) async throws -> IdentityLogin {
        guard local == current() else { throw IdentityFailure.changed }
        let expected: Data?
        switch choice {
        case .guest:
            guard let local, local == comparison.guest?.payload else { throw IdentityFailure.invalid }
            expected = local
        case .account:
            guard comparison.account != nil || comparison.guest == nil else { throw IdentityFailure.invalid }
            expected = comparison.account?.payload
            guard local == nil || expected != nil else { throw IdentityFailure.invalid }
        }
        let reply = try await post("confirm", ["ticket": comparison.ticket, "choice": choice.rawValue])
        let login = try JSONDecoder().decode(IdentityLogin.self, from: reply)
        guard login.token.hasPrefix("s_"), CloudSaveClient.isValidKey(String(login.token.dropFirst(2))),
              login.revision >= 0, login.created == (comparison.account == nil) else { throw IdentityFailure.invalid }
        let remote = try await client.fetch(key: login.token)
        try Task.checkCancellation()
        guard local == current(), remote.revision == login.revision, remote.payload == expected,
              (remote.revision == 0) == (expected == nil) else { throw IdentityFailure.changed }
        return login
    }

    /// A lost PUT reply is recoverable only by reading back the exact bytes. Never retry a write.
    static func verifiedUpload(_ data: Data, key: String, revision: Int, client: CloudSaveClient) async throws -> Int {
        guard revision >= 0, revision < Int.max, GameStore.isRestorableSave(data) else { throw IdentityFailure.invalid }
        if revision > 0 {
            let remote = try await client.fetch(key: key)
            guard remote.revision == revision else { throw IdentityFailure.changed }
            guard let payload = remote.payload, GameStore.isRestorableSave(payload)
            else { throw IdentityFailure.incompatible }
        }
        try Task.checkCancellation()
        do {
            let next = try await client.upload(data, revision: revision, key: key)
            guard next == revision + 1 else { throw IdentityFailure.changed }
        } catch CloudSaveError.offline {
            // Read back below.
        } catch CloudSaveError.conflict {
            _ = try await client.fetch(key: key)
            throw IdentityFailure.changed
        }
        try Task.checkCancellation()
        let read = try await client.fetch(key: key)
        guard read.revision == revision + 1, read.payload == data else { throw IdentityFailure.changed }
        return read.revision
    }
}
