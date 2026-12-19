import SwiftUI

/// 설정의 계정 연결. 복구키는 명시적으로 눌러야만 보이고, 화면을 벗어나거나 앱이 비활성화되면 다시 숨긴다.
struct AccountConnectionSection: View {
    let store: GameStore
    @State private var model = CloudSaveModel()
    @State private var keyInput = ""
    @State private var entersKey = false
    @State private var confirmsDisconnect = false
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var messageFocused: Bool
    private let captionInk = Color(red: 110 / 255, green: 90 / 255, blue: 129 / 255)

    var body: some View {
        #if DEBUG
        connectionContent
        #else
        if model.isAvailable {
            connectionContent
        }
        #endif
    }

    private var connectionContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("계정 연결")
                .font(.body.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if !model.isAvailable {
                note("이 기기에서는 서버 저장을 쓸 수 없어요. 진행은 이 기기에만 저장돼요.")
            } else if model.isLinked {
                linked
            } else {
                unlinked
            }
            if let message = model.message {
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(model.messageIsError ? Color(red: 150 / 255, green: 40 / 255, blue: 70 / 255) : captionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($messageFocused)
            }
            if model.isBusy {
                ProgressView().accessibilityLabel("서버와 통신 중")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .onChange(of: model.message) { messageFocused = true }
        .onChange(of: scenePhase) { if scenePhase != .active { model.hideKey() } }
        .onDisappear { model.hideKey() }
        .overlay(alignment: .bottom) { Divider().overlay(Color(red: 228 / 255, green: 214 / 255, blue: 245 / 255)) }
        .alert("서버 저장을 덮어쓸까요?", isPresented: binding(for: .overwrite)) {
            Button("취소", role: .cancel) { model.cancelConfirmation() }
            Button("덮어쓰기", role: .destructive) { model.confirmOverwriteServer(store: store) }
        } message: {
            Text("서버에 이 기기에서 저장하지 않은 진행이 있어요. 덮어쓰면 서버의 기존 저장은 사라져요.")
        }
        .alert("이 기기의 진행을 바꿀까요?", isPresented: binding(for: .replace)) {
            Button("취소", role: .cancel) { model.cancelConfirmation() }
            Button("불러오기", role: .destructive) { model.confirmReplaceLocal(store: store) }
        } message: {
            Text("서버 저장으로 지금 진행을 바꿔요. 지금 진행은 기기에 백업해 둬요.")
        }
        .alert("연결을 해제할까요?", isPresented: $confirmsDisconnect) {
            Button("취소", role: .cancel) {}
            Button("연결 해제", role: .destructive) { model.disconnect() }
        } message: {
            Text("이 기기에서 복구키를 지워요. 복구키를 적어 두지 않았다면 서버 저장을 다시 찾을 수 없어요.")
        }
    }

    private enum Kind { case overwrite, replace }

    private func binding(for kind: Kind) -> Binding<Bool> {
        Binding {
            switch (kind, model.confirmation) {
            case (.overwrite, .overwriteServer), (.replace, .replaceLocal): true
            default: false
            }
        } set: { _ in
            // SwiftUI can dismiss the alert before invoking its button action.
            // Only the explicit confirm and cancel actions consume the pending decision.
        }
    }

    @ViewBuilder
    private var unlinked: some View {
        note("계정을 연결해도 지금 저장은 바뀌지 않아요. 저장과 불러오기는 직접 눌러야 해요.")
        if entersKey {
            SecureField("복구키 43자", text: $keyInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.password)
                .font(.body.monospaced())
                .padding(12)
                .frame(minHeight: 44)
                .clayTile(fill: ToyPlanetPanels.lavender)
            HStack(spacing: 8) {
                action("취소", tone: .grey) { entersKey = false; keyInput = "" }
                action("연결", enabled: !keyInput.isEmpty && !model.isBusy) {
                    Task {
                        if await model.connect(existingKey: keyInput) { keyInput = ""; entersKey = false }
                    }
                }
            }
        } else {
            action("새 계정 만들기", enabled: !model.isBusy) { Task { await model.createAccount() } }
            action("기존 복구키 입력", tone: .sky, enabled: !model.isBusy) { entersKey = true }
        }
    }

    @ViewBuilder
    private var linked: some View {
        note("연결됨 · 서버 저장과 불러오기는 직접 눌러야 해요.")
        action("서버에 저장", enabled: !model.isBusy) { Task { await model.save(store: store) } }
        action("서버에서 불러오기", tone: .sky, enabled: !model.isBusy) { Task { await model.prepareLoad() } }
        if let key = model.revealedKey {
            VStack(alignment: .leading, spacing: 8) {
                Text("복구키").font(.subheadline.weight(.semibold))
                Text(key)
                    .font(.body.monospaced())
                    .privacySensitive()
                    .fixedSize(horizontal: false, vertical: true)
                note("다른 사람에게 보여 주지 마세요. 이 키가 있으면 저장을 불러올 수 있어요.")
                HStack(spacing: 8) {
                    action("복사", tone: .sky) {
                        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: key]],
                                                      options: [.localOnly: true,
                                                                .expirationDate: Date().addingTimeInterval(60)])
                    }
                    action("숨기기", tone: .grey) { model.hideKey() }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clayTile(fill: ToyPlanetPanels.lavender)
        } else {
            action("복구키 보기", tone: .grey) { model.revealKey() }
        }
        action("연결 해제", tone: .grey) { confirmsDisconnect = true }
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
