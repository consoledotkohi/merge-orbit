import SwiftUI

/** S0 로딩 화면. 표시 시간을 정하지 않고, 준비가 끝나면 앱이 곧바로 S1로 바꾼다 */
struct LoadingScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, proxy.size.height * 0.55, 520)
            let diameter = width * 0.65

            VStack(spacing: 0) {
                Spacer()
                Image("logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: width * 0.82, height: width * 0.52)
                    .accessibilityLabel("Merge Orbit")
                Spacer()
                Image("village-ch1-background")
                    .resizable()
                    .scaledToFill()
                    .frame(width: diameter, height: diameter)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.selection.opacity(0.6), lineWidth: 2))
                    .shadow(color: Theme.selection.opacity(0.3), radius: 24)
                    .accessibilityHidden(true)
                Spacer()
                loadingStatus
                    .frame(width: width * 0.76)
                    .padding(.bottom, proxy.size.height * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { StarField().ignoresSafeArea() }
    }

    private var loadingStatus: some View {
        HStack(alignment: .top, spacing: 8) {
            Image("vivo-face-joy")
                .resizable()
                .scaledToFill()
                .frame(width: 40, height: 40)
                .background(Theme.panel)
                .clipShape(Circle())
                .overlay(Circle().stroke(.mint, lineWidth: 2))
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Capsule()
                    .fill(.black.opacity(0.35))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(colors: [.mint, Theme.selection],
                                                 startPoint: .leading, endPoint: .trailing))
                            .scaleEffect(x: progress, anchor: .leading)
                    }
                    .overlay(Capsule().stroke(Theme.panelEdge))
                    .frame(height: 8)
                    .onAppear {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) {
                            progress = 1
                        }
                    }
                Text("정류장에 접속하는 중…")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.top, 16)
        }
    }
}
