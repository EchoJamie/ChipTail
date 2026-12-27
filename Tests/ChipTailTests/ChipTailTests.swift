import AppKit
import XCTest
@testable import ChipTail

final class ChipTailTests: XCTestCase {
    func testAnimationPace() {
        XCTAssertEqual(Pace.cyclesPerSecond(-1), 3)
        XCTAssertEqual(Pace.cyclesPerSecond(50), 2)
        XCTAssertEqual(Pace.cyclesPerSecond(101), 1)
        let acceleration = Pace.next(0, after: 1) - 1
        let deceleration = 3 - Pace.next(100, after: 3)
        XCTAssertGreaterThan(acceleration, deceleration)
        XCTAssertLessThan(acceleration, 2)
        XCTAssertGreaterThan(deceleration, 0)
    }

    func testAllAnimalsSlowDownAsLoadRises() {
        for icon in MenuIcon.allCases where icon != .gauge {
            var previous = Pace.playbackRate(Pace.cyclesPerSecond(0), for: icon)
            XCTAssertEqual(previous, icon == .squirrel ? 2 : 3)
            for load in 1...100 {
                let cycles = Pace.cyclesPerSecond(Double(load))
                let rate = Pace.playbackRate(cycles, for: icon)
                XCTAssertLessThan(rate, previous)
                previous = rate
            }
            XCTAssertEqual(previous, 1)
        }
    }

    func testCPUHistoryUsesElapsedTimeEvenWhenPartiallyFilled() {
        let sample = CPUSample(time: 300, usage: 40)
        XCTAssertEqual(sample.position(endingAt: 300), 1)
        XCTAssertEqual(sample.position(endingAt: 308), 112.0 / 120, accuracy: 1e-10)
        XCTAssertEqual(sample.position(endingAt: 360), 0.5)
        XCTAssertEqual(sample.position(endingAt: 420), 0)
    }

    @MainActor
    func testStatusIconHasNoPercentageField() {
        let view = StatusIcon(frame: NSRect(x: 0, y: 0, width: 43, height: 24))
        for icon in MenuIcon.allCases {
            view.update(load: 65, icon: icon)
            // A hidden text field can still trigger menu-bar layout on each display refresh.
            XCTAssertFalse(view.subviews.contains { $0 is NSTextField })
        }
    }

    func testFanRangeIsCommonToAllFans() {
        let first = FanSpeed(id: 0, rpm: 1990, range: 1199...7199)
        let second = FanSpeed(id: 1, rpm: 1950, range: 1550.5...6599.9)
        XCTAssertEqual(ThermalUsage(fans: [first]).controlRange, 1199...7199)
        XCTAssertEqual(ThermalUsage(fans: [first, second]).controlRange, 1551...6599)
        let disjoint = FanSpeed(id: 1, rpm: 8000, range: 7500...9000)
        XCTAssertNil(ThermalUsage(fans: [first, disjoint]).controlRange)
    }

    func testFanModeRequiresMatchingReadingsFromEveryFan() {
        var first = FanSpeed(id: 0, rpm: 2000, range: 1200...6200)
        var second = FanSpeed(id: 1, rpm: 2300, range: 1600...6400)
        XCTAssertNil(ThermalUsage(fans: [first, second]).fanMode)
        XCTAssertEqual(ThermalUsage(fans: [first, second]).controlRange, 1600...6200)
        first.mode = .automatic
        XCTAssertNil(ThermalUsage(fans: [first, second]).fanMode)
        second.mode = .automatic
        XCTAssertEqual(ThermalUsage(fans: [first, second]).fanMode, .automatic)
        first.mode = .manual
        XCTAssertNil(ThermalUsage(fans: [first, second]).fanMode)
        second.mode = .manual
        XCTAssertEqual(ThermalUsage(fans: [first, second]).fanMode, .manual)
        XCTAssertNil(FanSpeed.Mode(rawValue: 3))
        XCTAssertNil(ThermalUsage(fans: []).fanMode)
    }

