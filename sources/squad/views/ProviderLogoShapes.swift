import SwiftUI
import SquadCore

/// Crisp 8-ray starburst emblem inspired by Claude's logo.
struct ClaudeStarburstShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerR = min(rect.width, rect.height) * 0.48
        let innerR = outerR * 0.30
        let rays = 8
        var path = Path()

        for i in 0..<(rays * 2) {
            let angle = (Double(i) * .pi / Double(rays)) - (.pi / 2.0)
            let radius = (i % 2 == 0) ? outerR : innerR
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}

/// Crisp 4-point sparkle emblem inspired by Gemini's logo.
struct GeminiSparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.48
        let ctrl = r * 0.16

        var path = Path()
        path.move(to: CGPoint(x: cx, y: cy - r))
        path.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + ctrl, y: cy - ctrl))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx + ctrl, y: cy + ctrl))
        path.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - ctrl, y: cy + ctrl))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx - ctrl, y: cy - ctrl))
        path.closeSubpath()
        return path
    }
}

/// Stylized orbital delta / A emblem for Antigravity (self-contained vector, works on all macOS versions).
struct AntigravityLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()

        // Outer delta arch
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.08))
        path.addLine(to: CGPoint(x: rect.maxX - w * 0.10, y: rect.maxY - h * 0.12))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.midY + h * 0.08),
            control: CGPoint(x: rect.maxX - w * 0.24, y: rect.midY + h * 0.20)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.10, y: rect.maxY - h * 0.12),
            control: CGPoint(x: rect.minX + w * 0.24, y: rect.midY + h * 0.20)
        )
        path.closeSubpath()
        return path
    }
}

struct ProviderLogoView: View {
    let provider: ProviderKind
    var authMode: AuthMode = .subscriptionCLI
    var size: CGFloat = 14
    var tint: Color

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            switch provider {
            case .claude:
                ClaudeStarburstShape()
                    .fill(tint)
                    .frame(width: size, height: size)
            case .gemini:
                GeminiSparkShape()
                    .fill(tint)
                    .frame(width: size, height: size)
            case .antigravity:
                AntigravityLogoShape()
                    .fill(tint)
                    .frame(width: size, height: size)
            case .custom:
                Image(systemName: "terminal.fill")
                    .font(.system(size: size * 0.82, weight: .semibold))
                    .foregroundColor(tint)
                    .frame(width: size, height: size)
            }

            if authMode == .apiKey {
                Image(systemName: "key.fill")
                    .font(.system(size: max(6.5, size * 0.45), weight: .bold))
                    .foregroundColor(.white)
                    .padding(1.5)
                    .background(Circle().fill(tint))
                    .offset(x: 3, y: 3)
            }
        }
    }
}
