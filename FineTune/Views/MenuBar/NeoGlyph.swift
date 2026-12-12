// FineTune/Views/MenuBar/NeoGlyph.swift
// The app icon's speaker seen from the front, drawn as a menu bar glyph: a tile with the
// surround and the gap around the dust cap cut out.

import AppKit
import SwiftUI

nonisolated enum NeoGlyph {
    /// Side of the tile at the menu bar's 14 pt medium: the size of `app.fill` there.
    static let side: CGFloat = 13
    /// Opacity of a step that is not lit, as in the system's variable symbols.
    static let unlitAlpha: CGFloat = 0.3

    struct Geometry: Equatable {
        let hole: CGFloat
        let ringOuter: CGFloat
        let ringInner: CGFloat
        let cap: CGFloat
        /// When set, a muted glyph is the tile with this hole alone: on 1x the slash and its
        /// gap across ring and cap leave a grid of pixels.
        var mutedHole: CGFloat? = nil
    }

    /// Rim and ring are 1.5 pt wide, like the strokes of `speaker.wave.3.fill`.
    static let geometry = Geometry(hole: 5, ringOuter: 3.85, ringInner: 2.35, cap: 1.45)
    /// On a 1x screen the centre is a pixel centre, so radii ending on half points put every
    /// edge on a pixel edge. With the 2x radii the 1 pt gaps smear into grey.
    static let onePixelGeometry = Geometry(hole: 5.5, ringOuter: 4.5, ringInner: 2.5, cap: 1.5, mutedHole: 4.5)

    static func geometry(deviceScale: CGFloat) -> Geometry {
        deviceScale < 1.5 ? onePixelGeometry : geometry
    }

    /// How much of the glyph is lit, and whether it is crossed out.
    struct Look: Equatable {
        var ringAlpha: CGFloat = 1
        var capAlpha: CGFloat = 1
        var muted = false

        static let plain = Look()
        static let muted = Look(muted: true)

        /// The ring and cap as two level steps: the cap lights first.
        static func rings(lit: Int) -> Look {
            Look(ringAlpha: lit >= 2 ? 1 : NeoGlyph.unlitAlpha, capAlpha: lit >= 1 ? 1 : NeoGlyph.unlitAlpha)
        }
    }

    private static let strokeWidth: CGFloat = 1.5

    /// Fills the glyph in black with the tile's lower left corner at `origin`.
    static func draw(in context: CGContext, at origin: CGPoint, geometry: Geometry, look: Look = .plain) {
        let centre = CGPoint(x: origin.x + side / 2, y: origin.y + side / 2)
        func circle(_ radius: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
        }
        func fill(_ parts: [CGPath], alpha: CGFloat) {
            let path = CGMutablePath()
            parts.forEach { path.addPath($0) }
            context.setFillColor(NSColor(white: 0, alpha: alpha).cgColor)
            context.addPath(path)
            context.fillPath(using: .evenOdd)
        }
        let tile = RoundedRectangle(cornerRadius: 0.155 * side, style: .continuous)
            .path(in: CGRect(origin: origin, size: CGSize(width: side, height: side))).cgPath

        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        if look.muted, let mutedHole = geometry.mutedHole {
            fill([tile, circle(mutedHole)], alpha: 1)
        } else {
            fill([tile, circle(geometry.hole)], alpha: 1)
            fill([circle(geometry.ringOuter), circle(geometry.ringInner)], alpha: look.ringAlpha)
            fill([circle(geometry.cap)], alpha: look.capAlpha)
        }
        if look.muted {
            // The slash runs corner to corner and its round ends stop at the tile's sides:
            // the tile stays where it is when mute toggles, and nothing reaches past it.
            let inset = strokeWidth / 2
            let start = CGPoint(x: origin.x + inset, y: origin.y + side - inset)
            let end = CGPoint(x: origin.x + side - inset, y: origin.y + inset)
            let slash = CGMutablePath()
            slash.move(to: start)
            slash.addLine(to: end)
            // The gap runs on through the corners, as in the system's slashed symbols.
            let reach: CGFloat = 3
            let gap = CGMutablePath()
            gap.move(to: CGPoint(x: start.x - reach, y: start.y + reach))
            gap.addLine(to: CGPoint(x: end.x + reach, y: end.y - reach))
            context.setBlendMode(.clear)
            context.addPath(gap.copy(strokingWithWidth: strokeWidth + 2 * 1.1, lineCap: .butt, lineJoin: .miter, miterLimit: 1))
            context.fillPath()
            context.setBlendMode(.normal)
            fill([slash.copy(strokingWithWidth: strokeWidth, lineCap: .round, lineJoin: .round, miterLimit: 1)], alpha: 1)
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }

    // MARK: Waves

    /// Radii and centre-line half angles of the three waves of `speaker.wave.3.fill`,
    /// measured on macOS 27 and drawn here so the waves do not depend on the system's symbol.
    static let waveRadii: [CGFloat] = [6.5, 9.85, 12.9]
    private static let waveHalfAngles: [CGFloat] = [21, 25.5, 28]
    /// Between the tile and the first wave, on the centre line.
    private static let waveGap: CGFloat = 2

    /// Right edge of the outer wave, from the tile's left edge.
    static var wavesReach: CGFloat {
        side + waveGap + strokeWidth + waveRadii[2] - waveRadii[0]
    }

    /// Tile position in the Neo Waves slot. Tile and waves leave about half a point on
    /// either side, so moving them onto whole pixels never pushes them out of the slot.
    static func wavesTileX(slotWidth: CGFloat) -> CGFloat {
        (slotWidth - wavesReach) / 2
    }

    /// Draws the waves to the right of a tile at `origin`; `lit` waves are fully opaque.
    static func drawWaves(in context: CGContext, tileOrigin origin: CGPoint, lit: Int) {
        let centre = CGPoint(x: origin.x + side + waveGap + strokeWidth / 2 - waveRadii[0], y: origin.y + side / 2)
        context.saveGState()
        for (index, radius) in waveRadii.enumerated() {
            let angle = waveHalfAngles[index] * .pi / 180
            let arc = CGMutablePath()
            arc.addArc(center: centre, radius: radius, startAngle: -angle, endAngle: angle, clockwise: false)
            context.setFillColor(NSColor(white: 0, alpha: index < lit ? 1 : unlitAlpha).cgColor)
            context.addPath(arc.copy(strokingWithWidth: strokeWidth, lineCap: .round, lineJoin: .round, miterLimit: 1))
            context.fillPath()
        }
        context.restoreGState()
    }
}
