#if os(macOS)
import Foundation
import Darwin

/// Zero-root native Apple Silicon per-domain power reader using dynamic `dlopen("/usr/lib/libIOReport.dylib")`.
/// Resolves all symbols via `dlsym` (zero private header imports) and degrades gracefully on Intel or
/// restricted sandboxes without crashing.
public final class IOReportPowerReader: @unchecked Sendable {
    public struct DomainPowerWatts: Sendable, Equatable {
        public let cpuWatts: Double
        public let gpuWatts: Double
        public let aneWatts: Double

        public init(cpuWatts: Double, gpuWatts: Double, aneWatts: Double) {
            self.cpuWatts = cpuWatts
            self.gpuWatts = gpuWatts
            self.aneWatts = aneWatts
        }
    }

    // Exact C ABI function pointer types for `/usr/lib/libIOReport.dylib`
    private typealias CopyChannelsInGroupFn = @convention(c) (
        CFString, CFString?, UInt64, UInt64, UInt64
    ) -> Unmanaged<CFDictionary>?

    private typealias CreateSubscriptionFn = @convention(c) (
        UnsafeMutableRawPointer?,
        CFMutableDictionary,
        UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>?,
        UInt64,
        CFTypeRef?
    ) -> UnsafeMutableRawPointer?

    private typealias CreateSamplesFn = @convention(c) (
        UnsafeMutableRawPointer,
        CFMutableDictionary,
        CFTypeRef?
    ) -> Unmanaged<CFDictionary>?

    private typealias CreateSamplesDeltaFn = @convention(c) (
        CFDictionary,
        CFDictionary,
        CFTypeRef?
    ) -> Unmanaged<CFDictionary>?

    private typealias IterateFn = @convention(c) (
        CFDictionary,
        @convention(block) (CFDictionary) -> Int32
    ) -> Void

    private typealias ChannelGetStringFn = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias SimpleGetIntFn = @convention(c) (CFDictionary, Int32) -> Int64

    private struct ResolvedSymbols {
        let copyChannelsInGroup: CopyChannelsInGroupFn
        let createSubscription: CreateSubscriptionFn
        let createSamples: CreateSamplesFn
        let createSamplesDelta: CreateSamplesDeltaFn
        let iterate: IterateFn
        let getGroup: ChannelGetStringFn
        let getChannelName: ChannelGetStringFn
        let getUnitLabel: ChannelGetStringFn
        let getSimpleInt: SimpleGetIntFn
    }

    private let lock = NSLock()
    private var initialized: Bool = false
    private var dylibHandle: UnsafeMutableRawPointer?
    private var symbols: ResolvedSymbols?
    private var subscription: UnsafeMutableRawPointer?
    private var subbedChannels: CFMutableDictionary?
    private var prevSample: CFDictionary?
    private var prevSampleTime: TimeInterval = 0
    private var lastWatts: DomainPowerWatts?

    public init() {}

    deinit {
        if let sub = subscription {
            Unmanaged<AnyObject>.fromOpaque(sub).release()
            subscription = nil
        }
        subbedChannels = nil
        prevSample = nil
        if let handle = dylibHandle {
            dlclose(handle)
            dylibHandle = nil
        }
    }

    /// Samples Apple Silicon `"Energy Model"` delta channels to obtain real `cpuWatts`, `gpuWatts`, and `aneWatts`.
    /// Returns `nil` when `libIOReport.dylib` is unavailable (Intel/sandbox) or on the initial baseline tick.
    public func sampleWatts() -> DomainPowerWatts? {
        lock.lock()
        defer { lock.unlock() }

        guard ensureInitializedLocked(),
              let syms = symbols,
              let sub = subscription,
              let channels = subbedChannels else {
            return nil
        }

        let now = Date().timeIntervalSince1970
        guard let currentUnmanaged = syms.createSamples(sub, channels, nil) else {
            return lastWatts
        }
        let currentSample = currentUnmanaged.takeRetainedValue()

        guard let previous = prevSample else {
            prevSample = currentSample
            prevSampleTime = now
            return nil
        }

        let elapsed = now - prevSampleTime
        guard elapsed >= 0.15 else {
            return lastWatts
        }

        prevSample = currentSample
        prevSampleTime = now

        guard let deltaUnmanaged = syms.createSamplesDelta(previous, currentSample, nil) else {
            return lastWatts
        }
        let deltaSample = deltaUnmanaged.takeRetainedValue()

        var cpuPackageWatts: Double?
        var cpuSubClusterWatts: Double = 0
        var hasCpuSubCluster = false
        var gpuPackageWatts: Double?
        var gpuFallbackWatts: Double = 0
        var hasGpuFallback = false
        var aneWattsSum: Double = 0
        var hasAne = false

        syms.iterate(deltaSample) { channel in
            let groupStr = syms.getGroup(channel)?.takeUnretainedValue() as String? ?? ""
            guard groupStr == "Energy Model" else { return 0 }

            let name = syms.getChannelName(channel)?.takeUnretainedValue() as String? ?? ""
            let unit = syms.getUnitLabel(channel)?.takeUnretainedValue() as String? ?? ""
            let rawValue = syms.getSimpleInt(channel, 0)

            guard let watts = Self.wattsFromEnergy(
                rawValue: rawValue,
                unitLabel: unit,
                elapsedSeconds: elapsed
            ) else {
                return 0
            }

            if name == "CPU Energy" {
                cpuPackageWatts = watts
            } else if name == "ECPU" || name == "PCPU" || name == "ECPU0" || name == "PCPU0" {
                cpuSubClusterWatts += watts
                hasCpuSubCluster = true
            } else if name == "GPU Energy" {
                gpuPackageWatts = watts
            } else if name.hasPrefix("GPU") && name.contains("Energy") {
                gpuFallbackWatts += watts
                hasGpuFallback = true
            } else if name == "ANE0" || name == "ANE" || name == "ANE Energy" {
                aneWattsSum += watts
                hasAne = true
            }
            return 0
        }

        let resolvedCPU = cpuPackageWatts ?? (hasCpuSubCluster ? cpuSubClusterWatts : nil)
        let resolvedGPU = gpuPackageWatts ?? (hasGpuFallback ? gpuFallbackWatts : nil)

        guard resolvedCPU != nil || resolvedGPU != nil || hasAne else {
            return lastWatts
        }

        let result = DomainPowerWatts(
            cpuWatts: Self.clampWatts(resolvedCPU ?? 0),
            gpuWatts: Self.clampWatts(resolvedGPU ?? 0),
            aneWatts: Self.clampWatts(hasAne ? aneWattsSum : 0)
        )
        lastWatts = result
        return result
    }

