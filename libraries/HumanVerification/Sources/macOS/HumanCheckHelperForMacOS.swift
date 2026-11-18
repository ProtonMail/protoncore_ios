//
//  HumanCheckHelperForMacOS.swift
//  ProtonCore-HumanVerification - Created on 2/1/16.
//
//  Copyright (c) 2022 Proton Technologies AG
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

#if os(macOS)

import AppKit
import ProtonCoreAPIClient
import ProtonCoreNetworking
import ProtonCoreServices
import enum ProtonCoreDataModel.ClientApp

public class HumanCheckHelper: HumanVerifyDelegate {
    private let presenter: @MainActor () -> NSViewController?
    public weak var responseDelegateForLoginAndSignup: HumanVerifyResponseDelegate?
    public weak var paymentDelegateForLoginAndSignup: HumanVerifyPaymentDelegate?
    private let apiService: APIService
    private let supportURL: URL
    private var verificationCompletion: ((HumanVerifyFinishReason) -> Void)?
    private var humanCheckCoordinator: HumanCheckCoordinator?
    private let clientApp: ClientApp

    /// `presenter` returns the view controller to show the challenge over. If it returns nil, the challenge ends as
    /// if the user had closed it, so the request fails instead of waiting. It is called on the main thread.
    public init(apiService: APIService,
                supportURL: URL? = nil,
                clientApp: ClientApp,
                presenter: @escaping @MainActor () -> NSViewController?) {
        self.apiService = apiService
        self.supportURL = supportURL ?? HVCommon.defaultSupportURL(clientApp: clientApp)
        self.clientApp = clientApp
        self.presenter = presenter
    }

    /// Shows the challenge over `viewController`, or over the key window if it is nil.
    public convenience init(apiService: APIService,
                            supportURL: URL? = nil,
                            viewController: NSViewController? = nil,
                            clientApp: ClientApp) {
        self.init(apiService: apiService, supportURL: supportURL, clientApp: clientApp) {
            viewController ?? NSApplication.shared.keyWindow?.contentViewController
        }
    }

    public func onHumanVerify(parameters: HumanVerifyParameters, currentURL: URL?, completion: (@escaping (HumanVerifyFinishReason) -> Void)) {

        // check if payment token exists
        if let paymentToken = paymentDelegateForLoginAndSignup?.paymentToken {
            let client = TestApiClient(api: self.apiService)
            let route = client.createHumanVerifyRoute(destination: nil, type: VerifyMethod(predefinedMethod: .payment), token: paymentToken)
            // retrigger request and use header with payment token
            completion(.verification(header: route.header, verificationCodeBlock: { result, _, verificationFinishBlock in
                self.paymentDelegateForLoginAndSignup?.paymentTokenStatusChanged(status: result == true ? .success : .fail)
                if result {
                    verificationFinishBlock?()
                } else {
                    // if request still has an error, start human verification UI
                    self.startMenuCoordinator(parameters: parameters, completion: completion)
                }
            }))
        } else {
            // start human verification UI
            startMenuCoordinator(parameters: parameters, completion: completion)
        }
    }

    private func startMenuCoordinator(parameters: HumanVerifyParameters, completion: (@escaping (HumanVerifyFinishReason) -> Void)) {
        let coordinator = HumanCheckCoordinator(apiService: apiService, parameters: parameters, clientApp: clientApp, presenter: presenter)
        coordinator.delegate = self
        guard coordinator.start() else {
            // Nowhere to show the challenge, so end it instead of waiting forever.
            completion(.close)
            return
        }
        humanCheckCoordinator = coordinator
        responseDelegateForLoginAndSignup?.onHumanVerifyStart()
        verificationCompletion = completion
    }

    public func getSupportURL() -> URL {
        return supportURL
    }
}

extension HumanCheckHelper: HumanCheckMenuCoordinatorDelegate {
    func verificationCode(tokenType: TokenType, verificationCodeBlock: @escaping (SendVerificationCodeBlock)) {
        let client = TestApiClient(api: self.apiService)
        let route = client.createHumanVerifyRoute(destination: tokenType.destination, type: tokenType.verifyMethod, token: tokenType.token)
        verificationCompletion?(.verification(header: route.header, verificationCodeBlock: { result, error, finish in
            verificationCodeBlock(result, error, finish)
            if result {
                self.responseDelegateForLoginAndSignup?.onHumanVerifyEnd(result: .success)
            }
        }))
    }

    func close() {
        verificationCompletion?(.close)
        self.responseDelegateForLoginAndSignup?.onHumanVerifyEnd(result: .cancel)
    }

    func closeWithError(code: Int, description: String) {
        verificationCompletion?(.closeWithError(code: code, description: description))
        self.responseDelegateForLoginAndSignup?.onHumanVerifyEnd(result: .cancel)
    }
}

#endif
