//
//  DemoStreamScene.swift
//  MoonArc for macOS
//
//  The abstract demo scene shown by the demo stream and the connecting
//  screen: a dark blue-gray field with a perspective grid, slow concentric
//  rings, a crescent mark and a quiet equalizer. Drawn with Canvas.
//

import SwiftUI

struct DemoStreamScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()

    var body: some View {
        Group {
            if reduceMotion {
                Canvas { context, size in
                    DemoSceneRenderer.draw(context: &context, size: size, t: 14.0)
                }
            } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSince(startDate) + 14.0
                    Canvas { context, size in
                        DemoSceneRenderer.draw(context: &context, size: size, t: t)
                    }
                }
            }
        }
        .background(Color(hex: 0x0C0F14))
        .accessibilityLabel(Text("MoonArc demo stream"))
    }
}

enum DemoSceneRenderer {
    private static func hash01(_ n: Int) -> Double {
        let x = sin(Double(n) * 127.1 + 311.7) * 43758.5453
        return x - floor(x)
    }

    static func draw(context: inout GraphicsContext, size: CGSize, t: Double) {
        let W = Double(size.width)
        let H = Double(size.height)
        guard W > 2, H > 2 else { return }
        let full = Path(CGRect(origin: .zero, size: size))

        // 1. Background: deep blue-gray gradient
        context.fill(full, with: .linearGradient(
            Gradient(colors: [Color(hex: 0x0B0E13), Color(hex: 0x111826), Color(hex: 0x0A0D12)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: H)))

        // 2. Soft blue glow behind the mark
        let center = CGPoint(x: W * 0.70, y: H * 0.36)
        let glowR = max(W, H) * 0.55
        context.fill(Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
                     with: .radialGradient(Gradient(colors: [Color(hex: 0x1E4C9A).opacity(0.42), Color(hex: 0x1E4C9A).opacity(0.0)]),
                                           center: center, startRadius: 0, endRadius: glowR))

        // 3. Perspective grid on the lower half
        let horizon = H * 0.52
        let vpx = W * 0.5
        var grid = Path()
        for i in -12...12 {
            let xBottom = vpx + Double(i) * W * 0.085
            grid.move(to: CGPoint(x: vpx + (xBottom - vpx) * 0.06, y: horizon))
            grid.addLine(to: CGPoint(x: xBottom, y: H))
        }
        for k in 0...14 {
            let f = Double(k) / 14.0
            let y = horizon + (H - horizon) * pow(f, 1.9)
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: W, y: y))
        }
        context.stroke(grid, with: .color(Color.white.opacity(0.055)), lineWidth: 1)

