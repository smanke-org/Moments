import AppKit

// `Moments list --json`, `Moments mcp`: answered by the running app (Agent/AgentCLI.swift).
#if DEBUG
let demo = DemoMoments.isOn
#else
let demo = false
#endif
if !demo, let code = AgentCLI.runIfRequested() { exit(code) }

#if DEBUG
// `Moments --init-schema`: writes every record type and field to CloudKit's Development database, so
// none is missing when it's deployed to Production. `Moments --backup <folder>` saves a backup there.
if let task = SchemaTools.requested() { exit(task) }
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
