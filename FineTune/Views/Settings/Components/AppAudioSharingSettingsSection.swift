// FineTune/Views/Settings/Components/AppAudioSharingSettingsSection.swift
import SwiftUI

/// Settings for sharing an app's audio: the shortcut and the virtual device it uses.
struct AppAudioSharingSettingsSection<Recorder: View>: View {
    @Bindable var settings: SettingsManager
    let sharing: AppAudioSharing
    @ViewBuilder let recorder: () -> Recorder

    static var howItWorks: LocalizedStringResource {
        "Also plays an app on a virtual device and uses that device as the microphone, for example to send a video's sound as a voice message. If it is not clear which app you mean, you can choose. Press again to switch back."
    }

    var body: some View {
        SettingsSection("Share App Audio") {
            SettingsRow(
                "Share App Audio",
                description: Self.howItWorks
            ) {
                recorder()
            }
            SettingsRowDivider()
            let devices = sharing.devices
            SettingsRow(
                "Virtual Device",
                description: devices.isEmpty
                    ? "None found. This needs a virtual audio device such as BlackHole."
                    : "Where the app's audio goes"
            ) {
                if !devices.isEmpty {
                    Picker("", selection: Binding(
                        get: { sharing.device?.uid },
                        set: { settings.appSettings.appAudioShareDeviceUID = $0 }
                    )) {
                        if sharing.device == nil {
                            Text("Choose…").tag(String?.none)
                        }
                        ForEach(devices, id: \.uid) { device in
                            Text(device.name).tag(Optional(device.uid))
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }
}
