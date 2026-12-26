import SwiftUI
import AVFoundation
#if os(macOS)
import AppKit
#endif

extension View {
    func twCheckboxPointer() -> some View {
        #if os(macOS)
        background { CheckboxPointer() }
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct CheckboxPointer: NSViewRepresentable {
    func makeNSView(context: Context) -> CursorView { CursorView() }

    func updateNSView(_ view: CursorView, context: Context) {
        guard view.enabled != context.environment.isEnabled else { return }
        view.enabled = context.environment.isEnabled
        view.window?.invalidateCursorRects(for: view)
    }

    final class CursorView: NSView {
        var enabled = true

        // Nur den Zeiger setzen. Klicks bleiben beim SwiftUI-Button.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func resetCursorRects() {
            super.resetCursorRects()
            let area = bounds.intersection(visibleRect)
            if enabled && !area.isEmpty {
                addCursorRect(area, cursor: .pointingHand)
            }
        }
    }
}
#endif

/// Abhak-Kreis (5.2): 24 pt sichtbar, 44 pt Trefferfläche.
struct CheckCircle: View {
    let isDone: Bool
    let color: Color
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var finishing = false

    var body: some View {
        Button {
            guard !finishing else { return }
            guard !isDone, !reduceMotion else {
                if !isDone { CompletionSound.play() }
                action()
                return
            }
            finishing = true
            CompletionSound.play()
            DispatchQueue.main.asyncAfter(deadline: .now() + TW.Motion.completionDuration) {
                action()
                finishing = false
            }
        } label: {
            ZStack {
                if finishing {
                    CompletionMark(color: color)
                } else {
                    Circle().strokeBorder(color, lineWidth: TW.Size.checkStroke)
                    if isDone {
                        Circle().fill(color)
                        CompletionLine(progress: 1)
                            .stroke(Color.twBackground, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .frame(width: TW.Size.check, height: TW.Size.check)
            .frame(width: TW.Size.tapTarget, height: TW.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .twPlainButtonStyle()
        .twCheckboxPointer()
        .sensoryFeedback(.success, trigger: finishing) { _, new in new }
        .sensoryFeedback(.success, trigger: isDone) { _, new in new && reduceMotion }
        .accessibilityLabel(isDone ? "Erledigt" : "Nicht erledigt")
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}

/// Abhak-Kreis einer Mission, überall gleich: 44-pt-Trefferfläche, optisch 24 pt.
struct DeliverableCheck: View {
    let deliverable: Deliverable
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        CheckCircle(isDone: deliverable.completedAt != nil, color: deliverable.quest?.color.color ?? .twTextSecondary) {
            TaskActions.toggleDone(deliverable, toasts: toasts)
        }
        .padding(-(TW.Size.tapTarget - TW.Size.check) / 2)
        .accessibilityLabel("\(deliverable.name) \(deliverable.completedAt == nil ? "nicht erledigt" : "erledigt")")
    }
}

/// Sonnenbogen und Haken teilen sich denselben animierten Pfad.
struct CompletionMark: View {
    let color: Color
    @State private var progress = 0.0

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: TW.Size.checkStroke)
            Circle().fill(color).opacity(((progress - 0.60) / 0.4).clamped(to: 0...1))
            CompletionSun(progress: progress)
                .fill(Color.twSunriseGold)
                .opacity((1 - progress / 0.75).clamped(to: 0...1))
            CompletionLine(progress: progress)
                .stroke(Color.twSunriseOutline, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .opacity((1 - (progress - 0.6) / 0.4).clamped(to: 0...1))
            CompletionLine(progress: progress)
                .stroke(Color.twBackground, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .opacity(((progress - 0.6) / 0.4).clamped(to: 0...1))
        }
        .onAppear {
            withAnimation(.linear(duration: TW.Motion.completionDuration)) { progress = 1 }
        }
        .accessibilityHidden(true)
    }
}

private struct CompletionSun: Shape {
    var progress: Double
    var animatableData: Double { get { progress } set { progress = newValue } }
    func path(in rect: CGRect) -> Path {
        let rise = min(1, progress / 0.36)
        let base = rect.height * 0.66
        let radius = rect.width * 0.34
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - radius, y: base))
        for step in 0...24 {
            let u = Double(step) / 24
            path.addLine(to: CGPoint(x: rect.midX - radius * cos(.pi * u),
                                     y: base - radius * rise * sin(.pi * u)))
        }
        path.closeSubpath()
        return path
    }
}

private struct CompletionLine: Shape {
    var progress: Double
    var animatableData: Double { get { progress } set { progress = newValue } }
    func path(in rect: CGRect) -> Path {
        let rise = min(1, progress / 0.36)
        let raw = ((progress - 0.36) / 0.64).clamped(to: 0...1)
        let morph = raw * raw * (3 - 2 * raw)
        var path = Path()
        for step in 0...24 {
            let u = Double(step) / 24
            let sx = 0.5 - 0.34 * cos(.pi * u)
            let sy = 0.66 - 0.34 * rise * sin(.pi * u)
            let tx: Double, ty: Double
            if u < 0.42 {
                let p = u / 0.42
                tx = 0.26 + 0.19 * p; ty = 0.50 + 0.19 * p
            } else {
                let p = (u - 0.42) / 0.58
                tx = 0.45 + 0.32 * p; ty = 0.69 - 0.40 * p
            }
            let point = CGPoint(x: rect.width * (sx + (tx - sx) * morph),
                                y: rect.height * (sy + (ty - sy) * morph))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

@MainActor
enum CompletionSound {
    private static var player: AVAudioPlayer?
    static func play() {
        guard UserDefaults.standard.object(forKey: SettingKey.completionSound) as? Bool ?? true,
              let url = Bundle.main.url(forResource: "Sonnenstrahl", withExtension: "wav") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
