import Foundation
import CoreGraphics

/// High-performance RGBA8888 pixel surface backed by raw memory for crisp Nearest-Neighbor pixel art.
/// Uses pure native `while` loops (zero Swift `ClosedRange` / generic `min`/`max` overhead),
/// fixed-point Screen/Alpha blending, cached hex shading, and zero-CGImage `SKMutableTexture` row-flip copies.
public final class PixelBuffer: @unchecked Sendable {
    public let width: Int
    public let height: Int
    public let byteCount: Int
    private let rawPtr: UnsafeMutablePointer<UInt8>
    private let u32Ptr: UnsafeMutablePointer<UInt32>
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var hexCache: [String: (UInt8, UInt8, UInt8)] = [:]

    private static let hexChars: [UInt8] = Array("0123456789ABCDEF".utf8)
    private static let shadeCacheLock = NSLock()
    private nonisolated(unsafe) static var shadeCache: [UInt64: String] = [:]

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.byteCount = width * height * 4
        self.rawPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: byteCount)
        self.rawPtr.initialize(repeating: 0, count: byteCount)
        self.u32Ptr = UnsafeMutableRawPointer(rawPtr).bindMemory(to: UInt32.self, capacity: width * height)
    }

    deinit {
        rawPtr.deallocate()
    }

    public func clear() {
        memset(rawPtr, 0, byteCount)
    }

    /// Single-call `memcpy` from another same-sized `PixelBuffer` (used for static architecture caching).
    @inline(__always)
    public func copyFrom(_ source: PixelBuffer) {
        guard source.width == width, source.height == height else { return }
        memcpy(rawPtr, source.rawPtr, byteCount)
    }

    /// Copies RGBA8888 pixel data with vertical Y-flip into `dst` (e.g. `SKMutableTexture.modifyPixelData`),
    /// avoiding per-frame `Data` + `CGImage` + `SKTexture` GPU texture churn.
    public func copyRGBAFlippedY(into dst: UnsafeMutableRawPointer) {
        let rowBytes = width &* 4
        let srcBase = UnsafeRawPointer(rawPtr)
        var y = 0
        let h = height
        while y < h {
            let srcOffset = y &* rowBytes
            let dstOffset = (h &- 1 &- y) &* rowBytes
            memcpy(dst.advanced(by: dstOffset), srcBase.advanced(by: srcOffset), rowBytes)
            y &+= 1
        }
    }

    /// Zero-allocation RGBA8888 → BGRA8888 (`kCVPixelFormatType_32BGRA`, `'BGRA'`) row copy directly into
    /// a locked `IOSurface` backing buffer, eliminating per-frame `CGImage` & Metal texture uploads.
    public func copyBGRA(into dst: UnsafeMutablePointer<UInt8>, bytesPerRow: Int) {
        let w = width
        let h = height
        let src32 = u32Ptr
        if (bytesPerRow & 3) == 0 && (Int(bitPattern: dst) & 3) == 0 {
            let dstStride32 = bytesPerRow >> 2
            let dst32 = UnsafeMutableRawPointer(dst).bindMemory(to: UInt32.self, capacity: dstStride32 &* h)
            var y = 0
            var srcRow = 0
            var dstRow = 0
            while y < h {
                var x = 0
                while x < w {
                    let px = src32[srcRow &+ x]
                    dst32[dstRow &+ x] = (px & 0xFF00_FF00) | ((px & 0x00FF_0000) >> 16) | ((px & 0x0000_00FF) << 16)
                    x &+= 1
                }
                srcRow &+= w
                dstRow &+= dstStride32
                y &+= 1
            }
        } else {
            let src = rawPtr
            let srcStride = w &* 4
            var y = 0
            var sRow = 0
            var dRow = 0
            while y < h {
                var x = 0
                var sIdx = sRow
                var dIdx = dRow
                while x < w {
                    dst[dIdx] = src[sIdx &+ 2]
                    dst[dIdx &+ 1] = src[sIdx &+ 1]
                    dst[dIdx &+ 2] = src[sIdx]
                    dst[dIdx &+ 3] = src[sIdx &+ 3]
                    x &+= 1
                    sIdx &+= 4
                    dIdx &+= 4
                }
                sRow &+= srcStride
                dRow &+= bytesPerRow
                y &+= 1
            }
        }
    }

    @inline(__always)
    private func resolveHex(_ hex: String) -> (UInt8, UInt8, UInt8) {
        if let hit = hexCache[hex] { return hit }
        let parsed = Self.parseHex(hex)
        if hexCache.count < 512 {
            hexCache[hex] = parsed
        }
        return parsed
    }

    public func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String) {
        let (r, g, b) = resolveHex(hex)
        fillRect(x, y, w, h, r: r, g: g, b: b)
    }

    public func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, r: UInt8, g: UInt8, b: UInt8) {
        let x0 = x < 0 ? 0 : x
        let y0 = y < 0 ? 0 : y
        let x1Raw = x &+ w
        let y1Raw = y &+ h
        let x1 = x1Raw > width ? width : x1Raw
        let y1 = y1Raw > height ? height : y1Raw
        guard x0 < x1 && y0 < y1 else { return }

        // Little-endian RGBA8888 packed UInt32
        let packed: UInt32 = UInt32(r) | (UInt32(g) << 8) | (UInt32(b) << 16) | 0xFF00_0000
        let span = x1 &- x0
        let strideW = width
        let dst32 = u32Ptr
        var rowBase = y0 &* strideW &+ x0
        var py = y0
        while py < y1 {
            var i = 0
            while i < span {
                dst32[rowBase &+ i] = packed
                i &+= 1
            }
            rowBase &+= strideW
            py &+= 1
        }
    }

    public func blendRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String, alpha: Double) {
        let (r, g, b) = resolveHex(hex)
        blendRect(x, y, w, h, r: r, g: g, b: b, alpha: alpha)
    }

    public func blendRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, r: UInt8, g: UInt8, b: UInt8, alpha: Double) {
        if alpha <= 0.002 { return }
        if alpha >= 0.996 {
            fillRect(x, y, w, h, r: r, g: g, b: b)
            return
        }
        let x0 = x < 0 ? 0 : x
        let y0 = y < 0 ? 0 : y
        let x1Raw = x &+ w
        let y1Raw = y &+ h
        let x1 = x1Raw > width ? width : x1Raw
        let y1 = y1Raw > height ? height : y1Raw
        guard x0 < x1 && y0 < y1 else { return }

        // Fast 8-bit fixed-point alpha blend
        let aInt = Int(alpha * 256.0)
        let invInt = 256 &- aInt
        let sr = Int(r) &* aInt
        let sg = Int(g) &* aInt
        let sb = Int(b) &* aInt
        let dst = rawPtr
        let rowBytes = width &* 4
        let startCol = x0 &* 4
        let endCol = x1 &* 4

        var rowOffset = y0 &* rowBytes
        var py = y0
        while py < y1 {
            var idx = rowOffset &+ startCol
            let rowEnd = rowOffset &+ endCol
            while idx < rowEnd {
                dst[idx] = UInt8((Int(dst[idx]) &* invInt &+ sr) >> 8)
                dst[idx &+ 1] = UInt8((Int(dst[idx &+ 1]) &* invInt &+ sg) >> 8)
                dst[idx &+ 2] = UInt8((Int(dst[idx &+ 2]) &* invInt &+ sb) >> 8)
                dst[idx &+ 3] = 255
                idx &+= 4
            }
            rowOffset &+= rowBytes
            py &+= 1
        }
    }

    /// Fast fixed-point Screen-blend for luminous warm lamp cones & theater glow without muddy brown boxes.
    @inline(__always)
    public func screenPixel(_ x: Int, _ y: Int, r: Double, g: Double, b: Double, alpha: Double) {
        guard x >= 0, x < width, y >= 0, y < height, alpha > 0.002 else { return }
        let idx = (y &* width &+ x) &* 4
        let sr = Int(r * alpha)
        let sg = Int(g * alpha)
        let sb = Int(b * alpha)
        let dr = Int(rawPtr[idx])
        let dg = Int(rawPtr[idx &+ 1])
        let db = Int(rawPtr[idx &+ 2])
        let nr = dr &+ sr &- ((dr &* sr) >> 8)
        let ng = dg &+ sg &- ((dg &* sg) >> 8)
        let nb = db &+ sb &- ((db &* sb) >> 8)
        rawPtr[idx] = UInt8(nr > 255 ? 255 : (nr < 0 ? 0 : nr))
        rawPtr[idx &+ 1] = UInt8(ng > 255 ? 255 : (ng < 0 ? 0 : ng))
        rawPtr[idx &+ 2] = UInt8(nb > 255 ? 255 : (nb < 0 ? 0 : nb))
        rawPtr[idx &+ 3] = 255
    }

    public func strokeRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, hex: String, alpha: Double = 1.0) {
        let (r, g, b) = resolveHex(hex)
        blendRect(x, y, w, 1, r: r, g: g, b: b, alpha: alpha)
        blendRect(x, y &+ h &- 1, w, 1, r: r, g: g, b: b, alpha: alpha)
        blendRect(x, y, 1, h, r: r, g: g, b: b, alpha: alpha)
        blendRect(x &+ w &- 1, y, 1, h, r: r, g: g, b: b, alpha: alpha)
    }

    /// Physically accurate downward trapezoidal light cone using hoisted row math & 8-bit fixed-point Screen blend.
    public func drawLampCone(
        topY: Int,
        botY: Int,
        topLeftX: Double,
        topRightX: Double,
        botLeftX: Double,
        botRightX: Double,
        topRGB: (Double, Double, Double),
        botRGB: (Double, Double, Double),
        topAlpha: Double,
        botAlpha: Double
    ) {
        guard botY > topY else { return }
        let invSpanY = 1.0 / Double(botY &- topY)
        let dst = rawPtr
        let w = width
        let h = height
        let rowStride = w &* 4
        let yStart = topY < 0 ? 0 : topY
        let yEnd = botY >= h ? (h &- 1) : botY
        guard yStart <= yEnd else { return }

        let dLeftX = botLeftX - topLeftX
        let dRightX = botRightX - topRightX
        let dR = botRGB.0 - topRGB.0
        let dG = botRGB.1 - topRGB.1
        let dB = botRGB.2 - topRGB.2
        let dAlpha = botAlpha - topAlpha

        var py = yStart
        var rowBase = py &* rowStride
        while py <= yEnd {
            let t = Double(py &- topY) * invSpanY
            let lx = topLeftX + dLeftX * t
            let rx = topRightX + dRightX * t
            let baseA = topAlpha + dAlpha * t
            if baseA > 0.002 {
                let rInt = Int(topRGB.0 + dR * t)
                let gInt = Int(topRGB.1 + dG * t)
                let bInt = Int(topRGB.2 + dB * t)
                let baseA256 = baseA * 256.0
                let fullA256 = Int(baseA256)

                let xStartRaw = Int(floor(lx))
                let xEndRaw = Int(ceil(rx))
                let xStart = xStartRaw < 0 ? 0 : xStartRaw
                let xEnd = xEndRaw >= w ? (w &- 1) : xEndRaw

                // Split row into [left feathered 2px] + [constant-alpha interior span (zero Double math!)] + [right feathered 2px]
                let innerStartRaw = Int(ceil(lx + 2.0))
                let innerEndRaw = Int(floor(rx - 2.0))
                let innerStart = innerStartRaw > xStart ? innerStartRaw : xStart
                let innerEnd = innerEndRaw < xEnd ? innerEndRaw : xEnd

                // 1. Left feathered edge (at most 2 pixels)
                var px = xStart
                let leftLimit = innerStart <= innerEnd ? innerStart : (xEnd &+ 1)
                var idx = rowBase &+ (px &* 4)
                while px < leftLimit {
                    let fpx = Double(px)
                    let distL = fpx - lx
                    let distR = rx - fpx
                    let minDist = distL < distR ? distL : distR
                    let edgeRaw = minDist * 0.5
                    if edgeRaw > 0.01 {
                        let edge = edgeRaw < 1.0 ? edgeRaw : 1.0
                        let a256 = Int(baseA256 * edge)
                        if a256 > 0 {
                            let sr = (rInt &* a256) >> 8
                            let sg = (gInt &* a256) >> 8
                            let sb = (bInt &* a256) >> 8
                            let dr = Int(dst[idx])
                            let dg = Int(dst[idx &+ 1])
                            let db = Int(dst[idx &+ 2])
                            let nr = dr &+ sr &- ((dr &* sr) >> 8)
                            let ng = dg &+ sg &- ((dg &* sg) >> 8)
                            let nb = db &+ sb &- ((db &* sb) >> 8)
                            dst[idx] = UInt8(nr > 255 ? 255 : nr)
                            dst[idx &+ 1] = UInt8(ng > 255 ? 255 : ng)
                            dst[idx &+ 2] = UInt8(nb > 255 ? 255 : nb)
                            dst[idx &+ 3] = 255
                        }
                    }
                    px &+= 1
                    idx &+= 4
                }

                // 2. Interior constant-alpha span (96%+ of pixels — pure hoisted integer Screen blend!)
                if innerStart <= innerEnd && fullA256 > 0 {
                    let sr = (rInt &* fullA256) >> 8
                    let sg = (gInt &* fullA256) >> 8
                    let sb = (bInt &* fullA256) >> 8
                    px = innerStart
                    idx = rowBase &+ (px &* 4)
                    while px <= innerEnd {
                        let dr = Int(dst[idx])
                        let dg = Int(dst[idx &+ 1])
                        let db = Int(dst[idx &+ 2])
                        let nr = dr &+ sr &- ((dr &* sr) >> 8)
                        let ng = dg &+ sg &- ((dg &* sg) >> 8)
                        let nb = db &+ sb &- ((db &* sb) >> 8)
                        dst[idx] = UInt8(nr > 255 ? 255 : nr)
                        dst[idx &+ 1] = UInt8(ng > 255 ? 255 : ng)
                        dst[idx &+ 2] = UInt8(nb > 255 ? 255 : nb)
                        dst[idx &+ 3] = 255
                        px &+= 1
                        idx &+= 4
                    }

                    // 3. Right feathered edge (at most 2 pixels)
                    while px <= xEnd {
                        let fpx = Double(px)
                        let distL = fpx - lx
                        let distR = rx - fpx
                        let minDist = distL < distR ? distL : distR
                        let edgeRaw = minDist * 0.5
                        if edgeRaw > 0.01 {
                            let edge = edgeRaw < 1.0 ? edgeRaw : 1.0
                            let a256 = Int(baseA256 * edge)
                            if a256 > 0 {
                                let srE = (rInt &* a256) >> 8
                                let sgE = (gInt &* a256) >> 8
                                let sbE = (bInt &* a256) >> 8
                                let dr = Int(dst[idx])
                                let dg = Int(dst[idx &+ 1])
                                let db = Int(dst[idx &+ 2])
                                let nr = dr &+ srE &- ((dr &* srE) >> 8)
                                let ng = dg &+ sgE &- ((dg &* sgE) >> 8)
                                let nb = db &+ sbE &- ((db &* sbE) >> 8)
                                dst[idx] = UInt8(nr > 255 ? 255 : nr)
                                dst[idx &+ 1] = UInt8(ng > 255 ? 255 : ng)
                                dst[idx &+ 2] = UInt8(nb > 255 ? 255 : nb)
                                dst[idx &+ 3] = 255
                            }
                        }
                        px &+= 1
                        idx &+= 4
                    }
                }
            }
            py &+= 1
            rowBase &+= rowStride
        }
    }

    /// Unclipped smooth radial screen glow using sqrt-free quadratic falloff `(1 - d²/r²)²`.
    public func drawRadialGlow(
        cx: Double,
        cy: Double,
        radius: Double,
        r: Double,
        g: Double,
        b: Double,
        maxAlpha: Double
    ) {
        guard radius > 0, maxAlpha > 0.002 else { return }
        let w = width
        let h = height
        let x0Raw = Int(floor(cx - radius))
        let x1Raw = Int(ceil(cx + radius))
        let y0Raw = Int(floor(cy - radius))
        let y1Raw = Int(ceil(cy + radius))
        let x0 = x0Raw < 0 ? 0 : x0Raw
        let x1 = x1Raw >= w ? (w &- 1) : x1Raw
        let y0 = y0Raw < 0 ? 0 : y0Raw
        let y1 = y1Raw >= h ? (h &- 1) : y1Raw
        guard x0 <= x1 && y0 <= y1 else { return }

        let r2 = radius * radius
        let invR2 = 1.0 / r2
        let rInt = Int(r)
        let gInt = Int(g)
        let bInt = Int(b)
        let maxA256 = maxAlpha * 256.0
        let dst = rawPtr
        let rowStride = w &* 4

        var py = y0
        var rowBase = py &* rowStride
        while py <= y1 {
            let dy = Double(py) - cy
            let dy2 = dy * dy
            let rem = r2 - dy2
            if rem > 0 {
                let span = sqrt(rem)
                let rx0Raw = Int(ceil(cx - span))
                let rx1Raw = Int(floor(cx + span))
                let rx0 = rx0Raw > x0 ? rx0Raw : x0
                let rx1 = rx1Raw < x1 ? rx1Raw : x1
                if rx0 <= rx1 {
                    var px = rx0
                    var idx = rowBase &+ (px &* 4)
                    while px <= rx1 {
                        let dx = Double(px) - cx
                        let t = 1.0 - (dx * dx + dy2) * invR2
                        let a256 = Int(maxA256 * t * t)
                        if a256 > 1 {
                            let sr = (rInt &* a256) >> 8
                            let sg = (gInt &* a256) >> 8
                            let sb = (bInt &* a256) >> 8
                            let dr = Int(dst[idx])
                            let dg = Int(dst[idx &+ 1])
                            let db = Int(dst[idx &+ 2])
                            let nr = dr &+ sr &- ((dr &* sr) >> 8)
                            let ng = dg &+ sg &- ((dg &* sg) >> 8)
                            let nb = db &+ sb &- ((db &* sb) >> 8)
                            dst[idx] = UInt8(nr > 255 ? 255 : nr)
                            dst[idx &+ 1] = UInt8(ng > 255 ? 255 : ng)
                            dst[idx &+ 2] = UInt8(nb > 255 ? 255 : nb)
                            dst[idx &+ 3] = 255
                        }
                        px &+= 1
                        idx &+= 4
                    }
                }
            }
            py &+= 1
            rowBase &+= rowStride
        }
    }

    /// Copy another PixelBuffer (e.g. 32x32 Duty Officer Badge) cleanly at (destX, destY) with pre-clipped loops.
    public func blit(from source: PixelBuffer, destX: Int, destY: Int) {
        let sW = source.width
        let sH = source.height
        let dW = width
        let dH = height

        let sx0 = destX < 0 ? -destX : 0
        let sy0 = destY < 0 ? -destY : 0
        let sx1Raw = dW &- destX
        let sy1Raw = dH &- destY
        let sx1 = sx1Raw < sW ? sx1Raw : sW
        let sy1 = sy1Raw < sH ? sy1Raw : sH
        guard sx0 < sx1 && sy0 < sy1 else { return }

        let src = source.rawPtr
        let dst = rawPtr
        let sStride = sW &* 4
        let dStride = dW &* 4

        var sy = sy0
        while sy < sy1 {
            var sIdx = sy &* sStride &+ (sx0 &* 4)
            var dIdx = (destY &+ sy) &* dStride &+ ((destX &+ sx0) &* 4)
            var sx = sx0
            while sx < sx1 {
                if src[sIdx &+ 3] != 0 {
                    dst[dIdx] = src[sIdx]
                    dst[dIdx &+ 1] = src[sIdx &+ 1]
                    dst[dIdx &+ 2] = src[sIdx &+ 2]
                    dst[dIdx &+ 3] = 255
                }
                sx &+= 1
                sIdx &+= 4
                dIdx &+= 4
            }
            sy &+= 1
        }
    }

    public func makeCGImage() -> CGImage? {
        let data = Data(bytes: rawPtr, count: byteCount) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    /// Zero-allocation fast ASCII `#RRGGBB` hex parser.
    public static func parseHex(_ hex: String) -> (UInt8, UInt8, UInt8) {
        var val: UInt32 = 0
        var digits = 0
        for byte in hex.utf8 {
            if byte == 0x23 { continue } // '#'
            let nibble: UInt32
            if byte >= 0x30 && byte <= 0x39 {
                nibble = UInt32(byte &- 0x30)
            } else if byte >= 0x41 && byte <= 0x46 {
                nibble = UInt32(byte &- 0x37)
            } else if byte >= 0x61 && byte <= 0x66 {
                nibble = UInt32(byte &- 0x57)
            } else {
                return (255, 255, 255)
            }
            val = (val << 4) | nibble
            digits &+= 1
        }
        guard digits == 6 else { return (255, 255, 255) }
        return (UInt8((val >> 16) & 0xFF), UInt8((val >> 8) & 0xFF), UInt8(val & 0xFF))
    }

    /// Fast lookup-table hex shader with lightweight cache (zero `String(format:)` overhead!).
    public static func shadeHex(_ hex: String, factor: Double) -> String {
        let (r, g, b) = parseHex(hex)
        let fQuant = Int((factor * 100.0).rounded())
        let cacheKey: UInt64 = (UInt64(r) << 40) | (UInt64(g) << 32) | (UInt64(b) << 24) | UInt64(UInt32(bitPattern: Int32(truncatingIfNeeded: fQuant)))

        shadeCacheLock.lock()
        if let hit = shadeCache[cacheKey] {
            shadeCacheLock.unlock()
            return hit
        }
        shadeCacheLock.unlock()

        let nrRaw: Int
        let ngRaw: Int
        let nbRaw: Int
        if factor >= 0 {
            nrRaw = Int(Double(r) + (255.0 - Double(r)) * factor)
            ngRaw = Int(Double(g) + (255.0 - Double(g)) * factor)
            nbRaw = Int(Double(b) + (255.0 - Double(b)) * factor)
        } else {
            let mult = 1.0 + factor
            nrRaw = Int(Double(r) * mult)
            ngRaw = Int(Double(g) * mult)
            nbRaw = Int(Double(b) * mult)
        }
        let nr = nrRaw < 0 ? 0 : (nrRaw > 255 ? 255 : nrRaw)
        let ng = ngRaw < 0 ? 0 : (ngRaw > 255 ? 255 : ngRaw)
        let nb = nbRaw < 0 ? 0 : (nbRaw > 255 ? 255 : nbRaw)

        let bytes: [UInt8] = [
            0x23,
            hexChars[nr >> 4], hexChars[nr & 0xF],
            hexChars[ng >> 4], hexChars[ng & 0xF],
            hexChars[nb >> 4], hexChars[nb & 0xF]
        ]
        let out = String(decoding: bytes, as: UTF8.self)

        shadeCacheLock.lock()
        if shadeCache.count < 1024 {
            shadeCache[cacheKey] = out
        }
        shadeCacheLock.unlock()
        return out
    }
}
