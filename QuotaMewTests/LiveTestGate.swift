import Foundation
import XCTest

/// Never persist permission to contact an account or schedule a system notification.
func requireLiveTest(_ flag: String) throws {
    guard ProcessInfo.processInfo.environment[flag] == "1" else {
        throw XCTSkip("Explicit per-process opt-in required: \(flag)=1")
    }
    #if DEBUG
    guard Bundle.main.bundleIdentifier == "dev.quotapulse.development.app" else {
        throw XCTSkip("Live tests require the isolated Debug app")
    }
    #else
    throw XCTSkip("Live tests require a Debug build")
    #endif
}
