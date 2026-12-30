//
//  MeetingManagerApp.swift
//  MeetingAgent
//
//  Created by Jessie Gibson on 1/23/26.
//

#if os(macOS)
import SwiftUI

/// `xcodebuild test` launches this app to host the unit tests. Launch work that can raise
/// a system prompt must be skipped then: nobody may be there to answer it
/// (REGRESSION_REGISTER.md L25).
enum TestHost {
    static let isActive =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
        || NSClassFromString("XCTestCase") != nil
}

@main
struct MeetingAgentApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var manager = MeetingManager()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            if TestHost.isActive {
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
