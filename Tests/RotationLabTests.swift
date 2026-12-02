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
                let angle = try XCTUnwrap(result["angleDegrees"] as? Double)
                if matched {
                    XCTAssertLessThan(min(abs(angle), 360 - abs(angle)), 1)
                } else {
                    XCTAssertTrue(["Geometry request denied", "Interface did not match"].contains(status), status)
                    XCTAssertGreaterThan(abs(angle), 80)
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
            }
            let exits = try state(app)["backgroundCount"] as? Int ?? 0
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
            app.activate()
            try waitForState(app) { ($0["backgroundCount"] as? Int ?? 0) > exits }
        }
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
        case .landscapeRight: return 3
        default: return 0
        }
    }
}
