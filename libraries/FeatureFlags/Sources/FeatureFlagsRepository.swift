//
//  FeatureFlagsRepository.swift
//  ProtonCore-FeatureFlags - Created on 29.09.23.
//
//  Copyright (c) 2023 Proton Technologies AG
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

import ProtonCoreLog
import ProtonCoreServices
@preconcurrency import ProtonCoreUtilities
import Foundation

/**
 The FeatureFlagsRepository class is responsible for managing feature flags and their state.
 It conforms to the FeatureFlagsRepositoryProtocol.
 */
public final class FeatureFlagsRepository: FeatureFlagsRepositoryProtocol, @unchecked Sendable {

    /// The local data source for feature flags.
    private var _localDataSource: Atomic<any LocalFeatureFlagsDataSourceProtocol>

    /// The remote data source for feature flags.
    private var _remoteDataSource: Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?>

    /// The local data source for overridden feature flags.
    private let overrideLocalDataSource: Atomic<any OverrideFeatureFlagDataSourceProtocol>

    /// Everyone currently listening to ``flagsUpdates``, keyed so each can remove itself when it stops.
    private let updateObservers = Atomic<[UUID: AsyncStream<String>.Continuation]>([:])

    // If we notice a explosion of threads using concurrent queue we should move to a serial queue
    private let queue = DispatchQueue(label: "ch.proton.featureflagsrepository_queue", attributes: .concurrent)

    /// The local data source for feature flags.
    var localDataSource: Atomic<any LocalFeatureFlagsDataSourceProtocol> {
        get {
            return queue.sync {
                _localDataSource
            }
        }
        set {
            queue.async(flags: .barrier) { [weak self] in
                self?._localDataSource = newValue
            }
        }
    }

    /// The remote data source for feature flags.
    var remoteDataSource: Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?> {
        get {
            return queue.sync {
                _remoteDataSource
            }
        }
        set {
            queue.async(flags: .barrier) { [weak self] in
                self?._remoteDataSource = newValue
            }
        }
    }

    /// The configuration for feature flags.
    private(set) var userId: String {
        get {
            return _userId ?? ""
        }
        set {
            _userId = newValue
            localDataSource.value.setUserIdForActiveSession(newValue)
        }
    }

    private var _userId: String?

    public static let shared = FeatureFlagsRepository.makeFeatureFlagsRepository(userDefaults: .standard)

    /**
     Private initialization of the shared FeatureFlagsRepository instance.
     - Parameters:
     - localDataSource: The local data source for feature flags.
     - remoteDataSource: The remote data source for feature flags.
     */
    init(localDataSource: Atomic<any LocalFeatureFlagsDataSourceProtocol>,
         remoteDataSource: Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?>,
         overrideLocalDataSource: Atomic<any OverrideFeatureFlagDataSourceProtocol> = Atomic<any OverrideFeatureFlagDataSourceProtocol>(OverrideLocalFeatureFlagsDatasource())
    ) {
        self._localDataSource = localDataSource
        self._remoteDataSource = remoteDataSource
        self.overrideLocalDataSource = overrideLocalDataSource
        self._userId = localDataSource.value.userIdForActiveSession
    }

    // Internal func for testing
    func updateRemoteDataSource(with remoteDataSource: Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?>) {
        self.remoteDataSource = remoteDataSource
    }
}

// MARK: - For single-user clients

public extension FeatureFlagsRepository {

    /**
     Updates the local data source conforming to the `LocalFeatureFlagsProtocol` protocol
     */
    func updateLocalDataSource(_ localDataSource: Atomic<any LocalFeatureFlagsDataSourceProtocol>) {
        self.localDataSource = localDataSource
    }

    /**
     Sets the FeatureFlagsRepository configuration with the given user id.

     - Parameters:
     - userId: The user id used to initialize the configuration for feature flags.
     */
    func setUserId(_ userId: String) {
        self.userId = userId
    }

