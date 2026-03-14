import Foundation
import XCTest

@testable import Prism

@MainActor
final class LLMProviderFactoryTests: XCTestCase {
    func testOnDeviceSelectedAndSupportedReturnsFoundationProvider() throws {
        let settings = makeSettings(testName: #function)
        settings.backend = .foundationModels

        let sut = DefaultLLMProviderFactory(
            settings: settings,
            keychainService: MockFactoryKeychainService(apiKey: nil),
            foundationModelsSupportProvider: { .available }
        )

        let resolved = try sut.makeProvider()

        XCTAssertEqual(resolved.backend, .foundationModels)
        XCTAssertTrue(resolved.provider is FoundationModelsProvider)
    }

    func testOnDeviceSelectedAndUnsupportedThrowsPreciseError() {
        let settings = makeSettings(testName: #function)
        settings.backend = .foundationModels

        let sut = DefaultLLMProviderFactory(
            settings: settings,
            keychainService: MockFactoryKeychainService(apiKey: "secret"),
            foundationModelsSupportProvider: { .unsupportedDevice }
        )

        XCTAssertThrowsError(try sut.makeProvider()) { error in
            XCTAssertEqual(error as? LLMError, .unsupportedDevice)
        }
    }

    func testCloudSelectedMissingAPIKeyThrowsMissingKey() {
        let settings = makeSettings(testName: #function)
        settings.backend = .remote

        let sut = DefaultLLMProviderFactory(
            settings: settings,
            keychainService: MockFactoryKeychainService(apiKey: nil),
            foundationModelsSupportProvider: { .available }
        )

        XCTAssertThrowsError(try sut.makeProvider()) { error in
            XCTAssertEqual(error as? LLMError, .missingAPIKey)
        }
    }

    func testAutoSelectedPrefersOnDeviceWhenAvailable() throws {
        let settings = makeSettings(testName: #function)
        settings.backend = .auto
        settings.cloudFallbackEnabled = true

        let sut = DefaultLLMProviderFactory(
            settings: settings,
            keychainService: MockFactoryKeychainService(apiKey: "secret"),
            foundationModelsSupportProvider: { .available }
        )

        let resolved = try sut.makeProvider()

        XCTAssertEqual(resolved.backend, .foundationModels)
    }

    func testAutoSelectedFallsBackToRemoteWhenOnDeviceUnavailable() throws {
        let settings = makeSettings(testName: #function)
        settings.backend = .auto
        settings.cloudFallbackEnabled = true

        let sut = DefaultLLMProviderFactory(
            settings: settings,
            keychainService: MockFactoryKeychainService(apiKey: "secret"),
            foundationModelsSupportProvider: { .unsupportedDevice }
        )

        let resolved = try sut.makeProvider()

        XCTAssertEqual(resolved.backend, .remote)
        XCTAssertTrue(resolved.provider is OpenAIStreamingProvider)
    }

    private func makeSettings(testName: String) -> AppSettings {
        let defaults = UserDefaults(suiteName: testName)!
        defaults.removePersistentDomain(forName: testName)
        return AppSettings(defaults: defaults)
    }
}

private struct MockFactoryKeychainService: KeychainServicing {
    let apiKey: String?

    func saveAPIKey(_ key: String) throws {}
    func loadAPIKey() throws -> String? { apiKey }
    func deleteAPIKey() throws {}
}
