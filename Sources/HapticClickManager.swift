import UIKit
import AudioToolbox

final class HapticClickManager {
    static let shared = HapticClickManager()
    private let scrollGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private let buttonGenerator = UIImpactFeedbackGenerator(style: .medium)

    var hapticsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "haptics_enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "haptics_enabled") }
    }

    var clickSoundEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "sound_enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "sound_enabled") }
    }

    private init() {
        scrollGenerator.prepare()
        buttonGenerator.prepare()
    }

    func playScrollTick() {
        if hapticsEnabled {
            scrollGenerator.impactOccurred(intensity: 0.75)
            scrollGenerator.prepare()
        }
        if clickSoundEnabled {
            AudioServicesPlaySystemSound(1104)
        }
    }

    func playButtonPress() {
        if hapticsEnabled {
            buttonGenerator.impactOccurred(intensity: 1.0)
            buttonGenerator.prepare()
        }
        if clickSoundEnabled {
            AudioServicesPlaySystemSound(1104)
        }
    }
}
