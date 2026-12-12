// FineTune/Views/MenuBar/MenuBarIconImage+NSImage.swift
// AppKit bridge for MenuBarIconImage — kept separate so the value types
// file (MenuBarIconState.swift) stays AppKit-free and the Equatable
// conformances remain nonisolated under Swift 6 strict concurrency.

import AppKit

@MainActor
extension MenuBarIconImage {
    /// The status item is variable-length: icons of differing sizes resize it and shift every neighboring menu bar item.
    /// 24 x 18 on macOS 27. It grows with the Speaker style's glyphs where a system draws them larger.
    static let canvasSize = NSSize(
        width: speakerSlotWidth,
        height: fitted(minimum: 18, natural: (speakerGlyphSizes + microphoneGlyphSizes).map(\.height))
    )

    /// Size and weight of the system's own menu bar symbols (Wi-Fi, Focus, Control Center),
    /// measured against them on macOS 27. The default configuration is a size smaller and lighter.
    static let symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)

    /// A slot or canvas dimension: the size laid out for macOS 27, or the largest glyph that
    /// has to fit if that is larger. The glyphs are drawn unscaled, so a slot smaller than
    /// its glyph would cut it off. macOS 26 draws at least one of them larger than macOS 27.
    nonisolated static func fitted(minimum: CGFloat, natural: [CGFloat]) -> CGFloat {
        max(minimum, (natural.max() ?? 0).rounded(.up))
    }

    private static func naturalSizes(of symbols: [String]) -> [NSSize] {
        symbols.compactMap {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil)?
                .withSymbolConfiguration(symbolConfiguration)?.size
        }
    }

    private static let speakerGlyphSizes = naturalSizes(of: ["speaker.wave.3.fill", "speaker.slash.fill"])
    private static let microphoneGlyphSizes = naturalSizes(of: ["mic.and.signal.meter.fill", "mic.slash.fill"])

    /// Vertical origin that puts a symbol where the menu bar puts its own: the alignment rect
    /// (the cap-height box) is centred, the glyph may reach above and below it.
    static func baselineOriginY(for image: NSImage, scale: CGFloat = 1, canvasHeight: CGFloat) -> CGFloat {
        let alignment = image.alignmentRect
        return canvasHeight / 2 - (alignment.midY * scale)
    }

    /// Moves a point onto the nearest pixel of the screen it is drawn on. A glyph drawn half
    /// a pixel off is smeared across two pixels: on a 1x screen a symbol centred at 1.5 pt
    /// (AirPods Pro, 21 pt wide on a 24 pt canvas) looked blurry next to the system's own
    /// icons. Rounding happens in device space, because the menu bar can place the whole
    /// image half a pixel off the grid too; rounding in the image's own space then left the
    /// glyph a pixel below the system's icons on a 1x screen.
    nonisolated static func pixelAligned(_ point: NSPoint, deviceTransform: CGAffineTransform) -> NSPoint {
        guard deviceTransform.a.isFinite, deviceTransform.d.isFinite,
              deviceTransform.a != 0, deviceTransform.d != 0 else { return point }
        let device = point.applying(deviceTransform)
        let snapped = CGPoint(x: device.x.rounded(), y: device.y.rounded())
        return snapped.applying(deviceTransform.inverted())
    }

    /// User-to-device transform of the context an image's drawing handler is running in: the
    /// handler runs again for each screen the menu bar is drawn on.
    nonisolated static func currentDeviceTransform() -> CGAffineTransform {
        NSGraphicsContext.current?.cgContext.userSpaceToDeviceSpaceTransform ?? .identity
    }

    func nsImage(accessibilityDescription: String = "FineTune Neo") -> NSImage? {
        let source: NSImage?
        switch self {
        case .systemSymbol(let name):
            source = NSImage(systemSymbolName: name, accessibilityDescription: accessibilityDescription)?
                .withSymbolConfiguration(Self.symbolConfiguration)
        case .neo:
            let image = Self.neoImage(width: Self.canvasSize.width, tileX: (Self.canvasSize.width - NeoGlyph.side) / 2, look: .plain)
            image.accessibilityDescription = accessibilityDescription
            return image
        case .neoWaves:
            let image = Self.neoImage(width: Self.canvasSize.width, tileX: NeoGlyph.wavesTileX(slotWidth: Self.speakerSlotWidth), look: .plain, litWaves: 3)
            image.accessibilityDescription = accessibilityDescription
            return image
        case .neoDevice(let symbol):
            return Self.neoDeviceImage(symbol: symbol, accessibilityDescription: accessibilityDescription)
        case .levels(let output, let input, let glyph):
            return Self.levelsImage(output: output, input: input, glyph: glyph, accessibilityDescription: accessibilityDescription)
        }
        guard let source else { return nil }

        let canvas = Self.canvasSize
        let scale = min(1, canvas.width / source.size.width, canvas.height / source.size.height)
        let drawRect = NSRect(
            x: (canvas.width - source.size.width * scale) / 2,
            y: Self.baselineOriginY(for: source, scale: scale, canvasHeight: canvas.height),
            width: source.size.width * scale,
            height: source.size.height * scale
        )
        let image = NSImage(size: canvas, flipped: false) { _ in
            let origin = Self.pixelAligned(drawRect.origin, deviceTransform: Self.currentDeviceTransform())
            source.draw(in: NSRect(origin: origin, size: drawRect.size))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }

    /// The Neo glyph in an image as high as the canvas, its tile at `tileX` and centred
    /// vertically like `app.fill` on its alignment rect. Waves are drawn when `litWaves` is set.
    static func neoImage(width: CGFloat, tileX: CGFloat, look: NeoGlyph.Look, litWaves: Int? = nil) -> NSImage {
        let height = canvasSize.height
        let tileOrigin = NSPoint(x: tileX, y: (height - NeoGlyph.side) / 2)
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let deviceTransform = Self.currentDeviceTransform()
            let origin = Self.pixelAligned(tileOrigin, deviceTransform: deviceTransform)
            NeoGlyph.draw(in: context, at: origin, geometry: NeoGlyph.geometry(deviceScale: abs(deviceTransform.a)), look: look)
            if let litWaves {
                NeoGlyph.drawWaves(in: context, tileOrigin: origin, lit: litWaves)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    static let neoDeviceTileX: CGFloat = 1
    static let neoDeviceGap: CGFloat = 6
    static var neoDeviceSlotX: CGFloat { neoDeviceTileX + NeoGlyph.side + neoDeviceGap }
    /// One width for every device, so switching devices moves nothing to the left of the icon.
    static var neoDeviceCanvasSize: NSSize {
        NSSize(width: neoDeviceSlotX + canvasSize.width, height: canvasSize.height)
    }

    /// The device sits at the left of its slot, so the gap after the tile is the same for
    /// every device; one wider than the slot is scaled down as in the Device style. A symbol
    /// as tall as the canvas (radio.fill) is kept inside it, where the baseline would push it out.
    /// With `fitted`, the image ends just after the device, with the same margin as before the
    /// tile, so the settings can centre it; the menu bar keeps the fixed width.
    static func neoDeviceImage(symbol: String, fitted: Bool = false, accessibilityDescription: String) -> NSImage? {
        guard let source = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfiguration) else { return nil }
        let slot = canvasSize
        let scale = min(1, slot.width / source.size.width, slot.height / source.size.height)
        let canvas = fitted
            ? NSSize(width: neoDeviceSlotX + source.size.width * scale + neoDeviceTileX, height: slot.height)
            : neoDeviceCanvasSize
        let height = source.size.height * scale
        let deviceRect = NSRect(
            x: neoDeviceSlotX,
            y: min(max(baselineOriginY(for: source, scale: scale, canvasHeight: canvas.height), 0), canvas.height - height),
            width: source.size.width * scale,
            height: height
        )
        let tile = neoImage(width: neoDeviceSlotX, tileX: neoDeviceTileX, look: .plain)
        let image = NSImage(size: canvas, flipped: false) { _ in
            let deviceTransform = Self.currentDeviceTransform()
            tile.draw(in: NSRect(origin: .zero, size: tile.size))
            source.draw(in: NSRect(origin: Self.pixelAligned(deviceRect.origin, deviceTransform: deviceTransform), size: deviceRect.size))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}

// MARK: - Levels

/// The Speaker style draws the system symbols macOS uses for volume and microphone level.
/// Their variable value lights the waves and dots in whole steps, so two neighbouring steps
/// are blended to show the level without steps.
@MainActor
extension MenuBarIconImage {
    /// Width of `speaker.wave.3.fill`, the widest speaker glyph: 24 on macOS 27. The speaker
    /// body sits at the left of that glyph, so narrower speaker glyphs are left-aligned and
    /// the body never moves.
    static let speakerSlotWidth = fitted(minimum: 24, natural: speakerGlyphSizes.map(\.width))
    /// Width of `mic.and.signal.meter.fill`: 19 on macOS 27. The microphone sits at its right.
    static let microphoneSlotWidth = fitted(minimum: 19, natural: microphoneGlyphSizes.map(\.width))
    static let slotGap: CGFloat = 4
    /// Next to the microphone, the Neo glyph without waves takes only its own width.
    static let neoPairSlotWidth: CGFloat = NeoGlyph.side + 2

    static func outputSlotWidth(_ glyph: MenuBarOutputGlyph, paired: Bool) -> CGFloat {
        glyph == .neo && paired ? neoPairSlotWidth : speakerSlotWidth
    }

    static func levelsCanvasSize(output: Bool, input: Bool, glyph: MenuBarOutputGlyph = .speaker) -> NSSize {
        guard output, input else { return canvasSize }
        return NSSize(width: outputSlotWidth(glyph, paired: true) + slotGap + microphoneSlotWidth, height: canvasSize.height)
    }

    /// One image of a glyph and the weight it is drawn with. The weights of a glyph add up to 1.
    struct LevelLayer {
        let image: NSImage
        let weight: CGFloat
    }

    /// Variable value that lights exactly `lit` of a symbol's `steps` layers.
    static func variableValue(lit: Int, of steps: Int) -> Double {
        lit <= 0 ? 0 : (Double(min(lit, steps)) - 0.5) / Double(steps)
    }

    /// How many layers are fully lit at `level`, and how far the next one has faded in.
    static func litLayers(level: Double, steps: Int) -> (lit: Int, next: Double) {
        let position = max(0, min(1, level.isFinite ? level : 0)) * Double(steps)
        let lit = min(steps, Int(position.rounded(.down)))
        let next = position - Double(lit)
        return (lit, next < 0.001 ? 0 : next)
    }

    private static func layers(symbol: String, steps: Int, level: Double) -> [LevelLayer] {
        layers(steps: steps, level: level) { count in
            NSImage(
                systemSymbolName: symbol,
                variableValue: variableValue(lit: count, of: steps),
                accessibilityDescription: nil
            )?.withSymbolConfiguration(symbolConfiguration)
        }
    }

    /// The image with `lit` steps lit, blended with the next step as far as the level reaches into it.
    private static func layers(steps: Int, level: Double, image: (Int) -> NSImage?) -> [LevelLayer] {
        let (lit, next) = litLayers(level: level, steps: steps)
        guard let base = image(lit) else { return [] }
        guard next > 0, let upper = image(lit + 1) else { return [LevelLayer(image: base, weight: 1)] }
        return [LevelLayer(image: base, weight: 1 - next), LevelLayer(image: upper, weight: next)]
    }

    private static func plain(_ symbol: String) -> [LevelLayer] {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfiguration)
            .map { [LevelLayer(image: $0, weight: 1)] } ?? []
    }

    private static func speakerLayers(_ level: MenuBarLevel) -> [LevelLayer] {
        switch level {
        case .muted:            return plain("speaker.slash.fill")
        case .level(let value): return layers(symbol: "speaker.wave.3.fill", steps: 3, level: value)
        }
    }

    /// The Neo glyph keeps its tile where it is when mute toggles.
    private static func neoLayers(_ level: MenuBarLevel, waves: Bool, slotWidth: CGFloat) -> [LevelLayer] {
        let tileX = waves ? NeoGlyph.wavesTileX(slotWidth: slotWidth) : (slotWidth - NeoGlyph.side) / 2
        switch level {
        case .muted:
            return [LevelLayer(image: neoImage(width: slotWidth, tileX: tileX, look: .muted), weight: 1)]
        case .level(let value):
            return layers(steps: waves ? 3 : 2, level: value) { lit in
                waves
                    ? neoImage(width: slotWidth, tileX: tileX, look: .plain, litWaves: lit)
                    : neoImage(width: slotWidth, tileX: tileX, look: .rings(lit: lit))
            }
        }
    }

    private static func outputLayers(_ level: MenuBarLevel, glyph: MenuBarOutputGlyph, slotWidth: CGFloat) -> [LevelLayer] {
        switch glyph {
        case .speaker:  return speakerLayers(level)
        case .neo:      return neoLayers(level, waves: false, slotWidth: slotWidth)
        case .neoWaves: return neoLayers(level, waves: true, slotWidth: slotWidth)
        }
    }

    private static func microphoneLayers(_ level: MenuBarLevel) -> [LevelLayer] {
        switch level {
        case .muted:            return plain("mic.slash.fill")
        case .level(let value): return layers(symbol: "mic.and.signal.meter.fill", steps: 4, level: value)
        }
    }

    private static func levelsImage(output: MenuBarLevel?, input: MenuBarLevel?, glyph: MenuBarOutputGlyph, accessibilityDescription: String) -> NSImage? {
        let canvas = levelsCanvasSize(output: output != nil, input: input != nil, glyph: glyph)
        let outputSlot = outputSlotWidth(glyph, paired: output != nil && input != nil)
        var placed: [(layers: [LevelLayer], origin: NSPoint)] = []

        func place(_ layers: [LevelLayer], slotX: CGFloat, slotWidth: CGFloat, alignRight: Bool, nudge: CGFloat = 0) -> Bool {
            guard let size = layers.first?.image.size else { return false }
            let x = (alignRight ? slotX + slotWidth - size.width : slotX) + nudge
            guard let image = layers.first?.image else { return false }
            placed.append((layers, NSPoint(x: x, y: baselineOriginY(for: image, canvasHeight: canvas.height))))
            return true
        }

        if let output {
            guard place(outputLayers(output, glyph: glyph, slotWidth: outputSlot), slotX: 0, slotWidth: outputSlot, alignRight: false) else { return nil }
        }
        if let input {
            // Alone, the microphone slot is centred in the shared canvas.
            let slotX = output != nil
                ? outputSlot + slotGap
                : ((canvas.width - microphoneSlotWidth) / 2).rounded(.down)
            // The crossed-out microphone sits half a point further left in its glyph than the
            // one next to the meter; the nudge keeps it in place when mute toggles.
            let nudge: CGFloat = input == .muted ? 0.5 : 0
            guard place(microphoneLayers(input), slotX: slotX, slotWidth: microphoneSlotWidth, alignRight: true, nudge: nudge) else { return nil }
        }
        guard !placed.isEmpty else { return nil }

        let image = NSImage(size: canvas, flipped: false) { _ in
            let deviceTransform = Self.currentDeviceTransform()
            for glyph in placed {
                let origin = Self.pixelAligned(glyph.origin, deviceTransform: deviceTransform)
                for (index, layer) in glyph.layers.enumerated() {
                    // Adding the weighted layers keeps the glyph's own edges at their alpha;
                    // drawing one over the other would thicken them while a step fades in.
                    layer.image.draw(
                        in: NSRect(origin: origin, size: layer.image.size),
                        from: .zero,
                        operation: index == 0 ? .sourceOver : .plusLighter,
                        fraction: layer.weight
                    )
                }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
    }
}
