// FineTuneTests/MenuBarIconImageSizeTests.swift
// Size invariance for menu bar icons — the status item is variable-length,
// so icons of differing sizes resize it and shift neighboring items.

import AppKit
import Testing
@testable import FineTune

@Suite("MenuBarIconImage — size invariance")
@MainActor
struct MenuBarIconImageSizeTests {

    /// Every image the coordinator can put on the status bar button.
    private var reachableImages: [MenuBarIconImage] {
        var images: [MenuBarIconImage] = [.levels(output: .muted, input: nil), .levels(output: nil, input: .muted)]
        images += [0, 0.1, 1.0 / 3.0, 0.5, 0.9, 1].flatMap { level -> [MenuBarIconImage] in
            [.levels(output: .level(level), input: nil), .levels(output: nil, input: .level(level))]
        }
        images += MenuBarIconStyle.allCases.filter { $0 != .neoDevice }.flatMap { style in
            MenuBarLevelSource.allCases.filter { $0 != .outputAndInput }.map {
                MenuBarIconState.baseline(style: style, volume: 0.5, muted: false, levelSource: $0 == .none ? .output : $0, neoLevelSource: $0).image
            }
        }
        for glyph in [MenuBarOutputGlyph.neo, .neoWaves] {
            images += [MenuBarLevel.muted, .level(0), .level(0.3), .level(0.6), .level(1)].map { .levels(output: $0, input: nil, glyph: glyph) }
        }
        images += DeviceIconCatalog.categories.flatMap(\.entries).map { .systemSymbol($0.symbol) }
        // Resolver fallbacks not in the catalog (AudioDeviceID.iconSymbol / TransportType.defaultIconSymbol).
        images += [
            "macstudio.fill", "macmini.fill", "macbook", "desktopcomputer", "display",
            "appletv", "homepod", "homepodmini", "airplayaudio", "bolt.horizontal",
            "tv", "speaker.wave.2", "hifispeaker",
        ].map { .systemSymbol($0) }
        return images
    }

    @Test("every reachable icon renders at one shared size")
    func allIconsShareOneSize() throws {
        let canonical = try #require(MenuBarIconImage.levels(output: .level(1), input: nil).nsImage()).size
        for image in reachableImages {
            let rendered = try #require(image.nsImage(), "\(image) produced no NSImage")
            #expect(rendered.size == canonical, "\(image) is \(rendered.size), canonical is \(canonical)")
        }
    }

    @Test("Neo + Device has one width for every device symbol")
    func neoDeviceSharesOneSize() throws {
        let expected = MenuBarIconImage.neoDeviceCanvasSize
        #expect(expected.height == MenuBarIconImage.canvasSize.height)
        for symbol in MenuBarIconImageSizeTests.deviceSymbols {
            let rendered = try #require(MenuBarIconImage.neoDevice(symbol: symbol).nsImage(), "\(symbol)")
            #expect(rendered.size == expected, "\(symbol) is \(rendered.size)")
        }
    }

    @Test("The settings preview of Neo + Device has the same margin on both sides; the menu bar icon keeps its width")
    func neoDevicePreviewIsBalanced() throws {
        let symbol = MenuBarIconStyle.defaultDeviceSymbol
        let source = try #require(NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(MenuBarIconImage.symbolConfiguration))
        let preview = try #require(MenuBarIconImage.neoDeviceImage(symbol: symbol, fitted: true, accessibilityDescription: ""))
        let rightMargin = preview.size.width - MenuBarIconImage.neoDeviceSlotX - source.size.width
        #expect(rightMargin == MenuBarIconImage.neoDeviceTileX)
        #expect(preview.size.width < MenuBarIconImage.neoDeviceCanvasSize.width)
        #expect(try #require(MenuBarIconImage.neoDevice(symbol: symbol).nsImage()).size == MenuBarIconImage.neoDeviceCanvasSize)
    }

