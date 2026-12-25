import SwiftUI

struct AudioDiagnosticsSection: View {
    @State private var result: AudioDiagnostics?
    @State private var running = false
    @State private var copied = false

    var body: some View {
        SettingsSection("Audio Diagnostics") {
            SettingsRow(
                "Local report",
                description: "Checks the default output and recent audio logs. No audio is recorded."
            ) {
                Button(running ? "Checking…" : "Run Check") {
                    running = true
                    copied = false
                    result = nil
                    Task {
                        result = await Task.detached(priority: .utility) {
                            AudioDiagnostics.collect()
                        }.value
                        running = false
                    }
                }
                .disabled(running)
            }
            if let result {
                SettingsRowDivider()
                reportDetails(result)
                SettingsRowDivider()
                HStack(spacing: 16) {
                    Text("Device names and log messages are left out.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(copied ? "Copied" : "Copy Report") {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(result.report, forType: .string)
                    }
                    .disabled(copied)
                    .task(id: copied) {
                        guard copied else { return }
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        copied = false
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
    }

    private func reportDetails(_ result: AudioDiagnostics) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            reportRow("Default output", value: result.deviceName ?? String(localized: "Unavailable"))
            reportRow("Connection", value: String(localized: result.transport.displayLabel))
            reportRow("Sample rate", value: result.rateLabel())
            reportRow("Buffer", value: result.bufferLabel())
            reportRow("Checked", value: result.date.formatted(date: .abbreviated, time: .standard))
            Text(result.versionLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider().padding(.vertical, 4)
            Text(AudioDiagnostics.logPeriod)
                .fontWeight(.medium)
            if let counts = result.counts {
                reportRow("Skipped cycles in Neo", value: counts.neo.formatted())
                reportRow("Skipped cycles in other processes", value: counts.other.formatted())
                reportRow("Core Audio overload messages", value: counts.system.formatted())
                Text(AudioDiagnostics.logNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Audio logs unavailable.")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 13).monospacedDigit())
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func reportRow(_ label: LocalizedStringResource, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
            Spacer(minLength: 0)
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
