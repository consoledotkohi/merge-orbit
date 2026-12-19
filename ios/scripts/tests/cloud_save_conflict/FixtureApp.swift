import SwiftUI
import CryptoKit

@main
struct MergeOrbitApp: App {
    static let gameTextSize: DynamicTypeSize = .large
    private static let saveURL = URL.applicationSupportDirectory.appending(path: "qa-game.json")
    @State private var store = GameStore(saveURL: Self.saveURL)
    @State private var snapshots = 0

    var body: some Scene {
        WindowGroup {
            ScrollView {
                AccountConnectionSection(store: store)
                Button("QA compare local data") {
                    guard let raw = store.exportSaveData(),
                          let json = try? JSONSerialization.jsonObject(with: raw),
                          let sorted = try? JSONSerialization.data(withJSONObject: json, options: .sortedKeys),
                          let onDisk = try? Data(contentsOf: Self.saveURL) else { return }
                    let digest = SHA256.hash(data: sorted + onDisk).map { String(format: "%02x", $0) }.joined()
                    Task {
                        var request = URLRequest(url: URL(string: "http://127.0.0.1:18781/qa/local")!)
                        request.httpMethod = "POST"
                        request.httpBody = Data(digest.utf8)
                        if let (_, response) = try? await URLSession.shared.data(for: request),
                           (response as? HTTPURLResponse)?.statusCode == 204 {
                            snapshots += 1
                        }
                    }
                }
                Text("QA snapshots: \(snapshots)")
            }
            .padding()
        }
    }
}
