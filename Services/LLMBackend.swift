import Foundation

enum LLMBackend: String, Codable, CaseIterable, Identifiable {
    case foundationModels
    case remote
    case auto

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .foundationModels:
            return "On Device"
        case .remote:
            return "Cloud"
        case .auto:
            return "Auto"
        }
    }
}
