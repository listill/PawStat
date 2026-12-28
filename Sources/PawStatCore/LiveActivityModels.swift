import Foundation

// MARK: - Cross-Platform Live Activity Payload (ActivityKit Ready for iOS & Future macOS SDKs)

public struct PawStatLiveActivityPayload: Codable, Equatable, Hashable, Sendable {
    public var petName: String
    public var speciesRaw: String
    public var activityTitle: String
    public var statusSubtitle: String
    public var cpuPercent: Double
    public var socCelsius: Double
    public var totalWatts: Double
    public var pomodoroRemainingSeconds: Int?
    public var isBreakSleeping: Bool
    public var isMusicPlaying: Bool
    public var activeLongTask: String?

    public init(
        petName: String,
        speciesRaw: String,
        activityTitle: String,
        statusSubtitle: String,
        cpuPercent: Double,
        socCelsius: Double,
        totalWatts: Double,
        pomodoroRemainingSeconds: Int? = nil,
        isBreakSleeping: Bool = false,
        isMusicPlaying: Bool = false,
        activeLongTask: String? = nil
    ) {
        self.petName = petName
        self.speciesRaw = speciesRaw
        self.activityTitle = activityTitle
        self.statusSubtitle = statusSubtitle
        self.cpuPercent = cpuPercent
        self.socCelsius = socCelsius
        self.totalWatts = totalWatts
        self.pomodoroRemainingSeconds = pomodoroRemainingSeconds
        self.isBreakSleeping = isBreakSleeping
        self.isMusicPlaying = isMusicPlaying
        self.activeLongTask = activeLongTask
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

@available(iOS 16.2, *)
public struct PawStatLiveActivityAttributes: ActivityAttributes {
    public typealias ContentState = PawStatLiveActivityPayload

    public var hostId: String
    public var hostName: String
    public var chipName: String

    public init(hostId: String, hostName: String, chipName: String) {
        self.hostId = hostId
        self.hostName = hostName
        self.chipName = chipName
    }
}

@available(iOS 16.2, *)
public enum PawStatLiveActivityManager {
    public static var isSystemActivityKitAvailable: Bool { true }

    public static var isEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public static func startOrUpdate(
        hostId: String,
        hostName: String,
        chipName: String,
        payload: PawStatLiveActivityPayload
    ) async {
        guard isEnabled else { return }
        let content = ActivityContent(state: payload, staleDate: Date().addingTimeInterval(60))
        if let existing = Activity<PawStatLiveActivityAttributes>.activities.first(where: { $0.attributes.hostId == hostId }) {
            await existing.update(content)
        } else {
            let attrs = PawStatLiveActivityAttributes(hostId: hostId, hostName: hostName, chipName: chipName)
            _ = try? Activity<PawStatLiveActivityAttributes>.request(attributes: attrs, content: content, pushType: nil)
        }
    }

    public static func endAll() async {
        for activity in Activity<PawStatLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#else
public enum PawStatLiveActivityManager {
    public static var isSystemActivityKitAvailable: Bool { false }
    public static var isEnabled: Bool { false }

    public static func startOrUpdate(
        hostId: String,
        hostName: String,
        chipName: String,
        payload: PawStatLiveActivityPayload
    ) async {
        // Native macOS uses PawStat's top Live Activity companion panel;
        // iOS companions mirror real ActivityKit Live Activities to macOS menu bar automatically.
    }

    public static func endAll() async {}
}
#endif
