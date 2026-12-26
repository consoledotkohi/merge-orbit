import AuthenticationServices
import UIKit
import GoogleSignIn

@MainActor
final class PlatformLogin: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private static var active: PlatformLogin?
    private let provider: IdentityProvider
    private var pendingScheme: String?

    static func handle(_ url: URL) {
        guard ProviderConfiguration.accepts(url, pendingScheme: active?.pendingScheme) else { return }
        _ = GIDSignIn.sharedInstance.handle(url)
    }

    private var result: CheckedContinuation<String, Error>?
    private var controller: ASAuthorizationController?
    private let window: UIWindow

    init?(provider: IdentityProvider) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return nil }
        switch provider {
        case .apple:
            guard ProviderConfiguration.appleEnabled(Bundle.main.infoDictionary ?? [:])
            else { return nil }
        case .google:
            guard let scheme = ProviderConfiguration.googleScheme(Bundle.main.infoDictionary ?? [:])
            else { return nil }
            pendingScheme = scheme
        }
        self.provider = provider
        self.window = window
    }

    func token(nonce: String) async throws -> String {
        try Task.checkCancellation()
        guard Self.active == nil, window.isKeyWindow else { throw IdentityFailure.unavailable }
        Self.active = self
        defer { Self.active = nil }
        switch provider {
        case .apple:
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.nonce = nonce
            let controller = ASAuthorizationController(authorizationRequests: [request])
            self.controller = controller
            controller.delegate = self
            controller.presentationContextProvider = self
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    result = continuation
                    controller.performRequests()
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.controller?.cancel()
                    self?.finish(.failure(CancellationError()))
                }
            }
        case .google:
            guard var presenter = window.rootViewController else { throw IdentityFailure.unavailable }
            while let next = presenter.presentedViewController { presenter = next }
            let sdk = GIDSignIn.sharedInstance
            do {
                let signIn = try await sdk.signIn(
                    withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: nonce)
                defer { sdk.signOut() }
                try Task.checkCancellation()
                guard let token = signIn.user.idToken?.tokenString else { throw IdentityFailure.invalid }
                return token
            } catch let error as NSError where error.domain == kGIDSignInErrorDomain
                && error.code == GIDSignInError.canceled.rawValue {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                throw IdentityFailure.unavailable
            }
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { window }

    private func finish(_ value: Result<String, Error>) {
        controller = nil
        result?.resume(with: value)
        result = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard self.controller === controller else { return }
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let bytes = credential.identityToken, let token = String(data: bytes, encoding: .utf8)
        else { finish(.failure(IdentityFailure.invalid)); return }
        finish(.success(token))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        guard self.controller === controller else { return }
        if (error as? ASAuthorizationError)?.code == .canceled { finish(.failure(CancellationError())) }
        else { finish(.failure(IdentityFailure.unavailable)) }
    }
}
