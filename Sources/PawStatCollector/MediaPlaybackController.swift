#if os(macOS)
import Foundation
import AppKit
import ApplicationServices
import PawStatCore

// MARK: - Media Control Result

public enum MediaControlResult: Equatable, Sendable {
    case succeeded(String)
    case needsAccessibilityPermission(String)
    case noActivePlayer
}

// MARK: - Zero-Root Official Public macOS Media Playback Controller

/// Controls macOS music playback using strictly official public APIs:
/// - AppleScript for Apple Music and Spotify;
/// - Public `NX_KEYTYPE_PLAY` system-defined media key via `CGEvent.post(tap: .cghidEventTap)`
///   when Accessibility permission (`AXIsProcessTrusted()`) is granted for universal players
///   (QQ Music, NetEase Cloud Music, YesPlayMusic, etc.).
public enum MediaPlaybackController {
    /// Checks whether this process has macOS Accessibility trust for posting media key events.
    public static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Opens the standard macOS Accessibility permission prompt and System Settings pane
    /// so subsequent clicks always give immediate visual feedback even after dismissing the one-time system dialog.
    public static func promptAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Plays or pauses the active music player using official public macOS APIs.
    @discardableResult
    public static func setMusicPlayback(playing: Bool, appName: String?) -> MediaControlResult {
        let trimmed = appName?.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Official AppleScript direct control for Apple Music & Spotify (no Accessibility prompt needed)
        if trimmed == "Apple Music" {
            let cmd = playing ? "play" : "pause"
            if runAppleScript("tell application \"Music\" to \(cmd)") {
                return .succeeded("Apple Music")
            }
        } else if trimmed == "Spotify" {
            let cmd = playing ? "play" : "pause"
            if runAppleScript("tell application \"Spotify\" to \(cmd)") {
                return .succeeded("Spotify")
            }
        }

        // 2. Universal players (QQ 音乐 / 网易云音乐 / etc.): public NX_KEYTYPE_PLAY media key
        let targetName = (trimmed?.isEmpty == false) ? trimmed! : L("音乐 App", "Music App")
        guard AXIsProcessTrusted() else {
            return .needsAccessibilityPermission(targetName)
        }

        let posted = postPlayPauseMediaKey()
        return posted ? .succeeded(targetName) : .noActivePlayer
    }

    // MARK: - Internal Public API Bridges

    private static func runAppleScript(_ source: String) -> Bool {
        guard let script = NSAppleScript(source: source) else { return false }
        var errorDict: NSDictionary?
        _ = script.executeAndReturnError(&errorDict)
        return errorDict == nil
    }

    private static func postPlayPauseMediaKey() -> Bool {
        // NX_KEYTYPE_PLAY = 16; keyDown = 0x0A, keyUp = 0x0B
        let keyCode = 16
        let downData1 = (keyCode << 16) | (0x0A << 8)
        let upData1 = (keyCode << 16) | (0x0B << 8)

        guard let keyDown = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: 0x0A00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: downData1,
            data2: -1
        )?.cgEvent,
        let keyUp = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: 0x0B00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: upData1,
            data2: -1
        )?.cgEvent else {
            return false
        }

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
#endif
