import Foundation
import CoreGraphics
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision
import PawStatCore

/// 100% On-Device Apple Vision + Perceptual CIE-Lab K-Means Photo-to-Pixel-Pet Analyzer.
/// Zero network requests, zero photo storage, zero external API keys required.
public enum PetPhotoAnalyzer {
    /// Backward-compatible entry point forwarding to `analyzeLocally`.
    public static func extractLocally(
        fromImageData data: Data,
        petName: String = L("我的小宠", "My Pet"),
        preferredSpecies: PetSpecies = .cat
    ) -> AIPetCustomizationResult? {
        analyzeLocally(fromImageData: data, petName: petName, preferredSpecies: preferredSpecies)
    }

    // MARK: - Color Space Primitives (sRGB <-> Perceptual CIE-Lab D65)

    private struct RGB: Equatable {
        let r: Int
        let g: Int
        let b: Int

        var hex: String {
            String(format: "#%02X%02X%02X", min(255, max(0, r)), min(255, max(0, g)), min(255, max(0, b)))
        }

        var saturation: Double {
            let mx = max(r, max(g, b))
            let mn = min(r, min(g, b))
            guard mx > 0 else { return 0 }
            return Double(mx - mn) / Double(mx)
        }

        var lab: Lab {
            @inline(__always)
            func toLinear(_ c8: Int) -> Double {
                let c = Double(min(255, max(0, c8))) / 255.0
                return c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
            }
            let rl = toLinear(r)
            let gl = toLinear(g)
            let bl = toLinear(b)

            let x = (0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl) / 0.95047
            let y = (0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl) / 1.00000
            let z = (0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl) / 1.08883

            @inline(__always)
            func f(_ t: Double) -> Double {
                t > 0.008856 ? cbrt(t) : (7.787 * t + 16.0 / 116.0)
            }
            let fx = f(x)
            let fy = f(y)
            let fz = f(z)

            return Lab(
                L: 116.0 * fy - 16.0,
                a: 500.0 * (fx - fy),
                b: 200.0 * (fy - fz)
            )
        }

        func scaled(_ factor: Double) -> RGB {
            RGB(
                r: min(255, max(0, Int(round(Double(r) * factor)))),
                g: min(255, max(0, Int(round(Double(g) * factor)))),
                b: min(255, max(0, Int(round(Double(b) * factor))))
            )
        }

        func blended(with other: RGB, weight: Double) -> RGB {
            let w = min(1.0, max(0.0, weight))
            let inv = 1.0 - w
            return RGB(
                r: min(255, max(0, Int(round(Double(r) * inv + Double(other.r) * w)))),
                g: min(255, max(0, Int(round(Double(g) * inv + Double(other.g) * w)))),
                b: min(255, max(0, Int(round(Double(b) * inv + Double(other.b) * w))))
            )
        }

        /// Gentle pixel-art harmonization keeping hue & identity faithful while avoiding muddy blacks or blown whites.
        func harmonizedForPixelCoat() -> RGB {
            let l = lab.L
            if l < 13.0 {
                // Lift pitch-black slightly to rich pixel charcoal so eyes & contours read crisply
                return self.blended(with: RGB(r: 38, g: 42, b: 54), weight: 0.55)
            }
            if l > 95.5 {
                // Soften pure clipped white slightly to warm cream-white for cozy pixel contrast
                return self.blended(with: RGB(r: 246, g: 242, b: 235), weight: 0.45)
            }
            return self
        }
    }

    private struct Lab: Equatable {
        let L: Double
        let a: Double
        let b: Double

        var chroma: Double {
            sqrt(a * a + b * b)
        }

        @inline(__always)
        func distanceSq(to other: Lab) -> Double {
            let dL = L - other.L
            let da = a - other.a
            let db = b - other.b
            return dL * dL + da * da + db * db
        }

        func distance(to other: Lab) -> Double {
            sqrt(distanceSq(to: other))
        }
    }

    private struct LabPixel {
        let x: Int
        let y: Int
        let rgb: RGB
        let lab: Lab
        let weight: Double
    }

    private struct ColorCluster {
        var rgb: RGB
        var lab: Lab
        var ratio: Double

        var isWarmOrange: Bool {
            lab.a > 7.5 && lab.b > 17.5 && lab.L >= 30.0 && lab.L <= 84.0
        }

        var isDark: Bool {
            lab.L < 31.0 || (lab.L < 36.0 && lab.b < 22.0 && lab.a < 12.0)
        }

        var isWhiteOrCream: Bool {
            lab.L > 76.0 && lab.chroma < 21.0
        }

        var isCoolBlueGrey: Bool {
            lab.L >= 30.0 && lab.L <= 74.0 && lab.chroma < 22.0 && lab.b < 6.0 && lab.a < 8.0
        }

        var isWarmBrown: Bool {
            lab.L >= 26.0 && lab.L <= 66.0 && lab.a >= 3.0 && lab.b >= 10.0
        }
    }

    private struct PoseAnatomySignals {
        var detectedPose: Bool = false
        var primaryEyeRGB: RGB?
        var secondaryEyeRGB: RGB?
        var isHeterochromia: Bool = false
        var noseRGB: RGB?
        var earStyleHint: PetEarStyle?
        var earTipLum: Double?
        var torsoLum: Double?
        var neckBibRGB: RGB?
        var neckHasWhiteScarf: Bool = false
        var collarRGB: RGB?
        var whitePawsDetected: Bool = false
        var whiteTailTipDetected: Bool = false
        var bodyTypeHint: PetBodyType?
    }

    // MARK: - 5-Stage On-Device Apple Vision + CIE-Lab K-Means Analyzer