    // MARK: - Pure Static Unit Conversion (Unit-Tested)

    /// Converts an `IOReport` energy delta integer (`nJ`, `uJ`/`µJ`, `mJ`, `J`) or power unit (`mW`, `W`)
    /// into clamped Watts (`0.0...150.0`), returning `nil` on invalid/unrecognized values.
    internal static func wattsFromEnergy(
        rawValue: Int64,
        unitLabel: String,
        elapsedSeconds: TimeInterval
    ) -> Double? {
        guard rawValue >= 0, elapsedSeconds >= 0.05 else { return nil }
        let unit = unitLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let watts: Double
        switch unit {
        case "nj":
            watts = (Double(rawValue) * 1e-9) / elapsedSeconds
        case "uj", "µj", "μj":
            watts = (Double(rawValue) * 1e-6) / elapsedSeconds
        case "mj":
            watts = (Double(rawValue) * 1e-3) / elapsedSeconds
        case "j":
            watts = Double(rawValue) / elapsedSeconds
        case "mw":
            watts = Double(rawValue) * 1e-3
        case "w":
            watts = Double(rawValue)
        default:
            return nil
        }

        guard watts.isFinite, watts >= 0.0, watts <= 150.0 else { return nil }
        return (watts * 100.0).rounded() / 100.0
    }

    private static func clampWatts(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        let clamped = min(150.0, max(0.0, value))
        return (clamped * 10.0).rounded() / 10.0
    }

    // MARK: - Dynamic Loader (Caller Holds Lock)

    private func ensureInitializedLocked() -> Bool {
        if initialized {
            return symbols != nil && subscription != nil && subbedChannels != nil
        }
        initialized = true

        guard let handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else {
            return false
        }

        guard let pCopy = dlsym(handle, "IOReportCopyChannelsInGroup"),
              let pSub = dlsym(handle, "IOReportCreateSubscription"),
              let pSamples = dlsym(handle, "IOReportCreateSamples"),
              let pDelta = dlsym(handle, "IOReportCreateSamplesDelta"),
              let pIter = dlsym(handle, "IOReportIterate"),
              let pGroup = dlsym(handle, "IOReportChannelGetGroup"),
              let pName = dlsym(handle, "IOReportChannelGetChannelName"),
              let pUnit = dlsym(handle, "IOReportChannelGetUnitLabel"),
              let pSimple = dlsym(handle, "IOReportSimpleGetIntegerValue") else {
            dlclose(handle)
            return false
        }

        let resolved = ResolvedSymbols(
            copyChannelsInGroup: unsafeBitCast(pCopy, to: CopyChannelsInGroupFn.self),
            createSubscription: unsafeBitCast(pSub, to: CreateSubscriptionFn.self),
            createSamples: unsafeBitCast(pSamples, to: CreateSamplesFn.self),
            createSamplesDelta: unsafeBitCast(pDelta, to: CreateSamplesDeltaFn.self),
            iterate: unsafeBitCast(pIter, to: IterateFn.self),
            getGroup: unsafeBitCast(pGroup, to: ChannelGetStringFn.self),
            getChannelName: unsafeBitCast(pName, to: ChannelGetStringFn.self),
            getUnitLabel: unsafeBitCast(pUnit, to: ChannelGetStringFn.self),
            getSimpleInt: unsafeBitCast(pSimple, to: SimpleGetIntFn.self)
        )

        guard let rawChannelsUnmanaged = resolved.copyChannelsInGroup("Energy Model" as CFString, nil, 0, 0, 0) else {
            dlclose(handle)
            return false
        }
        let rawChannels = rawChannelsUnmanaged.takeRetainedValue()
        guard let mutableChannels = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, rawChannels) else {
            dlclose(handle)
            return false
        }

        var subbedOut: Unmanaged<CFMutableDictionary>?
        guard let sub = resolved.createSubscription(nil, mutableChannels, &subbedOut, 0, nil),
              let subbedDict = subbedOut?.takeRetainedValue() else {
            dlclose(handle)
            return false
        }

        self.dylibHandle = handle
        self.symbols = resolved
        self.subscription = sub
        self.subbedChannels = subbedDict

        // Take initial baseline sample immediately so the first telemetry tick can already compute a delta
        if let baseline = resolved.createSamples(sub, subbedDict, nil) {
            self.prevSample = baseline.takeRetainedValue()
            self.prevSampleTime = Date().timeIntervalSince1970
        }

        return true
    }
}
#endif
