import Foundation
import Observation
import MergeOrbitCore

/** 머지 화면 상태. 게임 규칙은 MergeOrbitCore.MergeGame이 갖고, 여기서는 화면용 상태와 저장만 맡는다 */
@MainActor
@Observable
final class GameStore {
    private(set) var game: MergeGame
    private(set) var now: Date
    var selected: BoardPosition?
    private(set) var toast: String?
    private(set) var discoveryBanner: Item?
    /** 합치기/생산 연출용: 마지막으로 바뀐 칸과 매번 바뀌는 토큰 */
    private(set) var lastChanged: (position: BoardPosition, token: Int)?
    var isStorageOpen = false
    var isEnergyPanelOpen = false

    private var toastTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var changeToken = 0
    private let saveURL: URL

    init(now: Date = .now, saveURL: URL = GameStore.defaultSaveURL) {
        self.now = now
        self.saveURL = saveURL
        if let data = try? Data(contentsOf: saveURL),
           let saved = try? JSONDecoder().decode(MergeGame.self, from: data) {
            game = saved
            game.regenerateEnergy(now: now)
        } else {
            game = .newGame(now: now)
        }
    }

    // MARK: 화면에서 부르는 동작

    /** 1초마다 호출. 에너지 숫자가 바뀔 때만 game을 건드려서 보드를 매초 다시 그리지 않게 한다 */
    func tick() {
        now = .now
        var energy = game.energy
        energy.regenerate(now: now)
        if energy.current != game.energy.current {
            game.regenerateEnergy(now: now)
            save()
        }
    }

    func tap(_ position: BoardPosition) {
        switch game.board[position] {
        case .generator:
            selected = position
            produce(at: position)
        case .item:
            selected = selected == position ? nil : position
        case .empty, .scrap:
            selected = nil
        }
    }

    func drag(from: BoardPosition, to: BoardPosition) {
        let before = game.discovered
        let result = game.drag(from: from, to: to)
        switch result {
        case .merged(let cell, let position, _):
            selected = position
            markChanged(position)
            if case .item(let item) = cell, !before.contains(item) { showDiscovery(item) }
        case .moved, .swapped:
            if selected == from { selected = to }
        case .none:
            return
        }
        save()
    }

    func store(from position: BoardPosition) {
        switch game.store(from: position) {
        case .success:
            if selected == position { selected = nil }
            save()
        case .storageFull:
            showToast("창고가 꽉 찼어요")
        case .notStorable:
            showToast("생성기는 창고에 넣을 수 없어요")
        case .boardFull, .invalidSlot:
            break
        }
    }

    func retrieve(slot: Int) {
        switch game.retrieve(slot: slot) {
        case .success: save()
        case .boardFull: showToast("보드가 꽉 찼어요")
        default: break
        }
    }

    func sortBoard() {
        game.sortBoard()
        selected = nil
        save()
    }

    func cycleMultiplier() {
        game.cycleMultiplier()
        save()
    }

    // MARK: 내부

    private func produce(at position: BoardPosition) {
        let before = game.discovered
        switch game.tapGenerator(at: position, now: .now) {
        case .produced(let item, let target):
            markChanged(target)
            if !before.contains(item) { showDiscovery(item) }
            save()
        case .boardFull:
            showToast("보드가 꽉 찼어요")
        case .notEnoughEnergy:
            // 막힌 순간에 결제를 권하지 않는다 (화면 설계서 0. 공통 원칙)
            showToast("에너지가 부족해요")
        case .notAGenerator:
            break
        }
    }

    private func markChanged(_ position: BoardPosition) {
        changeToken += 1
        lastChanged = (position, changeToken)
    }

    private func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            toast = nil
        }
    }

    private func showDiscovery(_ item: Item) {
        discoveryBanner = item
        bannerTask?.cancel()
        bannerTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            discoveryBanner = nil
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(game).write(to: saveURL, options: .atomic)
        } catch {
            print("저장 실패: \(error)")
        }
    }

    nonisolated static var defaultSaveURL: URL {
        URL.applicationSupportDirectory.appending(path: "merge-game.json")
    }
}
