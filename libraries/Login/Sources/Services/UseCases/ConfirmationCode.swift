//
//  ConfirmationCode.swift
//  ProtonCore-Login - Created on 04/12/2026.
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

import CryptoKit
import Foundation

/// How a device secret becomes its confirmation code.
///
/// The device being enrolled shows the code and a different client re-derives it from the
/// same secret, so both sides have to use the version the API recorded for the device.
public enum ConfirmationCodeVersion: Int, Codable, Equatable {
    /// Encodes the lowercase hex string of the digest. The 4 symbols only cover the ASCII of
    /// its first hex digits, so just 512 codes are reachable.
    case v1 = 1
    /// Encodes the digest bytes.
    case v2 = 2

    /// The version a device reported. An absent field means V1, as for every device enrolled
    /// before the field existed.
    ///
    /// Throws ``UnsupportedConfirmationCodeVersionError`` for a version this client cannot derive,
    /// so the device is refused instead of checked against a code it never showed.
    public init(reported: ReportedConfirmationCodeVersion?) throws {
        switch reported {
        case nil, .v1:
            self = .v1
        case .v2:
            self = .v2
        case .unknown(let version):
            throw UnsupportedConfirmationCodeVersionError(version: version)
        }
    }
}

public struct UnsupportedConfirmationCodeVersionError: LocalizedError, Equatable {
    public let version: Int

    public var errorDescription: String? {
        LSTranslation._loginservice_error_generic.l10n
    }
}

enum ConfirmationCode {
    static let length = 4

    /// Every version hashes the ASCII bytes of the base64 device secret; the version then decides
    /// what gets Crockford-base32-encoded. Web and the Rust clients pin the same derivation, so do
    /// not change it without a compatibility review.
    static func derive(deviceSecret: String, version: ConfirmationCodeVersion) -> String {
        let digest = Data(CryptoKit.SHA256.hash(data: Data(deviceSecret.utf8)))
        let encoded = switch version {
        case .v1:
            Crockford32.encode(Data(digest.map { String(format: "%02x", $0) }.joined().utf8))
        case .v2:
            Crockford32.encode(digest)
        }
        return String(encoded.prefix(length))
    }
}
