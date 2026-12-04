//
//  AuthDeviceTests.swift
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
import ProtonCoreUtilities
@testable import ProtonCoreLogin

final class AuthDeviceTests: XCTestCase {

    private func deviceJSON(id: String, confirmationCodeVersion: Int? = nil) -> String {
        let version = confirmationCodeVersion.map { #", "ConfirmationCodeVersion": \#($0)"# } ?? ""
        return """
        {"ID": "\(id)", "State": 2, "Name": "iPhone", "LocalizedClientName": "Proton Mail for iOS", \
        "Platform": "iOS", "LastActivityTime": "1735030910"\(version)}
        """
    }

    private func decodeDevices(_ devices: [String]) throws -> [AuthDevice] {
        let json = #"{"Code": 1000, "AuthDevices": [\#(devices.joined(separator: ", "))]}"#
        return try JSONDecoder.decapitalisingFirstLetter
            .decode(AuthDevicesResponse.self, from: XCTUnwrap(json.data(using: .utf8)))
            .authDevices
    }

    func testADeviceWithoutAConfirmationCodeVersionDecodesAsNil() throws {
        let devices = try decodeDevices([deviceJSON(id: "device-1")])

        XCTAssertEqual(devices.map(\.confirmationCodeVersion), [nil])
    }

    func testKnownConfirmationCodeVersionsDecodeAsTheirCase() throws {
        let devices = try decodeDevices([
            deviceJSON(id: "device-1", confirmationCodeVersion: 1),
            deviceJSON(id: "device-2", confirmationCodeVersion: 2)
        ])

        XCTAssertEqual(devices.map(\.confirmationCodeVersion), [.v1, .v2])
    }

    func testAnUnknownConfirmationCodeVersionKeepsTheRestOfTheList() throws {
        let devices = try decodeDevices([
            deviceJSON(id: "device-1", confirmationCodeVersion: 7),
            deviceJSON(id: "device-2", confirmationCodeVersion: 2)
        ])

        XCTAssertEqual(devices.map(\.confirmationCodeVersion), [.unknown(7), .v2])
    }

    func testConfirmationCodeVersionsEncodeAsTheirInteger() throws {
        let versions: [ReportedConfirmationCodeVersion] = [.v1, .v2, .unknown(7)]

        let encoded = try String(decoding: JSONEncoder().encode(versions), as: UTF8.self)

        XCTAssertEqual(encoded, "[1,2,7]")
    }

    func testAReportedVersionMapsToTheDerivationToCheck() throws {
        XCTAssertEqual(try ConfirmationCodeVersion(reported: nil), .v1)
        XCTAssertEqual(try ConfirmationCodeVersion(reported: .v1), .v1)
        XCTAssertEqual(try ConfirmationCodeVersion(reported: .v2), .v2)
        XCTAssertThrowsError(try ConfirmationCodeVersion(reported: .unknown(7))) { error in
            XCTAssertEqual(error as? UnsupportedConfirmationCodeVersionError, .init(version: 7))
        }
    }

    func testAnUnsupportedVersionIsReportedAsAGenericError() {
        let error = UnsupportedConfirmationCodeVersionError(version: 7)

        XCTAssertEqual(error.localizedDescription, LSTranslation._loginservice_error_generic.l10n)
    }
}
