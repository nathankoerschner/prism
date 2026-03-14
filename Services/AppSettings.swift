import Foundation

@MainActor
final class AppSettings: ObservableObject {
    @Published var backend: LLMBackend {
        didSet { defaults.set(backend.rawValue, forKey: Keys.backend) }
    }

    @Published var cloudFallbackEnabled: Bool {
        didSet { defaults.set(cloudFallbackEnabled, forKey: Keys.cloudFallbackEnabled) }
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var baseURLString: String {
        didSet { defaults.set(baseURLString, forKey: Keys.baseURL) }
    }

    @Published var debugModeEnabled: Bool {
        didSet { defaults.set(debugModeEnabled, forKey: Keys.debugModeEnabled) }
    }

    @Published var handwritingPointsPerSecond: Double {
        didSet { defaults.set(handwritingPointsPerSecond, forKey: Keys.handwritingPointsPerSecond) }
    }

    @Published var handwritingCharacterDelay: Double {
        didSet { defaults.set(handwritingCharacterDelay, forKey: Keys.handwritingCharacterDelay) }
    }

    @Published var handwritingLetterSpacing: Double {
        didSet { defaults.set(handwritingLetterSpacing, forKey: Keys.handwritingLetterSpacing) }
    }

    @Published var handwritingSpaceWidth: Double {
        didSet { defaults.set(handwritingSpaceWidth, forKey: Keys.handwritingSpaceWidth) }
    }

    @Published var showTurnBoxes: Bool {
        didSet { defaults.set(showTurnBoxes, forKey: Keys.showTurnBoxes) }
    }

    let availableModels = [
        "anthropic/claude-opus-4.1",
        "anthropic/claude-3-opus",
        "gpt-4o",
        "gpt-4-turbo"
    ]

    private let defaults: UserDefaults

    private enum Keys {
        static let backend = "settings.backend"
        static let cloudFallbackEnabled = "settings.cloudFallbackEnabled"
        static let model = "settings.model"
        static let baseURL = "settings.baseURL"
        static let debugModeEnabled = "settings.debugModeEnabled"
        static let handwritingPointsPerSecond = "settings.handwritingPointsPerSecond"
        static let handwritingCharacterDelay = "settings.handwritingCharacterDelay"
        static let legacyHandwritingWordDelay = "settings.handwritingWordDelay"
        static let handwritingLetterSpacing = "settings.handwritingLetterSpacing"
        static let handwritingSpaceWidth = "settings.handwritingSpaceWidth"
        static let showTurnBoxes = "settings.showTurnBoxes"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.backend = LLMBackend(rawValue: defaults.string(forKey: Keys.backend) ?? "auto") ?? .auto
        self.cloudFallbackEnabled = defaults.object(forKey: Keys.cloudFallbackEnabled) as? Bool ?? true
        self.model = defaults.string(forKey: Keys.model) ?? "gpt-4o"
        self.baseURLString = defaults.string(forKey: Keys.baseURL) ?? "https://api.openai.com"
        self.debugModeEnabled = defaults.bool(forKey: Keys.debugModeEnabled)

        let storedPointsPerSecond = defaults.object(forKey: Keys.handwritingPointsPerSecond) as? Double
        self.handwritingPointsPerSecond = storedPointsPerSecond ?? 140

        let storedCharacterDelay = (defaults.object(forKey: Keys.handwritingCharacterDelay) as? Double)
            ?? (defaults.object(forKey: Keys.legacyHandwritingWordDelay) as? Double)
        self.handwritingCharacterDelay = storedCharacterDelay ?? 0.22

        let storedLetterSpacing = defaults.object(forKey: Keys.handwritingLetterSpacing) as? Double
        self.handwritingLetterSpacing = storedLetterSpacing ?? 6

        let storedSpaceWidth = defaults.object(forKey: Keys.handwritingSpaceWidth) as? Double
        self.handwritingSpaceWidth = storedSpaceWidth ?? 16

        if defaults.object(forKey: Keys.showTurnBoxes) == nil {
            self.showTurnBoxes = true
        } else {
            self.showTurnBoxes = defaults.bool(forKey: Keys.showTurnBoxes)
        }
    }

    var baseURL: URL {
        URL(string: baseURLString) ?? URL(string: "https://api.openai.com")!
    }
}
