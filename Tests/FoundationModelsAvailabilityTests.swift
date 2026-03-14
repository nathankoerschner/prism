import XCTest

@testable import Prism

final class FoundationModelsAvailabilityTests: XCTestCase {
    func testStatusTextForUnsupportedDeviceIsActionable() {
        XCTAssertEqual(
            FoundationModelsSupport.unsupportedDevice.statusText,
            "This device does not support Apple Intelligence."
        )
    }

    func testOnlyAvailableStateIsMarkedAvailable() {
        XCTAssertTrue(FoundationModelsSupport.available.isAvailable)
        XCTAssertFalse(FoundationModelsSupport.unsupportedOS.isAvailable)
        XCTAssertFalse(FoundationModelsSupport.unsupportedDevice.isAvailable)
        XCTAssertFalse(FoundationModelsSupport.disabledInSettings.isAvailable)
    }
}