    /// Analyzes a pet photo completely on-device using Apple Vision (species, foreground matting,
    /// 25-joint animal pose) + perceptual CIE-Lab K-Means (`k = 4`) + stripe gradient variance,
    /// returning a tailored `PetGenome` v2 and synthesized 32×32 PNG duty badge.
    public static func analyzeLocally(
        fromImageData data: Data,
        petName: String = L("我的小宠", "My Pet"),
        preferredSpecies: PetSpecies? = nil
    ) -> AIPetCustomizationResult? {
        guard !data.isEmpty,
              let uprightCG = decodeUprightCGImage(from: data) else {
            return nil
        }

        let sampleSize = 96
        guard let rgba = renderRGBA(cgImage: uprightCG, size: sampleSize) else {
            return nil
        }

        // Vision handler on upright image (shared across Stages 1, 2, 3)
        let visionHandler = VNImageRequestHandler(cgImage: uprightCG, options: [:])
        var usedVisionSignal = false

        // --- Stage 1: Animal Species & Bounding Box (`VNRecognizeAnimalsRequest`, macOS 10.15+ / iOS 13+) ---
        var detectedSpecies: PetSpecies? = nil
        var animalBBox: CGRect? = nil
        let animalReq = VNRecognizeAnimalsRequest()
        if (try? visionHandler.perform([animalReq])) != nil,
           let bestAnimal = animalReq.results?
                .sorted(by: { $0.confidence > $1.confidence })
                .first(where: { $0.confidence >= 0.35 }) {
            usedVisionSignal = true
            animalBBox = expandNormalizedRect(bestAnimal.boundingBox, margin: 0.06)
            if let topLabel = bestAnimal.labels.sorted(by: { $0.confidence > $1.confidence }).first?.identifier.lowercased() {
                if topLabel.contains("dog") {
                    detectedSpecies = .dog
                } else if topLabel.contains("cat") {
                    detectedSpecies = .cat
                }
            }
        }

        let species: PetSpecies = preferredSpecies ?? detectedSpecies ?? .cat

        // --- Stage 2: Hair-Level Foreground Subject Matting (`VNGenerateForegroundInstanceMaskRequest`, macOS 14+ / iOS 17+) ---
        var foregroundMask: [UInt8]? = nil
        var maskUsedVision = false
        if #available(macOS 14.0, iOS 17.0, *) {
            if let rawMask = extractForegroundMask96(handler: visionHandler, size: sampleSize) {
                var refined = rawMask
                if let bbox = animalBBox {
                    applyNormalizedBBoxClip(bbox, toMask: &refined, size: sampleSize)
                }
                let fgCount = refined.reduce(0) { $0 + ($1 >= 110 ? 1 : 0) }
                let totalPx = sampleSize * sampleSize
                // Accept Vision foreground mask when it genuinely isolates a subject (2.5% ... 96% of frame)
                if fgCount >= Int(Double(totalPx) * 0.025) && fgCount <= Int(Double(totalPx) * 0.96) {
                    foregroundMask = refined
                    maskUsedVision = true
                    usedVisionSignal = true
                }
            }
        }

        // Graceful fallback mask when Vision matting unavailable (e.g. iOS 16 or synthetic flat test PNGs)
        if foregroundMask == nil {
            foregroundMask = buildFallbackMask(rgba: rgba, size: sampleSize, animalBBox: animalBBox)
        }
        let activeMask = foregroundMask!

        // Collect foreground pixels in CIE-Lab space
        let fgPixels = collectForegroundLabPixels(rgba: rgba, mask: activeMask, size: sampleSize)
        guard !fgPixels.isEmpty else { return nil }

        // --- Stage 4A: Perceptual CIE-Lab K-Means (k = 4, deterministic k-means++, 12 iterations) ---
        let clusters = runPerceptualLabKMeans(pixels: fgPixels, k: 4, iterations: 12)
        guard let dominantCluster = clusters.first else { return nil }

        // Compute foreground stripe gradient / local luminance variance
        let stripeScore = computeStripeEnergy(rgba: rgba, mask: activeMask, size: sampleSize)

