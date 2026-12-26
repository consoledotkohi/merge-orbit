import SwiftUI

extension View {
    /// A system alert escapes the settings scroll view and owns accessibility focus until dismissed.
    func syncUpdateAlert(_ issue: Binding<SyncIssue?>) -> some View {
        alert("앱 업데이트 필요", isPresented: Binding(
            get: { issue.wrappedValue != nil },
            set: { if !$0 { issue.wrappedValue = nil } }
        ), presenting: issue.wrappedValue) { _ in
            Button("닫기", role: .cancel) {}
        } message: { value in
            Text(value.reason)
        }
    }
}

struct AccountManagementButton: View {
    let store: GameStore
    let resume: () -> Void
    private let model = CloudSaveModel.shared
    @Binding var managesAccount: Bool
    @State private var completed = false

    var body: some View {
        BoundedButton(actionID: "계정 관리", style: ClayPressStyle(), requiresSingleContact: true, accountTransition: true) {
            managesAccount = true
        } label: {
            ProfileLink(asset: "clay-info", title: "계정 관리")
        }
            .disabled(model.isBusy || model.confirmation != nil || store.isSaveBlocked)
            .fullScreenCover(isPresented: $managesAccount, onDismiss: {
                if completed {
                    completed = false
                    resume()
                }
            }) {
                AccountFlowView(store: store) { _ in
                    completed = true
                    managesAccount = false
                }
            }
    }
}

/// 설정의 계정 연결. 복구키는 명시적으로 눌러야만 보이고, 화면을 벗어나거나 앱이 비활성화되면 다시 숨긴다.
struct AccountConnectionSection: View {
    let store: GameStore
    private let model = CloudSaveModel.shared
    @State private var presentation: UUID?
    @State private var keyInput = ""
    @State private var entersKey = false
    @State private var confirmsDisconnect = false
    @State private var updateAlert: SyncIssue?
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var messageFocused: Bool
    @FocusState private var keyFocused: Bool
    private let captionInk = Color(red: 110 / 255, green: 90 / 255, blue: 129 / 255)

