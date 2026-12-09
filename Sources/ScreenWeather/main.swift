import AppKit

MainActor.assumeIsolated {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: "--render-promo"), idx + 1 < args.count {
        let outPath = args[idx + 1]
        let previewDir = (idx + 2 < args.count && args[idx + 2] == "--previews" && idx + 3 < args.count) ? args[idx + 3] : nil
        PromoRenderer.render(outputPath: outPath, previewDir: previewDir)
        exit(0)
    }
    if let idx = args.firstIndex(of: "--audit"), idx + 1 < args.count {
        PromoRenderer.runAudit(outputDir: args[idx + 1])
        exit(0)
    }

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