    func testIncompleteFanDataDoesNotEnableManualControl() {
        let first = FanSpeed(id: 0, rpm: nil, range: 1200...6200)
        let second = FanSpeed(id: 1, rpm: 2400, range: 1400...6800)
        let partial = ThermalUsage(fans: [first, second])
        XCTAssertEqual(partial.fans?.last?.id, 1)
        XCTAssertNil(partial.controlRange)
        XCTAssertNil(ThermalUsage(fans: [FanSpeed(id: 0, rpm: 2000, range: nil)]).controlRange)
        XCTAssertNil(ThermalUsage().controlRange)
        XCTAssertNil(ThermalUsage(fans: []).controlRange)
    }
}

extension ChipTailTests {
    private func simulate(_ initial: String, apply: (Double, URL) -> String?,
                          restore: () -> String?) throws -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let command = dir.appendingPathComponent("command")
        try initial.write(to: command, atomically: true, encoding: .utf8)
        return FanControlWorker.run(commandURL: command, statusURL: dir.appendingPathComponent("status"),
                                    clientPID: getpid(), apply: { apply($0, command) }, restore: restore)
    }

    func testManualChangesAndAutomaticRestore() throws {
        var targets: [Double] = []
        var restores = 0
        let result = try simulate("2100") { rpm, command in
            targets.append(rpm)
            do {
                try (targets.count == 1 ? "2600" : "auto").write(to: command, atomically: true, encoding: .utf8)
            } catch { return error.localizedDescription }
            return nil
        } restore: {
            restores += 1
            return nil
        }
        XCTAssertEqual(result, "stopped")
        XCTAssertEqual(targets, [2100, 2600])
        XCTAssertEqual(restores, 1)
    }

    func testRestoreWhenClientIsGone() {
        let unused = URL(fileURLWithPath: "/dev/null")
        var restored = false
        let result = FanControlWorker.run(commandURL: unused, statusURL: unused, clientPID: Int32.max,
                                          apply: { _ in XCTFail(); return nil },
                                          restore: { restored = true; return nil })
        XCTAssertEqual(result, "stopped")
        XCTAssertTrue(restored)
    }

    func testControlErrorsAreNotReportedAsAutomaticSuccess() throws {
        let failed = try simulate("2100", apply: { _,_ in "write failed" }, restore: { nil })
        XCTAssertEqual(failed, "error:write failed")
        let recovery = try simulate("auto", apply: { _,_ in XCTFail(); return nil }, restore: { "not restored" })
        XCTAssertEqual(recovery, "recovery:not restored")
    }

    func testAutomaticControlIsConfirmedOnlyAfterSuccessfulRetry() throws {
        var attempts = 0
        let result = try simulate("auto", apply: { _, _ in XCTFail(); return nil }) {
            attempts += 1
            return attempts == 1 ? "manual mode still active" : nil
        }
        XCTAssertEqual(result, "stopped")
        XCTAssertEqual(attempts, 2)
    }
}

