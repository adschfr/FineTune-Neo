import CoreGraphics
import Foundation
import Testing
@testable import FineTune

@MainActor
struct DevicePriorityDragTests {
    private let devices = ["A", "B", "C", "D"].enumerated().map {
        AudioDevice(id: UInt32($0.offset + 1), uid: $0.element, name: $0.element, icon: nil, supportsAutoEQ: false)
    }
    private let list = CGRect(x: 10, y: 100, width: 400, height: 160)
    private let popup = CGRect(x: 0, y: 50, width: 420, height: 340)
    private let heights: [String: CGFloat] = ["A": 40, "B": 40, "C": 40, "D": 40]

    private func move(_ drag: inout DevicePriorityDrag, _ uid: String, from start: CGFloat,
                      to y: CGFloat, x: CGFloat = 50) {
        drag = drag.updated(uid: uid, location: CGPoint(x: x, y: y), translation: y - start,
                            devices: devices, heights: heights, list: list, popup: popup)
    }

    private func order(_ drag: DevicePriorityDrag) -> [String] {
        devices.indices.sorted { drag.placement(at: $0).priority < drag.placement(at: $1).priority }
            .map { devices[$0].uid }
    }

    @Test("The lifted row stays under the grab point as its neighbours move")
    func betweenRows() {
        var drag = DevicePriorityDrag.idle
        move(&drag, "A", from: 108, to: 119)
        #expect(drag.placement(at: 0).offset == 11)
        #expect(drag.target == 0)
        move(&drag, "A", from: 108, to: 148)
        #expect(order(drag) == ["B", "A", "C", "D"])
        #expect(drag.placement(at: 0).lifted)
        #expect(drag.placement(at: 0).offset == 40)
        #expect(drag.placement(at: 1).offset == -40)
        #expect(drag.placement(at: 2).offset == 0)
        #expect(devices.map(\.uid) == ["A", "B", "C", "D"])
    }

    @Test("A fast drag can cross several rows in either direction")
    func reverseDirection() {
        var drag = DevicePriorityDrag.idle
        move(&drag, "D", from: 240, to: 168)
        #expect(order(drag) == ["A", "D", "B", "C"])
        move(&drag, "D", from: 240, to: 101)
        #expect(order(drag) == ["D", "A", "B", "C"])
        #expect(drag.placement(at: 3).offset == -120)
        move(&drag, "D", from: 240, to: 259)
        #expect(order(drag) == ["A", "B", "C", "D"])
    }

    @Test("Small movements at the same boundary do not reverse the preview")
    func hysteresis() {
        var drag = DevicePriorityDrag.idle
        for y in [142, 139, 141, 138] {
            move(&drag, "B", from: 160, to: CGFloat(y))
            #expect(drag.target == 1)
        }
        for y in [135, 141, 138, 142, 140] {
            move(&drag, "B", from: 160, to: CGFloat(y))
            #expect(drag.target == 0)
        }
        move(&drag, "B", from: 160, to: 146)
        #expect(drag.target == 1)
    }

    @Test("Escape blocks further updates until release")
    func cancelled() {
        var drag = DevicePriorityDrag.idle
        move(&drag, "A", from: 120, to: 250)
        drag = .cancelled
        move(&drag, "A", from: 120, to: 190)
        #expect(drag.target == nil)
        #expect(order(drag) == ["A", "B", "C", "D"])
    }

    @Test("Releasing over the header or footer selects the nearest end")
    func overshoot() {
        var drag = DevicePriorityDrag.idle
        for (y, expected) in [(70, 0), (340, 3), (40, 0), (400, 3)] {
            move(&drag, "B", from: 160, to: CGFloat(y))
            #expect(drag.target == expected)
            #expect(drag.placement(at: 1).offset == (expected == 0 ? -40 : 80))
        }
    }

    @Test("A small slip outside the popup is allowed, a clear exit cancels")
    func outside() {
        var drag = DevicePriorityDrag.idle
        move(&drag, "A", from: 120, to: 190, x: -8)
        #expect(drag.target == 2)
        move(&drag, "A", from: 120, to: 190, x: -20)
        move(&drag, "A", from: 120, to: 190)
        #expect(drag == .cancelled)
    }

    @Test("Crossing an expanded neighbour uses its full height")
    func crossExpandedRow() {
        let tall = CGRect(x: 10, y: 100, width: 400, height: 260)
        var sizes = heights
        sizes["B"] = 140
        var drag = DevicePriorityDrag.idle
        for (y, expected) in [(190, 0), (195, 1), (189, 1), (185, 0)] {
            drag = drag.updated(
                uid: "A", location: CGPoint(x: 50, y: CGFloat(y)), translation: CGFloat(y - 120),
                devices: devices, heights: sizes, list: tall, popup: popup
            )
            #expect(drag.target == expected)
        }
    }

    @Test("An expanded row moves the other devices by its full height")
    func expandedNeighbour() {
        let tall = CGRect(x: 10, y: 100, width: 400, height: 260)
        var sizes = heights
        sizes["B"] = 140
        let drag = DevicePriorityDrag.idle.updated(
            uid: "B", location: CGPoint(x: 50, y: 240), translation: 80,
            devices: devices, heights: sizes, list: tall, popup: popup
        )
        #expect(order(drag) == ["A", "C", "D", "B"])
        #expect(drag.placement(at: 2).offset == -140)
        #expect(drag.placement(at: 3).offset == -140)
    }

    @Test("A disconnected source cannot reorder the remaining devices")
    func disconnected() {
        var drag = DevicePriorityDrag.idle
        move(&drag, "A", from: 120, to: 245)
        drag = drag.updated(uid: "A", location: CGPoint(x: 50, y: 160), translation: 40,
                            devices: Array(devices.dropFirst()), heights: heights, list: list, popup: popup)
        #expect(drag == .cancelled)
    }
}
