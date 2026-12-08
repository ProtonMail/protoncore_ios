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

import ProtonCoreUIFoundations
import SwiftUI

struct HomeView: View {
    @ObservedObject var account: DemoAccount

    let identity: String

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                let artwork: Image = IconProvider.passTopImage
                artwork
                    .resizable()
                    .scaledToFit()
                    .accessibilityHidden(true)

                VStack(spacing: 24) {
                    Text("ProtonCore Demo")
                        .font(.largeTitle.bold())
                        .foregroundStyle(ColorProvider.TextNorm)
                        .accessibilityAddTraits(.isHeader)

                    accountControls

                    Label {
                        Text("Environment: \(account.environmentName)")
                    } icon: {
                        let globe: Image = IconProvider.globe
                        globe.renderingMode(.template)
                    }
                    .font(.footnote)
                    .foregroundStyle(ColorProvider.TextWeak)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
            }
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(ColorProvider.BackgroundNorm.ignoresSafeArea())
    }

    @ViewBuilder
    private var accountControls: some View {
        VStack(spacing: 8) {
            let avatar: Image = IconProvider.userCircle
            avatar
                .resizable()
                .renderingMode(.template)
                .frame(width: 32, height: 32)
                .foregroundStyle(ColorProvider.IconAccent)
                .accessibilityHidden(true)

            Text("Signed in as")
                .font(.subheadline)
                .foregroundStyle(ColorProvider.TextWeak)
            Text(identity)
                .font(.headline)
                .foregroundStyle(ColorProvider.TextNorm)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(ColorProvider.BackgroundSecondary, in: RoundedRectangle(cornerRadius: 12))

        if account.showSignOutError {
            PCBanner(
                style: .constant(.init(style: .error)),
                content: .constant(.init(
                    message: "Couldn’t sign out. Try again to end the server session.",
                    buttonTitle: "Dismiss",
                    buttonAction: { account.showSignOutError = false }
                ))
            )
        }

        VStack(spacing: 8) {
            PCButton(
                style: .constant(.init(mode: .solid())),
                content: .constant(.init(title: "Sign out", isAnimating: account.isSigningOut, action: account.signOut))
            )
            if account.showSignOutError {
                PCButton(
                    style: .constant(.init(mode: .text)),
                    content: .constant(.init(title: "Forget local session", action: account.clearSession))
                )
            }
        }
    }
}
