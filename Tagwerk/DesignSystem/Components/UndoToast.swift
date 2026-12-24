import SwiftUI

/// Glas-Toast mit „Widerrufen“ (5.13).
struct UndoToast: View {
    let message: String
    var canUndo = true
    let onUndo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: TW.Space.s) {
            Image(systemName: Icon.done).foregroundStyle(Color.twSuccess)
            Text(message).font(.twSubheadline).lineLimit(1)
            Spacer(minLength: TW.Space.xs)
            if canUndo {
                Button("Widerrufen", action: onUndo)
                    .font(.twSubheadline.weight(.semibold))
                    .foregroundStyle(Color.twAccentText)
                    .padding(.horizontal, TW.Space.m)
                    .frame(height: TW.Size.toastButton)
                    .background(Color.twAccent.opacity(TW.Size.toastActionTint), in: Capsule())
                    .twPlainButtonStyle(outset: TW.Space.xxs)
            }
        }
        .padding(.leading, TW.Space.m).padding(.trailing, TW.Space.xs)
        .frame(height: TW.Size.toastHeight)
        .twGlass()
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .onAppear { AccessibilityNotification.Announcement(message).post() }
    }
}