    /**
     Sets the FeatureFlagsRepository remote data source with the given api service.

     - Parameters:
     - apiService: The api service used to initialize the remote data source for feature flags.
     - completionExecutor: The executor used to determine how the completion handler is executed:
     - `asyncMainExecutor`: Executes tasks asynchronously on the main dispatch queue.
     - `immediateExecutor`: Executes tasks immediately, ignoring any delays.
     */
    func setApiService(_ apiService: any APIService, completionExecutor: CompletionBlockExecutor = .asyncMainExecutor) {
        remoteDataSource = Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?>(
            DefaultRemoteFeatureFlagsDataSource(apiService: apiService, completionExecutor: completionExecutor)
        )
    }

    /**
     Asynchronously fetches the feature flags from the remote data source and updates the local data source.

     - Throws: An error if the operation fails.
     */
    func fetchFlags() async throws {
        guard let remoteDataSource = self.remoteDataSource.value else {
            assertionFailure("No apiService was set. You need to set the apiService of by calling `setApiService` in order to fetch the feature flags.")
            return
        }

        let (flags, userID) = try await remoteDataSource.getFlags()
        localDataSource.value.upsertFlags(.init(flags: flags), userId: userID)
        notifyFlagsUpdated(for: userID)
    }

    /**
     Emits the id of the user whose flags were just stored, each time a fetch completes.

     Flags belong to an account, so the values held straight after a sign-in are still the previous account's until a
     fetch replaces them. A caller that has to read a flag for the account that has just appeared can await this
     rather than starting a fetch of its own.

     Each call returns its own stream, and every stream receives every update. A stream stops delivering when the
     caller stops iterating it.
     */
    var flagsUpdates: AsyncStream<String> {
        AsyncStream { continuation in
            let id = UUID()
            updateObservers.mutate { $0[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.updateObservers.mutate { $0[id] = nil }
            }
        }
    }

    private func notifyFlagsUpdated(for userId: String) {
        for continuation in updateObservers.value.values {
            continuation.yield(userId)
        }
    }

    /**
     A Boolean function indicating if a feature flag is enabled or not.
     The flag is fetched from the local data source and is intended for use in a single-user context.
     If an overridden flag is found, it gets returned instead of the local value.

     - Parameters:
     - flag: The flag we want to know the state of.
     - reloadValue: Pass `true` if you want the latest stored value for the flag. Pass `false` if  you want the "static" value, which is always the same as the first returned.
     */
    func isEnabled(_ flag: any FeatureFlagTypeProtocol, reloadValue: Bool = false) -> Bool {
        isEnabled(flag, for: nil, reloadValue: reloadValue)
    }

    /**
     A Boolean function indicating if a feature flag is enabled or not.
     The flag is fetched from the local data source and is intended for use in multi-user contexts.
     If an overridden flag is found, it gets returned instead of the local value.

     - Parameters:
     - flag: The flag we want to know the state of.
     - userId: The user id for which we want to check the flag value. If the userId is `nil`, the first-set userId will be used.  See ``setUserId(_)``.
     - reloadValue: Pass `true` if you want the latest stored value for the flag. Pass `false` if  you want the "static" value, which is always the same as the first returned.
     */
    func isEnabled(_ flag: any FeatureFlagTypeProtocol, for userId: String?, reloadValue: Bool) -> Bool {
        getFlag(flag, for: userId, reloadValue: reloadValue)?.enabled ?? false
    }

    /// Checks the override or fetches the flag using the supplied session without changing the repository's active session or cache.
    func isEnabled(_ flag: any FeatureFlagTypeProtocol, fetchingWith apiService: any APIService) async throws -> Bool {
        if let overriddenFlag = overrideLocalDataSource.value.getFeatureFlags()?.getFlag(for: flag) {
            return overriddenFlag.enabled
        }
        let dataSource = DefaultRemoteFeatureFlagsDataSource(apiService: apiService, completionExecutor: .immediateExecutor)
        let flags = try await dataSource.fetchFlags()
        return FeatureFlags(flags: flags).isEnabled(for: flag)
    }

    /**
     The flag is fetched from the local data source and is intended for use in multi-user contexts.
     If an overridden flag is found, it gets returned instead of the local value.

     - Parameters:
     - flag: The flag we want to know the state of.
     - userId: The user id for which we want to check the flag value. If the userId is `nil`, the first-set userId will be used.  See ``setUserId(_)``.
     - reloadValue: Pass `true` if you want the latest stored value for the flag. Pass `false` if  you want the "static" value, which is always the same as the first returned.
     */
    func getFlag(_ flag: any FeatureFlagTypeProtocol, for userId: String?, reloadValue: Bool) -> FeatureFlag? {
        let tempUserId: String = userId ?? self.userId

        // Search for an existing global overridden flag
        let overriddenFlag = overrideLocalDataSource.value.getFeatureFlags()?.getFlag(for: flag)

        if let overriddenNoIdFlag = overriddenFlag {
            return overriddenNoIdFlag
        }

        let flag = localDataSource.value.getFeatureFlags(
            userId: tempUserId,
            reloadFromLocalDataSource: reloadValue
        )?.getFlag(for: flag)

        return flag
    }
}

// MARK: - Flag Override
public extension FeatureFlagsRepository {

