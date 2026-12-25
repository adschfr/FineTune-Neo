// FineTune/Views/Settings/SettingsRootView.swift
import SwiftUI

@MainActor
struct SettingsRootView: View {
    @Bindable var settings: SettingsManager
    @Bindable var audioEngine: AudioEngine
    @Bindable var deviceVolumeMonitor: DeviceVolumeMonitor
    @Bindable var accessibility: AccessibilityPermissionService
    @Bindable var mediaKeyStatus: MediaKeyStatus
    let mediaKeyMonitor: MediaKeyMonitor
    let shortcutsRegistry: ShortcutsRegistry
    @ObservedObject var updateManager: UpdateManager

    enum Section: String, Hashable, CaseIterable, Identifiable {
        case general, audio, shortcuts, updates, about
        var id: Self { self }
    }

    @State private var selection: Section = .general

    var body: some View {
        TabView(selection: $selection) {
            GeneralTab(
                settings: settings,
                onResetAll: {
                    shortcutsRegistry.audioSharing?.stop()
                    audioEngine.handleSettingsReset()
                    shortcutsRegistry.resetShortcuts()
                    audioEngine.deviceMonitor.customNamesChanged()
                    deviceVolumeMonitor.setSystemFollowDefault()
                }
            )
            .tabItem { Label("General", systemImage: "gearshape") }
            .tag(Section.general)

            AudioTab(
                settings: settings,
                audioEngine: audioEngine,
                deviceVolumeMonitor: deviceVolumeMonitor
            )
            .tabItem { Label("Audio", systemImage: "speaker.wave.2") }
            .tag(Section.audio)

            ShortcutsTab(
                settings: settings,
                accessibility: accessibility,
                mediaKeyStatus: mediaKeyStatus,
                mediaKeyMonitor: mediaKeyMonitor,
                shortcutsRegistry: shortcutsRegistry,
                audioEngine: audioEngine
            )
            .tabItem { Label("Shortcuts", systemImage: "command") }
            .tag(Section.shortcuts)

            UpdatesTab(updateManager: updateManager)
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
                .tag(Section.updates)

            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(Section.about)
        }
        .frame(width: 720, height: 560)
        // Here rather than in the tabs: a tab that is not shown misses the changes of a reset.
        .onChange(of: settings.appSettings.lockInputDevice) { oldValue, newValue in
            if !oldValue && newValue {
                audioEngine.handleInputLockEnabled()
            }
        }
        .onChange(of: settings.appSettings.loudnessCompensationEnabled) { _, newValue in
            audioEngine.setLoudnessCompensationEnabled(newValue)
        }
        .onChange(of: settings.appSettings.loudnessEqualizationEnabled) { _, newValue in
            audioEngine.setLoudnessEqualizationEnabled(newValue)
        }
        #if !APP_STORE
        .onChange(of: settings.appSettings.ddcVolumeControlEnabled) { _, newValue in
            audioEngine.setDDCVolumeControlEnabled(newValue)
        }
        #endif
        .onChange(of: settings.appSettings.callPassthroughEnabled) { _, _ in
            audioEngine.reconcileCallPassthrough()
        }
        .onChange(of: settings.appSettings.disconnectOutputsOfAbsentDisplays) { _, _ in
            audioEngine.displayOutputSettingChanged()
        }
        .onChange(of: settings.appSettings.mediaKeyControlEnabled) { _, _ in
            mediaKeyMonitor.reconcile()
        }
        .preferredColorScheme(settings.appSettings.appearance.swiftUIColorScheme)
        .background(WindowAppearanceBridge(appearance: settings.appSettings.appearance.nsAppearance))
        .background(WindowTitleBridge(title: String(localized: "FineTune Neo Settings")))
    }
}
