//
//  GenerateConfirmationCodeTests.swift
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
@testable import ProtonCoreLogin

final class GenerateConfirmationCodeTests: XCTestCase {

    private let userId = "userId"
    /// 32 zero bytes, base64 encoded; its codes are web's test vectors.
    private let zeroSecret = Data(count: 32).base64EncodedString()

    private func generateCode(storedVersion: ConfirmationCodeVersion?) throws -> String {
        let repository = DeviceSecretRepositoryProtocolMock()
        try repository.upsert(deviceSecret: .init(
            userId: userId,
            deviceId: "deviceId",
            secret: zeroSecret,
            token: "token",
            confirmationCodeVersion: storedVersion
        ))
        return try GenerateConfirmationCode(deviceSecretRepository: repository).invoke(userId: userId)
    }

    func testASecretWithoutAStoredVersionShowsTheV1Code() throws {
        XCTAssertEqual(try generateCode(storedVersion: nil), "6MRK")
    }

    func testShowsTheCodeOfTheStoredVersion() throws {
        XCTAssertEqual(try generateCode(storedVersion: .v1), "6MRK")
        XCTAssertEqual(try generateCode(storedVersion: .v2), "A5J3")
    }

    func testAMissingSecretThrows() {
        let sut = GenerateConfirmationCode(deviceSecretRepository: DeviceSecretRepositoryProtocolMock())

        XCTAssertThrowsError(try sut.invoke(userId: userId)) { error in
            XCTAssertEqual(error as? SSOLoginError, .deviceSecretNotFound)
        }
    }
}
