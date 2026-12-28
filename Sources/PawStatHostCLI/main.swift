import Foundation
import PawStatCore
import PawStatCollector

/// Lightweight headless macOS telemetry CLI (`swift run PawStatHost [--once] [--json]`).
/// Collects real zero-root hardware metrics at 1Hz directly from Darwin/IOKit/SMC/IOReport.
@main
struct PawStatHostCLI {
    static func main() async {
        let args = CommandLine.arguments
        let onceMode = args.contains("--once")
        let jsonMode = args.contains("--json")

        let engine = HostTelemetryEngine()

        if onceMode {
            // Prime 2 samples separated by 350ms so CPU/Network deltas are live & accurate
            _ = await engine.captureSnapshot()
            try? await Task.sleep(for: .milliseconds(350))
            let snap = await engine.captureSnapshot()

            if jsonMode {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                if let data = try? encoder.encode(snap), let text = String(data: data, encoding: .utf8) {
                    print(text)
                }
            } else {
                printSummary(snap)
            }
            return
        }

        print("PawStat CLI Monitor started: \(engine.hostName) (\(engine.chipName))")
        print("Streaming 1Hz local telemetry... Press Ctrl+C to stop.\n")

        while !Task.isCancelled {
            let snap = await engine.captureSnapshot()
            printSummary(snap)
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private static func printSummary(_ snap: PawStatSnapshot) {
        let memUsed = ByteFormatter.formatBytes(snap.memory.usedBytes)
        let memTotal = ByteFormatter.formatBytes(snap.memory.totalBytes)
        let rx = ByteFormatter.formatSpeed(snap.network.rxBytesPerSec)
        let tx = ByteFormatter.formatSpeed(snap.network.txBytesPerSec)
        print(
            "[\(snap.petActivityState.shortCode)] \(snap.hostName) (\(snap.chipName)) | " +
            "CPU \(snap.cpu.totalPercent)% (\(snap.cpu.tierSummaries.map { "\($0.tier.shortPrefix):\($0.percent)%" }.joined(separator: " "))) | " +
            "GPU \(snap.gpu.utilizationPercent)% | MEM \(memUsed)/\(memTotal) [\(snap.memory.pressure.rawValue)] | " +
            "\(snap.power.totalWatts)W \(snap.thermal.socCelsius)°C | NET ↓\(rx) ↑\(tx)"
        )
    }
}
