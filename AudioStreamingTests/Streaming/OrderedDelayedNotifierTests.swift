import XCTest
@testable import AudioStreaming

final class OrderedDelayedNotifierTests: XCTestCase {
    func testDeliversInScheduledOrderEvenWhenALaterCallIsShorter() {
        let notifier = OrderedDelayedNotifier()
        var delivered = [Int]()
        let done = expectation(description: "both delivered")
        done.expectedFulfillmentCount = 2
        notifier.notify(after: 0.2) { delivered.append(1); done.fulfill() }
        notifier.notify(after: 0) { delivered.append(2); done.fulfill() }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(delivered, [1, 2])
    }

    func testDeliverAllPendingDeliversAtOnce() {
        let notifier = OrderedDelayedNotifier()
        var delivered = [Int]()
        let done = expectation(description: "delivered early")
        notifier.notify(after: 10) { delivered.append(1); done.fulfill() }
        notifier.deliverAllPending()
        wait(for: [done], timeout: 1)
        XCTAssertEqual(delivered, [1])
    }

    func testCancelAllPendingDropsWithoutDelivering() {
        let notifier = OrderedDelayedNotifier()
        var delivered = [Int]()
        notifier.notify(after: 0.1) { delivered.append(1) }
        notifier.cancelAllPending()
        let later = expectation(description: "a callback scheduled after the cancel still runs")
        notifier.notify(after: 0) { delivered.append(2); later.fulfill() }
        wait(for: [later], timeout: 1)
        // past the cancelled callback's deadline
        let settle = expectation(description: "settle")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { settle.fulfill() }
        wait(for: [settle], timeout: 1)
        XCTAssertEqual(delivered, [2])
    }
}
