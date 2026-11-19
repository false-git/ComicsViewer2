import Foundation
import os

enum OpenTiming {
    static let signposter = OSSignposter(
        subsystem: "net.wizard-limit.comicsviewer2",
        category: "Open"
    )

    private static let logger = Logger(
        subsystem: "net.wizard-limit.comicsviewer2",
        category: "OpenTiming"
    )

    static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        signposter.beginInterval(name)
    }

    static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }

    static func log(_ stage: String, _ duration: Duration) {
        let components = duration.components
        let milliseconds = Double(components.seconds) * 1_000
            + Double(components.attoseconds) / 1e15
        logger.notice(
            "OPEN_TIMING \(stage, privacy: .public)=\(String(format: "%.3f", milliseconds), privacy: .public) ms"
        )
    }
}
