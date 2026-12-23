import SwiftUI

/// The Kadr logo: a frame with two corner brackets and a dot.
struct LogoMark: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(Theme.accent)
            Canvas { context, canvasSize in
                let s = canvasSize.width / 48
                var brackets = Path()
                brackets.move(to: CGPoint(x: 13 * s, y: 20 * s))
                brackets.addLine(to: CGPoint(x: 13 * s, y: 13 * s))
                brackets.addLine(to: CGPoint(x: 20 * s, y: 13 * s))
                brackets.move(to: CGPoint(x: 35 * s, y: 28 * s))
                brackets.addLine(to: CGPoint(x: 35 * s, y: 35 * s))
                brackets.addLine(to: CGPoint(x: 28 * s, y: 35 * s))
                context.stroke(
                    brackets,
                    with: .color(Theme.onAccent),
                    style: StrokeStyle(lineWidth: 3.6 * s, lineCap: .round, lineJoin: .round)
                )
                let dot = Path(ellipseIn: CGRect(x: 19.5 * s, y: 19.5 * s, width: 9 * s, height: 9 * s))
                context.fill(dot, with: .color(Theme.onAccent))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Icon over a label, used in the editor toolbar and the home quick tools.
struct ToolButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color = Theme.text
    var boxed: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                if boxed {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .regular))
                        .frame(width: 52, height: 52)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 21, weight: .regular))
                        .frame(height: 26)
                }
                Text(title)
                    .font(.system(size: 11))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(boxed ? Theme.text : tint)
            }
            .foregroundStyle(tint)
            .frame(width: boxed ? 68 : 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Small square button used for undo, redo and similar controls.
struct IconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .regular))
                .frame(width: 36, height: 36)
                .foregroundStyle(enabled ? Theme.text : Theme.textMuted)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }
}
