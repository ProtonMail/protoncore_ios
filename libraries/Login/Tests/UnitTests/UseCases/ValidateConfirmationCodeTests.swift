//
//  ValidateConfirmationCodeTests.swift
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
#if canImport(ProtonCoreTestingToolkitUnitTestsCore)
import ProtonCoreTestingToolkitUnitTestsDataModel
import ProtonCoreTestingToolkitUnitTestsNetworking
#else
import ProtonCoreTestingToolkit
#endif
import ProtonCoreDataModel
import ProtonCoreNetworking
@testable import ProtonCoreLogin

final class ValidateConfirmationCodeTests: XCTestCase {

    private let sut = ValidateConfirmationCode()
    private let deviceSecret = GenerateDeviceSecret().invoke()

    private func code(_ version: ConfirmationCodeVersion) -> String {
        ConfirmationCode.derive(deviceSecret: deviceSecret, version: version)
    }

    func testAV2DeviceAcceptsOnlyItsV2Code() throws {
        let version = try ConfirmationCodeVersion(reported: .v2)

        XCTAssertTrue(sut.matches(code: code(.v2), deviceSecret: deviceSecret, version: version))
        XCTAssertFalse(sut.matches(code: code(.v1), deviceSecret: deviceSecret, version: version))
    }

    func testAV1DeviceAndADeviceWithoutAVersionAcceptOnlyTheV1Code() throws {
        for reported in [ReportedConfirmationCodeVersion.v1, nil] {
            let version = try ConfirmationCodeVersion(reported: reported)

            XCTAssertTrue(sut.matches(code: code(.v1), deviceSecret: deviceSecret, version: version))
            XCTAssertFalse(sut.matches(code: code(.v2), deviceSecret: deviceSecret, version: version))
        }
    }

    func testAnUnknownVersionIsRefusedBeforeTheActivationTokenIsRead() {
        var authDevice = AuthDevice.mock
        authDevice.confirmationCodeVersion = .unknown(7)
        let userData = UserData(credential: .dummy, user: .dummy, salts: [], passphrases: [:], addresses: [], scopes: [])

        // The mock device has no activation token, so getting past the version check would
        // throw `deviceSecretNotFound`.
        XCTAssertNil(authDevice.activationToken)
        XCTAssertThrowsError(try sut.invoke(userData: userData, authDevice: authDevice, code: code(.v1))) { error in
            XCTAssertEqual(error as? UnsupportedConfirmationCodeVersionError, .init(version: 7))
        }
    }
}