extension ChipTailTests {
    func testLegSegmentsKeepTheirLengthThroughTheStride() {
        func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
            hypot(a.x - b.x, a.y - b.y)
        }
        for poses in [Squirrel.poses, Cat.poses, Hare.poses] {
            let forelegs = poses.flatMap { [$0.front, $0.farFront] }
            let hindLegs = poses.flatMap { [$0.rear, $0.farRear] }
            let foreleg = forelegs[0]
            XCTAssertGreaterThan(length(foreleg.bend, foreleg.joint), length(foreleg.root, foreleg.bend))
            for legs in [forelegs, hindLegs] {
                let first = legs[0]
                // Even the hare's hind paw should be a small part of the limb.
                let paw = length(first.joint, first.tip)
                let lower = length(first.bend, first.hock ?? first.joint)
                let heel = length(first.hock ?? first.joint, first.joint)
                XCTAssertLessThan(paw, lower / 3)
                for leg in legs {
                    XCTAssertEqual(length(leg.root, leg.bend), length(first.root, first.bend), accuracy: 1e-6)
                    XCTAssertEqual(length(leg.bend, leg.hock ?? leg.joint), lower, accuracy: 1e-6)
                    XCTAssertEqual(length(leg.hock ?? leg.joint, leg.joint), heel, accuracy: 1e-6)
                    XCTAssertEqual(length(leg.joint, leg.tip), paw, accuracy: 1e-6)
                }
            }
        }
    }

    func testHareEarsStaySeparateAboveTheHead() throws {
        for frame in Hare.frames {
            let pixels = try XCTUnwrap(frame.dataProvider?.data) as Data
            // The top scanline must stay clear. Both ears should still be distinct
            // across the next three points at menu-bar resolution.
            XCTAssertTrue(pixels.prefix(frame.width * 4).allSatisfy { $0 == 0 })
            for y in 2...7 {
                let row = (0..<frame.width).map { pixels[y * frame.bytesPerRow + $0 * 4 + 3] > 127 }
                XCTAssertEqual(row.split(separator: false).count, 2)
            }
        }
    }

    func testHareEarClearsBackInFlight() throws {
        // Across the outer ear, keep a full point of daylight at 2x resolution.
        for i in [6, 7, 0] {
            let frame = Hare.frames[i]
            let pixels = try XCTUnwrap(frame.dataProvider?.data) as Data
            for x in 31...34 {
                let column = (0..<frame.height).map { pixels[$0 * frame.bytesPerRow + x * 4 + 3] > 127 }
                let shapes = column.split(separator: false)
                XCTAssertEqual(shapes.count, 2)
                if shapes.count == 2 {
                    XCTAssertGreaterThanOrEqual(shapes[1].startIndex - shapes[0].endIndex, 2)
                }
            }
        }
    }

    func testHareForelegsStayShort() {
        for pose in Hare.poses {
            for leg in [pose.front, pose.farFront] {
                // The visible reach can shorten when folded, but must not stretch on landing.
                let reach = hypot(leg.root.x - leg.joint.x, leg.root.y - leg.joint.y)
                XCTAssertLessThanOrEqual(reach, 11)
            }
        }
    }

    // Undo the simulated ground motion so a planted paw stays on one footprint.
    private func footprint(_ legs: [Leg], _ frames: ClosedRange<Int>, ground: CGFloat, step: CGFloat,
                           times: [Double]? = nil) -> CGFloat? {
        let contact = legs.indices.filter { legs[$0].tip.y >= ground }
        XCTAssertEqual(contact, Array(frames))
        let prints = contact.map { i in
            XCTAssertEqual(legs[i].tip.y, ground)
            XCTAssertEqual(legs[i].joint.y, ground)
            // Keep the elbow or knee at least a stroke radius off the sole.
            XCTAssertGreaterThan(ground - legs[i].bend.y, 3)
            return legs[i].tip.x + CGFloat(times?[i] ?? Double(i)) * step
        }
        XCTAssertEqual(Set(prints).count, 1)
        return prints.first
    }

    func testSquirrelAlternatesPlantedDiagonalPairs() {
        let poses = Squirrel.poses
        _ = footprint(poses.map(\.front), 1...3, ground: 36, step: 6.5)
        _ = footprint(poses.map(\.farRear), 2...3, ground: 34, step: 6.5)
        _ = footprint(poses.map(\.farFront), 5...7, ground: 34, step: 6.5)
        _ = footprint(poses.map(\.rear), 6...7, ground: 36, step: 6.5)
    }

    func testHarePlantsBothHindPawsForOnePush() {
        let poses = Hare.poses
        _ = footprint(poses.map(\.front), 1...2, ground: 36, step: 9)
        _ = footprint(poses.map(\.farFront), 2...3, ground: 34, step: 9)
        _ = footprint(poses.map(\.rear), 4...5, ground: 36, step: 9)
        _ = footprint(poses.map(\.farRear), 4...5, ground: 34, step: 9)
    }

    func testTailAndWaistKeepTheirFullness() throws {
        // Isolate the silhouette so a passing paw cannot mask a thinning waist.
        func coverageRatio(_ frames: [CGImage], _ columns: Range<Int>) throws -> Double {
            let areas = try frames.map { frame in
                let pixels = try XCTUnwrap(frame.dataProvider?.data) as Data
                var alpha = 0
                for y in 0..<frame.height {
                    for x in columns {
                        alpha += Int(pixels[y * frame.bytesPerRow + x * 4 + 3])
                    }
                }
                return Double(alpha)
            }
            return areas.max()! / areas.min()!
        }
        let cat = runnerCycle(Cat.poses, draw: Cat.drawTorso)
        let squirrel = runnerCycle(Squirrel.poses, draw: Squirrel.drawTorso)
        let hare = runnerCycle(Hare.poses, draw: Hare.drawTorso)
        // The cat's tail crosses its sample band at a steeper angle during the tuck.
        XCTAssertLessThan(try coverageRatio(cat, 5..<15), 1.10)
        for frames in [cat, squirrel, hare] {
            XCTAssertLessThan(try coverageRatio(frames, 23..<41), 1.05)
        }
    }

    func testRunnersTransferWeightWithoutSlidingTheHips() {
        for (poses, push) in [(Cat.poses, 5), (Squirrel.poses, 3), (Hare.poses, 4)] {
            let first = poses[0]
            for pose in poses {
                XCTAssertEqual(pose.back.x - pose.rear.root.x, first.back.x - first.rear.root.x, accuracy: 1e-6)
                XCTAssertEqual(pose.front.root.x - pose.rear.root.x,
                               first.front.root.x - first.rear.root.x, accuracy: 1e-6)
            }
            // Screen y grows downward. The chest dips on the forepaws, then rises as the hips load.
            let catchPose = poses[2]
            let pushPose = poses[push]
            XCTAssertGreaterThan(catchPose.chest.y, first.chest.y)
            XCTAssertGreaterThan(catchPose.chest.y, pushPose.chest.y)
            XCTAssertGreaterThan(catchPose.chest.x, pushPose.chest.x)
            XCTAssertGreaterThan(pushPose.hip.y, catchPose.hip.y)
            XCTAssertGreaterThan(pushPose.hip.y, poses[push + 1].hip.y)
        }
    }

    func testCatHocksFoldBeforeLanding() throws {
        for legs in [Cat.poses.map(\.rear), Cat.poses.map(\.farRear)] {
            let hocks = try legs.map { try XCTUnwrap($0.hock) }
            // The toes trail the heel in extension, then swing ahead while the heel is lifted.
            XCTAssertLessThan(legs[0].tip.x, hocks[0].x)
            XCTAssertGreaterThan(legs[2].tip.x, hocks[2].x)
            XCTAssertLessThan(hocks[2].y, legs[2].joint.y)
            XCTAssertLessThan(legs[2].tip.y, legs[3].tip.y)
        }
    }

    func testCatHindPawsFollowTheForepawPrints() {
        let times = Cat.frameTimes
        XCTAssertEqual(times.count, Cat.frames.count + 1)
        XCTAssertEqual(times.first, 0)
        XCTAssertEqual(times.last, 1)
        XCTAssertTrue(zip(times, times.dropFirst()).allSatisfy(<))
        XCTAssertEqual(footprint(Cat.poses.map(\.farFront), 0...2, ground: 34, step: 60, times: times),
                       footprint(Cat.poses.map(\.farRear), 4...5, ground: 34, step: 60, times: times))
        XCTAssertEqual(footprint(Cat.poses.map(\.front), 1...4, ground: 36, step: 60, times: times),
                       footprint(Cat.poses.map(\.rear), 5...6, ground: 36, step: 60, times: times))
    }

    func testSwallowGlidePreservesThePoseWhenLoadChanges() {
        let idle = Swallow.glideEnd(at: Pace.cyclesPerSecond(0))
        let busy = Swallow.glideEnd(at: Pace.cyclesPerSecond(90))
        let full = Swallow.glideEnd(at: Pace.cyclesPerSecond(100))
        XCTAssertEqual(idle, Swallow.spread)
        XCTAssertEqual(Swallow.glideEnd(at: Pace.cyclesPerSecond(75)), idle)
        XCTAssertGreaterThan(busy, idle)
        XCTAssertGreaterThan(full, busy)
        for end in [busy, full] {
            var previous = -1.0
            for i in 0...Swallow.frames.count {
                let phase = Double(i) / Double(Swallow.frames.count)
                let adjusted = Swallow.retime(phase, from: idle, to: end)
                XCTAssertGreaterThan(adjusted, previous)
                XCTAssertEqual(Swallow.retime(adjusted, from: end, to: idle), phase, accuracy: 1e-12)
                previous = adjusted
            }
            XCTAssertEqual(previous, 1)
        }
    }

    func testSwallowSilhouetteThroughoutTheBeat() throws {
        for frame in Swallow.frames {
            let pixels = try XCTUnwrap(frame.dataProvider?.data) as Data
            func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[y * frame.bytesPerRow + x * 4 + 3] }
            // Keep the fork and eye open at menu-bar scale, even during recovery.
            let tail = (0..<frame.height).map { alpha(9, $0) > 127 }
            XCTAssertEqual(tail.split(separator: false).count, 2)
            let eye = (0..<frame.height).map { alpha(51, $0) > 127 }
            let outline = eye.split(separator: false)
            XCTAssertEqual(outline.count, 2)
            if outline.count == 2 {
                XCTAssertGreaterThanOrEqual(outline[1].startIndex - outline[0].endIndex, 4)
            }
            XCTAssertTrue((0..<frame.width).allSatisfy { alpha($0, 0) == 0 && alpha($0, frame.height - 1) == 0 })
        }
    }

    func testEightDistinctFramesAndStaticPoses() throws {
        XCTAssertEqual(MenuIcon.allCases.prefix(2), [.squirrel, .cat])
        for icon in MenuIcon.allCases where icon != .gauge {
            let frames = icon.frames
            XCTAssertEqual(frames.count, 8)
            let still = try XCTUnwrap(icon.stillFrame)
            XCTAssertTrue(frames.contains { $0 === still })
            XCTAssertEqual(icon.width, 33)
            XCTAssertTrue(frames.allSatisfy { $0.width == Int(icon.width * 2) && $0.height == 36 })
            let pixels = try frames.map { try XCTUnwrap($0.dataProvider?.data) as Data }
            XCTAssertEqual(Set(pixels).count, frames.count)
        }
        XCTAssertTrue(MenuIcon.gauge.frames.isEmpty)
        XCTAssertNil(MenuIcon.gauge.stillFrame)
    }

    func testPreferenceDefaultsAndPersistence() throws {
        let name = "ChipTailTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let initial = Preferences(defaults: defaults)
        XCTAssertEqual(initial.icon, .squirrel)
        XCTAssertEqual(initial.appearance, .system)
        XCTAssertEqual(initial.language, .system)
        initial.icon = .gauge
        XCTAssertEqual(Preferences(defaults: defaults).icon, .gauge)
        initial.icon = .swallow
        initial.appearance = .light
        initial.language = .chinese
        let restored = Preferences(defaults: defaults)
        XCTAssertEqual(restored.icon, .swallow)
        XCTAssertEqual(restored.appearance, .light)
        XCTAssertTrue(restored.language.isChinese)
        XCTAssertFalse(AppLanguage.english.isChinese)
    }
}
