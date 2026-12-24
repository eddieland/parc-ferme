import SwiftUI

/// What a theme's poster says.
struct PosterWords {
    let line: String
    /// Repeated at the foot of the poster, faintly.
    var backdrop: String?

    /// By theme ID, one for every theme.
    static let all = [
        "lime": Self(line: "Lights out soon"),
        "ice": Self(line: "It’s hammer time", backdrop: "TICK TOCK"),
        "redHot": Self(line: "Box, box. No, stay out!", backdrop: "PLAN A PLAN B PLAN C PLAN D"),
        "charge": Self(line: "Tu tu du du", backdrop: "SIMPLY LOVELY"),
        "tangerine": Self(line: "Papaya rules", backdrop: "AFTER YOU NO, AFTER YOU"),
        "runway": Self(line: "Does it come in pink?", backdrop: "FRONT ROW"),
        "blueberry": Self(line: "Ask my big brother", backdrop: "PLOP"),
        "workshop": Self(line: "Held together by hope", backdrop: "CLANK BANG CLONK"),
        "disco": Self(line: "Vorsprung durch Disco", backdrop: "UNTZ"),
        "riptide": Self(line: "Smooth operator", backdrop: "SPLASH"),
        "loaded": Self(line: "Money’s no object", backdrop: "💰"),
        "blackTie": Self(line: "Fashionably late", backdrop: "SORRY WE’RE LATE"),
    ]
}

extension Theme {
    /// The theme's own line, above the poster.
    public var line: String { PosterWords.all[id]?.line ?? name }
}

/// The foot of the poster: the theme's words, over and over. Nothing for a theme without any.
public struct PosterFoot: View {
    let theme: Theme

    @Environment(\.dynamicTypeSize) private var textSize

    public init(theme: Theme) {
        self.theme = theme
    }

    public var body: some View {
        if let backdrop = PosterWords.all[theme.id]?.backdrop, !textSize.isAccessibilitySize {
            PosterBackdrop(text: backdrop, color: theme.accent, opacity: theme.emoji == nil ? 0.14 : 0.3)
                .frame(height: 150)
                .mask { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .center) }
        }
    }
}

/// Rows of the same words, tilted, over the whole strip.
private struct PosterBackdrop: View {
    let text: String
    let color: Color
    let opacity: Double

    var body: some View {
        Canvas { context, size in
            let words = context.resolve(
                Text(text).font(.system(size: 38, weight: .black)).foregroundStyle(color))
            let step = words.measure(in: CGSize(width: 2000, height: 100)).width + 14
            let reach = hypot(size.width, size.height) / 2
            context.opacity = opacity
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.rotate(by: .degrees(-6))
            for row in -Int(reach / 50)...Int(reach / 50) {
                // Each row starts elsewhere, so that the words do not line up.
                let shift = (Double(row) * 0.4).truncatingRemainder(dividingBy: 1) * step
                for x in stride(from: shift - reach - step, to: reach, by: step) {
                    context.draw(words, at: CGPoint(x: x, y: Double(row) * 50), anchor: .leading)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
