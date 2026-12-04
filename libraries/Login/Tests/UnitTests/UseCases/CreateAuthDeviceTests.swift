//
//  CreateAuthDeviceTests.swift
//  ProtonCore-Login-Tests - Created on 27.11.2024.
//
//  Copyright (c) 2024 Proton Technologies AG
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

#if os(iOS)
import XCTest
import ProtonCoreServices
#if canImport(ProtonCoreTestingToolkitUnitTestsServices)
import ProtonCoreTestingToolkitUnitTestsFeatureFlag
import ProtonCoreTestingToolkitUnitTestsServices
#else
import ProtonCoreTestingToolkit
#endif
@testable import ProtonCoreFeatureFlags
@testable import ProtonCoreLogin

final class CreateAuthDeviceTests: XCTestCase, JSONMockLoader {

    var sut: CreateAuthDevice!
    var apiService: APIServiceMock!
    var deviceSecretRepository: DeviceSecretRepositoryProtocolMock!
    var sentParameters: [String: Any]?
    var deletedDevicePaths: [String] = []

    let userId = "testUserId"

    override func setUpWithError() throws {
        try super.setUpWithError()
        apiService = APIServiceMock()
        deviceSecretRepository = DeviceSecretRepositoryProtocolMock()
        sut = CreateAuthDevice(
            userId: userId,
            apiService: apiService,
            deviceSecretRepository: deviceSecretRepository
        )
    }

    override func tearDownWithError() throws {
        super.tearDown()
        sut = nil
        apiService = nil
        sentParameters = nil
        deletedDevicePaths = []
    }

    @discardableResult
    private func stubCreateAuthDevice(
        reporting reportedVersion: ReportedConfirmationCodeVersion?,
        flags: [FeatureFlag]? = [],
        deleteFails: Bool = false
    ) throws -> String {
        let createDeviceDataRes = try loadMockJSON(filename: "CreateAuthDeviceOK")
        let createDeviceRes = try JSONDecoder.decapitalisingFirstLetter
            .decode(CreateAuthDeviceResponse.self, from: createDeviceDataRes)
        createDeviceRes.authDevice?.confirmationCodeVersion = reportedVersion
        let deviceID = try XCTUnwrap(createDeviceRes.authDevice?.ID)
        let deleteDeviceData = try loadMockJSON(filename: "DeleteAuthDeviceOK")
        let deleteDeviceResponse = try JSONDecoder.decapitalisingFirstLetter
            .decode(DefaultResponse.self, from: deleteDeviceData)

        apiService.requestDecodableStub.bodyIs { [unowned self] _, method, path, parameters, _, authenticated, _, _, _, _, _, completion in
            switch (method, path) {
            case (.get, "/feature/v2/frontend"):
                XCTAssertTrue(authenticated)
                if let flags {
                    completion(nil, .success(FeatureFlagResponse(code: 1000, toggles: flags)))
                } else {
                    completion(nil, .failure(.badResponse()))
                }
            case (.post, "/auth/v4/devices"):
                sentParameters = parameters as? [String: Any]
                completion(nil, .success(createDeviceRes))
            case (.delete, let path):
                deletedDevicePaths.append(path)
                if deleteFails {
                    completion(nil, .failure(.badResponse()))
                } else {
                    completion(nil, .success(deleteDeviceResponse))
                }
            default:
                XCTFail("Unexpected request: \(method) \(path)")
                completion(nil, .failure(.badResponse()))
            }
        }
        return deviceID
    }

    func testRequestsV1WhileTheFlagIsOff() async throws {
        try stubCreateAuthDevice(reporting: .v1)

        try await sut.invoke()

        XCTAssertEqual(sentParameters?["ConfirmationCodeVersion"] as? Int, 1)
    }

    func testRequestsV2WhenTheFlagIsOn() async throws {
        try stubCreateAuthDevice(reporting: .v2, flags: [.ssoConfirmationCodeV2])

        try await sut.invoke()

        XCTAssertEqual(sentParameters?["ConfirmationCodeVersion"] as? Int, 2)
        XCTAssertEqual(try deviceSecretRepository.getByUserId(userId: userId)?.confirmationCodeVersion, .v2)
    }

    func testRequestsV1WhenTheFlagFetchFails() async throws {
        try stubCreateAuthDevice(reporting: .v1, flags: nil)

        try await sut.invoke()

        XCTAssertEqual(sentParameters?["ConfirmationCodeVersion"] as? Int, 1)
    }

    func testStoresTheVersionTheBackendReportedRatherThanTheOneRequested() async throws {
        try stubCreateAuthDevice(reporting: .v2)

        try await sut.invoke()

        XCTAssertEqual(sentParameters?["ConfirmationCodeVersion"] as? Int, 1)
        XCTAssertEqual(try deviceSecretRepository.getByUserId(userId: userId)?.confirmationCodeVersion, .v2)
    }

    func testABackendThatReportsNoVersionStoresV1() async throws {
        try stubCreateAuthDevice(reporting: nil)

        try await sut.invoke()

        XCTAssertEqual(try deviceSecretRepository.getByUserId(userId: userId)?.confirmationCodeVersion, .v1)
    }

    func testAnUnknownReportedVersionDeletesTheNewDeviceAndStoresNothing() async throws {
        let deviceID = try stubCreateAuthDevice(reporting: .unknown(7))

        await assertEnrollmentFailsWithUnsupportedVersion()

        XCTAssertEqual(deletedDevicePaths, ["/auth/v4/devices/\(deviceID)"])
        XCTAssertTrue(deviceSecretRepository.store.isEmpty)
    }

    func testAFailedDeletePreservesTheUnsupportedVersionError() async throws {
        let deviceID = try stubCreateAuthDevice(reporting: .unknown(7), deleteFails: true)

        await assertEnrollmentFailsWithUnsupportedVersion()

        XCTAssertEqual(deletedDevicePaths, ["/auth/v4/devices/\(deviceID)"])
        XCTAssertTrue(deviceSecretRepository.store.isEmpty)
    }

    private func assertEnrollmentFailsWithUnsupportedVersion(file: StaticString = #filePath, line: UInt = #line) async {
        do {
            try await sut.invoke()
            XCTFail("Expected an unsupported confirmation code version error", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? UnsupportedConfirmationCodeVersionError, .init(version: 7), file: file, line: line)
        }
    }

    func testCreateAuthDeviceSuccess() async throws {
        try stubCreateAuthDevice(reporting: nil)

        try await sut.invoke()
        let deviceSecret = try deviceSecretRepository.getByUserId(userId: userId)
        XCTAssertNotNil(deviceSecret)

        XCTAssertEqual(deviceSecret?.userId, userId)
        XCTAssertNotNil(deviceSecret?.deviceId)
        XCTAssertNotNil(deviceSecret?.token)
        XCTAssertNotNil(deviceSecret?.secret)
        XCTAssertTrue(deletedDevicePaths.isEmpty)
    }
}
#endif
