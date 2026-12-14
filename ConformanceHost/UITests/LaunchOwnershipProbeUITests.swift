//
//  LaunchOwnershipProbeUITests.swift
//  ConformanceHostUITests
//
//  Who launches the app, and what a test observes, with the driver's
//  `TestRunnerConfig.runnerLaunchesApp` true (the runner makes the one launch,
//  the host does not call app.launch()) and false (the old contract: the host
//  launches, the runner launches again when the file has a launch, mocks or
//  initialState). Opt-in, like the other probes:
//  TEST_RUNNER_LAUNCH_OWNERSHIP_PROBE=1 in the xcodebuild process environment.
//
//  Each arm runs both ways and asserts the same observations: the
//  initialState receipt (shared and reopen), a flow's viewModels, the run
//  orientation (declared == observed), and a key the harness put in
//  launchEnvironment riding the launch (CONFORMANCE_FIXTURE_IDS: without it
//  the app shows no fixture and nothing below can pass). It also asserts the
//  number of launches, counted on the XCUIApplication, and prints the time of
//  a wait on an element that is already there, the old way
//  (waitForExistence) and the driver's (ElementScope.wait).
//

import XCTest

/// Counts every launch made on it: the host's and the runner's.
final class CountingApplication: XCUIApplication {
    private(set) var launches = 0
    override func launch() {
        launches += 1
        super.launch()
    }
}

