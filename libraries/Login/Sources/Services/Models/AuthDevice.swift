//
//  AuthDevice.swift
//  ProtonCore-Login - Created on 30.09.24.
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
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with ProtonCore. If not, see https://www.gnu.org/licenses/.
//

import Foundation

/// `AuthDevice` object is the data model for the devices for which an SSO user
/// currently has authenticated/.
public struct AuthDevice: Codable, Equatable {

    public var ID: String
    public var deviceToken: String?
    public var state: State
    public var name: String
    public var localizedClientName: String
    public var platform: Platform?
    public var lastActivityTime: String
    public var activationToken: String?
    public var activationAddressID: String?
    /// The confirmation code derivation the device reported when it enrolled. Devices that
    /// predate the field omit it, which means V1.
    public var confirmationCodeVersion: ReportedConfirmationCodeVersion?

    public enum State: Int, Codable, Equatable {
        case inactive = 0
        case active = 1
        case pendingActivation = 2
        case pendingAdminActivation = 3
        case rejected = 4
        case activeNoAssociatedSession = 5
    }

    public enum Platform: String, Codable {
        case android = "Android"
        case androidTV = "AndroidTv"
        case appleTV = "AppleTv"
        case iOS = "iOS"
        case macOS = "macOS"
        case linux = "Linux"
        case web = "Web"
        case windows = "Windows"
        case unknown

        public init(from decoder: Decoder) throws {
            self = try Platform(rawValue: decoder.singleValueContainer().decode(RawValue.self)) ?? .unknown
        }
    }

    public init(
        ID: String,
        deviceToken: String?,
        state: State,
        name: String,
        localizedClientName: String,
        platform: Platform?,
        lastActivityTime: String,
        activationToken: String?,
        activationAddressID: String?,
        confirmationCodeVersion: ReportedConfirmationCodeVersion? = nil
    ) {
        self.ID = ID
        self.deviceToken = deviceToken
        self.state = state
        self.name = name
        self.localizedClientName = localizedClientName
        self.platform = platform
        self.lastActivityTime = lastActivityTime
        self.activationToken = activationToken
        self.activationAddressID = activationAddressID
        self.confirmationCodeVersion = confirmationCodeVersion
    }
}

/// `ConfirmationCodeVersion` as the API sends it. `unknown` holds a value this client does not
/// know, so one such device does not stop the whole device list it arrives in from decoding.
public enum ReportedConfirmationCodeVersion: Codable, Equatable {
    case v1
    case v2
    case unknown(Int)

    public init(rawValue: Int) {
        self = switch rawValue {
        case ConfirmationCodeVersion.v1.rawValue: .v1
        case ConfirmationCodeVersion.v2.rawValue: .v2
        default: .unknown(rawValue)
        }
    }

    public var rawValue: Int {
        switch self {
        case .v1: ConfirmationCodeVersion.v1.rawValue
        case .v2: ConfirmationCodeVersion.v2.rawValue
        case .unknown(let rawValue): rawValue
        }
    }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

#if DEBUG
public extension AuthDevice {
    static var mock: AuthDevice {
        return .init(
            ID: "123",
            deviceToken: "",
            state: .active,
            name: "Your device",
            localizedClientName: "Proton Mail",
            platform: .iOS,
            lastActivityTime: "2024-12-12T14:40:37.537",
            activationToken: nil,
            activationAddressID: nil
        )
    }
}
#endif
