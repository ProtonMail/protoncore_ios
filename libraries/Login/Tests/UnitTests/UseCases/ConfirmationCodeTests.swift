//
//  ConfirmationCodeTests.swift
//  ProtonCore-Login-Tests - Created on 04/12/2026.
//
//  Copyright (c) 2026 Proton AG
//
//  This file is part of Proton AG and ProtonCore.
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

import XCTest
import ProtonCoreHash
@testable import ProtonCoreLogin

final class ConfirmationCodeTests: XCTestCase {

    /// 32 zero bytes, base64 encoded
    private let zeroSecret = Data(count: 32).base64EncodedString()

    /// The vectors web pins in `packages/shared/tests/keys/device.spec.ts`; a device and its
    /// verifier can run on different clients, so these must never drift.
    func testDerivationMatchesTheWebVectors() {
        XCTAssertEqual(ConfirmationCode.derive(deviceSecret: zeroSecret, version: .v1), "6MRK")
        XCTAssertEqual(ConfirmationCode.derive(deviceSecret: zeroSecret, version: .v2), "A5J3")
    }

    func testV1KeepsTheDerivationOfEarlierReleases() {
        for _ in 0..<32 {
            let secret = GenerateDeviceSecret().invoke()
            let earlierReleases = String(Crockford32.encode(secret.sha256.data(using: .utf8)!).prefix(4))

            XCTAssertEqual(ConfirmationCode.derive(deviceSecret: secret, version: .v1), earlierReleases)
        }
    }

    func testEveryVersionDerivesAFourCharacterCode() {
        let secret = GenerateDeviceSecret().invoke()

        XCTAssertEqual(ConfirmationCode.derive(deviceSecret: secret, version: .v1).count, ConfirmationCode.length)
        XCTAssertEqual(ConfirmationCode.derive(deviceSecret: secret, version: .v2).count, ConfirmationCode.length)
    }
}