        // --- Stage 3: 25-Joint Anatomical Pose Sampling (`VNDetectAnimalBodyPoseRequest`, macOS 14+ / iOS 17+) ---
        var poseSignals = PoseAnatomySignals()
        if #available(macOS 14.0, iOS 17.0, *) {
            poseSignals = extractAnimalPoseSignals(
                handler: visionHandler,
                rgba: rgba,
                mask: activeMask,
                size: sampleSize,
                species: species,
                primaryLab: dominantCluster.lab
            )
            if poseSignals.detectedPose {
                usedVisionSignal = true
            }
        }

        // Estimate body proportions from foreground mask if pose didn't provide one
        let bodyType = poseSignals.bodyTypeHint ?? inferBodyTypeFromMask(mask: activeMask, size: sampleSize)

        // --- Stage 4B: Coat Pattern Classification & Palette Harmonization ---
        let orangeClusters = clusters.filter(\.isWarmOrange)
        let darkClusters = clusters.filter(\.isDark)
        let whiteClusters = clusters.filter(\.isWhiteOrCream)
        let blueGreyClusters = clusters.filter(\.isCoolBlueGrey)

        let orangeRatio = orangeClusters.reduce(0.0) { $0 + $1.ratio }
        let darkRatio = darkClusters.reduce(0.0) { $0 + $1.ratio }
        let whiteRatio = whiteClusters.reduce(0.0) { $0 + $1.ratio }
        let blueGreyRatio = blueGreyClusters.reduce(0.0) { $0 + $1.ratio }

        let poseIndicatesPointed: Bool = {
            guard let earL = poseSignals.earTipLum, let torsoL = poseSignals.torsoLum else { return false }
            return torsoL > 62.0 && earL < 46.0 && (torsoL - earL) > 22.0
        }()

        let clusterIndicatesPointed: Bool = {
            guard dominantCluster.lab.L > 64.0,
                  whiteRatio >= 0.48,
                  let darkExtremity = darkClusters.first,
                  darkExtremity.ratio >= 0.05 && darkExtremity.ratio <= 0.28,
                  orangeRatio < 0.10,
                  stripeScore < 0.18 else {
                return false
            }
            return true
        }()

        let pattern: String
        let breedHint: String
        var primaryFur: RGB
        var secondaryFur: RGB
        var bellyFur: RGB
        var foreheadM = false
        var backStripes = false
        var whitePaws = poseSignals.whitePawsDetected
        var whiteTailTip = poseSignals.whiteTailTipDetected
        var whiteScarf = poseSignals.neckHasWhiteScarf
        var eyePatch: PetEyePatch = .none

        if orangeRatio >= 0.10 && darkRatio >= 0.10 && whiteRatio >= 0.14 {
            // Calico (三花): orange + dark brown/black + white/cream
            pattern = "calico"
            breedHint = species == .dog ? L("三色柯基 / 斑点犬", "Tricolor Corgi / Spotted Dog") : L("三花猫", "Calico Cat")
            primaryFur = (whiteClusters.first?.rgb ?? RGB(r: 250, g: 244, b: 235)).harmonizedForPixelCoat()
            secondaryFur = (orangeClusters.first?.rgb ?? RGB(r: 234, g: 148, b: 70)).harmonizedForPixelCoat()
            bellyFur = RGB(r: 252, g: 249, b: 244)
            whitePaws = true
            eyePatch = .right
        } else if darkRatio >= 0.20 && whiteRatio >= 0.16 && orangeRatio < 0.10 {
            // Tuxedo / Bicolor (奶牛 / 边牧): crisp dark primary + bright white belly/secondary (NEVER muddy grey!)
            pattern = species == .dog ? "bicolor" : "tuxedo"
            breedHint = species == .dog ? L("边牧双色犬", "Border Collie Bicolor") : L("奶牛猫", "Tuxedo Cat")
            primaryFur = (darkClusters.first?.rgb ?? RGB(r: 36, g: 40, b: 50)).harmonizedForPixelCoat()
            let cleanWhite = (whiteClusters.first?.rgb ?? RGB(r: 248, g: 246, b: 242)).harmonizedForPixelCoat()
            secondaryFur = cleanWhite
            bellyFur = cleanWhite
            whitePaws = true
            whiteScarf = true
        } else if poseIndicatesPointed || clusterIndicatesPointed {
            // Siamese / Seal Point (重点色)
            pattern = "seal_point"
            breedHint = species == .dog ? L("奶油重点色犬", "Cream Point Dog") : L("重点色猫", "Seal Point Cat")
            primaryFur = (whiteClusters.first?.rgb ?? dominantCluster.rgb).harmonizedForPixelCoat()
            secondaryFur = (darkClusters.first?.rgb ?? RGB(r: 90, g: 64, b: 51)).harmonizedForPixelCoat()
            bellyFur = primaryFur.blended(with: RGB(r: 253, g: 248, b: 240), weight: 0.65)
        } else if dominantCluster.lab.L >= 26.0 && dominantCluster.lab.L <= 80.0 && stripeScore >= 0.10 {
            // Tabby / Tabby Bicolor (虎斑 / 橘白虎斑 / 美短)
            let isOrangeTabby = orangeRatio >= 0.28 || dominantCluster.isWarmOrange
            pattern = (whiteRatio >= 0.12 || isOrangeTabby) ? "tabby_bicolor" : "tabby"
            if isOrangeTabby {
                breedHint = species == .dog ? L("柴犬风格", "Shiba Inu Style") : L("橘白虎斑猫", "Orange & White Tabby")
                primaryFur = (orangeClusters.first?.rgb ?? dominantCluster.rgb).harmonizedForPixelCoat()
                let darkerOrange = orangeClusters.dropFirst().first?.rgb
                    ?? clusters.first(where: { $0.lab.L < primaryFur.lab.L - 8.0 && $0.ratio >= 0.08 })?.rgb
                    ?? primaryFur.scaled(0.76)
                secondaryFur = darkerOrange.harmonizedForPixelCoat()
            } else {
                breedHint = species == .dog ? L("虎斑纹萌犬", "Brindle Dog") : L("银灰虎斑猫", "Silver Tabby Cat")
                primaryFur = dominantCluster.rgb.harmonizedForPixelCoat()
                let stripeTone = clusters.dropFirst().first(where: { $0.lab.distance(to: dominantCluster.lab) >= 12.0 && !$0.isWhiteOrCream })?.rgb
                    ?? primaryFur.scaled(0.72)
                secondaryFur = stripeTone.harmonizedForPixelCoat()
            }
            bellyFur = (poseSignals.neckBibRGB ?? whiteClusters.first?.rgb ?? primaryFur.blended(with: RGB(r: 248, g: 241, b: 229), weight: 0.78)).harmonizedForPixelCoat()
            foreheadM = (species == .cat)
            backStripes = true
            whitePaws = whitePaws || whiteRatio >= 0.12 || isOrangeTabby
            whiteTailTip = whiteTailTip || isOrangeTabby
            whiteScarf = whiteScarf || whiteRatio >= 0.12
        } else {
            // Solid coat (橘猫、英短蓝猫、黑猫、白猫、金毛暖棕犬等)
            pattern = "solid"
            primaryFur = dominantCluster.rgb.harmonizedForPixelCoat()
            let distinctSecond = clusters.dropFirst().first(where: { $0.lab.distance(to: dominantCluster.lab) >= 14.0 })?.rgb
            secondaryFur = (distinctSecond ?? primaryFur.scaled(dominantCluster.lab.L > 38.0 ? 0.78 : 1.28)).harmonizedForPixelCoat()
            bellyFur = (poseSignals.neckBibRGB
                ?? whiteClusters.first?.rgb
                ?? (dominantCluster.lab.L > 80.0
                    ? primaryFur.scaled(0.93)
                    : primaryFur.blended(with: RGB(r: 247, g: 240, b: 228), weight: 0.72))).harmonizedForPixelCoat()

            if orangeRatio >= 0.35 || dominantCluster.isWarmOrange {
                breedHint = species == .dog ? L("柴犬风格", "Shiba Inu Style") : L("暖橘猫", "Ginger Cat")
            } else if blueGreyRatio >= 0.45 || dominantCluster.isCoolBlueGrey {
                breedHint = species == .dog ? L("蓝灰萌犬", "Blue-Grey Dog") : L("英短蓝猫", "British Shorthair Blue")
            } else if dominantCluster.isDark {
                breedHint = species == .dog ? L("黑柴 / 深色系犬", "Black Shiba / Dark Dog") : L("玄猫", "Black Cat")
            } else if dominantCluster.isWhiteOrCream {
                breedHint = species == .dog ? L("萨摩耶 / 奶油犬", "Samoyed / Cream Dog") : L("奶油白猫", "Cream White Cat")
            } else if dominantCluster.isWarmBrown {
                breedHint = species == .dog ? L("金毛暖棕犬", "Golden Retriever Style") : L("暖棕短毛猫", "Warm Brown Shorthair")
            } else {
                breedHint = species == .dog ? L("田园萌犬", "Mixed Breed Dog") : L("短毛萌猫", "Domestic Shorthair")
            }
        }

        // Eyes (prefer real pose-sampled iris + heterochromia; otherwise harmonious coat-matched eye color)
        let eyeStyle: PetEyeStyle
        let eyeRGB: RGB
        let secondaryEyeRGB: RGB
        if let sampledEye = poseSignals.primaryEyeRGB {
            eyeRGB = sampledEye
            if poseSignals.isHeterochromia, let secondEye = poseSignals.secondaryEyeRGB {
                eyeStyle = .heterochromia
                secondaryEyeRGB = secondEye
            } else {
                eyeStyle = .round
                secondaryEyeRGB = RGB(r: 245, g: 158, b: 11)
            }
        } else {
            eyeStyle = .round
            secondaryEyeRGB = RGB(r: 245, g: 158, b: 11)
            if pattern == "seal_point" || dominantCluster.isWhiteOrCream {
                eyeRGB = RGB(r: 72, g: 156, b: 228) // sapphire / sky blue
            } else if dominantCluster.isWarmOrange || orangeRatio >= 0.35 {
                eyeRGB = RGB(r: 74, g: 158, b: 92) // emerald green
            } else if dominantCluster.isDark || pattern == "tuxedo" {
                eyeRGB = RGB(r: 242, g: 186, b: 56) // golden amber
            } else if dominantCluster.isCoolBlueGrey {
                eyeRGB = RGB(r: 232, g: 154, b: 44) // copper amber (classic British Shorthair)
            } else {
                eyeRGB = species == .dog ? RGB(r: 62, g: 44, b: 32) : RGB(r: 86, g: 146, b: 92)
            }
        }

        // Nose (prefer real pose-sampled nose, else harmonious default)
        let noseRGB: RGB
        if let sampledNose = poseSignals.noseRGB {
            let nl = sampledNose.lab
            if nl.L < 38.0 {
                noseRGB = RGB(r: 58, g: 50, b: 54) // dark charcoal nose
            } else if nl.a > 12.0 {
                noseRGB = RGB(r: 224, g: 132, b: 140) // pink nose
            } else {
                noseRGB = RGB(r: 142, g: 94, b: 78) // warm brown nose
            }
        } else if species == .dog || dominantCluster.isDark || pattern == "seal_point" {
            noseRGB = RGB(r: 64, g: 54, b: 56)
        } else {
            noseRGB = RGB(r: 220, g: 130, b: 136)
        }

        // Ear style (prefer pose-measured ear geometry)
        let earStyle: PetEarStyle = poseSignals.earStyleHint ?? {
            switch species {
            case .cat: return .pointed
            case .dog: return dominantCluster.isWarmOrange ? .pointed : .floppy
            case .redPanda: return .pointed
            case .capybara: return .folded
            }
        }()

        let earInner = primaryFur.blended(with: RGB(r: 238, g: 166, b: 168), weight: 0.70)

        // Collar (prefer pose-detected high-saturation neck collar)
        let collarRGB: RGB
        let hasCollarBell: Bool
        let neckwear: PetNeckwear
        if let detectedCollar = poseSignals.collarRGB {
            collarRGB = detectedCollar
            hasCollarBell = true
            neckwear = .bellCollar
        } else {
            collarRGB = (dominantCluster.isWarmOrange || pattern == "calico")
                ? RGB(r: 217, g: 74, b: 74)
                : RGB(r: 56, g: 189, b: 248)
            hasCollarBell = true
            neckwear = .bellCollar
        }

        let cleanedName = petName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanedName.isEmpty ? L("我的小宠", "My Pet") : cleanedName
        let bodyTemplate: String = {
            switch species {
            case .cat:
                switch bodyType {
                case .slim: return "cat_sleek"
                case .standard: return "cat_standard"
                case .chubby: return "cat_chubby"
                }
            case .dog:
                return bodyType == .chubby ? "dog_corgi" : "dog_golden"
            case .redPanda:
                return "red_panda_fluffy"
            case .capybara:
                return "capybara_chill"
            }
        }()

        let genome = PetGenome(
            schemaVersion: 2,
            petId: "pet_local_\(UUID().uuidString.prefix(8).lowercased())",
            name: finalName,
            species: species,
            bodyTemplate: bodyTemplate,
            bodyType: bodyType,
            earStyle: earStyle,
            eyeStyle: eyeStyle,
            pattern: pattern,
            palette: PetPalette(
                primaryFur: primaryFur.hex,
                secondaryFur: secondaryFur.hex,
                bellyFur: bellyFur.hex,
                earInner: earInner.hex,
                eyes: eyeRGB.hex,
                secondaryEye: secondaryEyeRGB.hex,
                nose: noseRGB.hex,
                collar: collarRGB.hex
            ),
            markings: PetMarkings(
                whitePaws: whitePaws,
                whiteTailTip: whiteTailTip,
                foreheadM: foreheadM,
                eyePatch: eyePatch,
                blush: true,
                whiskers: species == .cat,
                whiteScarf: whiteScarf,
                backStripes: backStripes
            ),
            accessories: PetAccessories(
                collarBell: hasCollarBell,
                cyberVisorColor: "#38BDF8",
                headwear: .none,
                eyewear: .none,
                neckwear: neckwear,
                handProp: .none
            )
        )

        let badgePNG = renderPixelDutyBadgePNG(
            primary: primaryFur,
            secondary: secondaryFur,
            belly: bellyFur,
            earInner: earInner,
            eyes: eyeRGB,
            secondaryEye: secondaryEyeRGB,
            isHeterochromia: eyeStyle == .heterochromia,
            nose: noseRGB,
            collar: collarRGB,
            pattern: pattern,
            species: species
        )

        let sourceTag = usedVisionSignal ? "local_vision" : "local_palette"
        let prefixSummary = maskUsedVision
            ? L("已自动抠图识别", "Auto subject cutout")
            : L("已提取毛色特征", "Coat palette extracted")
        let summary = L(
            "\(prefixSummary) · 主色 \(primaryFur.hex) / 配色 \(secondaryFur.hex) / 瞳色 \(eyeRGB.hex)",
            "\(prefixSummary) · Primary \(primaryFur.hex) / Accent \(secondaryFur.hex) / Eyes \(eyeRGB.hex)"
        )
        let confidence: Double = (maskUsedVision && poseSignals.detectedPose) ? 0.94 : (usedVisionSignal ? 0.90 : 0.85)

        return AIPetCustomizationResult(
            genome: genome,
            badgePNGBase64: badgePNG?.base64EncodedString(),
            breedHint: breedHint,
            paletteSummary: summary,
            confidence: confidence,
            source: sourceTag
        )
    }

    // MARK: - Stage 0 & 2: Orientation, Rendering & Vision Foreground Mask Helpers

    private static func decodeUprightCGImage(from data: Data) -> CGImage? {
        if let ciImage = CIImage(data: data, options: [.applyOrientationProperty: true]),
           !ciImage.extent.isEmpty {
            let ciContext = CIContext(options: [.useSoftwareRenderer: false])
            if let cg = ciContext.createCGImage(ciImage, from: ciImage.extent) {
                return cg
            }
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func renderRGBA(cgImage: CGImage, size: Int) -> [UInt8]? {
        var rgba = [UInt8](repeating: 0, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
        return rgba
    }

    private static func expandNormalizedRect(_ rect: CGRect, margin: CGFloat) -> CGRect {
        let minX = max(0, rect.minX - rect.width * margin)
        let minY = max(0, rect.minY - rect.height * margin)
        let maxX = min(1, rect.maxX + rect.width * margin)
        let maxY = min(1, rect.maxY + rect.height * margin)
        return CGRect(x: minX, y: minY, width: max(0.01, maxX - minX), height: max(0.01, maxY - minY))
    }

    @available(macOS 14.0, iOS 17.0, *)
    private static func extractForegroundMask96(handler: VNImageRequestHandler, size: Int) -> [UInt8]? {
        let maskReq = VNGenerateForegroundInstanceMaskRequest()
        guard (try? handler.perform([maskReq])) != nil,
              let obs = maskReq.results?.first,
              !obs.allInstances.isEmpty,
              let pixelBuffer = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) else {
            return nil
        }

        let ciMask = CIImage(cvPixelBuffer: pixelBuffer)
        let ciContext = CIContext(options: [.useSoftwareRenderer: false])
        guard let maskCG = ciContext.createCGImage(ciMask, from: ciMask.extent) else {
            return nil
        }

        var gray = [UInt8](repeating: 0, count: size * size)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &gray,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .medium
        ctx.draw(maskCG, in: CGRect(x: 0, y: 0, width: size, height: size))
        return gray
    }

    private static func applyNormalizedBBoxClip(_ bbox: CGRect, toMask mask: inout [UInt8], size: Int) {
        let x0 = max(0, Int(floor(bbox.minX * CGFloat(size))))
        let x1 = min(size - 1, Int(ceil(bbox.maxX * CGFloat(size))))
        // Vision Y is bottom-left; top-down pixel Y is inverted
        let y0 = max(0, Int(floor((1.0 - bbox.maxY) * CGFloat(size))))
        let y1 = min(size - 1, Int(ceil((1.0 - bbox.minY) * CGFloat(size))))

        for y in 0..<size {
            for x in 0..<size {
                if x < x0 || x > x1 || y < y0 || y > y1 {
                    mask[y * size + x] = 0
                }
            }
        }
    }

    private static func buildFallbackMask(rgba: [UInt8], size: Int, animalBBox: CGRect?) -> [UInt8] {
        var mask = [UInt8](repeating: 0, count: size * size)
        if let bbox = animalBBox {
            for i in 0..<mask.count { mask[i] = 255 }
            applyNormalizedBBoxClip(bbox, toMask: &mask, size: size)
            return mask
        }

        // Estimate outer 1px border color and check if it is uniform across all 4 edges
        var borderR = 0, borderG = 0, borderB = 0, borderN = 0
        for i in 0..<size {
            let coords = [(i, 0), (i, size - 1), (0, i), (size - 1, i)]
            for (x, y) in coords {
                let idx = (y * size + x) * 4
                guard rgba[idx + 3] >= 180 else { continue }
                borderR += Int(rgba[idx])
                borderG += Int(rgba[idx + 1])
                borderB += Int(rgba[idx + 2])
                borderN += 1
            }
        }

        if borderN > 0 {
            let bLab = RGB(r: borderR / borderN, g: borderG / borderN, b: borderB / borderN).lab
            var matchCount = 0
            for i in 0..<size {
                let coords = [(i, 0), (i, size - 1), (0, i), (size - 1, i)]
                for (x, y) in coords {
                    let idx = (y * size + x) * 4
                    guard rgba[idx + 3] >= 180 else { continue }
                    let pLab = RGB(r: Int(rgba[idx]), g: Int(rgba[idx + 1]), b: Int(rgba[idx + 2])).lab
                    if pLab.distanceSq(to: bLab) < 36.0 {
                        matchCount += 1
                    }
                }
            }

            // If outer border is uniform, flood-fill ONLY connected exterior background pixels from the edges.
            // Interior patches of the same color (e.g. white chest/calico fur) stay 100% preserved!
            if Double(matchCount) / Double(borderN) > 0.85 {
                var visited = [Bool](repeating: false, count: size * size)
                var queue: [Int] = []
                queue.reserveCapacity(size * 4)

                func enqueueIfBg(_ x: Int, _ y: Int) {
                    let p = y * size + x
                    guard !visited[p] else { return }
                    let idx = p * 4
                    if rgba[idx + 3] < 180 {
                        visited[p] = true
                        queue.append(p)
                        return
                    }
                    let pLab = RGB(r: Int(rgba[idx]), g: Int(rgba[idx + 1]), b: Int(rgba[idx + 2])).lab
                    if pLab.distanceSq(to: bLab) < 36.0 {
                        visited[p] = true
                        queue.append(p)
                    }
                }

                for i in 0..<size {
                    enqueueIfBg(i, 0)
                    enqueueIfBg(i, size - 1)
                    enqueueIfBg(0, i)
                    enqueueIfBg(size - 1, i)
                }

                var head = 0
                while head < queue.count {
                    let p = queue[head]
                    head &+= 1
                    let x = p % size
                    let y = p / size
                    if x > 0 { enqueueIfBg(x - 1, y) }
                    if x + 1 < size { enqueueIfBg(x + 1, y) }
                    if y > 0 { enqueueIfBg(x, y - 1) }
                    if y + 1 < size { enqueueIfBg(x, y + 1) }
                }

                var fgCount = 0
                for p in 0..<(size * size) where !visited[p] && rgba[p * 4 + 3] >= 180 {
                    mask[p] = 255
                    fgCount += 1
                }
                if fgCount >= Int(Double(size * size) * 0.10) {
                    return mask
                }
            }
        }

        // Default soft center 75% subject region (`12..<84` for `96×96`)
        let inset = size / 8
        for y in inset..<(size - inset) {
            for x in inset..<(size - inset) {
                let p = y * size + x
                if rgba[p * 4 + 3] >= 180 {
                    mask[p] = 255
                }
            }
        }
        return mask
    }

    // MARK: - Stage 3: 25-Joint Animal Body Pose Sampling

    @available(macOS 14.0, iOS 17.0, *)
    private static func extractAnimalPoseSignals(
        handler: VNImageRequestHandler,
        rgba: [UInt8],
        mask: [UInt8],
        size: Int,
        species: PetSpecies,
        primaryLab: Lab
    ) -> PoseAnatomySignals {
        var signals = PoseAnatomySignals()
        let poseReq = VNDetectAnimalBodyPoseRequest()
        guard (try? handler.perform([poseReq])) != nil,
              let pose = poseReq.results?.first else {
            return signals
        }

        func jointPoint(_ name: VNAnimalBodyPoseObservation.JointName, minConf: Float = 0.25) -> CGPoint? {
            guard let pt = try? pose.recognizedPoint(name), pt.confidence >= minConf else { return nil }
            let px = min(Double(size - 1), max(0.0, pt.location.x * Double(size - 1)))
            let py = min(Double(size - 1), max(0.0, (1.0 - pt.location.y) * Double(size - 1)))
            return CGPoint(x: px, y: py)
        }

        func sampleRegion(around pt: CGPoint, radius: Int, filterPupilGlare: Bool = false) -> (rgb: RGB, lab: Lab, count: Int)? {
            let cx = Int(round(pt.x))
            let cy = Int(round(pt.y))
            var rSum = 0.0, gSum = 0.0, bSum = 0.0
            var count = 0
            for y in max(0, cy - radius)...min(size - 1, cy + radius) {
                for x in max(0, cx - radius)...min(size - 1, cx + radius) {
                    guard mask[y * size + x] >= 80 else { continue }
                    let idx = (y * size + x) * 4
                    guard rgba[idx + 3] >= 180 else { continue }
                    let rgb = RGB(r: Int(rgba[idx]), g: Int(rgba[idx + 1]), b: Int(rgba[idx + 2]))
                    if filterPupilGlare {
                        let l = rgb.lab.L
                        if l < 12.0 || l > 92.0 { continue }
                    }
                    rSum += Double(rgb.r)
                    gSum += Double(rgb.g)
                    bSum += Double(rgb.b)
                    count += 1
                }
            }
            guard count > 0 else { return nil }
            let avg = RGB(
                r: Int(round(rSum / Double(count))),
                g: Int(round(gSum / Double(count))),
                b: Int(round(bSum / Double(count)))
            )
            return (avg, avg.lab, count)
        }

        let leftEyePt = jointPoint(.leftEye)
        let rightEyePt = jointPoint(.rightEye)
        let nosePt = jointPoint(.nose)
        let neckPt = jointPoint(.neck)

        if leftEyePt != nil || rightEyePt != nil || nosePt != nil || neckPt != nil {
            signals.detectedPose = true
        }

        // 1. Eyes + heterochromia detection (deltaE > 22)
        let leftIris = leftEyePt.flatMap { sampleRegion(around: $0, radius: 2, filterPupilGlare: true) }
        let rightIris = rightEyePt.flatMap { sampleRegion(around: $0, radius: 2, filterPupilGlare: true) }
        if let l = leftIris, let r = rightIris {
            if l.lab.distance(to: r.lab) > 22.0 {
                signals.isHeterochromia = true
                signals.primaryEyeRGB = l.rgb
                signals.secondaryEyeRGB = r.rgb
            } else {
                signals.primaryEyeRGB = l.rgb.blended(with: r.rgb, weight: 0.5)
            }
        } else if let one = leftIris ?? rightIris {
            signals.primaryEyeRGB = one.rgb
        }

        // 2. Nose color
        if let nosePt, let sampled = sampleRegion(around: nosePt, radius: 2) {
            signals.noseRGB = sampled.rgb
        }

        // 3. Ear geometry (pointed / bigEars / folded / floppy) + ear tip luminance for Siamese points
        let leftEarTop = jointPoint(.leftEarTop)
        let leftEarBottom = jointPoint(.leftEarBottom)
        let rightEarTop = jointPoint(.rightEarTop)
        let rightEarBottom = jointPoint(.rightEarBottom)

        var headScale: Double = 14.0
        if let lEye = leftEyePt, let rEye = rightEyePt {
            headScale = max(6.0, hypot(Double(lEye.x - rEye.x), Double(lEye.y - rEye.y)))
        } else if let eye = leftEyePt ?? rightEyePt, let nose = nosePt {
            headScale = max(6.0, hypot(Double(eye.x - nose.x), Double(eye.y - nose.y)))
        }

        var earHeightRatios: [Double] = []
        var uprightVotes = 0
        var droopyVotes = 0
        var earTipLums: [Double] = []

        for (topOpt, botOpt) in [(leftEarTop, leftEarBottom), (rightEarTop, rightEarBottom)] {
            if let top = topOpt, let bot = botOpt {
                let len = hypot(Double(top.x - bot.x), Double(top.y - bot.y))
                earHeightRatios.append(len / headScale)
                // In top-down pixels, smaller Y is higher on the head
                if top.y < bot.y - 1.5 {
                    uprightVotes += 1
                } else {
                    droopyVotes += 1
                }
            }
            if let top = topOpt, let tipSample = sampleRegion(around: top, radius: 2) {
                earTipLums.append(tipSample.lab.L)
            }
        }

        if !earHeightRatios.isEmpty {
            let avgRatio = earHeightRatios.reduce(0, +) / Double(earHeightRatios.count)
            if droopyVotes > uprightVotes || avgRatio < 0.35 {
                signals.earStyleHint = species == .dog ? .floppy : .folded
            } else if avgRatio > 1.15 {
                signals.earStyleHint = .bigEars
            } else {
                signals.earStyleHint = .pointed
            }
        }
        if !earTipLums.isEmpty {
            signals.earTipLum = earTipLums.reduce(0, +) / Double(earTipLums.count)
        }

        // 4. Neck sampling: white chest bib + high-saturation collar detection
        if let neckPt {
            let cx = Int(round(neckPt.x))
            let cy = Int(round(neckPt.y))
            var bibR = 0.0, bibG = 0.0, bibB = 0.0, bibCount = 0
            var colR = 0.0, colG = 0.0, colB = 0.0, colCount = 0
            var neckTotal = 0

            for y in max(0, cy - 4)...min(size - 1, cy + 4) {
                for x in max(0, cx - 4)...min(size - 1, cx + 4) {
                    guard mask[y * size + x] >= 80 else { continue }
                    let idx = (y * size + x) * 4
                    guard rgba[idx + 3] >= 180 else { continue }
                    neckTotal += 1
                    let rgb = RGB(r: Int(rgba[idx]), g: Int(rgba[idx + 1]), b: Int(rgba[idx + 2]))
                    let lab = rgb.lab
                    if rgb.saturation > 0.45 && lab.distance(to: primaryLab) > 24.0 {
                        colR += Double(rgb.r)
                        colG += Double(rgb.g)
                        colB += Double(rgb.b)
                        colCount += 1
                    } else if lab.L > 76.0 && lab.chroma < 18.0 {
                        bibR += Double(rgb.r)
                        bibG += Double(rgb.g)
                        bibB += Double(rgb.b)
                        bibCount += 1
                    }
                }
            }

            if neckTotal > 0 {
                if Double(colCount) / Double(neckTotal) >= 0.16 {
                    signals.collarRGB = RGB(
                        r: Int(round(colR / Double(colCount))),
                        g: Int(round(colG / Double(colCount))),
                        b: Int(round(colB / Double(colCount)))
                    )
                }
                if Double(bibCount) / Double(neckTotal) >= 0.25 {
                    signals.neckBibRGB = RGB(
                        r: Int(round(bibR / Double(bibCount))),
                        g: Int(round(bibG / Double(bibCount))),
                        b: Int(round(bibB / Double(bibCount)))
                    )
                    signals.neckHasWhiteScarf = true
                }
            }
        }

        // Torso luminance midpoint between neck and tailTop (for Siamese point contrast)
        if let neck = neckPt, let tailTop = jointPoint(.tailTop) {
            let mid = CGPoint(x: (neck.x + tailTop.x) * 0.5, y: (neck.y + tailTop.y) * 0.5)
            if let torsoSample = sampleRegion(around: mid, radius: 5) {
                signals.torsoLum = torsoSample.lab.L
            }
        } else {
            signals.torsoLum = primaryLab.L
        }

        // 5. Paws: detect white socks/paws significantly lighter than primary fur
        let pawJoints: [VNAnimalBodyPoseObservation.JointName] = [
            .leftFrontPaw, .rightFrontPaw, .leftBackPaw, .rightBackPaw
        ]
        for paw in pawJoints {
            if let pt = jointPoint(paw), let s = sampleRegion(around: pt, radius: 3) {
                if s.lab.L > 74.0 && s.lab.chroma < 19.0 && (s.lab.L - primaryLab.L) > 16.0 {
                    signals.whitePawsDetected = true
                    break
                }
            }
        }

        // 6. Tail tip: detect white tail tip
        if let tailPt = jointPoint(.tailBottom), let s = sampleRegion(around: tailPt, radius: 3) {
            if s.lab.L > 74.0 && s.lab.chroma < 19.0 && (s.lab.L - primaryLab.L) > 16.0 {
                signals.whiteTailTipDetected = true
            }
        }

        // 7. Body proportions from neck-to-tail span vs foreground thickness
        if let neck = neckPt, let tail = jointPoint(.tailTop) {
            let spineLen = hypot(Double(neck.x - tail.x), Double(neck.y - tail.y))
            if spineLen > 10.0 {
                let ratio = spineLen / max(8.0, headScale)
                if ratio > 3.6 {
                    signals.bodyTypeHint = .slim
                } else if ratio < 2.2 {
                    signals.bodyTypeHint = .chubby
                } else {
                    signals.bodyTypeHint = .standard
                }
            }
        }

        return signals
    }

    private static func inferBodyTypeFromMask(mask: [UInt8], size: Int) -> PetBodyType {
        var minX = size, maxX = -1, minY = size, maxY = -1, fg = 0
        for y in 0..<size {
            for x in 0..<size where mask[y * size + x] >= 110 {
                fg += 1
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard fg > 0, maxX > minX, maxY > minY else { return .chubby }
        let boxArea = Double((maxX - minX + 1) * (maxY - minY + 1))
        let fillRatio = Double(fg) / max(1.0, boxArea)
        if fillRatio > 0.64 { return .chubby }
        if fillRatio < 0.42 { return .slim }
        return .standard
    }

    // MARK: - Stage 4: Perceptual CIE-Lab K-Means (k = 4) & Stripe Energy

    private static func collectForegroundLabPixels(rgba: [UInt8], mask: [UInt8], size: Int) -> [LabPixel] {
        var pixels: [LabPixel] = []
        pixels.reserveCapacity((size * size) / 2)
        for y in 0..<size {
            for x in 0..<size {
                let m = mask[y * size + x]
                guard m >= 110 else { continue }
                let idx = (y * size + x) * 4
                guard rgba[idx + 3] >= 180 else { continue }
                let rgb = RGB(r: Int(rgba[idx]), g: Int(rgba[idx + 1]), b: Int(rgba[idx + 2]))
                pixels.append(LabPixel(x: x, y: y, rgb: rgb, lab: rgb.lab, weight: Double(m) / 255.0))
            }
        }
        return pixels
    }

    /// Deterministic farthest-point K-Means++ in CIE-Lab space (`k = 4`, 12 Lloyd iterations).
    private static func runPerceptualLabKMeans(pixels: [LabPixel], k: Int, iterations: Int) -> [ColorCluster] {
        guard !pixels.isEmpty else { return [] }
        let targetK = min(k, pixels.count)

        // Deterministic Seed 0: pick pixel closest to the most populated 16-bin luminance bucket
        var lumBins = [Int](repeating: 0, count: 16)
        for p in pixels {
            let bin = min(15, max(0, Int(p.lab.L / 100.0 * 16.0)))
            lumBins[bin] += 1
        }
        let bestBin = lumBins.enumerated().max(by: { $0.element < $1.element })?.offset ?? 8
        let targetL = (Double(bestBin) + 0.5) * (100.0 / 16.0)
        var centers: [Lab] = []
        centers.reserveCapacity(targetK)
        if let seed0 = pixels.min(by: { abs($0.lab.L - targetL) < abs($1.lab.L - targetL) }) {
            centers.append(seed0.lab)
        } else {
            centers.append(pixels[0].lab)
        }

        // Deterministic K-Means++ seeds 1..<k (farthest point in CIE-Lab space)
        var minDistSq = [Double](repeating: .greatestFiniteMagnitude, count: pixels.count)
        while centers.count < targetK {
            let lastCenter = centers[centers.count - 1]
            var bestIdx = -1
            var maxDist = -1.0
            for i in 0..<pixels.count {
                let d2 = pixels[i].lab.distanceSq(to: lastCenter)
                if d2 < minDistSq[i] { minDistSq[i] = d2 }
                if minDistSq[i] > maxDist {
                    maxDist = minDistSq[i]
                    bestIdx = i
                }
            }
            guard bestIdx >= 0, maxDist > 4.0 else { break }
            centers.append(pixels[bestIdx].lab)
        }

        let actualK = centers.count
        var assignments = [Int](repeating: 0, count: pixels.count)

        for _ in 0..<iterations {
            var sumL = [Double](repeating: 0, count: actualK)
            var sumA = [Double](repeating: 0, count: actualK)
            var sumB = [Double](repeating: 0, count: actualK)
            var sumW = [Double](repeating: 0, count: actualK)
            var changed = false

            for i in 0..<pixels.count {
                let p = pixels[i]
                var bestC = 0
                var bestD = p.lab.distanceSq(to: centers[0])
                var c = 1
                while c < actualK {
                    let d = p.lab.distanceSq(to: centers[c])
                    if d < bestD {
                        bestD = d
                        bestC = c
                    }
                    c &+= 1
                }
                if assignments[i] != bestC {
                    assignments[i] = bestC
                    changed = true
                }
                let w = p.weight
                sumL[bestC] += p.lab.L * w
                sumA[bestC] += p.lab.a * w
                sumB[bestC] += p.lab.b * w
                sumW[bestC] += w
            }

            for c in 0..<actualK where sumW[c] > 0 {
                centers[c] = Lab(
                    L: sumL[c] / sumW[c],
                    a: sumA[c] / sumW[c],
                    b: sumB[c] / sumW[c]
                )
            }
            if !changed { break }
        }

        // Accumulate exact average sRGB & weight ratio per cluster
        var rSum = [Double](repeating: 0, count: actualK)
        var gSum = [Double](repeating: 0, count: actualK)
        var bSum = [Double](repeating: 0, count: actualK)
        var wSum = [Double](repeating: 0, count: actualK)
        var totalWeight = 0.0

        for i in 0..<pixels.count {
            let c = assignments[i]
            let p = pixels[i]
            let w = p.weight
            rSum[c] += Double(p.rgb.r) * w
            gSum[c] += Double(p.rgb.g) * w
            bSum[c] += Double(p.rgb.b) * w
            wSum[c] += w
            totalWeight += w
        }
        guard totalWeight > 0 else { return [] }

        var rawClusters: [ColorCluster] = []
        for c in 0..<actualK where wSum[c] > 0 {
            let rgb = RGB(
                r: Int(round(rSum[c] / wSum[c])),
                g: Int(round(gSum[c] / wSum[c])),
                b: Int(round(bSum[c] / wSum[c]))
            )
            rawClusters.append(ColorCluster(rgb: rgb, lab: rgb.lab, ratio: wSum[c] / totalWeight))
        }
        rawClusters.sort { $0.ratio > $1.ratio }

        // Merge perceptually near-duplicate clusters (`deltaE < 10`)
        var merged: [ColorCluster] = []
        for cluster in rawClusters {
            if let existingIdx = merged.firstIndex(where: { $0.lab.distance(to: cluster.lab) < 10.0 }) {
                let e = merged[existingIdx]
                let combined = e.ratio + cluster.ratio
                let wNew = cluster.ratio / max(0.0001, combined)
                let blendedRGB = e.rgb.blended(with: cluster.rgb, weight: wNew)
                merged[existingIdx] = ColorCluster(rgb: blendedRGB, lab: blendedRGB.lab, ratio: combined)
            } else {
                merged.append(cluster)
            }
        }
        return merged.sorted { $0.ratio > $1.ratio }
    }

    /// Computes directional interior luminance edge transition rate (`max(horizRate, vertRate)`)
    /// to reliably distinguish horizontal/vertical striped tabby coats from smooth solid coats.
    private static func computeStripeEnergy(rgba: [UInt8], mask: [UInt8], size: Int) -> Double {
        var horizPairs = 0
        var horizJumps = 0
        var vertPairs = 0
        var vertJumps = 0

        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let pIdx = y * size + x
                guard mask[pIdx] >= 140 else { continue }
                let i = pIdx * 4
                let l0Pct = (0.299 * Double(rgba[i]) + 0.587 * Double(rgba[i + 1]) + 0.114 * Double(rgba[i + 2])) / 2.55

                if mask[pIdx + 1] >= 140 {
                    let j = (pIdx + 1) * 4
                    let lx = (0.299 * Double(rgba[j]) + 0.587 * Double(rgba[j + 1]) + 0.114 * Double(rgba[j + 2])) / 2.55
                    horizPairs += 1
                    let d = abs(l0Pct - lx)
                    if d >= 10.0 && d <= 48.0 {
                        horizJumps += 1
                    }
                }
                if mask[pIdx + size] >= 140 {
                    let k = (pIdx + size) * 4
                    let ly = (0.299 * Double(rgba[k]) + 0.587 * Double(rgba[k + 1]) + 0.114 * Double(rgba[k + 2])) / 2.55
                    vertPairs += 1
                    let d = abs(l0Pct - ly)
                    if d >= 10.0 && d <= 48.0 {
                        vertJumps += 1
                    }
                }
            }
        }
        let hRate = horizPairs > 20 ? Double(horizJumps) / Double(horizPairs) : 0.0
        let vRate = vertPairs > 20 ? Double(vertJumps) / Double(vertPairs) : 0.0
        return max(hRate, vRate)
    }

    // MARK: - Stage 5: 32×32 Pixel Duty Badge PNG Synthesis

    private static func renderPixelDutyBadgePNG(
        primary: RGB,
        secondary: RGB,
        belly: RGB,
        earInner: RGB,
        eyes: RGB,
        secondaryEye: RGB,
        isHeterochromia: Bool,
        nose: RGB,
        collar: RGB,
        pattern: String,
        species: PetSpecies
    ) -> Data? {
        let size = 32
        var pixels = [UInt8](repeating: 0, count: size * size * 4)

        func setPx(_ x: Int, _ y: Int, _ c: RGB, _ a: UInt8 = 255) {
            guard x >= 0, x < size, y >= 0, y < size else { return }
            let i = (y * size + x) * 4
            pixels[i] = UInt8(min(255, max(0, c.r)))
            pixels[i + 1] = UInt8(min(255, max(0, c.g)))
            pixels[i + 2] = UInt8(min(255, max(0, c.b)))
            pixels[i + 3] = a
        }

        func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGB) {
            for py in y..<(y + h) {
                for px in x..<(x + w) {
                    setPx(px, py, c)
                }
            }
        }

        // Warm cozy parchment badge card background + walnut pixel frame
        let bg = RGB(r: 250, g: 241, b: 224)
        let border = RGB(r: 138, g: 92, b: 56)
        let innerHighlight = RGB(r: 255, g: 250, b: 240)
        fillRect(2, 2, 28, 28, bg)
        fillRect(2, 1, 28, 1, border)
        fillRect(2, 30, 28, 1, border)
        fillRect(1, 2, 1, 28, border)
        fillRect(30, 2, 1, 28, border)
        fillRect(3, 3, 26, 1, innerHighlight)

        let earFur = pattern == "seal_point" ? secondary : primary
        let outline = earFur.scaled(0.55)
        if species == .dog {
            fillRect(5, 8, 5, 9, secondary)
            fillRect(22, 8, 5, 9, secondary)
            fillRect(6, 9, 3, 6, earFur)
            fillRect(23, 9, 3, 6, earFur)
        } else {
            fillRect(7, 5, 5, 6, earFur)
            fillRect(20, 5, 5, 6, earFur)
            fillRect(8, 6, 3, 4, earInner)
            fillRect(21, 6, 3, 4, earInner)
            fillRect(7, 4, 4, 1, outline)
            fillRect(21, 4, 4, 1, outline)
        }

        // Round chibi head
        fillRect(8, 9, 16, 13, primary)
        fillRect(7, 11, 18, 9, primary)

        // Pattern-specific head accents
        if pattern == "calico" {
            fillRect(8, 9, 6, 5, secondary)
            fillRect(19, 9, 5, 5, RGB(r: 45, g: 42, b: 50))
        } else if pattern == "seal_point" {
            fillRect(10, 12, 12, 7, secondary)
        } else if pattern.contains("tabby") {
            fillRect(13, 9, 2, 3, secondary)
            fillRect(17, 9, 2, 3, secondary)
        } else if pattern == "tuxedo" || pattern == "bicolor" {
            fillRect(13, 12, 6, 5, belly)
        }

        // Lower muzzle / cheeks
        fillRect(10, 17, 12, 5, belly)

        // Sparkling eyes (supporting heterochromia)
        let darkPupil = RGB(r: 28, g: 24, b: 32)
        let sparkle = RGB(r: 255, g: 255, b: 255)
        fillRect(10, 14, 3, 3, eyes)
        fillRect(19, 14, 3, 3, isHeterochromia ? secondaryEye : eyes)
        setPx(11, 15, darkPupil)
        setPx(20, 15, darkPupil)
        setPx(10, 14, sparkle)
        setPx(19, 14, sparkle)

        // Blush & nose
        let blush = RGB(r: 244, g: 164, b: 164)
        fillRect(8, 17, 2, 1, blush)
        fillRect(22, 17, 2, 1, blush)
        fillRect(15, 17, 2, 2, nose)

        // Shoulders, collar & golden bell
        fillRect(9, 24, 14, 5, primary)
        fillRect(12, 24, 8, 5, belly)
        fillRect(9, 22, 14, 2, collar)
        fillRect(15, 23, 2, 2, RGB(r: 251, g: 191, b: 36))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cgImage = CGImage(
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: size * 4,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else {
            return nil
        }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return mutableData as Data
    }
}
