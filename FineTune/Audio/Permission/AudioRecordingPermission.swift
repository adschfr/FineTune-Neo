// FineTune/Audio/Permission/AudioRecordingPermission.swift
import Foundation
import AppKit
import os

#if !ENABLE_TCC_SPI && !DEBUG
#error("Release builds need ENABLE_TCC_SPI. Without it the capture permission is always unavailable.")
#endif

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.finetuneapp.FineTune", category: "Permission")

// MARK: - Permission Status

enum AudioCapturePermissionStatus {
    case unknown
    case authorized
    case denied
    case unavailable

    init(preflight: Int?, canRequest: Bool) {
        switch preflight {
        case 0: self = .authorized
        case 1: self = .denied
        case nil: self = .unavailable
        default: self = canRequest ? .unknown : .unavailable
        }
    }
}

// MARK: - AudioRecordingPermission

@Observable
@MainActor
final class AudioRecordingPermission {

    var status: AudioCapturePermissionStatus = .unknown

    init() {
        refreshStatus()
        registerForActivation()
    }

    /// Check current TCC status without prompting.
    func refreshStatus() {
        #if ENABLE_TCC_SPI
        let result = Self.preflightSPI?(Self.tccServiceAudioCapture, nil)
        status = AudioCapturePermissionStatus(preflight: result, canRequest: Self.requestSPI != nil)
        logger.debug("Audio capture permission: \(String(describing: self.status))")
        #else
        status = .unavailable
        #endif
    }

    /// Trigger the system permission dialog. Only shows once per app per TCC service.
    /// Subsequent calls are no-ops at the OS level.
    func request() {
        #if ENABLE_TCC_SPI
        guard status == .unknown, let request = Self.requestSPI else { return }
        request(Self.tccServiceAudioCapture, nil) { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                self.status = granted ? .authorized : .denied
                logger.info("Audio capture permission request result: \(granted)")
            }
        }
        #endif
    }

    // MARK: - App Activation Observer

    private func registerForActivation() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshStatus()
            }
        }
    }

    // MARK: - TCC SPI (Private Framework)

    #if ENABLE_TCC_SPI
    private static let tccServiceAudioCapture = "kTCCServiceAudioCapture" as CFString

    private typealias PreflightFunc = @convention(c) (CFString, CFDictionary?) -> Int
    private typealias RequestFunc = @convention(c) (CFString, CFDictionary?, @escaping (Bool) -> Void) -> Void

    private static let apiHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)
    }()

    private static let preflightSPI: PreflightFunc? = {
        guard let handle = apiHandle,
              let sym = dlsym(handle, "TCCAccessPreflight") else { return nil }
        return unsafeBitCast(sym, to: PreflightFunc.self)
    }()

    private static let requestSPI: RequestFunc? = {
        guard let handle = apiHandle,
              let sym = dlsym(handle, "TCCAccessRequest") else { return nil }
        return unsafeBitCast(sym, to: RequestFunc.self)
    }()
    #endif
}
