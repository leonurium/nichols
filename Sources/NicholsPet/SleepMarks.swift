import SwiftUI
import NicholsKernel

/// Animated "zzz" beside a sleeping pet.
///
/// Drawn as real text rather than pixel cells: at 30 pt tall a pixel glyph was a
/// few points across and read as a speck. Text is legible, and the animation makes
/// the state obvious at a glance.
public struct SleepMarks: View {
    public let reduceMotion: Bool

    public init(reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        if reduceMotion {
            marks(phase: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: false)) { timeline in
                marks(phase: phase(at: timeline.date))
            }
        }
    }

    /// 0...1 looping roughly every 1.6 s.
    private func phase(at date: Date) -> Double {
        let t = date.timeIntervalSinceReferenceDate
        return t.truncatingRemainder(dividingBy: 1.6) / 1.6
    }

    private func marks(phase: Double) -> some View {
        // Three "z"s drift up and to the right, fading as they rise, so the loop
        // reads as breathing out rather than blinking.
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(0..<3, id: \.self) { index in
                let local = (phase + Double(index) * 0.33)
                    .truncatingRemainder(dividingBy: 1.0)
                Text("z")
                    .font(.system(size: 7 + CGFloat(index) * 3, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 0.62, green: 0.85, blue: 1.0))
                    .shadow(color: Color(red: 0.06, green: 0.14, blue: 0.32), radius: 1, x: 0, y: 1)
                    .opacity(1.0 - local * 0.85)
                    .offset(x: CGFloat(local) * 7,
                            y: -CGFloat(local) * 9 - CGFloat(index) * 2)
            }
        }
        .frame(width: 34, height: 30, alignment: .bottomLeading)
        .clipped()
        .accessibilityLabel("Asleep")
    }
}
