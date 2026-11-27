//
//  DisplayLinkDriver.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import QuartzCore

/// Frame loop on `CADisplayLink`.
///
/// Asks for a frame rate range per ``FramePace`` instead of one fixed rate, so ProMotion
/// screens run at 120 Hz only while something moves fast and drop to 60 Hz or 30 Hz
/// when the scene is calm. Frame rate ranges follow Apple's
/// [Optimizing iPhone and iPad apps to support ProMotion displays](https://developer.apple.com/documentation/quartzcore/optimizing-iphone-and-ipad-apps-to-support-promotion-displays).
final class DisplayLinkDriver: FrameDriving {
    // MARK: - Nested Types

    /// `CADisplayLink` retains its target, so it gets a proxy that holds the driver weakly.
    private final class Proxy: NSObject {
        weak var driver: DisplayLinkDriver?
        /// When the previous tick started, in `CACurrentMediaTime()` seconds.
        var lastTickStart: Double?
        /// When the main run loop last went to sleep, in `CACurrentMediaTime()` seconds.
        var lastIdle: Double = 0

        init(driver: DisplayLinkDriver) {
            self.driver = driver
        }

        @objc
        func tick(_ link: CADisplayLink) {
            let now = CACurrentMediaTime()
            // The run loop sleeps once a frame's work and drawing are done. If it has not slept
            // since the previous tick, the main thread was busy the whole time.
            let work = lastTickStart.map { start in
                lastIdle > start ? lastIdle - start : now - start
            }
            lastTickStart = now

            let tick = FrameTick(timestamp: link.targetTimestamp, interval: link.targetTimestamp - link.timestamp, work: work)
            driver?.onFrame?(tick)
        }
    }

    private enum Constants {
        /// Hz.
        static let proMotionRate = 120
        /// Hz. A ceiling at or below this keeps the interactive pace at the drifting range.
        static let standardRate = 60
        /// The system may lower the rate within each range to save power.
        static let interactive = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        /// 48 to 60 Hz.
        static let drifting = CAFrameRateRange(minimum: 48, maximum: 60, preferred: 60)
        /// 24 to 30 Hz.
        static let idle = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
    }

    // MARK: - Properties(public)

    /// Called on the main run loop once per display refresh.
    var onFrame: FrameTickAction?

    // MARK: - Properties(private)

    private var link: CADisplayLink?
    /// Notes when the main run loop goes to sleep, to measure ``FrameTick/work``.
    private var idleObserver: CFRunLoopObserver?
    private var pace = FramePace.interactive
    /// Highest rate the quality tier allows, in hertz.
    private var ceiling = Constants.proMotionRate

    // MARK: - Deinit

    isolated deinit {
        stop()
    }

    // MARK: - Methods(public)

    /// Adds the display link to the main run loop in `.common` mode, so frames keep coming during scrolls and gestures.
    ///
    /// Does nothing when the driver already runs.
    func start() {
        guard link == nil else {
            return
        }

        let proxy = Proxy(driver: self)
        let link = CADisplayLink(target: proxy, selector: #selector(Proxy.tick))
        link.preferredFrameRateRange = frameRateRange(for: pace)
        link.add(to: .main, forMode: .common)
        self.link = link

        // Ordered last, so it fires after Core Animation has committed the frame.
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, CFIndex.max) { [weak proxy] _, _ in
            MainActor.assumeIsolated {
                proxy?.lastIdle = CACurrentMediaTime()
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        idleObserver = observer
    }

    /// Invalidates the display link; ``start()`` creates a new one.
    func stop() {
        link?.invalidate()
        link = nil

        if let idleObserver {
            CFRunLoopObserverInvalidate(idleObserver)
            self.idleObserver = nil
        }
    }

    /// Switches the requested frame rate range; a repeated pace costs nothing.
    func setPace(_ pace: FramePace) {
        guard pace != self.pace else {
            return
        }

        self.pace = pace
        link?.preferredFrameRateRange = frameRateRange(for: pace)
    }

    /// Caps the rate at `ceiling` hertz; at 60 Hz or below the interactive pace uses the drifting range.
    func setFrameRateCeiling(_ ceiling: Int) {
        guard ceiling != self.ceiling else {
            return
        }

        self.ceiling = ceiling
        link?.preferredFrameRateRange = frameRateRange(for: pace)
    }

    // MARK: - Methods(private)

    private func frameRateRange(for pace: FramePace) -> CAFrameRateRange {
        switch pace {
        case .interactive where ceiling > Constants.standardRate:
            Constants.interactive

        case .interactive, .drifting:
            Constants.drifting

        case .idle:
            Constants.idle
        }
    }
}