        var horizonLine = Path()
        horizonLine.move(to: CGPoint(x: 0, y: horizon))
        horizonLine.addLine(to: CGPoint(x: W, y: horizon))
        context.stroke(horizonLine,
                       with: .linearGradient(Gradient(colors: [Color.clear, Color(hex: 0x4C8DFF).opacity(0.38), Color.clear]),
                                             startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: W, y: 0)),
                       lineWidth: 1)

        // 4. Slow concentric rings + rotating arcs
        let baseR = min(W, H) * 0.10
        for (i, scale) in [1.0, 1.65, 2.4, 3.3].enumerated() {
            let r = baseR * scale + sin(t * 0.4 + Double(i) * 0.8) * 4.0
            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            let opacity = 0.26 - Double(i) * 0.05 + 0.04 * sin(t * 0.6 + Double(i))
            context.stroke(Path(ellipseIn: rect),
                           with: .color(Color(hex: 0x6FA8FF).opacity(max(0.04, opacity))),
                           lineWidth: i == 0 ? 1.6 : 1.0)
        }
        let arcR = baseR * 2.4
        let angle = t * 0.18
        var arc = Path()
        arc.addArc(center: center, radius: arcR, startAngle: .radians(angle), endAngle: .radians(angle + 0.9), clockwise: false)
        context.stroke(arc, with: .color(Color(hex: 0x4C8DFF).opacity(0.88)), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
        var arc2 = Path()
        arc2.addArc(center: center, radius: arcR, startAngle: .radians(angle + .pi), endAngle: .radians(angle + .pi + 0.45), clockwise: false)
        context.stroke(arc2, with: .color(Color(hex: 0x9CC4FF).opacity(0.55)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))

        let dotAngle = angle + 0.9
        let dot = CGPoint(x: center.x + cos(dotAngle) * arcR, y: center.y + sin(dotAngle) * arcR)
        context.fill(Path(ellipseIn: CGRect(x: dot.x - 8, y: dot.y - 8, width: 16, height: 16)),
                     with: .radialGradient(Gradient(colors: [Color(hex: 0x9CC4FF).opacity(0.55), Color.clear]),
                                           center: dot, startRadius: 0, endRadius: 16))
        context.fill(Path(ellipseIn: CGRect(x: dot.x - 3.2, y: dot.y - 3.2, width: 6.4, height: 6.4)),
                     with: .color(Color(hex: 0xC4DAFF)))

        // 5. Crescent mark (even-odd fill)
        let core = baseR * 0.64
        let coreRect = CGRect(x: center.x - core, y: center.y - core, width: core * 2, height: core * 2)
        let cut = core * 0.88
        let cutCenter = CGPoint(x: center.x + core * 0.36, y: center.y - core * 0.30)
        let cutRect = CGRect(x: cutCenter.x - cut, y: cutCenter.y - cut, width: cut * 2, height: cut * 2)
        var crescent = Path(ellipseIn: coreRect)
        crescent.addEllipse(in: cutRect)
        context.fill(crescent,
                     with: .linearGradient(Gradient(colors: [Color(hex: 0xD2E2FF), Color(hex: 0x6C9BF0)]),
                                           startPoint: CGPoint(x: coreRect.minX, y: coreRect.minY),
                                           endPoint: CGPoint(x: coreRect.maxX, y: coreRect.maxY)),
                     style: FillStyle(eoFill: true))

        // 6. Quiet equalizer bars near the bottom
        let barCount = 36
        let barsWidth = W * 0.42
        let barsX0 = W * 0.5 - barsWidth / 2
        let barsBaseY = H * 0.90
        let maxBarH = H * 0.095
        for i in 0..<barCount {
            let f = Double(i) / Double(barCount)
            let env = sin(f * .pi)
            let wob = 0.5 + 0.5 * sin(t * (1.6 + 1.8 * hash01(i + 3)) + Double(i) * 0.7)
            let h = max(2.0, maxBarH * env * (0.22 + 0.78 * wob))
            let unit = barsWidth / Double(barCount)
            let bw = unit * 0.55
            let x = barsX0 + Double(i) * unit
            let rect = CGRect(x: x, y: barsBaseY - h, width: bw, height: h)
            context.fill(Path(roundedRect: rect, cornerRadius: bw / 2),
                         with: .linearGradient(Gradient(colors: [Color(hex: 0x6FA8FF).opacity(0.85), Color(hex: 0x2F6BD6).opacity(0.45)]),
                                               startPoint: CGPoint(x: x, y: barsBaseY - h), endPoint: CGPoint(x: x, y: barsBaseY)))
        }

        // 7. Drifting particles
        for i in 0..<26 {
            let fx = hash01(i * 5 + 7) * W
            let span = H * 0.8
            let y = H * 0.92 - ((hash01(i + 13) * span + t * (3.0 + hash01(i + 29) * 5.0)).truncatingRemainder(dividingBy: span))
            let x = fx + sin(t * 0.35 + Double(i) * 1.1) * W * 0.012
            let r = 1.0 + hash01(i + 47) * 1.6
            let a = 0.18 + 0.30 * (0.5 + 0.5 * sin(t * 0.9 + Double(i) * 1.7))
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(hex: 0xA8C8FF).opacity(a)))
        }

        // 8. Grade: darker bottom for the HUD, vignette on the edges
        context.fill(full, with: .linearGradient(Gradient(colors: [Color.clear, Color.black.opacity(0.40)]),
                                                 startPoint: CGPoint(x: 0, y: H * 0.62), endPoint: CGPoint(x: 0, y: H)))
        context.fill(full, with: .radialGradient(Gradient(colors: [Color.clear, Color.black.opacity(0.44)]),
                                                 center: CGPoint(x: W / 2, y: H / 2),
                                                 startRadius: min(W, H) * 0.38, endRadius: max(W, H) * 0.80))
    }
}