    static var deviceSymbols: [String] {
        DeviceIconCatalog.categories.flatMap(\.entries).map(\.symbol) + [
            "macstudio.fill", "macmini.fill", "macbook", "desktopcomputer", "display",
            "appletv", "homepod", "homepodmini", "airplayaudio", "bolt.horizontal",
            "tv", "speaker.wave.2", "hifispeaker",
        ]
    }

    @Test("shared size never downscales the widest speaker symbol")
    func sharedSizeCoversNaturalSymbolSize() throws {
        let shared = try #require(MenuBarIconImage.levels(output: .level(1), input: nil).nsImage()).size
        let natural = try #require(NSImage(systemSymbolName: "speaker.wave.3.fill", accessibilityDescription: nil)).size
        #expect(shared.width >= natural.width)
        #expect(shared.height >= natural.height)
    }

    @Test("output and input together share one wider size, whatever their levels")
    func pairSharesOneSize() throws {
        for glyph in [MenuBarOutputGlyph.speaker, .neo, .neoWaves] {
            let canonical = MenuBarIconImage.levelsCanvasSize(output: true, input: true, glyph: glyph)
            #expect(canonical.width > MenuBarIconImage.canvasSize.width)
            #expect(canonical.height == MenuBarIconImage.canvasSize.height)
            let readings: [MenuBarLevel] = [.muted, .level(0), .level(0.4), .level(1)]
            for output in readings {
                for input in readings {
                    let rendered = try #require(MenuBarIconImage.levels(output: output, input: input, glyph: glyph).nsImage())
                    #expect(rendered.size == canonical, "\(glyph) \(output) / \(input) is \(rendered.size)")
                }
            }
        }
    }

    @Test("the slots cover the natural size of their widest glyphs")
    func slotsCoverNaturalSizes() throws {
        func size(_ name: String) throws -> NSSize {
            try #require(NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(MenuBarIconImage.symbolConfiguration)).size
        }
        for name in ["speaker.wave.3.fill", "speaker.slash.fill"] {
            let natural = try size(name)
            #expect(natural.width <= MenuBarIconImage.speakerSlotWidth, "\(name)")
            #expect(natural.height <= MenuBarIconImage.canvasSize.height, "\(name)")
        }
        for name in ["mic.and.signal.meter.fill", "mic.slash.fill"] {
            let natural = try size(name)
            #expect(natural.width <= MenuBarIconImage.microphoneSlotWidth, "\(name)")
            #expect(natural.height <= MenuBarIconImage.canvasSize.height, "\(name)")
        }
    }

    @Test("a slot keeps its laid-out size and grows only for a glyph that is larger")
    func slotsGrowWithTheirGlyphs() {
        #expect(MenuBarIconImage.fitted(minimum: 24, natural: [24, 15]) == 24)
        #expect(MenuBarIconImage.fitted(minimum: 24, natural: [20]) == 24)
        #expect(MenuBarIconImage.fitted(minimum: 24, natural: [25, 15]) == 25)
        #expect(MenuBarIconImage.fitted(minimum: 18, natural: [18.5]) == 19)
        // A symbol the system does not have leaves the laid-out size.
        #expect(MenuBarIconImage.fitted(minimum: 19, natural: []) == 19)
    }

    @Test("symbols sit on the menu bar's baseline: the alignment rect is centred, not the image")
    func baselineOrigin() throws {
        let image = try #require(NSImage(systemSymbolName: "speaker.wave.3.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(MenuBarIconImage.symbolConfiguration))
        let originY = MenuBarIconImage.baselineOriginY(for: image, canvasHeight: 18)
        #expect(abs(originY + image.alignmentRect.midY - 9) < 1e-9)
        let scaled = MenuBarIconImage.baselineOriginY(for: image, scale: 0.5, canvasHeight: 18)
        #expect(abs(scaled + image.alignmentRect.midY * 0.5 - 9) < 1e-9)
    }