final class LaunchOwnershipProbeUITests: XCTestCase {
    private let fixtureId = "TestBridge/initialState__applied"

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LAUNCH_OWNERSHIP_PROBE"] == "1",
                          "opt-in probe: TEST_RUNNER_LAUNCH_OWNERSHIP_PROBE=1")
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    private var isCodegen: Bool {
        ProcessInfo.processInfo.environment["CONFORMANCE_HOST_MODE"] == "codegen"
    }

    /// The screen id the face gives the fixture (INTERACTIVE_HOST_CONTRACT.md §6).
    private func screenId() throws -> String {
        guard isCodegen else { return "conformance_\(fixtureId.replacingOccurrences(of: "/", with: "_"))" }
        let url = try XCTUnwrap(Bundle(for: Self.self).resourceURL?.appendingPathComponent("codegen-map.json"))
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let entry = try XCTUnwrap((root["fixtures"] as? [String: Any])?[fixtureId] as? [String: Any])
        return try XCTUnwrap(entry["screenId"] as? String)
    }

    /// The host's half: its own launchEnvironment keys, and app.launch() only
    /// under the old contract.
    private func host(runnerLaunches: Bool) -> CountingApplication {
        let app = CountingApplication()
        app.launchEnvironment["CONFORMANCE_FIXTURE_IDS"] = fixtureId
        if isCodegen { app.launchEnvironment["CONFORMANCE_HOST_MODE"] = "codegen" }
        if !runnerLaunches { app.launch() }
        return app
    }

    private func config(runnerLaunches: Bool) -> TestRunnerConfig {
        var config = TestRunnerConfig()
        config.screenshotOnFailure = false
        config.runnerLaunchesApp = runnerLaunches
        return config
    }

    private func screenTest(_ body: [String: Any]) throws -> ScreenTest {
        var test: [String: Any] = [
            "type": "screen",
            "source": ["layout": "Layouts/\(try screenId()).json"],
            "metadata": ["name": "launch ownership"],
        ]
        test.merge(body) { _, new in new }
        return try JSONDecoder().decode(ScreenTest.self, from: JSONSerialization.data(withJSONObject: test))
    }

    private func flowTest(_ body: [String: Any]) throws -> FlowTest {
        var test: [String: Any] = ["type": "flow", "metadata": ["name": "launch ownership flow"]]
        test.merge(body) { _, new in new }
        return try JSONDecoder().decode(FlowTest.self, from: JSONSerialization.data(withJSONObject: test))
    }

    private func assertAllPassed(_ result: TestRunResult, _ label: String,
                                 file: StaticString = #filePath, line: UInt = #line) {
        for row in result.caseResults {
            XCTAssertTrue(row.passed, "\(label) [\(row.name)]: \(row.error?.localizedDescription ?? "")",
                          file: file, line: line)
        }
    }

    private func checks(_ email: String) -> [[String: Any]] {
        [["action": "waitFor", "id": "root"],
         ["assert": "text", "id": "label_email", "equals": email],
         ["assert": "state", "path": "tbEmail", "equals": email]]
    }

    // MARK: - shared

    /// A file with an initialState under shared: the receipt is awaited and
    /// the steps read the values either way; one launch with the runner's,
    /// two with the host's.
    func testSharedWithInitialState() throws {
        for runnerLaunches in [false, true] {
            let app = host(runnerLaunches: runnerLaunches)
            let result = JsonUITestRunner(app: app, config: config(runnerLaunches: runnerLaunches)).run(
                screenTest: try screenTest([
                    "initialState": ["viewModel": ["tbEmail": "shared@example.com"]],
                    "cases": [["name": "case", "steps": checks("shared@example.com")]],
                ]))
            assertAllPassed(result, "shared runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, runnerLaunches ? 1 : 2, "shared runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP shared+initialState runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches)")
        }
    }

    /// A file with nothing to carry: one launch either way — the host's, or
    /// the runner's plain one. The harness key rides it (the fixture shows).
    func testSharedWithNothingToCarry() throws {
        for runnerLaunches in [false, true] {
            let app = host(runnerLaunches: runnerLaunches)
            let result = JsonUITestRunner(app: app, config: config(runnerLaunches: runnerLaunches)).run(
                screenTest: try screenTest([
                    "cases": [["name": "case", "steps": [["action": "waitFor", "id": "root"],
                                                         ["assert": "visible", "id": "label_email"]]]],
                ]))
            assertAllPassed(result, "plain runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, 1, "plain runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP shared+plain runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches)")
        }
    }

    /// The run orientation is applied after the launch and before setup, and
    /// reported as declared and observed, the same either way.
    func testOrientationIsAppliedAfterTheLaunch() throws {
        for runnerLaunches in [false, true] {
            XCUIDevice.shared.orientation = .portrait
            let app = host(runnerLaunches: runnerLaunches)
            let result = JsonUITestRunner(app: app, config: config(runnerLaunches: runnerLaunches)).run(
                screenTest: try screenTest([
                    "orientation": "landscape",
                    "initialState": ["viewModel": ["tbEmail": "turned@example.com"]],
                    "cases": [["name": "case", "steps": checks("turned@example.com")]],
                ]))
            assertAllPassed(result, "orientation runnerLaunchesApp=\(runnerLaunches)")
            let row = try XCTUnwrap(result.caseResults.first)
            XCTAssertEqual(row.declaredOrientation, .landscape, "runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(row.observedOrientation, .landscape, "runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, runnerLaunches ? 1 : 2, "orientation runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP orientation runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches) "
                  + "declared=\(String(describing: row.declaredOrientation)) observed=\(String(describing: row.observedOrientation))")
            XCUIDevice.shared.orientation = .portrait
        }
    }

    // MARK: - reopen

    /// caseIsolation reopen: each case launches with its own merged
    /// initialState; nothing more before the file with the runner's launch.
    func testReopenLaunchesEachCase() throws {
        for runnerLaunches in [false, true] {
            let app = host(runnerLaunches: runnerLaunches)
            let result = JsonUITestRunner(app: app, config: config(runnerLaunches: runnerLaunches)).run(
                screenTest: try screenTest([
                    "caseIsolation": "reopen",
                    "initialState": ["viewModel": ["tbEmail": "file@example.com"]],
                    "cases": [
                        ["name": "first", "steps": checks("file@example.com")],
                        ["name": "second", "initialState": ["viewModel": ["tbEmail": "case@example.com"]],
                         "steps": checks("case@example.com")],
                    ],
                ]))
            assertAllPassed(result, "reopen runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, runnerLaunches ? 2 : 3, "reopen runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP reopen(2 cases) runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches)")
        }
    }

    // MARK: - flow

    /// A flow with viewModels: one launch carries them, the screen confirms
    /// them when the flow reaches it.
    func testFlowWithViewModels() throws {
        for runnerLaunches in [false, true] {
            let app = host(runnerLaunches: runnerLaunches)
            var config = config(runnerLaunches: runnerLaunches)
            config.verifyScreenTransitions = false
            let screen = try screenId()
            let result = JsonUITestRunner(app: app, config: config).run(flowTest: try flowTest([
                "initialState": ["viewModels": [screen: ["tbEmail": "flow@example.com"]]],
                "steps": checks("flow@example.com").map { $0.merging(["screen": screen]) { _, new in new } },
            ]))
            assertAllPassed(result, "flow runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, runnerLaunches ? 1 : 2, "flow runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP flow+viewModels runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches)")
        }
    }

    /// A flow with nothing to carry: one launch either way.
    func testFlowWithNothingToCarry() throws {
        for runnerLaunches in [false, true] {
            let app = host(runnerLaunches: runnerLaunches)
            var config = config(runnerLaunches: runnerLaunches)
            config.verifyScreenTransitions = false
            let result = JsonUITestRunner(app: app, config: config).run(flowTest: try flowTest([
                "steps": [["action": "waitFor", "id": "root"], ["assert": "visible", "id": "label_email"]],
            ]))
            assertAllPassed(result, "plain flow runnerLaunchesApp=\(runnerLaunches)")
            XCTAssertEqual(app.launches, 1, "plain flow runnerLaunchesApp=\(runnerLaunches)")
            print("LAUNCH-OWNERSHIP flow+plain runnerLaunchesApp=\(runnerLaunches) launches=\(app.launches)")
        }
    }

    // MARK: - the wait on an element already there

    /// Prints the time of a wait on an element that is already on screen:
    /// XCUITest's waitForExistence (the driver before) and ElementScope.wait
    /// (the driver now), without and with `within`. Asserts only that both
    /// find it; the times are the measurement.
    func testAWaitOnAnElementAlreadyThere() throws {
        let app = host(runnerLaunches: false)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "label_email").firstMatch
            .waitForExistence(timeout: 15))
        func median(_ values: [TimeInterval]) -> TimeInterval { values.sorted()[values.count / 2] }
        var before: [TimeInterval] = [], now: [TimeInterval] = [], nowWithin: [TimeInterval] = []
        for _ in 0..<15 {
            let element = app.descendants(matching: .any).matching(identifier: "label_email").firstMatch
            var start = Date()
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            before.append(Date().timeIntervalSince(start))

            start = Date()
            if case .found = ElementScope.wait(id: "label_email", within: nil, timeout: 5, in: app) {} else {
                XCTFail("ElementScope.wait did not find label_email")
            }
            now.append(Date().timeIntervalSince(start))

            start = Date()
            if case .found = ElementScope.wait(id: "label_email", within: "root", timeout: 5, in: app) {} else {
                XCTFail("ElementScope.wait within root did not find label_email")
            }
            nowWithin.append(Date().timeIntervalSince(start))
        }
        print(String(format: "LAUNCH-OWNERSHIP wait-on-present median: waitForExistence=%.3fs ElementScope.wait=%.3fs within=%.3fs (n=15; max %.3f / %.3f / %.3f)",
                     median(before), median(now), median(nowWithin),
                     before.max() ?? 0, now.max() ?? 0, nowWithin.max() ?? 0))
    }
}
