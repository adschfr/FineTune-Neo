// FineTuneTests/UpdateReminderTests.swift
import Sparkle
import Testing
@testable import FineTune

@MainActor
@Suite("Update reminder")
struct UpdateReminderTests {
    @Test("An update found in the background is announced until its session ends")
    func announcesAndClears() {
        var versions: [String?] = []
        var posted: [String] = []
        var withdrawn: [String] = []
        let reminder = UpdateReminder(
            post: { id, _, body in posted.append("\(id): \(body)") },
            withdraw: { withdrawn.append($0) }
        )
        reminder.onChange = { versions.append($0) }

        reminder.updateFound(version: "2026.12.5")
        #expect(versions == ["2026.12.5"])
        #expect(posted == ["update-available: Version 2026.12.5. Click to see what's new."])
        #expect(withdrawn.isEmpty)

        reminder.standardUserDriverWillFinishUpdateSession()
        #expect(versions == ["2026.12.5", nil])
        #expect(withdrawn == ["update-available"])
    }

    @Test("A click that arrives before the updater opens the update once it runs")
    func keepsAnEarlyClick() {
        let delegate = AppDelegate()
        var opened = 0
        delegate.showUpdate()
        delegate.openUpdate = { opened += 1 }
        #expect(opened == 1)
        delegate.openUpdate = { opened += 1 }
        #expect(opened == 1)
        delegate.showUpdate()
        #expect(opened == 2)
    }

    @Test("Sparkle shows only updates that take the focus right away")
    func leavesBackgroundUpdatesToTheReminder() {
        let reminder = UpdateReminder(post: { _, _, _ in }, withdraw: { _ in })
        let delegate: any SPUStandardUserDriverDelegate = reminder
        #expect(delegate.supportsGentleScheduledUpdateReminders == true)
        let update = SUAppcastItem.empty()
        #expect(delegate.standardUserDriverShouldHandleShowingScheduledUpdate?(update, andInImmediateFocus: true) == true)
        #expect(delegate.standardUserDriverShouldHandleShowingScheduledUpdate?(update, andInImmediateFocus: false) == false)
    }
}
