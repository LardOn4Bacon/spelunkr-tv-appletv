import XCTest
@testable import SpelunkrCore

final class DriftPolicyTests: XCTestCase {
    private let policy = DriftPolicy.standard

    func testStandardWatchdogIsTenSecondsAndEightSeconds() {
        XCTAssertEqual(DriftPolicy.standardRecheckInterval, 10)
        XCTAssertEqual(DriftPolicy.standardSeekThreshold, 8)
        XCTAssertEqual(policy.recheckInterval, 10)
        XCTAssertEqual(policy.seekThreshold, 8)
    }

    func testRecheckStartsAtTenSeconds() {
        XCTAssertFalse(policy.shouldRecheck(secondsSinceLastCheck: 0))
        XCTAssertFalse(policy.shouldRecheck(secondsSinceLastCheck: 9))
        XCTAssertTrue(policy.shouldRecheck(secondsSinceLastCheck: 10))
        XCTAssertTrue(policy.shouldRecheck(secondsSinceLastCheck: 11))
    }

    func testDriftOfEightSecondsDoesNotSeekAndPastEightDoes() {
        XCTAssertEqual(policy.action(playerMediaSeconds: 100, wantedMediaSeconds: 100), .hold)
        XCTAssertEqual(policy.action(playerMediaSeconds: 107, wantedMediaSeconds: 100), .hold)
        XCTAssertEqual(policy.action(playerMediaSeconds: 108, wantedMediaSeconds: 100), .hold)
        XCTAssertEqual(policy.action(playerMediaSeconds: 92, wantedMediaSeconds: 100), .hold)

        XCTAssertEqual(policy.action(playerMediaSeconds: 109, wantedMediaSeconds: 100), .reseek(100))
        XCTAssertEqual(policy.action(playerMediaSeconds: 91, wantedMediaSeconds: 100), .reseek(100))
        XCTAssertEqual(policy.action(playerMediaSeconds: 108.5, wantedMediaSeconds: 100), .reseek(100))
    }

    func testWatchdogIgnoresALargeDriftUntilTheRecheck() {
        let early = policy.check(playerMediaSeconds: 0, wantedMediaSeconds: 100, secondsSinceLastCheck: 9)
        XCTAssertEqual(early.checked, false)
        XCTAssertEqual(early.action, .hold)

        let dueAndClose = policy.check(playerMediaSeconds: 108, wantedMediaSeconds: 100, secondsSinceLastCheck: 10)
        XCTAssertEqual(dueAndClose.checked, true)
        XCTAssertEqual(dueAndClose.action, .hold)

        let dueAndFar = policy.check(playerMediaSeconds: 0, wantedMediaSeconds: 100, secondsSinceLastCheck: 10)
        XCTAssertEqual(dueAndFar.checked, true)
        XCTAssertEqual(dueAndFar.action, .reseek(100))
    }

    func testThresholdIsThePolicyValueRatherThanAFixedConstant() {
        let tight = DriftPolicy(recheckInterval: 4, seekThreshold: 1)
        XCTAssertEqual(tight.action(playerMediaSeconds: 1, wantedMediaSeconds: 0), .hold)
        XCTAssertEqual(tight.action(playerMediaSeconds: 1.5, wantedMediaSeconds: 0), .reseek(0))
        XCTAssertFalse(tight.shouldRecheck(secondsSinceLastCheck: 3))
        XCTAssertTrue(tight.shouldRecheck(secondsSinceLastCheck: 4))
        // The recovered 8 second tolerance would still hold this 1.5 second drift.
        XCTAssertEqual(policy.action(playerMediaSeconds: 1.5, wantedMediaSeconds: 0), .hold)
    }
}
