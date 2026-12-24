import AppKit

// `Moments list --json`, `Moments mcp`: answered by the running app (Agent/AgentCLI.swift).
if let code = AgentCLI.runIfRequested() { exit(code) }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
