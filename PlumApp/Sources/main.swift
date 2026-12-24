import AppKit
import Foundation

MainActor.assumeIsolated {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
        let status = PlumPreviewRenderer.renderPreview(to: args[idx + 1])
        exit(status)
    }

    PipSettingsAdoption.adoptIfNeeded()

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
