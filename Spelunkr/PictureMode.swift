import AVFoundation
import Foundation

/// How the 16:9 Apple TV frame holds the tape.
enum PictureMode: String, CaseIterable, Equatable {
    case fit
    case zoom
    case stretch

    static let storageKey = "spelunkr.pictureMode"

    var label: String {
        switch self {
        case .fit: return "Fit"
        case .zoom: return "Zoom"
        case .stretch: return "Stretch"
        }
    }

    var videoGravity: AVLayerVideoGravity {
        switch self {
        case .fit: return .resizeAspect
        case .zoom: return .resizeAspectFill
        case .stretch: return .resize
        }
    }

    var next: PictureMode {
        switch self {
        case .fit: return .zoom
        case .zoom: return .stretch
        case .stretch: return .fit
        }
    }

    static func load(defaults: UserDefaults = .standard) -> PictureMode {
        guard let raw = defaults.string(forKey: Self.storageKey), let mode = PictureMode(rawValue: raw) else {
            return .fit
        }
        return mode
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.storageKey)
    }
}
