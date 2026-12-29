import DeclaredAgeRange
import UIKit

/// Edge IT: the age signal California requires (Civil Code 1798.500-.505). Asked once at launch, and only where Apple
/// says it is required: the law also bars asking when it isn't. Only the range is kept, on this device. It is never
/// sent anywhere and nothing changes by age yet. iOS before 26.2 cannot tell whether asking is required, so it never
/// asks.
enum EdgeAgeSignal {
    /// Where the last shared range is kept: [lowest age, highest age], -1 where the range has no end.
    static let key = "ageSignalRange"

    /// Asks for the age range if required. A declined, unavailable or failed request changes nothing in the app.
    ///
    /// - Parameter viewController: The view controller to present Apple's sheet from.
    ///
    @available(iOS 26.2, *)
    @MainActor
    static func request(from viewController: UIViewController) async {
        do {
            guard try await required() else { return }
            switch try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in: viewController) {
            case let .sharing(range):
                UserDefaults.standard.set([range.lowerBound ?? -1, range.upperBound ?? -1], forKey: key)
            case .declinedSharing:
                UserDefaults.standard.removeObject(forKey: key)
            @unknown default:
                break
            }
        } catch {}
    }

    /// Whether Apple says this person has to be asked.
    @available(iOS 26.2, *)
    private static func required() async throws -> Bool {
        if #available(iOS 26.4, *) {
            return try await AgeRangeService.shared.requiredRegulatoryFeatures.contains(.declaredAgeRangeRequired)
        }
        return try await AgeRangeService.shared.isEligibleForAgeFeatures
    }
}
