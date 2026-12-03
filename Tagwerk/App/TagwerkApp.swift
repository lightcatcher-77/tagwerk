import SwiftUI
import SwiftData

@main
struct TagwerkApp: App {
    @State private var toasts: ToastCenter
    @State private var timer: TimerStore
    private let container: ModelContainer

    init() {
        let toasts = ToastCenter()
        _toasts = State(initialValue: toasts)
        _timer = State(initialValue: TimerStore(toasts: toasts))

        // Prototyp: Daten nur lokal auf dem Gerät. Für iCloud-Sync später
        // `cloudKitDatabase: .automatic` setzen und die iCloud-Fähigkeit aktivieren.
        let config = ModelConfiguration(cloudKitDatabase: .none)
        do {
            container = try ModelContainer(for: Quest.self, Deliverable.self, TaskItem.self, TimeEntry.self,
                                           configurations: config)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }

        let sampleKey = "didInsertSampleData"
        if !UserDefaults.standard.bool(forKey: sampleKey) {
            SampleData.insertIfEmpty(into: container.mainContext)
            UserDefaults.standard.set(true, forKey: sampleKey)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(toasts)
                .environment(timer)
                .tint(.twAccent)
        }
        .modelContainer(container)

        #if os(macOS)
        MenuBarExtra {
            MenuBarTimerPanel()
                .environment(toasts)
                .environment(timer)
                .modelContainer(container)
        } label: {
            MenuBarLabel().environment(timer)
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}

/// Wählt die Navigation je Plattform; Inhalte und Komponenten sind identisch.
struct RootView: View {
    @Environment(TimerStore.self) private var timer

    var body: some View {
        Group {
            #if os(iOS)
            PhoneRootView()
            #else
            MacRootView()
            #endif
        }
        .sensoryFeedback(trigger: timer.task?.persistentModelID) { _, new in
            new == nil ? .stop : .start
        }
    }
}

/// Steuerebene unten: Undo-Toast und Timer-Pille (Glas über soliden Inhalten).
struct ControlLayer: View {
    var showPill = true
    var onOpenFocus: () -> Void = {}
    @Environment(TimerStore.self) private var timer
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        VStack(spacing: TW.Space.xs) {
            if let toast = toasts.current {
                UndoToast(message: toast.message, canUndo: toast.undo != nil) { toasts.undoCurrent() }
            }
            if showPill && timer.isActive {
                TimerPill(onOpen: onOpenFocus)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, TW.Space.m)
        .padding(.bottom, TW.Space.xs)
        .animation(TW.Motion.morph, value: timer.isActive)
    }
}
