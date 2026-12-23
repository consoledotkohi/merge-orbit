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
                Image("clay-loading-planet")
                    .resizable()
                    .scaledToFit()
                    .frame(width: diameter, height: diameter)
                    .clipShape(RoundedRectangle(cornerRadius: diameter * 0.22))
                    .accessibilityHidden(true)
                Spacer()
                loadingStatus
                    .frame(width: width * 0.76)
                    .padding(.bottom, proxy.size.height * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { ClaySky() }
    }

    private var loadingStatus: some View {
        HStack(spacing: Theme.Spacing.small) {
            ClayIcon(kind: .timer, size: 36)

            VStack(spacing: Theme.Spacing.medium) {
                Capsule()
                    .fill(ToyPlanetPanels.lavender)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(colors: [ToyPlanetPanels.mint, ToyPlanetPanels.pink],
                                                 startPoint: .leading, endPoint: .trailing))
                            .scaleEffect(x: progress, anchor: .leading)
                    }
                    .overlay(Capsule().strokeBorder(ToyPlanetSurface.edge))
                    .frame(height: 8)
                    .onAppear {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) {
                            progress = 1
                        }
                    }
                Text("정류장에 접속하는 중…")
                    .font(.caption.bold())
                    .foregroundStyle(ToyPlanetSurface.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Theme.Inset.card)
        .clayTile(radius: Theme.Radius.insetCard, fill: ToyPlanetSurface.cream)
    }
}
