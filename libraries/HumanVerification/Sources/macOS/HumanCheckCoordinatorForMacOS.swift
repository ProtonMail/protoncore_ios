//
//  HumanCheckCoordinatorForMacOS.swift
//  ProtonCore-HumanVerification - Created on 8/20/19.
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
import ProtonCoreDataModel
import ProtonCoreNetworking
import ProtonCoreServices
import ProtonCoreUIFoundations

final class HumanCheckCoordinator {

    // MARK: - Private properties

    private let apiService: APIService
    private let clientApp: ClientApp
    private var destination: String = ""
    private var title: String?

    /// The view controller to show the challenge over, or nil if the app can't show one right now.
    private let presenter: @MainActor () -> NSViewController?
    /// Sends the solved token. Kept until the window has closed.
    private var pendingTokenSubmission: (() -> Void)?
    /// Run loop modes used to report the result once the window has closed.
    private var reportModes: [RunLoop.Mode] = [.default]

    /// View controllers
    private var initialViewController: HumanVerifyViewController?
    private var initialHelpViewController: HVHelpViewController?

    /// View models
    private let humanVerifyViewModel: HumanVerifyViewModel

    // MARK: - Public properties

    weak var delegate: HumanCheckMenuCoordinatorDelegate?

    // MARK: - Public methods

    init(apiService: APIService,
         parameters: HumanVerifyParameters,
         clientApp: ClientApp,
         presenter: @escaping @MainActor () -> NSViewController?) {
        self.presenter = presenter
        self.apiService = apiService
        self.clientApp = clientApp
        self.title = parameters.title

        self.humanVerifyViewModel = HumanVerifyViewModel(api: apiService, startToken: parameters.startToken, methods: parameters.methods, clientApp: clientApp)
        self.humanVerifyViewModel.onVerificationCodeBlock = { [weak self] verificationCodeBlock in
            // Solved, but the window is still open. The token goes out once it has closed.
            self?.pendingTokenSubmission = { [weak self] in
                guard let self = self else { return }
                self.delegate?.verificationCode(tokenType: self.humanVerifyViewModel.getToken(), verificationCodeBlock: verificationCodeBlock)
            }
        }

        if NSClassFromString("XCTest") == nil {
            if parameters.methods.count == 0 {
                self.initialHelpViewController = getHelpViewController
            } else {
                instantiateViewController()
            }
        }
    }

    /// Opens the challenge window. Returns false if there is nowhere to show it.
    func start() -> Bool {
        guard let presenter = MainActor.assumeIsolated(presenter) else { return false }
        // The run loop only goes back to its default mode once AppKit has fully closed our window, so we report
        // there. If another modal window was already open, that never happens, so we can't wait for it.
        reportModes = NSApplication.shared.modalWindow == nil ? [.default] : [.default, .modalPanel]
        if let viewController = initialHelpViewController ?? initialViewController {
            presenter.presentAsModalWindow(viewController)
        }
        return true
    }

    // MARK: - Private methods

    private func instantiateViewController() {
        self.initialViewController = instantiateVC(type: HumanVerifyViewController.self,
                                                   identifier: "HumanVerifyViewController")
        self.initialViewController?.viewModel = self.humanVerifyViewModel
        self.initialViewController?.delegate = self
        self.initialViewController?.viewTitle = title
    }

    private func closeWindow() {
        guard let viewController = initialHelpViewController ?? initialViewController else { return }
        viewController.presentingViewController?.dismiss(viewController)
    }

    /// Runs `report` once AppKit has fully closed the window. If the app opens another modal window before that,
    /// for example an error alert, AppKit can get stuck with every menu item disabled.
    private func afterWindowCloses(_ report: @escaping () -> Void) {
        RunLoop.main.perform(inModes: reportModes, block: report)
    }

    private func showHelp() {
        guard let initialViewController = initialViewController else { return }
        initialViewController.present(getHelpViewController,
                                      asPopoverRelativeTo: .zero,
                                      of: initialViewController.helpButton,
                                      preferredEdge: .maxX,
                                      behavior: .transient)
    }

    private var getHelpViewController: HVHelpViewController {
        let helpViewController = instantiateVC(type: HVHelpViewController.self,
                                               identifier: "HumanCheckHelpViewController")
        helpViewController.delegate = self
        helpViewController.viewModel = HelpViewModel(url: apiService.humanDelegate?.getSupportURL(), clientApp: clientApp)
        return helpViewController
    }
}

// MARK: - HumanVerifyViewControllerDelegate

extension HumanCheckCoordinator: HumanVerifyViewControllerDelegate {
    func willReopenViewController() {
        // The token was rejected as invalid, so show the challenge again. The first window is already closed.
        instantiateViewController()
        if !start() {
            delegate?.close()
        }
    }

    func didDismissViewController() {
        // Closing the window after solving the challenge doesn't cancel it.
        guard pendingTokenSubmission == nil else {
            didFinishViewController()
            return
        }
        afterWindowCloses { [weak delegate] in delegate?.close() }
    }

    func didFinishViewController() {
        guard let submitToken = pendingTokenSubmission else { return }
        pendingTokenSubmission = nil
        afterWindowCloses(submitToken)
    }

    func didShowHelpViewController() {
        showHelp()
    }

    func didDismissWithError(code: Int, description: String) {
        closeWindow()
        afterWindowCloses { [weak delegate] in delegate?.closeWithError(code: code, description: description) }
    }

    func emailAddressAlreadyTakenWithError(code: Int, description: String) {
        didDismissWithError(code: code, description: description)
    }
}

// MARK: - HVHelpViewControllerDelegate

extension HumanCheckCoordinator: HVHelpViewControllerDelegate {
    func didDismissHelpViewController() {
        // The help window is the whole challenge when the API offers no methods, so closing it ends the challenge.
        guard initialHelpViewController != nil else { return }
        afterWindowCloses { [weak delegate] in delegate?.close() }
    }
}

extension HumanCheckCoordinator {
    private func instantiateVC<T: NSViewController>(type: T.Type, identifier: String) -> T {
        let storyboard = NSStoryboard.init(name: "HumanVerify", bundle: HVCommon.bundle)
        let customViewController = storyboard.instantiateController(withIdentifier: identifier) as! T
        return customViewController
    }
}

#endif