    @Test("a level lights whole steps and fades the next one in")
    func litLayers() {
        #expect(MenuBarIconImage.litLayers(level: 0, steps: 3) == (0, 0))
        #expect(MenuBarIconImage.litLayers(level: 1, steps: 3) == (3, 0))
        let half = MenuBarIconImage.litLayers(level: 0.5, steps: 3)
        #expect(half.lit == 1)
        #expect(abs(half.next - 0.5) < 1e-9)
        let quarter = MenuBarIconImage.litLayers(level: 0.25, steps: 4)
        #expect(quarter.lit == 1)
        #expect(quarter.next == 0)
        #expect(MenuBarIconImage.litLayers(level: .nan, steps: 3) == (0, 0))
        #expect(MenuBarIconImage.litLayers(level: 7, steps: 3) == (3, 0))
    }

    @Test("the variable value for a step count lies inside that step")
    func variableValues() {
        #expect(MenuBarIconImage.variableValue(lit: 0, of: 3) == 0)
        #expect(abs(MenuBarIconImage.variableValue(lit: 1, of: 3) - 1.0 / 6.0) < 1e-9)
        #expect(abs(MenuBarIconImage.variableValue(lit: 3, of: 3) - 5.0 / 6.0) < 1e-9)
        #expect(abs(MenuBarIconImage.variableValue(lit: 4, of: 4) - 0.875) < 1e-9)
    }

    @Test("template rendering and accessibility description survive")
    func templateAndAccessibilitySurvive() throws {
        for image in [MenuBarIconImage.systemSymbol("speaker.fill"), .neo, .levels(output: .level(0.5), input: .muted)] {
            let rendered = try #require(image.nsImage())
            #expect(rendered.isTemplate, "\(image) lost template rendering")
            #expect(rendered.accessibilityDescription == "FineTune Neo", "\(image) lost accessibility description")
        }
    }
}

@Suite("MenuBarIconImage — pixel alignment")
@MainActor
struct MenuBarIconImagePixelAlignmentTests {

    @Test("Half points snap to whole pixels on a 1x screen")
    func roundsOnOneX() {
        let p = MenuBarIconImage.pixelAligned(NSPoint(x: 1.5, y: 1.5), deviceTransform: .identity)
        #expect(p == NSPoint(x: 2, y: 2))
    }

    @Test("Half points are whole pixels on a 2x screen and stay as they are")
    func keepsHalfPointsOnTwoX() {
        let twoX = CGAffineTransform(scaleX: 2, y: 2)
        #expect(MenuBarIconImage.pixelAligned(NSPoint(x: 1.5, y: 0.5), deviceTransform: twoX) == NSPoint(x: 1.5, y: 0.5))
        #expect(MenuBarIconImage.pixelAligned(NSPoint(x: 1.3, y: 0.2), deviceTransform: twoX) == NSPoint(x: 1.5, y: 0))
    }

    @Test("An image placed half a pixel off the grid keeps its half-point glyph where it is")
    func roundsInDeviceSpace() {
        // The menu bar put the image at y + 0.5 on a 1x screen: 1.5 in the image is 2 on the
        // screen, already a whole pixel, so nothing moves.
        let offset = CGAffineTransform(translationX: 0, y: 0.5)
        #expect(MenuBarIconImage.pixelAligned(NSPoint(x: 1.5, y: 1.5), deviceTransform: offset) == NSPoint(x: 2, y: 1.5))
    }

    @Test("A broken transform leaves the point alone")
    func ignoresBadTransform() {
        let p = NSPoint(x: 1.5, y: 1.5)
        let zero = CGAffineTransform(scaleX: 0, y: 0)
        #expect(MenuBarIconImage.pixelAligned(p, deviceTransform: zero) == p)
    }

    @Test("The Neo glyph uses its 1x radii only on 1x screens")
    func neoGeometryPerScale() {
        #expect(NeoGlyph.geometry(deviceScale: 1) == NeoGlyph.onePixelGeometry)
        #expect(NeoGlyph.geometry(deviceScale: 2) == NeoGlyph.geometry)
        #expect(NeoGlyph.geometry(deviceScale: 3) == NeoGlyph.geometry)
    }

