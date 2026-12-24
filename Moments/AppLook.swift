import SwiftUI

/// The app's own look: the system's, or always Light or Dark. Vision Pro has only one.
enum AppLook: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "appearance"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    static var current: AppLook { UserDefaults.standard.string(forKey: key).flatMap(AppLook.init) ?? .system }

    #if os(iOS)
    /// Set on the windows, so sheets and alerts follow too.
    @MainActor static func apply() {
        let style: UIUserInterfaceStyle = switch current { case .system: .unspecified; case .light: .light; case .dark: .dark }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
    #endif
}
