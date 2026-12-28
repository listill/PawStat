import Foundation

// MARK: - On-Device Pet Photo Customization Result

public struct AIPetCustomizationResult: Codable, Sendable, Equatable {
    public let genome: PetGenome
    public let badgePNGBase64: String?
    public let breedHint: String
    public let paletteSummary: String
    public let confidence: Double
    /// `"local_vision"` when analyzed via Apple Vision subject matting/pose, `"local_palette"` on fallback.
    public let source: String

    public init(
        genome: PetGenome,
        badgePNGBase64: String? = nil,
        breedHint: String,
        paletteSummary: String,
        confidence: Double,
        source: String
    ) {
        self.genome = genome
        self.badgePNGBase64 = badgePNGBase64
        self.breedHint = breedHint
        self.paletteSummary = paletteSummary
        self.confidence = min(1.0, max(0.0, confidence))
        self.source = source
    }

    public var badgePNGData: Data? {
        guard let badgePNGBase64, !badgePNGBase64.isEmpty else { return nil }
        return Data(base64Encoded: badgePNGBase64)
    }
}

// MARK: - Local Snapshot Bridge (Shared with macOS ScreenSaver)

public struct SharedWidgetSnapshot: Codable, Sendable, Equatable {
    public let hostId: String
    public let hostName: String
    public let chipName: String
    public let timestamp: Int64
    public let petActivityState: PetActivityState
    public let petName: String
    public let petSpecies: PetSpecies
    public let petPrimaryFurHex: String
    public let petAccentHex: String
    public let cpuPercent: Double
    public let gpuPercent: Double
    public let memoryPercent: Double
    public let socCelsius: Double
    public let totalWatts: Double
    public let batteryPercent: Int?
    public let isCharging: Bool
    public let isOnline: Bool
    public let pomodoroRemainingSeconds: Int?
    public let activeLongTask: String?

    public init(
        hostId: String,
        hostName: String,
        chipName: String,
        timestamp: Int64,
        petActivityState: PetActivityState,
        petName: String,
        petSpecies: PetSpecies,
        petPrimaryFurHex: String,
        petAccentHex: String,
        cpuPercent: Double,
        gpuPercent: Double,
        memoryPercent: Double,
        socCelsius: Double,
        totalWatts: Double,
        batteryPercent: Int? = nil,
        isCharging: Bool = false,
        isOnline: Bool = true,
        pomodoroRemainingSeconds: Int? = nil,
        activeLongTask: String? = nil
    ) {
        self.hostId = hostId
        self.hostName = hostName
        self.chipName = chipName
        self.timestamp = timestamp
        self.petActivityState = petActivityState
        self.petName = petName
        self.petSpecies = petSpecies
        self.petPrimaryFurHex = petPrimaryFurHex
        self.petAccentHex = petAccentHex
        self.cpuPercent = cpuPercent
        self.gpuPercent = gpuPercent
        self.memoryPercent = memoryPercent
        self.socCelsius = socCelsius
        self.totalWatts = totalWatts
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.isOnline = isOnline
        self.pomodoroRemainingSeconds = pomodoroRemainingSeconds
        self.activeLongTask = activeLongTask
    }

    public init(
        snapshot: PawStatSnapshot,
        genome: PetGenome,
        isOnline: Bool = true,
        pomodoroRemainingSeconds: Int? = nil,
        activeLongTask: String? = nil
    ) {
        let memPct: Double = snapshot.memory.totalBytes > 0
            ? min(100.0, max(0.0, (Double(snapshot.memory.usedBytes) / Double(snapshot.memory.totalBytes)) * 100.0))
            : 0.0
        self.init(
            hostId: snapshot.hostId,
            hostName: snapshot.hostName,
            chipName: snapshot.chipName,
            timestamp: snapshot.timestamp,
            petActivityState: isOnline ? snapshot.petActivityState : .offline,
            petName: genome.name,
            petSpecies: genome.species,
            petPrimaryFurHex: genome.palette.primaryFur,
            petAccentHex: genome.palette.collar,
            cpuPercent: snapshot.cpu.totalPercent,
            gpuPercent: snapshot.gpu.utilizationPercent,
            memoryPercent: memPct,
            socCelsius: snapshot.thermal.socCelsius,
            totalWatts: snapshot.power.totalWatts,
            batteryPercent: snapshot.battery?.chargePercent,
            isCharging: snapshot.battery?.isCharging ?? false,
            isOnline: isOnline,
            pomodoroRemainingSeconds: pomodoroRemainingSeconds,
            activeLongTask: activeLongTask
        )
    }
}

public enum SharedWidgetSnapshotBridge {
    public static let fileName = "latest_snapshot.json"

    public static func defaultFileURL() -> URL? {
        FileManager.pawStatApplicationSupportDirectory.appendingPathComponent(fileName)
    }

    @discardableResult
    public static func save(_ snapshot: SharedWidgetSnapshot, customURL: URL? = nil) -> Bool {
        guard let targetURL = customURL ?? defaultFileURL() else {
            return false
        }
        do {
            try FileManager.default.createDirectory(
                at: targetURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: targetURL, options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    public static func load(customURL: URL? = nil) -> SharedWidgetSnapshot? {
        guard let targetURL = customURL ?? defaultFileURL(),
              let data = try? Data(contentsOf: targetURL) else {
            return nil
        }
        return try? JSONDecoder().decode(SharedWidgetSnapshot.self, from: data)
    }
}
