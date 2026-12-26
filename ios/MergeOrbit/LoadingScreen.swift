import SwiftUI

/// S0 stays visible only while the root is choosing or restoring the local save.
struct LoadingScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trailing = false
    var restoring = false

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, proxy.size.height * 0.62)
            let short = proxy.size.height <= 680 && proxy.size.width <= 375
            let logo = short ? min(width * 0.74, 236) : min(width * 0.64, 230)
            let mascot = short ? min(width * 0.4, 128) : min(width * 0.34, 128)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Image("logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: logo, height: logo)
                    .offset(y: short ? (restoring ? -30 : -38) : -min(28, proxy.size.height * 0.04))
                    .accessibilityLabel("Merge Orbit")
                Image(decorative: "vivo-joy")
                    .resizable()
                    .scaledToFit()
                    .frame(width: mascot, height: mascot)
                    .offset(y: short ? (restoring ? -15 : -24) : 0)
                VStack(spacing: 7) {
                    if restoring {
                        activityBar
                            .frame(width: width * 0.65, height: 14)
                            .accessibilityHidden(true)
                    }
                    Text(restoring ? "저장 기록을 복원하는 중…" : "정류장에 접속하는 중…")
                        .font(.headline.weight(.black))
                        .foregroundStyle(Moonlight.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 16)
                .padding(.top, short ? 0 : 12)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, short ? 36 : 24)
        }
        .background { ClaySky() }
    }

    // No percentage is available while reading the local file.
    private var activityBar: some View {
        GeometryReader { proxy in
            let travel = proxy.size.width * 0.68
            Capsule().fill(Moonlight.ink.opacity(0.16))
                .overlay(alignment: .leading) {
                    Capsule().fill(Moonlight.gold)
                        .frame(width: proxy.size.width - travel)
                        .offset(x: reduceMotion ? travel / 2 : trailing ? travel : 0)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(), value: trailing)
                .onAppear { trailing = true }
        }
    }
}
