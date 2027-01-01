import XCTest
@testable import OpenContainerApp

final class MemoryLimitTests: XCTestCase {
    func testMaximumLimitLeavesReserve() {
        XCTAssertEqual(BackgroundKeeper.maximumLimitMB(physicalMB: 2824), 2824 - 128)
        XCTAssertEqual(BackgroundKeeper.maximumLimitMB(physicalMB: 3072), 3072 - 128)
        XCTAssertEqual(BackgroundKeeper.maximumLimitMB(physicalMB: 3840), 3840 - 128)
    }

    func testMaximumLimitHasFloor() {
        XCTAssertEqual(BackgroundKeeper.maximumLimitMB(physicalMB: 256), 512)
    }

    func testStandardBuildHasNoTrollStoreFeatures() {
        XCTAssertFalse(BackgroundKeeper.isTrollStoreBuild)
    }
}
