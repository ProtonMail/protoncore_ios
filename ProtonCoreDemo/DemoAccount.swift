//  Copyright (c) 2026 Proton Technologies AG
//
//  This file is part of Proton Technologies AG and ProtonCore.
//
//  ProtonCore is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  ProtonCore is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with ProtonCore.  If not, see <https://www.gnu.org/licenses/>.

import Combine
import ProtonCoreAuthentication
import ProtonCoreChallenge
import ProtonCoreCryptoGoInterface
import ProtonCoreDataModel
import ProtonCoreEnvironment
import ProtonCoreHumanVerification
import ProtonCoreLogin
import ProtonCoreLoginUI
import ProtonCoreServices
import UIKit

@MainActor
final class DemoAccount: ObservableObject {
    @Published private(set) var signedInAs: String?
    @Published private(set) var isSigningOut = false
    @Published var showSignOutError = false

    private let environment: Environment
    let environmentName: String
    private var session: DemoSession?
    private var deviceManagerUI: AuthDeviceManagerUI?
    private var flow: LoginAndSignup?

    init() {
        let domain = ProcessInfo.processInfo.environment["DYNAMIC_DOMAIN"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let domain, !domain.isEmpty {
            environment = .custom(domain)
            environmentName = domain
        } else {
            environment = .passProd
            environmentName = "Production"
        }
    }

    func makeWelcomeScreen() -> UIViewController {
        let session = DemoSession(environment: environment)
        let flow = LoginAndSignup(
            appName: "ProtonCore Demo",
            clientApp: .pass,
            apiService: session.api,
            minimumAccountType: .internal,
            paymentsAvailability: .notAvailable,
            signupAvailability: .available(parameters: .init(
                separateDomainsButton: false,
                passwordRestrictions: .default,
                summaryScreenVariant: .noSummaryScreen
            )),
            ssoCallbackScheme: "protonpass"
        )
        self.session = session
        self.flow = flow

        return flow.welcomeScreenForPresentingFlow(
            variant: .pass(.init(body: "ProtonCore Demo\nEnvironment: \(environmentName)"))
        ) { [weak self] (result: LoginResult) in
            self?.finishFlow(result)
        }
    }

    private func finishFlow(_ result: LoginResult) {
        flow = nil
        switch result {
        case .loggedIn(let data), .signedUp(let data):
            session?.auth.onSessionObtaining(credential: data.getCredential)
            if data.user.isSSOAccount, let session {
                let provider = SignedInMember(data: data, api: session.api)
                let manager = AuthDeviceManager(userManagerProvider: provider, apiManagerProvider: provider)
                let ui = AuthDeviceManagerUI(authDeviceManager: manager)
                deviceManagerUI = ui
                ui.setup()
                ui.forceFetchPendingDevices()
            }
            signedInAs = data.user.email ?? data.user.name ?? data.user.displayName ?? data.user.ID
        case .dismissed:
            session = nil
        }
    }

    func signOut() {
        guard let session, !isSigningOut else { return }
        guard let credential = session.auth.credential(sessionUID: session.api.sessionUID) else {
            clearSession()
            return
        }

        isSigningOut = true
        showSignOutError = false
        Authenticator(api: session.api).closeSession(credential) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSigningOut = false
                switch result {
                case .success:
                    self.clearSession()
                case .failure:
                    self.showSignOutError = true
                }
            }
        }
    }

    func clearSession() {
        showSignOutError = false
        deviceManagerUI = nil
        session = nil
        signedInAs = nil
    }
}

private struct SignedInMember: UserManagerProvider, APIManagerProvider {
    let data: LoginData
    let api: PMAPIService

    func getAllUsers() async throws -> [LoginData] { [data] }

    func getApiService(userId: String) throws -> any APIService {
        guard userId == data.user.ID else { throw URLError(.userAuthenticationRequired) }
        return api
    }
}

private final class DemoSession: APIServiceDelegate {
    let api: PMAPIService
    let auth = AuthHelper()
    private let humanVerification: HumanCheckHelper

    init(environment: Environment) {
        let clientApp: ClientApp = .pass
        api = PMAPIService.createAPIServiceWithoutSession(
            environment: environment,
            challengeParametersProvider: .forAPIService(clientApp: clientApp, challenge: PMChallenge())
        )
        humanVerification = HumanCheckHelper(apiService: api, inAppTheme: { .matchSystem }, clientApp: clientApp)
        api.authDelegate = auth
        api.humanDelegate = humanVerification
        api.serviceDelegate = self
    }

    var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "99.0.0"
        return "ios-pass@\(version)-dev"
    }

    var userAgent: String? { nil }
    var locale: String { Locale.autoupdatingCurrent.identifier }
    var additionalHeaders: [String: String]? { nil }

    func onUpdate(serverTime: Int64) {
        CryptoGo.CryptoUpdateTime(serverTime)
    }

    func isReachable() -> Bool { true }

    func onDohTroubleshot() {}
}
