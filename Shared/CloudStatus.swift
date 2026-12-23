import CloudKit

enum CloudStatus {
    static func text() async -> String {
        switch try? await CKContainer(identifier: Store.cloudContainer).accountStatus() {
        case .available: "On"
        case .noAccount: "Not signed in"
        case .restricted: "Restricted"
        default: "Unavailable"
        }
    }
}
