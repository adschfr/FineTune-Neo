import Foundation
import Testing
@testable import FineTune

@MainActor
struct AudioCapturePermissionTests {
    @Test func missingPermissionAPIIsNotConsent() {
        for canRequest in [true, false] {
            #expect(AudioCapturePermissionStatus(preflight: nil, canRequest: canRequest) == .unavailable)
            #expect(AudioCapturePermissionStatus(preflight: 0, canRequest: canRequest) == .authorized)
            #expect(AudioCapturePermissionStatus(preflight: 1, canRequest: canRequest) == .denied)
        }
        #expect(AudioCapturePermissionStatus(preflight: 2, canRequest: false) == .unavailable)
        #expect(AudioCapturePermissionStatus(preflight: 2, canRequest: true) == .unknown)
    }

    @Test func appDescribesSystemAudioCaptureOnly() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let description = try #require(info["NSAudioCaptureUsageDescription"] as? String)
        #expect(!description.isEmpty)
        #expect(info["NSMicrophoneUsageDescription"] == nil)
    }
}
