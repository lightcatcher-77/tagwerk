import SwiftUI

/// Zeigt den Undo-Toast (Design-System 5.13): 4 s sichtbar, neue Aktion ersetzt den alten Toast.
@MainActor @Observable
final class ToastCenter {
    struct Toast: Identifiable {
        let id = UUID()
        let message: String
        let undo: (() -> Void)?
    }

    private(set) var current: Toast?
    private var hideTask: Task<Void, Never>?

    func show(_ message: String, undo: (() -> Void)? = nil) {
        withAnimation(TW.Motion.standard) { current = Toast(message: message, undo: undo) }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: TW.Motion.toastDuration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func undoCurrent() {
        current?.undo?()
        dismiss()
    }

    func dismiss() {
        hideTask?.cancel()
        withAnimation(TW.Motion.standard) { current = nil }
    }
}
