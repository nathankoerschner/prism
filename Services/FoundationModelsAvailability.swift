import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

enum FoundationModelsSupport: Equatable {
    case available
    case unsupportedOS
    case unsupportedDevice
    case disabledInSettings
    case unavailableTemporarily(String)

    var isAvailable: Bool {
        if case .available = self {
            return true
        }
        return false
    }

    var statusText: String {
        switch self {
        case .available:
            return "Available"
        case .unsupportedOS:
            return "Requires iPadOS 26 or newer."
        case .unsupportedDevice:
            return "This device does not support Apple Intelligence."
        case .disabledInSettings:
            return "Enable Apple Intelligence in Settings to use on-device AI."
        case let .unavailableTemporarily(message):
            return message
        }
    }
}

enum FoundationModelsAvailability {
    static func current() -> FoundationModelsSupport {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.deviceNotEligible):
                return .unsupportedDevice
            case .unavailable(.appleIntelligenceNotEnabled):
                return .disabledInSettings
            case .unavailable(.modelNotReady):
                return .unavailableTemporarily("Apple Intelligence is still preparing the on-device model.")
            @unknown default:
                return .unavailableTemporarily("The on-device model is currently unavailable.")
            }
        } else {
            return .unsupportedOS
        }
        #else
        return .unsupportedOS
        #endif
    }
}