    var body: some View {
        let owner = presentation
        return VStack(alignment: .leading, spacing: 12) {
            Text("복구키로 저장")
                .font(.body.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if !model.isAvailable {
                note("이 기기에서는 서버 저장을 쓸 수 없어요. 진행은 이 기기에만 저장돼요.")
            } else if model.isLinked {
                linked(in: owner)
            } else {
                unlinked(in: owner)
            }
            if let message = model.message, message != CloudSaveError.updateMessage {
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(model.messageIsError ? Color(red: 150 / 255, green: 40 / 255, blue: 70 / 255) : captionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($messageFocused)
            }
            if model.isSavingManually {
                ProgressView().accessibilityLabel("서버와 통신 중")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .syncUpdateAlert($updateAlert)
        .onChange(of: model.updateEvent) {
            guard model.owns(owner), model.backupNeedsUpdate else { return }
            updateAlert = .backup
        }
        .onChange(of: model.message) {
            guard model.owns(owner), model.message != nil, model.message != CloudSaveError.updateMessage else { return }
            messageFocused = true
        }
        .onChange(of: model.repeatedErrorID) {
            guard model.owns(owner), model.repeatedErrorID != nil,
                  let message = model.message else { return }
            AccessibilityNotification.Announcement(message).post()
        }
        .onChange(of: scenePhase) {
            guard scenePhase != .active else { return }
            model.hideKey(in: presentation)
            if entersKey {
                model.cancelConnection(in: presentation)
                clearKeyInput()
            }
        }
        .onChange(of: model.isLinked) {
            if model.isLinked { clearKeyInput() }
        }
        .onAppear {
            presentation = model.open()
            if model.backupNeedsUpdate { updateAlert = .backup }
        }
        .onDisappear {
            model.close(presentation)
            presentation = nil
            confirmsDisconnect = false
            clearKeyInput()
        }
        .overlay(alignment: .bottom) { Divider().overlay(Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)) }
        .alert("서버 저장을 덮어쓸까요?", isPresented: binding(for: .overwrite, in: owner),
               presenting: model.confirmation) { decision in
            Button("취소", role: .cancel) { model.cancelConfirmation(decision.id, in: owner) }
            Button("덮어쓰기", role: .destructive) {
                model.confirmOverwriteServer(decision.id, store: store, in: owner)
            }
        } message: { decision in
            Text("\(comparison(decision.comparedLocal, title: "기기"))\n\(comparison(decision.comparedRemote, title: "서버"))\n덮어쓰면 서버의 기존 저장은 사라져요.")
        }
        .alert("이 기기의 진행을 바꿀까요?", isPresented: binding(for: .replace, in: owner),
               presenting: model.confirmation) { decision in
            Button("취소", role: .cancel) { model.cancelConfirmation(decision.id, in: owner) }
            Button("불러오기", role: .destructive) {
                model.confirmReplaceLocal(decision.id, store: store, in: owner)
            }
        } message: { _ in
            Text("서버 저장으로 지금 진행을 바꿔요. 지금 진행은 기기에 백업해 둬요.")
        }
        .alert("연결을 해제할까요?", isPresented: $confirmsDisconnect) {
            Button("취소", role: .cancel) {}
            Button("연결 해제", role: .destructive) { model.disconnect(in: owner) }
        } message: {
            Text("이 기기에서 복구키를 지워요. 복구키를 적어 두지 않았다면 서버 저장을 다시 찾을 수 없어요.")
        }
    }

    private func comparison(_ data: Data?, title: String) -> String {
        guard let data, let (profile, game) = GameStore.existingProgress(data) else { return title }
        return "\(title) · \(profile?.nickname ?? "기존 진행") · Lv. \(game.station.level) · \(game.chapter)장 · 금화 \(game.station.credits)"
    }

    private enum Kind { case overwrite, replace }

    private func binding(for kind: Kind, in owner: UUID?) -> Binding<Bool> {
        Binding {
            guard model.owns(owner) else { return false }
            return switch (kind, model.confirmation?.action) {
            case (.overwrite, .overwriteServer), (.replace, .replaceLocal): true
            default: false
            }
        } set: { _ in
            // SwiftUI can dismiss the alert before invoking its button action.
            // Only the explicit confirm and cancel actions consume the pending decision.
        }
    }

    @ViewBuilder
    private func unlinked(in owner: UUID?) -> some View {
        note("새 계정을 만들면 지금 진행을 서버에 저장해요. 기존 복구키로 연결하면 기기와 서버의 저장은 그대로예요.")
        if entersKey {
            Text("복구키").font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)
            SecureField("복구키 43자", text: $keyInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.password)
                .font(.body.monospaced())
                .privacySensitive()
                .focused($keyFocused)
                .padding(12)
                .frame(minHeight: 44)
                .clayTile(fill: ToyPlanetPanels.lavender)
                .onAppear { keyFocused = true }
            action("복구키로 연결", enabled: !keyInput.isEmpty && !model.isBusy) {
                keyFocused = false
                model.connect(existingKey: keyInput, in: owner)
            }
            action("복구키 입력 취소", tone: .grey) {
                model.cancelConnection(in: owner)
                clearKeyInput()
            }
        } else {
            action("새 계정 만들고 지금 진행 저장", enabled: !model.isBusy) {
                model.createAccountAndSave(store: store, in: owner)
            }
            action("기존 복구키로 연결", tone: .sky, enabled: !model.isBusy) { entersKey = true }
        }
    }

    @ViewBuilder
    private func linked(in owner: UUID?) -> some View {
        if model.backupNeedsUpdate {
            Text(CloudSaveError.updateMessage + " 기기 진행은 그대로예요. 업데이트 후 다시 확인해 주세요.")
                .font(.subheadline.bold()).foregroundStyle(Color(red: 0.52, green: 0.11, blue: 0.22))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        } else if model.needsFirstSave {
            note(model.isBusy
                 ? "첫 서버 저장을 확인하고 있어요."
                 : "첫 서버 저장을 확인하지 못했어요. 이 기기의 진행과 복구키는 보관돼 있어요.")
        } else if model.automaticBackupStatus == .off {
            note("연결됨 · 서버 저장과 불러오기는 직접 눌러야 해요.")
        }
        automaticBackup(in: owner)
        let saveTitle = model.backupNeedsUpdate ? "업데이트 후 저장 확인" : (model.needsFirstSave ? "첫 저장 다시 시도" : "서버에 저장")
        action(saveTitle, enabled: !model.isBusy) {
            model.hideKey(in: owner)
            model.save(store: store, in: owner)
        }
        action("서버에서 불러오기", tone: .sky, enabled: !model.isBusy) {
            model.hideKey(in: owner)
            model.prepareLoad(in: owner)
        }
        if model.owns(owner), let key = model.revealedKey {
            VStack(alignment: .leading, spacing: 8) {
                Text("복구키").font(.subheadline.weight(.semibold))
                Text(key)
                    .font(.body.monospaced())
                    .accessibilityHidden(true)
                    .privacySensitive()
                    .fixedSize(horizontal: false, vertical: true)
                note("다른 사람에게 보여 주지 마세요. 이 키가 있으면 저장을 불러올 수 있어요.")
                VStack(alignment: .leading, spacing: 8) {
                    action("복구키 복사", tone: .sky) {
                        guard model.owns(owner), model.revealedKey == key else { return }
                        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: key]],
                                                      options: [.localOnly: true,
                                                                .expirationDate: Date().addingTimeInterval(60)])
                    }
                    action("복구키 숨기기", tone: .grey) { model.hideKey(in: owner) }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clayTile(fill: ToyPlanetPanels.lavender)
        } else {
            action("복구키 보기", tone: .grey) { model.revealKey(in: owner) }
        }
        action("연결 해제", tone: .grey, enabled: !model.isSavingManually) {
            model.hideKey(in: owner)
            confirmsDisconnect = true
        }
    }

    @ViewBuilder
    private func automaticBackup(in owner: UUID?) -> some View {
        let status = model.automaticBackupStatus
        let enabled = status != .off
        switch status {
        case .off where model.backupNeedsUpdate: EmptyView()
        case .off: note("자동 백업을 켜면 이 기기에 저장된 새 진행을 서버에도 보관해요.")
        case .ready: note("자동 백업 켜짐")
        case .pending: note("자동 백업 대기 중")
        case .updateRequired: EmptyView()
        case .needsConfirmation: note("자동 백업을 계속하려면 서버 저장 또는 불러오기를 확인해 주세요.")
        }
        action(enabled ? "자동 백업 끄기" : "자동 백업 켜기", tone: .grey,
               enabled: !model.isSavingManually) {
            model.setAutomaticBackup(!enabled, in: owner)
        }
    }

    private func clearKeyInput() {
        keyFocused = false
        entersKey = false
        keyInput = ""
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(captionInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func action(_ title: String, tone: ClayActionStyle.Tone = .green, enabled: Bool = true,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Text(title) }
            .buttonStyle(ClayActionStyle(tone: tone))
            .disabled(!enabled)
    }
}
