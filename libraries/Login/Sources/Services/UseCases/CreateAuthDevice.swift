//
//  CreateAuthDevice.swift
//  ProtonCore-Login - Created on 26.11.24.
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
import UIKit
import ProtonCoreDataModel
import ProtonCoreCrypto
import ProtonCoreFeatureFlags
import ProtonCoreLog
import ProtonCoreObservability
import ProtonCoreServices

/// Creates a new auth device and stores the generated DeviceSecret on the Keychain
struct CreateAuthDevice {
    let userId: String
    let apiService: APIService
    let deviceSecretRepository: DeviceSecretRepositoryProtocol

    let generateDeviceSecret = GenerateDeviceSecret()

    init(
        userId: String,
        apiService: APIService,
        deviceSecretRepository: DeviceSecretRepositoryProtocol
    ) {
        self.userId = userId
        self.apiService = apiService
        self.deviceSecretRepository = deviceSecretRepository
    }

    func invoke(addresses: [Address]? = nil) async throws {
        do {
            // Generate new deviceSecret
            let deviceSecret = generateDeviceSecret.invoke()

            var activationToken: String?
            if let addresses,
               let primaryPrivateKeyStr = addresses.primary()?.keys.primary()?.privateKey {
                let primaryPrivateKey = ArmoredKey(value: primaryPrivateKeyStr)

                activationToken = try Encryptor.encrypt(
                    publicKey: ArmoredKey(value: primaryPrivateKey.armoredPublicKey),
                    cleartext: deviceSecret
                ).value
            }

            // Call POST /auth/v4/devices with ActivationToken and obtain a DeviceToken
            let deviceName = await UIDevice.current.name
            let createAuthDeviceRequest = CreateAuthDeviceRequest(
                name: deviceName,
                activationToken: activationToken,
                confirmationCodeVersion: try await requestedConfirmationCodeVersion()
            )
            let (_, result): (_, CreateAuthDeviceResponse) = try await apiService.perform(request: createAuthDeviceRequest)

            guard let authDevice = result.authDevice else { throw SSOLoginError.authDeviceNotFound }
            let confirmationCodeVersion: ConfirmationCodeVersion
            do {
                confirmationCodeVersion = try ConfirmationCodeVersion(reported: authDevice.confirmationCodeVersion)
            } catch let versionError as UnsupportedConfirmationCodeVersionError {
                do {
                    try await DeleteAuthDevice(apiService: apiService).invoke(deviceId: authDevice.ID)
                } catch {
                    PMLog.error("Failed to delete an auth device with an unsupported confirmation code version: \(error)")
                }
                throw versionError
            }
            guard let deviceToken = authDevice.deviceToken else { throw SSOLoginError.deviceTokenNotFound }

            // Persist DeviceSecret (secret, deviceId, token, confirmation code version)
            try deviceSecretRepository.upsert(deviceSecret: .init(
                userId: userId,
                deviceId: authDevice.ID,
                secret: deviceSecret,
                token: deviceToken,
                confirmationCodeVersion: confirmationCodeVersion
            ))
        } catch let error as SSOLoginError {
            let status: SSOAuthCreateDeviceHTTPResponseCodeStatus =
            error == .authDeviceNotFound ? .authDeviceNotFound : .deviceTokenNotFound
            ObservabilityEnv.report(.ssoAuthCreateDevice(status: status))
            throw error
        } catch {
            ObservabilityEnv.report(.ssoAuthCreateDevice(status: .fromResponseError(error)))
            throw error
        }
    }

    /// V2 only once every supported approver checks the version a device reports; until then the
    /// flag is off and approvers that predate the field derive V1.
    private func requestedConfirmationCodeVersion() async throws -> ConfirmationCodeVersion {
        let isV2Enabled = try? await FeatureFlagsRepository.shared.isEnabled(
            CoreFeatureFlagType.ssoConfirmationCodeV2,
            fetchingWith: apiService
        )
        try Task.checkCancellation()
        return isV2Enabled == true ? .v2 : .v1
    }
}

#endif
