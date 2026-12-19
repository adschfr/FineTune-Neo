import CoreGraphics

enum DevicePriorityDrag: Equatable {
    case idle
    case moving(source: Int, target: Int, offset: CGFloat, height: CGFloat)
    case cancelled

    var target: Int? {
        guard case let .moving(_, target, _, _) = self else { return nil }
        return target
    }

    /// Keep the rows in their original layout slots until the drop. Only the
    /// neighbours between source and target need to make room.
    func placement(at index: Int) -> (priority: Int, offset: CGFloat, lifted: Bool) {
        if case let .moving(source, target, offset, height) = self {
            if index == source { return (target, offset, true) }
            if source < index && index <= target { return (index - 1, -height, false) }
            if target <= index && index < source { return (index + 1, height, false) }
        }
        return (index, 0, false)
    }

    func updated(
        uid: String, location: CGPoint, translation: CGFloat, devices: [AudioDevice],
        heights: [String: CGFloat], list: CGRect, popup: CGRect
    ) -> Self {
        guard self != .cancelled, popup.insetBy(dx: -16, dy: -16).contains(location),
              let source = devices.firstIndex(where: { $0.uid == uid }) else { return .cancelled }
        guard !list.isEmpty, let height = heights[uid],
              devices.allSatisfy({ (heights[$0.uid] ?? 0) > 0 }) else { return self }

        let origin = list.minY + devices.prefix(source).reduce(0) { $0 + (heights[$1.uid] ?? 0) }
        let bottom = max(list.minY, list.maxY - height)
        let top: CGFloat
        if location.y <= list.minY {
            top = list.minY
        } else if location.y >= list.maxY {
            top = bottom
        } else {
            top = min(max(origin + translation, list.minY), bottom)
        }

        // Measure the remaining rows without the gap. These thresholds never
        // move with the preview. Require four points past a midpoint to switch.
        let previous = target ?? source
        var next = 0
        var y = list.minY
        for device in devices where device.uid != uid {
            guard let h = heights[device.uid] else { return self }
            let threshold = y + h / 2 + (next < previous ? -4 : 4)
            if top < threshold { break }
            next += 1
            y += h
        }
        return .moving(source: source, target: next, offset: top - origin, height: height)
    }
}
