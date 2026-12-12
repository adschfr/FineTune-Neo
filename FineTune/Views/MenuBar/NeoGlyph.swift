// FineTune/Views/MenuBar/NeoGlyph.swift
// The app icon's speaker seen from the front, drawn as a menu bar glyph: a tile with the
// surround and the gap around the dust cap cut out.

import AppKit
import SwiftUI

nonisolated enum NeoGlyph {
    /// Side of the tile at the menu bar's 14 pt medium: the size of `app.fill` there.
    static let side: CGFloat = 13

    struct Geometry: Equatable {
        let hole: CGFloat
        let ringOuter: CGFloat
        let ringInner: CGFloat
        let cap: CGFloat
    }

    /// Rim and ring are 1.5 pt wide, like the strokes of `speaker.wave.3.fill`.
    static let geometry = Geometry(hole: 5, ringOuter: 3.85, ringInner: 2.35, cap: 1.45)
    /// On a 1x screen the centre is a pixel centre, so radii ending on half points put every
    /// edge on a pixel edge. With the 2x radii the 1 pt gaps smear into grey.
    static let onePixelGeometry = Geometry(hole: 5.5, ringOuter: 4.5, ringInner: 2.5, cap: 1.5)

    static func geometry(deviceScale: CGFloat) -> Geometry {
        deviceScale < 1.5 ? onePixelGeometry : geometry
    }

    /// Fills the glyph in black with the tile's lower left corner at `origin`.
    static func draw(in context: CGContext, at origin: CGPoint, geometry: Geometry) {
        let centre = CGPoint(x: origin.x + side / 2, y: origin.y + side / 2)
        func circle(_ radius: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
        }
        let tile = RoundedRectangle(cornerRadius: 0.155 * side, style: .continuous)
            .path(in: CGRect(origin: origin, size: CGSize(width: side, height: side))).cgPath

        context.saveGState()
        context.setFillColor(NSColor.black.cgColor)
        for parts in [[tile, circle(geometry.hole)], [circle(geometry.ringOuter), circle(geometry.ringInner)]] {
            let path = CGMutablePath()
            parts.forEach { path.addPath($0) }
            context.addPath(path)
            context.fillPath(using: .evenOdd)
        }
        context.addPath(circle(geometry.cap))
        context.fillPath()
        context.restoreGState()
    }
}