    func setFlagOverride(_ flag: any FeatureFlagTypeProtocol, _ overrideWithValue: Bool) {

        let newFeatureFlag = FeatureFlag(name: flag.rawValue,
                                         enabled: overrideWithValue,
                                         variant: nil)

        overrideLocalDataSource.value.addFlag(newFeatureFlag)
    }

    func resetFlagOverride(_ flag: any FeatureFlagTypeProtocol) {

        let flagToRemove: FeatureFlag
        if let existingOverriddenFlag = overrideLocalDataSource.value.getFeatureFlags()?.getFlag(for: flag) {
            flagToRemove = existingOverriddenFlag
        } else {
            PMLog.debug("flag: \(flag) not found in localDataSource 🤷🏻")
            return
        }

        overrideLocalDataSource.value.removeFlag(flagToRemove)
    }

    func resetOverrides() {
        overrideLocalDataSource.value.cleanAllFlags()
    }
}

// MARK: - Reset

public extension FeatureFlagsRepository {
    /**
     Resets all feature flags.
     */
    func resetFlags() {
        localDataSource.value.cleanAllFlags()
    }

    /**
     Resets feature flags for a specific user.
     - Parameters:
     - userId: The ID of the user whose feature flags need to be reset.
     */
    func resetFlags(for userId: String) {
        localDataSource.value.cleanFlags(for: userId)
    }

    /**
     Resets userId.
     */
    func clearUserId() {
        localDataSource.value.clearUserId()
        _userId = ""
    }

    /**
     Creates and returns a new instance of `FeatureFlagsRepository` configured with the provided `UserDefaults`.

     This factory method initializes the repository with:
     - A default local feature flags data source using `UserDefaults`.
     - An override local feature flags data source for manually overriding feature flag values, also using `UserDefaults`.
     - A `nil` remote data source, which can be set later using ``setApiService(_:completionExecutor:)``.

     This setup is useful for initializing the repository in a predictable, default state for single-user or offline-first use cases.

     - Parameters:
        - userDefaults: The `UserDefaults` instance used to store and retrieve local and override feature flags.

     - Returns: A fully configured instance of `FeatureFlagsRepository`.
     */
    public static func makeFeatureFlagsRepository(userDefaults: UserDefaults) -> FeatureFlagsRepository {
        let local = Atomic<any LocalFeatureFlagsDataSourceProtocol>(
            DefaultLocalFeatureFlagsDatasource(userDefaults: userDefaults)
        )
        let override = Atomic<any OverrideFeatureFlagDataSourceProtocol>(
            OverrideLocalFeatureFlagsDatasource(userDefaults: userDefaults)
        )
        let remote = Atomic<(any RemoteFeatureFlagsDataSourceProtocol)?>(nil)

        return FeatureFlagsRepository(
            localDataSource: local,
            remoteDataSource: remote,
            overrideLocalDataSource: override
        )
    }
}
