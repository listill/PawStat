#if os(macOS)
import Foundation
import Darwin
import IOKit
import PawStatCore

/// Zero-root Storage & External Thunderbolt/USB SSD collector via BSD `getmntinfo` + IOKit `IOBlockStorageDriver`.
public final class StorageCollector: @unchecked Sendable {
    private var prevReadBytes: UInt64 = 0
    private var prevWriteBytes: UInt64 = 0
    private var prevTime: TimeInterval = 0

    public init() {
        _ = sample()
    }

    public func sample() -> [VolumeMetrics] {
        let (totalReadRate, totalWriteRate) = sampleGlobalDiskIO()

        var mntPtr: UnsafeMutablePointer<statfs>?
        let count = Int(getmntinfo(&mntPtr, MNT_NOWAIT))
        guard count > 0, let entries = mntPtr else {
            return fallbackRootVolume(readRate: totalReadRate, writeRate: totalWriteRate)
        }

        var volumes: [VolumeMetrics] = []
        var seenMounts: Set<String> = []

        for i in 0..<count {
            let fs = entries[i]
            let flags = UInt32(fs.f_flags)
            guard (flags & UInt32(MNT_LOCAL)) != 0 else { continue }
            guard (flags & UInt32(MNT_DONTBROWSE)) == 0 else { continue }

            let mountPoint = Self.cTupleString(fs.f_mntonname)
            guard !mountPoint.isEmpty, !seenMounts.contains(mountPoint) else { continue }

            // Keep root volume "/" and user-mounted external drives under "/Volumes/"
            let isRoot = mountPoint == "/"
            let isExternalMount = mountPoint.hasPrefix("/Volumes/")
            guard isRoot || isExternalMount else { continue }

            let blockSize = UInt64(fs.f_bsize)
            let totalBytes = UInt64(fs.f_blocks) * blockSize
            let freeBytes = UInt64(fs.f_bavail) * blockSize
            guard totalBytes > 1_000_000_000 else { continue }

            seenMounts.insert(mountPoint)

            let name: String
            if isRoot {
                name = (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? "Macintosh HD"
            } else {
                name = (mountPoint as NSString).lastPathComponent
            }

            volumes.append(VolumeMetrics(
                name: name,
                mountPoint: mountPoint,
                isExternal: isExternalMount,
                totalBytes: totalBytes,
                freeBytes: freeBytes,
                readBytesPerSec: isRoot ? totalReadRate : 0,
                writeBytesPerSec: isRoot ? totalWriteRate : 0
            ))
        }

        if volumes.isEmpty {
            return fallbackRootVolume(readRate: totalReadRate, writeRate: totalWriteRate)
        }

        return volumes.sorted { lhs, rhs in
            if lhs.mountPoint == "/" { return true }
            if rhs.mountPoint == "/" { return false }
            return lhs.name < rhs.name
        }
    }

    private func fallbackRootVolume(readRate: UInt64, writeRate: UInt64) -> [VolumeMetrics] {
        var fs = statfs()
        guard statfs("/", &fs) == 0 else { return [] }
        let blockSize = UInt64(fs.f_bsize)
        return [
            VolumeMetrics(
                name: "Macintosh HD",
                mountPoint: "/",
                isExternal: false,
                totalBytes: UInt64(fs.f_blocks) * blockSize,
                freeBytes: UInt64(fs.f_bavail) * blockSize,
                readBytesPerSec: readRate,
                writeBytesPerSec: writeRate
            )
        ]
    }

    private static func cTupleString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    private func sampleGlobalDiskIO() -> (UInt64, UInt64) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else {
            return (0, 0)
        }
        defer { IOObjectRelease(iterator) }

        var readBytes: UInt64 = 0
        var writeBytes: UInt64 = 0

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = propsRef?.takeRetainedValue() as? [String: Any],
               let stats = dict["Statistics"] as? [String: Any] {
                if let r = stats["Bytes (Read)"] as? UInt64 { readBytes &+= r }
                if let w = stats["Bytes (Write)"] as? UInt64 { writeBytes &+= w }
            }
        }

        let now = Date().timeIntervalSince1970
        defer {
            prevReadBytes = readBytes
            prevWriteBytes = writeBytes
            prevTime = now
        }

        guard prevTime > 0 else { return (0, 0) }
        let dt = max(0.1, now - prevTime)
        let dr = readBytes >= prevReadBytes ? (readBytes - prevReadBytes) : 0
        let dw = writeBytes >= prevWriteBytes ? (writeBytes - prevWriteBytes) : 0
        return (UInt64(Double(dr) / dt), UInt64(Double(dw) / dt))
    }
}
#endif
