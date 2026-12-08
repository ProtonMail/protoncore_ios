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

import ProtonCoreCryptoGoImplementation
import ProtonCoreEnvironment
import ProtonCoreServices
import SwiftUI

@main
struct ProtonCoreDemoApp: App {
    init() {
        injectDefaultCryptoImplementation()
        TrustKitWrapper.setUp()
        PMAPIService.trustKit = TrustKitWrapper.current
    }

    var body: some Scene {
        WindowGroup {
            DemoRoot()
        }
    }
}

private struct DemoRoot: View {
    @StateObject private var account = DemoAccount()

    var body: some View {
        if let identity = account.signedInAs {
            HomeView(account: account, identity: identity)
        } else {
            LoginWelcome(account: account)
                .ignoresSafeArea()
        }
    }
}

private struct LoginWelcome: UIViewControllerRepresentable {
    let account: DemoAccount

    func makeUIViewController(context: Context) -> UIViewController {
        account.makeWelcomeScreen()
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
