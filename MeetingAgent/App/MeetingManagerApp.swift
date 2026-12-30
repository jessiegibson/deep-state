//
//  MeetingManagerApp.swift
//  MeetingAgent
//
//  Created by Jessie Gibson on 1/23/26.
//

#if os(macOS)
import SwiftUI

@main
struct MeetingAgentApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var manager = MeetingManager()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    /// True when this process is the XCTest host (xcodebuild test injects the test
    /// bundle into the app and sets this variable). The real UI must not come up
    /// then: ContentView enumerates displays through ScreenCaptureKit, which makes
    /// TCC show the Screen Recording prompt, and on macOS 15+ the periodic "continue
    /// to allow" alert, on a machine where nobody can click it. One such alert on the
    /// factory worker left xcodebuild at "The test runner timed out while preparing
    /// to run tests" and stopped a whole exam sitting (2026-12-30).
    private static let isTestHost =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
        || NSClassFromString("XCTestCase") != nil

    var body: some Scene {
        WindowGroup {
            if Self.isTestHost {
                Text("Test host")
                    .frame(width: 200, height: 100)
            } else if hasCompletedOnboarding {
                ContentView(manager: manager)
            } else {
                OnboardingView(
                    manager: manager,
                    hasCompletedOnboarding: $hasCompletedOnboarding
                )
            }
        }
        .windowResizability(.contentMinSize)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}
#endif