    @Test("Muted on a 1x screen, the Neo tile has a plain hole; on 2x the ring stays")
    func neoMutedHoleOnlyAtOneX() throws {
        #expect(NeoGlyph.onePixelGeometry.mutedHole == 4.5)
        #expect(NeoGlyph.geometry.mutedHole == nil)
        let size = NSSize(width: 13, height: 13)
        // On the ring, in the quarter the slash and its gap do not cross.
        let point = CGPoint(x: 6.5 + 2.2, y: 6.5 + 2.2)
        func alpha(scale: Int, look: NeoGlyph.Look) throws -> Double {
            let data = try #require(pixels({
                guard let context = NSGraphicsContext.current?.cgContext else { return }
                NeoGlyph.draw(in: context, at: .zero, geometry: NeoGlyph.geometry(deviceScale: CGFloat(scale)), look: look)
            }, size: size, scale: scale))
            let height = Int(size.height) * scale
            let x = Int(point.x * CGFloat(scale)), y = height - 1 - Int(point.y * CGFloat(scale))
            return Double(data[y * (data.count / height) + x * 4 + 3]) / 255
        }
        // The ring's inner edge crosses the sampled pixel on 1x.
        #expect(try alpha(scale: 1, look: .plain) > 0.6)
        #expect(try alpha(scale: 1, look: .muted) < 0.05)
        #expect(try alpha(scale: 2, look: .muted) > 0.6)
    }

    /// Alpha of each pixel in the bitmap row through the Neo tile's centre.
    private func neoCentreRow(scale: Int) throws -> [Double] {
        let canvas = MenuBarIconImage.canvasSize
        let icon = try #require(MenuBarIconImage.neo.nsImage())
        let width = Int(canvas.width) * scale, height = Int(canvas.height) * scale
        let data = try #require(pixels({ icon.draw(in: NSRect(origin: .zero, size: canvas)) }, size: canvas, scale: scale))
        let bytesPerRow = data.count / height
        func alpha(_ x: Int, _ y: Int) -> Double { Double(data[y * bytesPerRow + x * 4 + 3]) / 255 }
        // The tile's top edge is a whole pixel row, so its first inked row is the tile's top.
        let top = try #require((0..<height).first { y in (0..<width).contains { alpha($0, y) > 0.5 } })
        let row = top + Int(NeoGlyph.side) * scale / 2
        return (0..<width).map { alpha($0, row) }
    }

    @Test("On a 1x screen every edge of the Neo glyph across its centre falls on a pixel edge")
    func neoIsCrispAtOneX() throws {
        let row = try neoCentreRow(scale: 1)
        // A circle meets the row at a pixel edge; its curve leaves a few percent in the pixel next to it.
        for (x, alpha) in row.enumerated() {
            #expect(alpha < 0.12 || alpha > 0.88, "pixel \(x) is \(alpha)")
        }
        #expect(row.filter { $0 > 0.88 }.count == 9, "rim, ring and cap: \(row)")
    }

    @Test("On a 2x screen the Neo tile's sides fall on pixel edges")
    func neoTileIsCrispAtTwoX() throws {
        let row = try neoCentreRow(scale: 2)
        let first = try #require(row.firstIndex { $0 > 0.01 })
        let last = try #require(row.lastIndex { $0 > 0.01 })
        #expect(row[first] > 0.99 && row[last] > 0.99)
        #expect(last - first + 1 == Int(NeoGlyph.side * 2))
    }

    @Test("The Neo waves fit the speaker slot")
    func wavesFitTheSlot() {
        let margin = (MenuBarIconImage.speakerSlotWidth - NeoGlyph.wavesReach) / 2
        #expect(NeoGlyph.wavesTileX(slotWidth: MenuBarIconImage.speakerSlotWidth) == margin)
        // Moving the tile onto whole pixels shifts it by up to half a point on a 1x screen.
        #expect(margin >= 0.5)
    }

    /// Images with the Neo glyph in the shape they reach the status bar, each with the same
    /// glyph drawn into a wider image where nothing can be cut off.
    private var neoImagesAndUnclipped: [(MenuBarIconImage, NSImage)] {
        let slot = MenuBarIconImage.speakerSlotWidth
        let wavesX = NeoGlyph.wavesTileX(slotWidth: slot)
        let ringsX = (slot - NeoGlyph.side) / 2
        func wide(_ tileX: CGFloat, _ look: NeoGlyph.Look, waves: Int? = nil) -> NSImage {
            MenuBarIconImage.neoImage(width: slot + 6, tileX: tileX + 3, look: look, litWaves: waves)
        }
        return [
            (.neoWaves, wide(wavesX, .plain, waves: 3)),
            (.levels(output: .level(1), input: nil, glyph: .neoWaves), wide(wavesX, .plain, waves: 3)),
            (.levels(output: .muted, input: nil, glyph: .neoWaves), wide(wavesX, .muted)),
            (.neo, wide(ringsX, .plain)),
            (.levels(output: .level(1), input: nil, glyph: .neo), wide(ringsX, .rings(lit: 2))),
            (.levels(output: .muted, input: nil, glyph: .neo), wide(ringsX, .muted)),
        ]
    }

    @Test("Nothing of the Neo glyphs is cut off on 1x or 2x screens, on whole or half points",
          arguments: [1, 2], [0, 0.5])
    func neoNothingCutOff(scale: Int, offset: CGFloat) throws {
        let size = NSSize(width: 40, height: 24)
        for (image, unclipped) in neoImagesAndUnclipped {
            let icon = try #require(image.nsImage())
            let origin = NSPoint(x: 5 + offset, y: 3 + offset)
            let drawn = try #require(pixels({ icon.draw(in: NSRect(origin: origin, size: icon.size)) }, size: size, scale: scale))
            let reference = try #require(pixels({
                unclipped.draw(in: NSRect(origin: NSPoint(x: origin.x - 3, y: origin.y), size: unclipped.size))
            }, size: size, scale: scale))
            #expect(inkTotal(drawn) > 0)
            #expect(abs(inkTotal(drawn) - inkTotal(reference)) < 0.05, "\(image) at \(scale)x, offset \(offset)")
        }
    }

    @Test("The Neo tile stays on the same pixels when mute toggles", arguments: [1, 2], [0, 0.5])
    func neoTileStaysWhenMuting(scale: Int, offset: CGFloat) throws {
        let size = NSSize(width: 40, height: 24)
        for glyph in [MenuBarOutputGlyph.neo, .neoWaves] {
            func box(_ level: MenuBarLevel) throws -> [Int] {
                let icon = try #require(MenuBarIconImage.levels(output: level, input: nil, glyph: glyph).nsImage())
                let data = try #require(pixels({
                    icon.draw(in: NSRect(origin: NSPoint(x: 5 + offset, y: 3 + offset), size: icon.size))
                }, size: size, scale: scale))
                return try tileBox(data, size: size, scale: scale)
            }
            let muted = try box(.muted)
            let playing = try box(.level(1))
            #expect(muted == playing, "\(glyph): \(muted) vs \(playing)")
        }
    }

    @Test("Nothing of Neo + Device is cut off, for any device, on 1x or 2x screens, on whole or half points",
          arguments: [1, 2], [0, 0.5])
    func neoDeviceNothingCutOff(scale: Int, offset: CGFloat) throws {
        let size = NSSize(width: 60, height: 24)
        let origin = NSPoint(x: 5 + offset, y: 3 + offset)
        let slot = MenuBarIconImage.canvasSize
        let tile = MenuBarIconImage.neoImage(width: MenuBarIconImage.neoDeviceSlotX, tileX: MenuBarIconImage.neoDeviceTileX, look: .plain)
        for symbol in MenuBarIconImageSizeTests.deviceSymbols {
            let icon = try #require(MenuBarIconImage.neoDevice(symbol: symbol).nsImage())
            let source = try #require(NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(MenuBarIconImage.symbolConfiguration))
            let drawn = try #require(pixels({ icon.draw(in: NSRect(origin: origin, size: icon.size)) }, size: size, scale: scale))
            // Tile and device drawn where the icon puts them, without its bounds to clip them.
            let reference = try #require(pixels({
                tile.draw(in: NSRect(origin: origin, size: tile.size))
                let scaleDown = min(1, slot.width / source.size.width, slot.height / source.size.height)
                let height = source.size.height * scaleDown
                let baseline = MenuBarIconImage.baselineOriginY(for: source, scale: scaleDown, canvasHeight: slot.height)
                let place = NSPoint(
                    x: origin.x + MenuBarIconImage.neoDeviceSlotX,
                    y: origin.y + min(max(baseline, 0), slot.height - height)
                )
                let aligned = MenuBarIconImage.pixelAligned(place, deviceTransform: MenuBarIconImage.currentDeviceTransform())
                source.draw(in: NSRect(origin: aligned, size: NSSize(width: source.size.width * scaleDown, height: source.size.height * scaleDown)))
            }, size: size, scale: scale))
            #expect(abs(inkTotal(drawn) - inkTotal(reference)) < 0.05, "\(symbol) at \(scale)x, offset \(offset)")
        }
    }

    private func inkTotal(_ data: Data) -> Double {
        stride(from: 3, to: data.count, by: 4).reduce(0) { $0 + Double(data[$1]) / 255 }
    }

    /// Leftmost column with ink, and the top and bottom rows with ink in the tile's width
    /// from there: the outer wave reaches above and below the tile.
    private func tileBox(_ data: Data, size: NSSize, scale: Int) throws -> [Int] {
        let width = Int(size.width) * scale, height = Int(size.height) * scale
        let bytesPerRow = data.count / height
        func inked(_ x: Int, _ y: Int) -> Bool { data[y * bytesPerRow + x * 4 + 3] > 8 }
        let left = try #require((0..<width).first { x in (0..<height).contains { inked(x, $0) } })
        let tile = left..<(left + Int(NeoGlyph.side) * scale)
        let rows = (0..<height).filter { y in tile.contains { inked($0, y) } }
        return [left, try #require(rows.first), try #require(rows.last)]
    }

    /// Draws an image into a bitmap with the given pixels per point and returns its bytes.
    private func pixels(_ draw: () -> Void, size: NSSize, scale: Int) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return rep.bitmapData.map { Data(bytes: $0, count: rep.bytesPerRow * rep.pixelsHigh) }
    }

    @Test("On a 1x screen the AirPods Pro icon is drawn on whole pixels")
    func airPodsIconIsCrispAtOneX() throws {
        let canvas = MenuBarIconImage.canvasSize
        let icon = try #require(MenuBarIconImage.systemSymbol("airpodspro").nsImage())
        let source = try #require(
            NSImage(systemSymbolName: "airpodspro", accessibilityDescription: nil)?
                .withSymbolConfiguration(MenuBarIconImage.symbolConfiguration)
        )
        // Where centring puts it, before rounding (1.5, 1.5 on macOS 27).
        let centred = NSPoint(
            x: (canvas.width - source.size.width) / 2,
            y: MenuBarIconImage.baselineOriginY(for: source, canvasHeight: canvas.height)
        )

        let drawn = pixels({ icon.draw(in: NSRect(origin: .zero, size: canvas)) }, size: canvas, scale: 1)
        let expected = pixels({
            // The bitmap's own device transform, as the icon's drawing handler sees it.
            let device = MenuBarIconImage.currentDeviceTransform()
            let snapped = MenuBarIconImage.pixelAligned(centred, deviceTransform: device).applying(device)
            #expect(snapped.x == snapped.x.rounded() && snapped.y == snapped.y.rounded())
            source.draw(in: NSRect(origin: MenuBarIconImage.pixelAligned(centred, deviceTransform: device), size: source.size))
        }, size: canvas, scale: 1)
        #expect(drawn != nil && drawn == expected)
    }
}
