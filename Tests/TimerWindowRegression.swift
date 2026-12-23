// Mit geöffneter Tagwerk-Hauptansicht auf dem Mac ausführen.
import AppKit

func windows() -> Set<Int> {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String: Any]]
    return Set(list.compactMap { window in
        guard window[kCGWindowOwnerName as String] as? String == "Tagwerk",
              window[kCGWindowLayer as String] as? Int == 0 else { return nil }
        return window[kCGWindowNumber as String] as? Int
    })
}

let before = windows()
precondition(!before.isEmpty, "Bitte zuerst das Tagwerk-Fenster einblenden.")
let config = NSWorkspace.OpenConfiguration()
config.activates = false
// Ein unbekannter Befehl nimmt denselben Weg, ohne den echten Timer zu ändern.
for _ in 0..<3 {
    let url = URL(string: "tagwerk://focus/window-test")!
    let app: NSRunningApplication = try await withCheckedThrowingContinuation { continuation in
        NSWorkspace.shared.open(url, configuration: config) { app, error in
            if let app { continuation.resume(returning: app) }
            else { continuation.resume(throwing: error!) }
        }
    }
    precondition(app.localizedName == "Tagwerk")
    try await Task.sleep(for: .seconds(1))
    let after = windows()
    print("Fenster vorher: \(before.count), jetzt: \(after.count)")
    if after != before { exit(1) }
}
