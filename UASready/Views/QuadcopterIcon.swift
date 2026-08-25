//
//  QuadcopterIcon.swift
//  UASready
//
//  Custom top-down quadcopter glyph (no SF Symbol exists for this view angle).
//  Renders as a single filled path, so it tints via foregroundStyle like a symbol.
//

import SwiftUI

/// Top-down quadcopter silhouette: four rotor discs, X-frame arms, center hull.
struct QuadcopterTopShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let ox = rect.midX - s / 2
        let oy = rect.midY - s / 2

        var path = Path()

        // Four rotor discs at the diagonal corners
        let rotorRadius = 0.17 * s
        let rotorCenters: [(CGFloat, CGFloat)] = [(0.22, 0.22), (0.78, 0.22), (0.22, 0.78), (0.78, 0.78)]
        for (cx, cy) in rotorCenters {
            let center = CGPoint(x: ox + cx * s, y: oy + cy * s)
            path.addEllipse(in: CGRect(
                x: center.x - rotorRadius, y: center.y - rotorRadius,
                width: rotorRadius * 2, height: rotorRadius * 2))
        }

        // X-frame arms connecting opposite rotors through the center
        let armLength = 0.792 * s // diagonal distance between opposite rotor centers
        let armWidth = 0.10 * s
        let armRect = CGRect(x: -armLength / 2, y: -armWidth / 2, width: armLength, height: armWidth)
        for angle in [CGFloat.pi / 4, -CGFloat.pi / 4] {
            let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle)
            path.addPath(Path(roundedRect: armRect, cornerRadius: armWidth / 2).applying(transform))
        }

        // Center hull
        let hullRadius = 0.18 * s
        path.addEllipse(in: CGRect(
            x: rect.midX - hullRadius, y: rect.midY - hullRadius,
            width: hullRadius * 2, height: hullRadius * 2))

        return path
    }
}

/// Category icon that uses the custom quadcopter glyph for Aircraft Operational
/// Envelope and the standard SF Symbol for every other category.
struct CategoryIconView: View {
    let category: AssessmentCategory
    let size: CGFloat

    var body: some View {
        if category == .aircraftLimits {
            QuadcopterTopShape()
                .frame(width: size, height: size)
        } else {
            Image(systemName: category.systemImage)
                .font(.system(size: size))
        }
    }
}

#Preview {
    HStack(spacing: 20) {
        QuadcopterTopShape().frame(width: 16, height: 16)
        QuadcopterTopShape().frame(width: 28, height: 28).foregroundStyle(.blue)
        QuadcopterTopShape().frame(width: 44, height: 44).foregroundStyle(.orange)
        QuadcopterTopShape().frame(width: 64, height: 64).foregroundStyle(.green)
    }
    .padding()
}
