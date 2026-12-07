import XCTest
import UIKit

final class RotationLabTests: XCTestCase {
    private func state(_ app: XCUIApplication) throws -> [String: Any] {
        let value = try XCTUnwrap(app.staticTexts["rotationDiagnostics"].value as? String)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any])
    }
    func testLockedWorldPhysicalRotationsAndTouch() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))
        let locked = NSPredicate { _, _ in (try? self.state(app)["locked"] as? Bool) == true }
        expectation(for: locked, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        let initial = try state(app)
        let native = initial["native"] as! Int
        let baseline = initial["distance"] as! Double
        let reversePortraitAngle: Double = UIDevice.current.userInterfaceIdiom == .phone ? 90 : 180
        let poses: [(UIDeviceOrientation, Double)] = [(.landscapeLeft,90),(.portraitUpsideDown,reversePortraitAngle),(.landscapeRight,270),(.portrait,0)]
        for (pose, expected) in poses {
            XCUIDevice.shared.orientation = pose
            let settled = NSPredicate { _, _ in
                guard let s = try? self.state(app), let a = s["angleDegrees"] as? Double else { return false }
                let delta = (a - expected).truncatingRemainder(dividingBy: 360)
                return min(abs(delta),abs(abs(delta)-360)) < 1
            }
            expectation(for: settled, evaluatedWith: nil)
            waitForExpectations(timeout: 7)
            let s = try state(app)
            XCTAssertEqual(s["native"] as? Int,native)
            XCTAssertEqual(s["locked"] as? Bool,true)
            if pose == .portraitUpsideDown, UIDevice.current.userInterfaceIdiom == .phone {
                // Let a full world turn elapse while the simulator remains upside down.
                let distance = s["distance"] as! Double
                try waitForState(app) { ($0["distance"] as? Double ?? 0) > distance + 28 }
                let ignored = try state(app)
                XCTAssertEqual(ignored["physicalPose"] as? Int, 1)
                XCTAssertEqual(ignored["angleDegrees"] as? Double, 90)
                XCTAssertEqual(ignored["handoffAttempts"] as? Int, 0)
            }
            let shot = XCTAttachment(screenshot: app.screenshot());shot.name = "Locked physical pose \(pose.rawValue)";shot.lifetime = .keepAlways;add(shot)
        }
        XCTAssertGreaterThan(try state(app)["distance"] as! Double, baseline + 20)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55,dy: 0.5))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7,dy: 0.5))
        from.press(forDuration: 0.1,thenDragTo: to)
        XCTAssertGreaterThanOrEqual(try state(app)["touches"] as! Int,1)
        app.buttons["Turn left"].tap()
        let manual = NSPredicate { _,_ in (try? self.state(app)["manualPose"] as? Int) == 1 }
        expectation(for: manual,evaluatedWith:nil);waitForExpectations(timeout:5)
        app.buttons["Follow device"].tap()
        XCTAssertEqual(try state(app)["manualPose"] as? Int,-1)
        app.terminate()
    }

    func testMenuControlsThroughManualTurnAndReturn() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))
        try waitForState(app) {
            $0["locked"] as? Bool == true && $0["physicalPose"] as? Int == 0
        }

        let slider = app.sliders["Rotation duration"]
        slider.adjust(toNormalizedSliderPosition: 1)
        let actions = ["Turn left", "Turn right", "Follow device", "Pause road"].map { app.buttons[$0] }
        let hint = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Turn the device to compare")).firstMatch
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(hint.exists)
        let portraitFrames = actions.map { $0.frame }
        let selectedMode = app.segmentedControls["rotationMode"].buttons["World only"]
        try assertSelectionIsDrawn(app, selection: selectedMode.frame, window: window)

        func waitForSettledMenu(at degrees: Double) throws {
            try waitForState(app) { abs(($0["angleDegrees"] as? Double ?? -999) - degrees) < 0.01 }
            // Keep each settled layout on screen for at least half a second of road travel.
            let distance = try XCTUnwrap(state(app)["distance"] as? Double)
            try waitForState(app) { ($0["distance"] as? Double ?? 0) >= distance + 14 }
            for control in actions + [slider] {
                XCTAssertTrue(control.isHittable, control.label)
                XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(control.frame), control.label)
            }
        }

        actions[0].tap()
        try waitForSettledMenu(at: 90)
        try assertSelectionIsDrawn(app, selection: selectedMode.frame, window: window)
        XCTAssertEqual(hint.exists, window.width >= 480)
        if window.width < 480 {
            // In the locked portrait window, the rotated compact row runs down the screen.
            let frames = actions.map { $0.frame }
            for (previous, next) in zip(frames, frames.dropFirst()) {
                XCTAssertEqual(previous.midX, next.midX, accuracy: 1)
                XCTAssertLessThanOrEqual(previous.maxY, next.minY + 1)
            }
        }

        app.buttons["Follow device"].tap()
        try waitForSettledMenu(at: 0)
        XCTAssertTrue(hint.exists)
        for (action, original) in zip(actions, portraitFrames) {
            let returned = action.frame
            XCTAssertEqual(returned.midX, original.midX, accuracy: 1, action.label)
            XCTAssertEqual(returned.midY, original.midY, accuracy: 1, action.label)
            XCTAssertEqual(returned.size, original.size, action.label)
        }

        app.buttons["Turn right"].tap()
        try waitForSettledMenu(at: -90)
        app.segmentedControls["rotationMode"].buttons["System"].tap()
        try waitForState(app) {
            $0["mode"] as? String == "System" && $0["locked"] as? Bool == false
                && $0["native"] as? Int == UIInterfaceOrientation.portrait.rawValue
                && $0["angleDegrees"] as? Double == 0 && $0["manualPose"] as? Int == -1
        }
        for button in ["Turn left", "Turn right", "Follow device"] {
            XCTAssertFalse(app.buttons[button].isEnabled, button)
        }
        app.buttons["Pause road"].tap()
        XCTAssertTrue(app.buttons["Resume road"].exists)
        app.buttons["Resume road"].tap()
        XCTAssertTrue(app.buttons["Pause road"].exists)
    }

    private func assertSelectionIsDrawn(_ app: XCUIApplication, selection: CGRect, window: CGRect) throws {
        let screenshot = try XCTUnwrap(app.screenshot().image.cgImage)
        let scaleX = CGFloat(screenshot.width) / window.width
        let scaleY = CGFloat(screenshot.height) / window.height
        let interior = selection.insetBy(dx: selection.width * 0.2, dy: selection.height * 0.2)
        let region = CGRect(x: (interior.minX - window.minX) * scaleX,
                            y: (interior.minY - window.minY) * scaleY,
                            width: interior.width * scaleX, height: interior.height * scaleY)
        let crop = try XCTUnwrap(screenshot.cropping(to: region))
        var rgba = [UInt8](repeating: 0, count: 16 * 16 * 4)
        try rgba.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 16, height: 16,
                                                  bitsPerComponent: 8, bytesPerRow: 64,
                                                  space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let gold = stride(from: 0, to: rgba.count, by: 4).count {
            rgba[$0] > 220 && rgba[$0 + 1] > 140 && rgba[$0 + 2] < 90
        }
        XCTAssertGreaterThan(gold, 100, "The active menu segment should be visible in the rendered frame")
    }

    func testMenuFramesAndHintFadeThroughoutTurns() {
        continueAfterFailure = false
        let phone = CGSize(width: 365, height: 700)
        let pad = CGSize(width: 785, height: 1050)
        for viewport in [phone, pad] {
            let safeBounds = CGRect(origin: .zero, size: viewport).insetBy(dx: -0.01, dy: -0.01)
            var previousCorners: [CGPoint] = []
            var previousOpacity: CGFloat?
            // Landscape left through portrait to landscape right, in half-degree steps.
            for step in -180...180 {
                let angle = CGFloat(step) * .pi / 360
                let layout = MenuLayout(viewport: viewport, angle: angle)
                let controls = [layout.title, layout.mode, layout.handoffMode, layout.readout, layout.hint,
                                layout.speedLabel, layout.slider, layout.left, layout.right, layout.follow, layout.pause]
                let context = "\(viewport) at \(CGFloat(step) / 2)°"
                let transform = CGAffineTransform(translationX: viewport.width / 2, y: viewport.height / 2)
                    .rotated(by: angle)
                    .scaledBy(x: layout.scale, y: layout.scale)
                    .translatedBy(x: -layout.size.width / 2, y: -layout.size.height / 2)


                var corners: [CGPoint] = []
                for (index, frame) in controls.enumerated() {
                    XCTAssertTrue(safeBounds.contains(frame.applying(transform)), context)
                    for other in controls.dropFirst(index + 1) {
                        XCTAssertFalse(frame.intersects(other), context)
                    }
                    for x in [frame.minX, frame.maxX] {
                        for y in [frame.minY, frame.maxY] {
                            corners.append(CGPoint(x: x, y: y).applying(transform))
                        }
                    }
                }
                for (old, new) in zip(previousCorners, corners) {
                    XCTAssertLessThan(hypot(new.x - old.x, new.y - old.y), 10, context)
                }
                previousCorners = corners

                let opacity = layout.hintOpacity
                if abs(step) == 180 || step == 0 || viewport == pad {
                    XCTAssertEqual(opacity, viewport == phone && abs(step) == 180 ? 0 : 1, accuracy: 0.001, context)
                }
                if let previousOpacity {
                    let change = step <= 0 ? opacity - previousOpacity : previousOpacity - opacity
                    XCTAssertGreaterThanOrEqual(change, -0.0001, context)
                    XCTAssertLessThan(change, 0.03, context)
                }
                previousOpacity = opacity
            }
        }
    }

    func testMenuControlsFollowDirectPathsBetweenPoses() {
        let phone = CGSize(width: 290, height: 812)
        let pad = CGSize(width: 785, height: 1050)
        for viewport in [phone, pad] {
            func screenCenters(at angle: CGFloat) -> [CGPoint] {
                let layout = MenuLayout(viewport: viewport, angle: angle)
                let transform = CGAffineTransform(rotationAngle: angle)
                    .scaledBy(x: layout.scale, y: layout.scale)
                    .translatedBy(x: -layout.size.width / 2, y: -layout.size.height / 2)
                return [layout.title, layout.mode, layout.handoffMode, layout.readout, layout.hint,
                        layout.speedLabel, layout.slider, layout.left, layout.right, layout.follow, layout.pause]
                    .map { CGPoint(x: $0.midX, y: $0.midY).applying(transform) }
            }
            for quadrant in -2..<2 {
                let start = CGFloat(quadrant) * .pi / 2
                let from = screenCenters(at: start)
                let to = screenCenters(at: start + .pi / 2)
                for degree in 1..<90 {
                    let offset = CGFloat(degree) * .pi / 180
                    let sine = sin(offset)
                    let progress = sine / (cos(offset) + sine)
                    for ((a, b), actual) in zip(zip(from, to), screenCenters(at: start + offset)) {
                        XCTAssertEqual(actual.x, a.x + (b.x - a.x) * progress, accuracy: 0.01)
                        XCTAssertEqual(actual.y, a.y + (b.y - a.y) * progress, accuracy: 0.01)
                    }
                }
            }
        }
    }

    func testSystemComparisonThenLockCurrentLandscape() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication();app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout:10))
        let initial = try state(app)
        let first = initial["native"] as! Int
        let drawable = try XCTUnwrap(initial["drawableWidth"] as? Double)
        XCTAssertGreaterThan(drawable, 0)
        XCTAssertEqual(initial["drawableHeight"] as? Double, drawable)
        app.segmentedControls["rotationMode"].buttons["System"].tap()
        XCUIDevice.shared.orientation = .landscapeRight
        let nativeTurn = NSPredicate { _,_ in
            guard let s = try? self.state(app) else { return false }
            return (s["native"] as? Int) != first && (s["locked"] as? Bool) == false
        }
        expectation(for:nativeTurn,evaluatedWith:nil);waitForExpectations(timeout:10)
        let landscape = try state(app)
        XCTAssertEqual(landscape["drawableWidth"] as? Double, drawable)
        XCTAssertEqual(landscape["drawableHeight"] as? Double, drawable)
        let system = XCTAttachment(screenshot:app.screenshot());system.name="System landscape comparison";system.lifetime = .keepAlways;add(system)
        app.segmentedControls["rotationMode"].buttons["World only"].tap()
        let lock = NSPredicate { _,_ in (try? self.state(app)["locked"] as? Bool) == true }
        expectation(for:lock,evaluatedWith:nil);waitForExpectations(timeout:10)
        let native = try state(app)["native"] as! Int
        XCUIDevice.shared.orientation = .portrait
        let turned = NSPredicate { _,_ in
            guard let s=try? self.state(app),let a=s["angleDegrees"] as? Double else{return false}
            return abs(a-90)<1
        }
        expectation(for:turned,evaluatedWith:nil);waitForExpectations(timeout:7)
        XCTAssertEqual(try state(app)["native"] as? Int,native)
        let result=XCTAttachment(screenshot:app.screenshot());result.name="Locked landscape native with portrait world";result.lifetime = .keepAlways;add(result)
        app.terminate()
    }

    func testHandoffModesReportActualInterfaceChanges() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))

        for mode in ["Unlock", "No animation", "Geometry"] {
            app.segmentedControls["handoffMode"].buttons[mode].tap()
            try waitForState(app) { $0["mode"] as? String == mode && $0["locked"] as? Bool == true }
            for (pose, expected) in [(UIDeviceOrientation.landscapeLeft, UIInterfaceOrientation.landscapeRight),
                                     (.landscapeRight, .landscapeLeft), (.portrait, .portrait)] {
                let before = try state(app)
                let lateSample = Date().addingTimeInterval(6)
                XCUIDevice.shared.orientation = pose
                let willAttempt = before["native"] as? Int != expected.rawValue
                try waitForState(app) {
                    $0["physicalPose"] as? Int == self.labPose(pose)
                        && ($0["distance"] as? Double ?? 0) > (before["distance"] as? Double ?? 0) + 27
                        && $0["handoffPending"] as? Bool == false
                        && $0["locked"] as? Bool == true
                        && (!willAttempt || ($0["handoffAttempts"] as? Int ?? 0) > (before["handoffAttempts"] as? Int ?? 0))
                }
                let result = try state(app)
                XCTAssertEqual(result["drawableWidth"] as? Double, before["drawableWidth"] as? Double)
                XCTAssertEqual(result["drawableHeight"] as? Double, before["drawableHeight"] as? Double)
                let status = try XCTUnwrap(result["result"] as? String)
                let matched = result["native"] as? Int == expected.rawValue
                try assertRenderedPose(pose, in: result)
                if !matched {
                    XCTAssertTrue(["Geometry request denied", "Interface did not match"].contains(status), status)
                }
                let diagnostics = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
                let evidence = XCTAttachment(data: diagnostics, uniformTypeIdentifier: "public.json")
                evidence.name = "\(mode) · \(pose.rawValue) · \(status)"
                evidence.lifetime = .keepAlways
                add(evidence)
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "\(mode) · \(pose.rawValue)"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                try waitForState(app) { _ in Date() >= lateSample }
                let held = try state(app)
                try assertRenderedPose(pose, in: held)
                XCTAssertEqual(held["locked"] as? Bool, true)
            }
            let exits = try state(app)["backgroundCount"] as? Int ?? 0
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
            app.activate()
            try waitForState(app) { ($0["backgroundCount"] as? Int ?? 0) > exits }
        }
    }

    func testNewPoseSupersedesPendingHandoff() throws {
        try checkSupersession(backgrounding: false)
    }

    func testNewPoseSupersedesPendingHandoffAfterBackgrounding() throws {
        try checkSupersession(backgrounding: true)
    }

    private func checkSupersession(backgrounding: Bool) throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        device.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))
        app.segmentedControls["handoffMode"].buttons["No animation"].tap()
        try waitForState(app) { $0["mode"] as? String == "No animation" && $0["locked"] as? Bool == true }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "orientation shown on the iOS line")).firstMatch.exists)

        device.orientation = .landscapeLeft
        var pendingID = 0
        let deadline = Date().addingTimeInterval(1.5)
        while pendingID == 0, Date() < deadline {
            pendingID = try state(app)["handoffID"] as? Int ?? 0
            if pendingID == 0 { Thread.sleep(forTimeInterval: 0.05) }
        }
        try XCTSkipIf(pendingID == 0, "UIKit did not leave the first handoff pending long enough to interrupt it")

        if backgrounding { device.press(.home) }
        device.orientation = .landscapeRight
        if backgrounding { app.activate() }
        try waitForState(app) { $0["physicalPose"] as? Int == self.labPose(.landscapeRight) }
        let changed = try state(app)
        XCTAssertGreaterThan(changed["handoffSupersessions"] as? Int ?? 0, 0)
        XCTAssertNotEqual(changed["handoffID"] as? Int, pendingID)
        if backgrounding { XCTAssertGreaterThan(changed["backgroundCount"] as? Int ?? 0, 0) }
        let lateSample = Date().addingTimeInterval(6)
        try waitForState(app) {
            Date() >= lateSample && $0["handoffPending"] as? Bool == false && $0["locked"] as? Bool == true
        }
        try assertRenderedPose(.landscapeRight, in: state(app))
    }

    private func assertRenderedPose(_ pose: UIDeviceOrientation, in diagnostics: [String: Any]) throws {
        let native = try XCTUnwrap(diagnostics["native"] as? Int)
        let nativeOrientations: [UIInterfaceOrientation] = [.portrait, .landscapeRight, .portraitUpsideDown, .landscapeLeft]
        let nativeQuarterTurn = try XCTUnwrap(nativeOrientations.firstIndex { $0.rawValue == native })
        let relative = try XCTUnwrap(diagnostics["angleDegrees"] as? Double)
        let error = (Double(nativeQuarterTurn - labPose(pose)) * 90 + relative).remainder(dividingBy: 360)
        XCTAssertEqual(error, 0, accuracy: 1, "Rendered pose for \(pose): \(diagnostics)")
    }

    func testLandscapeHomeSwipeAfterNonanimatedHandoff() throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))
        app.segmentedControls["rotationMode"].buttons["System"].tap()
        device.orientation = .landscapeRight
        try waitForState(app) {
            $0["mode"] as? String == "System"
                && $0["native"] as? Int == UIInterfaceOrientation.landscapeLeft.rawValue
        }
        let systemSwipeReachedHome = swipeHomeFromLandscape(in: app, label: "System")
        device.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.staticTexts["rotationDiagnostics"].waitForExistence(timeout: 10))
        try waitForState(app) { $0["native"] as? Int == UIInterfaceOrientation.portrait.rawValue }
        app.segmentedControls["handoffMode"].buttons["No animation"].tap()
        try waitForState(app) { $0["mode"] as? String == "No animation" && $0["locked"] as? Bool == true }

        let landscapes: [(UIDeviceOrientation, UIInterfaceOrientation)] = [
            (.landscapeLeft, .landscapeRight), (.landscapeRight, .landscapeLeft)
        ]
        var matched = false
        for (pose, interface) in landscapes {
            let wantedPose = labPose(pose)
            let originalAttemptCount = try state(app)["handoffAttempts"] as? Int ?? 0
            device.orientation = pose
            try waitForState(app) {
                $0["physicalPose"] as? Int == wantedPose
                    && ($0["handoffAttempts"] as? Int ?? 0) > originalAttemptCount
                    && $0["handoffPending"] as? Bool == false
                    && $0["locked"] as? Bool == true
            }
            let diagnostics = try state(app)
            if diagnostics["native"] as? Int == interface.rawValue,
               diagnostics["result"] as? String == "Interface matched" {
                matched = true
                break
            }
        }
        XCTAssertTrue(matched, "iOS never matched either landscape in No animation mode")
        let diagnostics = try state(app)
        let reachedHome = swipeHomeFromLandscape(in: app, label: "No animation")
        if !reachedHome, !systemSwipeReachedHome {
            throw XCTSkip("The synthesized swipe did not reach Home in either System or No animation mode.")
        }
        XCTAssertTrue(reachedHome, "The swipe from the landscape bottom edge did not background Rotation Lab")
        app.activate()
        try waitForState(app) { ($0["backgroundCount"] as? Int ?? 0) > (diagnostics["backgroundCount"] as? Int ?? 0) }
    }

    private func swipeHomeFromLandscape(in app: XCUIApplication, label: String) -> Bool {
        let window = app.windows.firstMatch
        XCTAssertGreaterThan(window.frame.width, window.frame.height)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(label) before the landscape Home swipe"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.998))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
        start.press(forDuration: 0, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        return app.wait(for: .runningBackground, timeout: 4) || app.state == .runningBackgroundSuspended
    }

    private func waitForState(_ app: XCUIApplication, matching condition: @escaping ([String: Any]) -> Bool) throws {
        let matches = NSPredicate { _, _ in (try? self.state(app)).map(condition) ?? false }
        let expectation = XCTNSPredicateExpectation(predicate: matches, object: nil)
        let result = XCTWaiter.wait(for: [expectation], timeout: 8)
        let diagnostics = try state(app)
        XCTAssertEqual(result, .completed, String(describing: diagnostics))
    }

    private func labPose(_ orientation: UIDeviceOrientation) -> Int {
        switch orientation {
        case .landscapeLeft: return 1
        case .portraitUpsideDown: return 2
        case .landscapeRight: return 3
        default: return 0
        }
    }
}
