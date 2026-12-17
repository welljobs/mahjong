#if os(iOS)
import UIKit

/// Tactile feedback for the local player's physical tile gestures.
@MainActor
enum TileTouchFeedback {
    private static let selection = UISelectionFeedbackGenerator()
    private static let impact = UIImpactFeedbackGenerator(style: .rigid)

    static func pickedUp() {
        selection.selectionChanged()
        impact.prepare()
    }

    static func prepareForRelease() {
        impact.prepare()
    }

    static func released() {
        impact.impactOccurred(intensity: 0.55)
    }
}
#endif
