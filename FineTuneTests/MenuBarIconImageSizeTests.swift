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
        images += MenuBarIconStyle.allCases.map {
            MenuBarIconState.baseline(style: $0, volume: 0.5, muted: false).image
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

    @Test("shared size never downscales the widest speaker symbol")
    func sharedSizeCoversNaturalSymbolSize() throws {
        let shared = try #require(MenuBarIconImage.levels(output: .level(1), input: nil).nsImage()).size
        let natural = try #require(NSImage(systemSymbolName: "speaker.wave.3.fill", accessibilityDescription: nil)).size
        #expect(shared.width >= natural.width)
        #expect(shared.height >= natural.height)
    }

    @Test("output and input together share one wider size, whatever their levels")
    func pairSharesOneSize() throws {
        let canonical = MenuBarIconImage.levelsCanvasSize(output: true, input: true)
        #expect(canonical.width > MenuBarIconImage.canvasSize.width)
        #expect(canonical.height == MenuBarIconImage.canvasSize.height)
        let readings: [MenuBarLevel] = [.muted, .level(0), .level(0.4), .level(1)]
        for output in readings {
            for input in readings {
                let rendered = try #require(MenuBarIconImage.levels(output: output, input: input).nsImage())
                #expect(rendered.size == canonical, "\(output) / \(input) is \(rendered.size)")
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
