//
//  FeedbackServiceProtocol.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Sound and haptics. Never blocks the frame that asks for them.
nonisolated protocol FeedbackServiceProtocol: Sendable {
    /// Queues an event. Events beyond a small buffer are dropped.
    func send(_ event: FeedbackEvent)

    /// Processing loop. Runs until the calling task is cancelled.
    func run() async
}
