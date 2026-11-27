//
//  BubbleSimulationTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Bubble Simulation")
struct BubbleSimulationTests {
    @Suite("Frame Snapshot")
    struct FrameSnapshot {
        @Test
        func testWhenNoFilmStepBetweenWritesShouldKeepSameGrids() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 1)
            var frame = BubbleFrame()
            sut.write(into: &frame)
            let first = frame.thickness

            // Act
            sut.write(into: &frame)

            // Assert
            #expect(frame.thickness == first)
            #expect(frame.thickness.count == frame.count * FilmPatch.count)
        }

        @Test
        func testWhenFilmStepsBetweenWritesShouldCopyNewGrids() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 1)
            var frame = BubbleFrame()
            sut.write(into: &frame)
            let first = frame.thickness

            // Act
            sut.run(seconds: 0.1)
            sut.write(into: &frame)

            // Assert
            #expect(frame.thickness != first)
            #expect(frame.thickness.count == frame.count * FilmPatch.count)
        }
    }

    @Suite("Forces")
    struct Forces {
        @Test
        func testWhenSettlingShouldGatherAroundAttractor() {
            // Arrange
            var sut = SimulationFactory.burst()
            let center = sut.layout.contentRect.center

            // Act
            sut.run(seconds: 8)

            // Assert
            let positions = sut.bodyList.map(\.position)
            let middle = positions.reduce(SIMD2<Float>.zero, +) / Float(positions.count)
            let columns = positions.map(\.x)
            let rows = positions.map(\.y)
            let width = (columns.max() ?? 0) - (columns.min() ?? 0)
            let height = (rows.max() ?? 0) - (rows.min() ?? 0)
            #expect(simd_distance(middle, center) < 40)
            #expect(width < 300)
            #expect(height > width)
        }

        @Test
        func testWhenAttractorShiftsShouldMoveClusterTowardsIt() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 6)
            let before = sut.bodyList.map(\.position).reduce(SIMD2<Float>.zero, +) / Float(sut.count)

            // Act
            sut.run(seconds: 4, input: SimulationInput(attractorOffset: SIMD2(80, 0)))

            // Assert
            let after = sut.bodyList.map(\.position).reduce(SIMD2<Float>.zero, +) / Float(sut.count)
            #expect(after.x - before.x > 30)
        }

        @Test
        func testWhenSettledShouldNotOverlap() {
            // Arrange
            var sut = SimulationFactory.burst()

            // Act
            sut.run(seconds: 8)

            // Assert
            #expect(sut.largestDrawnOverlap <= 0.5)
        }

        @Test(arguments: [UInt64(1), 7, 42])
        func testWhenAfterBurstShouldNotVisiblyOverlap(seed: UInt64) {
            // Arrange
            var sut = SimulationFactory.burst(seed: seed)
            sut.run(seconds: 1.5)
            var worst: Float = 0

            // Act
            for _ in 0..<360 {
                sut.run(seconds: 1 / 60, frameRate: 60)
                worst = max(worst, sut.largestDrawnOverlap)
            }

            // Assert
            // Measured 0 pt with the calm tuning; 1 pt leaves room for rounding.
            #expect(worst <= 1)
        }

        @Test
        func testWhenBubblesCollideDuringBurstShouldSquishVisibly() {
            // Arrange
            var sut = SimulationFactory.burst()
            var deepest: Float = 0

            // Act
            for _ in 0..<240 {
                sut.run(seconds: 1 / 120)
                let squish = sut.bodyList.filter(\.isCollidable).map { simd_length($0.deformation) }.max() ?? 0
                deepest = max(deepest, squish)
            }

            // Assert
            #expect(deepest > 0.08)
        }

        @Test(arguments: [UInt64(1), 7, 42])
        func testWhenSettledShouldRestCalmly(seed: UInt64) {
            // Arrange
            var sut = SimulationFactory.burst(seed: seed)
            sut.run(seconds: 4)
            var previous = sut.bodyList.map(\.velocity)
            var accelerations: [Float] = []

            // Act
            for _ in 0..<480 {
                sut.run(seconds: 1 / 120)
                let velocities = sut.bodyList.map(\.velocity)
                accelerations += zip(velocities, previous).map { simd_distance($0, $1) * 120 }
                previous = velocities
            }

            // Assert
            let sorted = accelerations.sorted()
            let p95 = sorted[Int(Double(sorted.count) * 0.95)]
            let speeds = sut.bodyList.map { simd_length($0.velocity) }
            #expect(p95 < 60)
            #expect((speeds.max() ?? 0) < 30)
        }

        @Test
        func testWhenSettledShouldStayInsideContentAndOffExclusions() {
            // Arrange
            var sut = SimulationFactory.burst()
            let content = sut.layout.contentRect

            // Act
            sut.run(seconds: 8, input: SimulationInput(attractorOffset: SIMD2(90, -300)))

            // Assert
            for body in sut.bodyList {
                #expect(body.position.x - body.radius >= content.minimum.x - 0.5)
                #expect(body.position.y - body.radius >= content.minimum.y - 0.5)
                #expect(body.position.x + body.radius <= content.maximum.x + 0.5)

                for zone in sut.layout.exclusions {
                    let closest = simd_clamp(body.position, zone.minimum, zone.maximum)
                    #expect(simd_distance(body.position, closest) >= body.radius - 0.5)
                }
            }
        }

        @Test
        func testWhenBurstingShouldNotExceedSpeedLimit() {
            // Arrange
            var sut = SimulationFactory.burst()
            var fastest: Float = 0

            // Act
            for _ in 0..<240 {
                sut.run(seconds: 1 / 120)
                fastest = max(fastest, sut.bodyList.map { simd_length($0.velocity) }.max() ?? 0)
            }

            // Assert
            #expect(fastest <= sut.configuration.maximumSpeed * 1.05)
        }
    }

    @Suite("Time Step")
    struct TimeStep {
        @Test
        func testWhenRunAt60And120HertzShouldReachSameState() {
            // Arrange
            var slow = SimulationFactory.burst()
            var fast = SimulationFactory.burst()

            // Act
            slow.run(seconds: 2, frameRate: 60)
            fast.run(seconds: 2, frameRate: 120)

            // Assert
            for (first, second) in zip(slow.bodyList, fast.bodyList) {
                #expect(simd_distance(first.position, second.position) < 0.01)
            }
        }

        @Test
        func testWhenSameSeedShouldProduceSameState() {
            // Arrange
            var first = SimulationFactory.burst(seed: 42)
            var second = SimulationFactory.burst(seed: 42)

            // Act
            first.run(seconds: 3)
            second.run(seconds: 3)

            // Assert
            #expect(first.bodyList.map(\.position) == second.bodyList.map(\.position))
        }

        @Test
        func testWhenFrameIsVeryLongShouldClampIt() {
            // Arrange
            var sut = SimulationFactory.burst()

            // Act
            _ = sut.advance(by: 5, input: SimulationInput())

            // Assert
            #expect(sut.time <= sut.configuration.maximumFrameDuration + 0.001)
        }

        @Test
        func testWhenBetweenStepsShouldInterpolatePositions() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 1)
            var frame = BubbleFrame()

            // Act
            _ = sut.advance(by: sut.configuration.timeStep / 2, input: SimulationInput())
            sut.write(into: &frame)

            // Assert
            let body = sut.bodies[frame.sprites[0].id.rawValue]
            let halfway = (body.previousPosition + body.position) / 2
            #expect(simd_distance(frame.sprites[0].center, halfway) < 0.05)
        }
    }

    @Suite("Seed")
    struct Seed {
        @Test
        func testWhenDraggedShouldFollowFingerOneToOneAtOnce() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)

            // Act
            _ = sut.dragSeed(to: rest + SIMD2(100, -200), velocity: .zero)

            // Assert
            #expect(sut.seedPosition == rest + SIMD2(100, -200))
        }

        @Test
        func testWhenTouchIsNearSeedShouldGrabWithoutJump() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            let finger = rest + SIMD2(60, 0)

            // Act
            let isGrabbed = sut.grabSeed(at: finger, minimumHitRadius: 22)
            _ = sut.dragSeed(to: finger + SIMD2(0, -10), velocity: .zero)

            // Assert
            #expect(isGrabbed)
            #expect(sut.seedPosition == rest + SIMD2(0, -10))
        }

        @Test
        func testWhenDraggedPastEdgeShouldKeepSeedOnScreen() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)

            // Act
            _ = sut.dragSeed(to: rest + SIMD2(-500, 0), velocity: .zero)

            // Assert
            #expect(sut.seedPosition?.x == sut.bodies[0].radius)
        }

        @Test
        func testWhenEnteringShouldSlideUpAndGrowWithOneSmallOvershoot() {
            // Arrange
            var sut = SimulationFactory.seeded()
            sut.placeSeed(isEntering: true)
            let rest = sut.layout.seedRest
            var radii: [Float] = []

            // Act
            let start = sut.seedPosition ?? .zero

            for _ in 0..<180 {
                sut.run(seconds: 1 / 120)
                radii.append(sut.bodies[0].radius)
            }

            // Assert
            let largest = radii.max() ?? 0
            #expect(start.y > sut.layout.size.y)
            #expect(radii[0] < sut.configuration.seedRadius * 0.5)
            #expect(largest > sut.configuration.seedRadius)
            #expect(largest < sut.configuration.seedRadius * 1.06)
            #expect(simd_distance(sut.seedPosition ?? .zero, rest) < 0.5)
            #expect(abs((radii.last ?? 0) - sut.configuration.seedRadius) < 0.1)
        }

        @Test
        func testWhenTouchMissesShouldNotGrab() {
            // Arrange
            var sut = SimulationFactory.seeded()

            // Act
            let isGrabbed = sut.grabSeed(at: SIMD2(10, 10), minimumHitRadius: 22)

            // Assert
            #expect(!isGrabbed)
        }

        @Test
        func testWhenReleasedShouldReturnToRest() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)
            _ = sut.dragSeed(to: rest + SIMD2(0, -150), velocity: .zero)

            // Act
            sut.releaseSeed(velocity: SIMD2(0, -600))
            sut.run(seconds: 2)

            // Assert
            #expect(simd_distance(sut.seedPosition ?? .zero, rest) < 0.5)
        }

        @Test
        func testWhenReturningShouldBeGrabbedAgain() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)
            _ = sut.dragSeed(to: rest + SIMD2(0, -200), velocity: .zero)
            sut.releaseSeed(velocity: .zero)
            sut.run(seconds: 0.1)
            let position = sut.seedPosition ?? .zero

            // Act
            let isGrabbed = sut.grabSeed(at: position, minimumHitRadius: 22)

            // Assert
            #expect(isGrabbed)
            #expect(sut.seedPosition == position)
        }

        @Test
        func testWhenJitteringOnMidlineShouldReportThresholdOnce() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            let toLine = sut.layout.midline - rest.y
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)
            let travels = [toLine - 1, toLine + 3, toLine - 2, toLine + 5, toLine - 1]

            // Act
            let crossings = travels.count { sut.dragSeed(to: rest + SIMD2(0, $0), velocity: .zero) }

            // Assert
            #expect(crossings == 1)
        }

        @Test
        func testWhenRaisedShouldGrow() {
            // Arrange
            var sut = SimulationFactory.seeded()
            let rest = sut.layout.seedRest
            _ = sut.grabSeed(at: rest, minimumHitRadius: 22)

            // Act
            _ = sut.dragSeed(to: SIMD2(rest.x, sut.layout.midline), velocity: .zero)

            // Assert
            #expect(sut.bodies[0].radius == sut.configuration.seedRaisedRadius)
        }
    }

    @Suite("Lifecycle")
    struct Lifecycle {
        @Test(arguments: [
            (SIMD2<Float>(375, 667), Float(20), Float(0), 23),
            (SIMD2<Float>(402, 874), Float(62), Float(34), 30),
            (SIMD2<Float>(440, 956), Float(62), Float(34), 36),
            (SIMD2<Float>(320, 480), Float(20), Float(0), 20),
            (SIMD2<Float>(600, 1200), Float(0), Float(0), 36)
        ])
        func testWhenBurstingShouldScaleCountWithArea(
            size: SIMD2<Float>,
            safeTop: Float,
            safeBottom: Float,
            expected: Int
        ) {
            // Arrange
            let layout = SimulationFactory.layout(size: size, safeTop: safeTop, safeBottom: safeBottom)
            var sut = SimulationFactory.seeded(layout: layout)

            // Act
            sut.beginBurst(releaseVelocity: .zero)

            // Assert
            #expect(sut.count == expected)
        }

        @Test
        func testWhenAllBubblesHaveAppearedShouldReportBurstFinishedOnce() {
            // Arrange
            var sut = SimulationFactory.burst()

            // Act
            let early = sut.run(seconds: 0.3)
            let late = sut.run(seconds: 1)
            let after = sut.run(seconds: 1)

            // Assert
            #expect(!early.contains(.burstFinished))
            #expect(late.contains(.burstFinished))
            #expect(!after.contains(.burstFinished))
        }

        @Test
        func testWhenPoppedShouldRemoveBubble() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            let before = sut.remainingCount

            // Act
            let size = sut.pop(BubbleID(rawValue: 0), at: sut.bodies[0].position)
            sut.run(seconds: 0.5)

            // Assert
            #expect(size != nil)
            #expect(sut.remainingCount == before - 1)
            #expect(sut.bodies[0].state == .popped)
        }

        @Test
        func testWhenPoppedShouldPushNeighbourAwayAfterDelay() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            sut.count = 3
            let center = sut.layout.contentRect.center

            for (index, offset) in [SIMD2<Float>.zero, SIMD2(90, 0), SIMD2(0, -270)].enumerated() {
                sut.bodies[index].position = center + offset
                sut.bodies[index].velocity = .zero
            }

            var control = sut

            // Act
            _ = sut.pop(BubbleID(rawValue: 0), at: center)
            sut.run(seconds: 0.1)
            control.run(seconds: 0.1)
            let farBeforeArrival = control.bodies[2].velocity.y - sut.bodies[2].velocity.y
            sut.run(seconds: 0.3)
            control.run(seconds: 0.3)
            let nearShift = sut.bodies[1].position.x - control.bodies[1].position.x
            let farShift = control.bodies[2].position.y - sut.bodies[2].position.y

            // Assert
            #expect(abs(farBeforeArrival) < 0.1)
            #expect(nearShift > 1)
            #expect(farShift > 0)
            #expect(farShift < nearShift / 4)
        }

        @Test
        func testWhenPoppedShouldReportTouchPointInBubbleRadii() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            let body = sut.bodies[2]

            // Act
            _ = sut.pop(BubbleID(rawValue: 2), at: body.position + SIMD2(body.radius / 2, 0))

            // Assert
            #expect(abs(sut.bodies[2].popOrigin.x - 0.5) < 0.001)
        }

        @Test
        func testWhenPoppedTwiceShouldIgnoreSecondPop() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 2)
            _ = sut.pop(BubbleID(rawValue: 3), at: .zero)

            // Act
            let second = sut.pop(BubbleID(rawValue: 3), at: .zero)

            // Assert
            #expect(second == nil)
        }

        @Test
        func testWhenOneBubbleIsLeftShouldMoveItToCenterAndKeepIt() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)

            // Act
            sut.popUntil(remaining: 1)
            let events = sut.run(seconds: 4)
            let last = sut.bodyList.firstIndex(where: \.isRemaining) ?? 0
            let popped = sut.pop(BubbleID(rawValue: last), at: sut.bodies[last].position)

            // Assert
            #expect(events.contains(.oneLeft))
            #expect(popped == nil)
            #expect(simd_distance(sut.bodies[last].position, sut.layout.contentRect.center) < 1)
            #expect(sut.bodies[last].radius > 100)
        }

        @Test
        func testWhenBudgetShrinksShouldRetireWithoutRestarting() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            let time = sut.time

            // Act
            sut.setBudget(18)
            sut.run(seconds: 4)

            // Assert
            #expect(sut.remainingCount == 18)
            #expect(sut.bodyList.count { $0.state == .dormant } == 12)
            #expect(sut.time > time)
        }

        @Test
        func testWhenBudgetRecoversShouldBringBackOnlyRetiredBubbles() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            _ = sut.pop(BubbleID(rawValue: 0), at: .zero)
            sut.run(seconds: 1)
            sut.setBudget(18)
            sut.run(seconds: 4)

            // Act
            sut.setBudget(30)
            sut.run(seconds: 6)

            // Assert
            #expect(sut.remainingCount == 29)
            #expect(sut.bodies[0].state == .popped)
            let areAllInside = sut.bodyList.filter(\.isRemaining).allSatisfy { $0.isContained }
            #expect(areAllInside)
            #expect(sut.largestDrawnOverlap <= 0.5)
        }

        @Test
        func testWhenBudgetRecoversWhileRetiringShouldGrowBack() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            sut.setBudget(18)
            sut.run(seconds: 0.3)

            // Act
            sut.setBudget(30)
            sut.run(seconds: 5)

            // Assert
            #expect(sut.remainingCount == 30)
            #expect(sut.bodyList.allSatisfy { $0.radius == $0.targetRadius })
        }

        @Test
        func testWhenBudgetIsLowerBeforeBurstShouldShowFewerBubbles() {
            // Arrange
            var sut = SimulationFactory.seeded()
            sut.setBudget(18)

            // Act
            sut.beginBurst(releaseVelocity: .zero)
            sut.run(seconds: 2)

            // Assert
            #expect(sut.remainingCount == 18)
        }
    }

    @Suite("Hit Testing")
    struct HitTesting {
        @Test
        func testWhenTouchingBubbleShouldReturnIt() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 6)
            let position = sut.interpolatedPosition(of: 4)

            // Act
            let id = sut.bubble(at: position, minimumHitRadius: 22)

            // Assert
            #expect(id == BubbleID(rawValue: 4))
        }

        @Test
        func testWhenTouchingEmptySpaceShouldReturnNil() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 6)

            // Act
            let id = sut.bubble(at: SIMD2(2, 870), minimumHitRadius: 22)

            // Assert
            #expect(id == nil)
        }
    }

    @Suite("Finale")
    struct Finale {
        @Test
        func testWhenOneIsLeftShouldBreatheWithinOnePointFivePercent() {
            // Arrange
            var sut = SimulationFactory.burst()
            sut.run(seconds: 3)
            sut.popUntil(remaining: 1)
            sut.run(seconds: 3)
            let target = sut.layout.size.x * sut.configuration.finaleRadiusShare
            let last = (0..<sut.count).first { index in
                sut.bodies[index].isRemaining
            } ?? 0
            var radii: [Float] = []

            // Act
            for _ in 0..<80 {
                sut.run(seconds: 0.1)
                radii.append(sut.bodies[last].radius)
            }

            // Assert
            let smallest = radii.min() ?? 0
            let largest = radii.max() ?? 0
            #expect(largest <= target * 1.016)
            #expect(smallest >= target * 0.984)
            #expect(largest - smallest > target * 0.02)
        }
    }
}
