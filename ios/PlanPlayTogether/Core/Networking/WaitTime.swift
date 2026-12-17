import Foundation

/// "2 minutes", "45 seconds": how long until something may be tried again.
enum WaitTime {
    static func text(seconds: Int) -> String {
        Duration.seconds(max(seconds, 1)).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 1))
    }
}
