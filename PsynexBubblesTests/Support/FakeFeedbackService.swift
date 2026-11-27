//
//  FakeFeedbackService.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Synchronization
@testable import PsynexBubbles

final class FakeFeedbackService: FeedbackServiceProtocol {
    private let log = Mutex<[FeedbackEvent]>([])

    var events: [FeedbackEvent] {
        log.withLock { $0 }
    }

    nonisolated func send(_ event: FeedbackEvent) {
        log.withLock { $0.append(event) }
    }

    nonisolated func run() async {}
}
