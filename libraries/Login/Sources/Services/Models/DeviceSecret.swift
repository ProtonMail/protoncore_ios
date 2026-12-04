//
//  ActivateAuthDeviceRequest.swift
//  ProtonCore-Login - Created on 13.11.24.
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

public struct DeviceSecret: Codable, Equatable {
    public let userId: String
    public let deviceId: String
    public let secret: String
    public let token: String
    /// The version the backend recorded for the device, which its approvers check. Secrets stored
    /// by earlier builds have none, which means V1: those builds never asked for another version.
    public let confirmationCodeVersion: ConfirmationCodeVersion?
}
