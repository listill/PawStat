#if os(macOS)
import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers
import PawStatCore
import PawStatCollector
import PawStatPixelScene

/// On-device Apple Vision + CIE-Lab K-Means Photo-to-Pixel-Pet panel embedded inside `宠物工坊`.
/// Runs 100% locally in memory with zero network requests and zero photo storage.
struct PetPhotoCustomizationSection: View {
    @ObservedObject var controller: AppController
    let theme: PawTheme

    @State private var petNameDraft: String = ""
    @State private var selectedSpeciesHint: PetSpecies? = nil
    @State private var selectedPhotoPreview: NSImage? = nil

    private var woodOuterBg: Color { theme.isDark ? Color(hex: 0x261912) : Color(hex: 0xF5E7CE) }
    private var woodCardBg: Color { theme.isDark ? Color(hex: 0x332218) : Color(hex: 0xFFF9EC) }
    private var woodBorder: Color { theme.isDark ? Color(hex: 0x7A4F30) : Color(hex: 0xB88B58) }
    private var woodInkPrimary: Color { theme.isDark ? Color(hex: 0xFEF3C7) : Color(hex: 0x3B2314) }
    private var woodInkSecondary: Color { theme.isDark ? Color(hex: 0xD6B892) : Color(hex: 0x6E472B) }

    var body: some View {
        let _ = controller.appLanguage
        VStack(spacing: 0) {
            // Warm Walnut Header Bar
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xFBBF24))
                Text(L("拍照定制像素宠", "Photo-to-Pixel Pet"))
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFEF3C7))
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(hex: 0xE5B567))
                    Text(L("本机离线识别 · 照片仅在内存中处理，不会上传或保存", "On-device only · Processed in memory, not uploaded or saved"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color(hex: 0xD6B892))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x452A1B), Color(hex: 0x2E1B11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: 0x8A5A36)).frame(height: 1.5)
            }

            let previewGenome = controller.aiCustomizationResult?.genome ?? controller.genome
            HStack(alignment: .center, spacing: 16) {
                // 1. Clickable Photo Slot
                Button {
                    openPetPhotoPicker()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(woodCardBg)
                            .frame(width: 82, height: 82)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(woodBorder, lineWidth: 1.3)
                            )
                        if let preview = selectedPhotoPreview {
                            Image(nsImage: preview)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: "photo.badge.plus")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(Color(hex: 0xE5B567))
                                Text(L("点击选图", "Choose Photo"))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(woodInkSecondary)
                            }
                        }
                    }
                    .pawInteractive(cornerRadius: 9)
                }
                .buttonStyle(.plain)
                .disabled(controller.isAnalyzingPetPhoto)

                // 2. Unified 3-Row Form
                VStack(alignment: .leading, spacing: 9) {
                    Text(L("选择自家猫狗照片，本机自动抠图识别毛色、花纹与五官并生成像素形象，可在下方继续微调。", "Pick a photo of your pet — on-device Vision extracts fur colors, markings & features into a pixel buddy you can fine-tune below."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(woodInkPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .center, spacing: 14) {
                        HStack(spacing: 6) {
                            Text(L("名字", "Name"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(woodInkSecondary)
                            TextField(controller.genome.name, text: $petNameDraft)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(woodInkPrimary)
                                .padding(.horizontal, 8)
                                .frame(width: 110, height: 26)
                                .background(woodCardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(woodBorder.opacity(0.85), lineWidth: 1)
                                )
                        }

                        HStack(spacing: 5) {
                            Text(L("物种", "Species"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(woodInkSecondary)
                            speciesPill(nil, title: L("自动", "Auto"))
                            speciesPill(.cat, title: L("猫", "Cat"))
                            speciesPill(.dog, title: L("狗", "Dog"))
                            speciesPill(.redPanda, title: L("小熊猫", "Red Panda"))
                            speciesPill(.capybara, title: L("水豚", "Capybara"))
                        }
                    }

                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            openPetPhotoPicker()
                        } label: {
                            HStack(spacing: 5.5) {
                                Image(systemName: controller.isAnalyzingPetPhoto ? "hourglass" : "camera.viewfinder")
                                    .font(.system(size: 11, weight: .bold))
                                Text(controller.isAnalyzingPetPhoto ? L("正在识别…", "Analyzing…") : L("选择照片生成", "Generate from Photo"))
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                            .foregroundStyle(Color(hex: 0x3B2314))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(Color(hex: 0xFBBF24))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color(hex: 0x7A4F30), lineWidth: 1.3)
                            )
                            .pawInteractive(cornerRadius: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(controller.isAnalyzingPetPhoto)

                        Text("PNG / JPEG / HEIC")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(woodInkSecondary)
                    }

                    if let status = controller.aiStudioStatusMessage {
                        Text(status)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(theme.isDark ? Color(hex: 0xFDE68A) : Color(hex: 0x9A3412))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(woodBorder.opacity(0.45))
                    .frame(width: 1, height: 74)

                // 3. Compact Generated Result Block
                HStack(alignment: .center, spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(theme.isDark ? Color(hex: 0x1E140E) : Color(hex: 0xFFFDF7))
                            .frame(width: 58, height: 58)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(woodBorder, lineWidth: 1.4)
                            )
                        if let badgeData = controller.aiCustomizationResult?.badgePNGData,
                           let badgeNS = NSImage(data: badgeData) {
                            Image(nsImage: badgeNS)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 48, height: 48)
                        } else if let cg = DutyBadgeRenderer.renderCGImage(genome: previewGenome, state: .idle) {
                            Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 48, height: 48)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Text(previewGenome.name)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(woodInkPrimary)
                                .lineLimit(1)
                            Text(controller.aiCustomizationResult?.breedHint ?? previewGenome.species.displayName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(woodInkSecondary)
                                .lineLimit(1)
                        }

                        if let res = controller.aiCustomizationResult {
                            HStack(spacing: 5) {
                                extractedSwatch(res.genome.palette.primaryFur, label: L("主色", "Fur"))
                                extractedSwatch(res.genome.palette.bellyFur, label: L("胸腹", "Belly"))
                                extractedSwatch(res.genome.palette.eyes, label: L("瞳色", "Eyes"))
                            }

                            Text(res.paletteSummary)
                                .font(.system(size: 9.5))
                                .foregroundStyle(woodInkSecondary)
                                .lineLimit(1)

                            Button {
                                controller.applyAIPetResult(res)
                            } label: {
                                Text(L("应用到暖屋与菜单栏", "Apply to Room & Bar"))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(Color(hex: 0xFEF3C7))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4.5)
                                    .background(Color(hex: 0x5A3A24))
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .stroke(Color(hex: 0xD9A05B), lineWidth: 1)
                                    )
                                    .pawInteractive(cornerRadius: 5)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(L("当前值班头像预览\n选图后自动识别毛色与五官", "Current pet preview\nPick a photo to extract coat & features"))
                                .font(.system(size: 10))
                                .foregroundStyle(woodInkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(width: 170, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(woodOuterBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.isDark ? Color(hex: 0x6F482D) : Color(hex: 0x5A3A24), lineWidth: 1.8)
        )
    }

    private func extractedSwatch(_ hexString: String, label: String) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Self.colorFromHex(hexString))
                .frame(width: 11, height: 11)
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(woodBorder.opacity(0.9), lineWidth: 0.8)
                )
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(woodInkSecondary)
        }
    }

    private static func colorFromHex(_ hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard let val = UInt32(cleaned, radix: 16) else { return Color(hex: 0xE5B567) }
        return Color(hex: val)
    }

    private func speciesPill(_ species: PetSpecies?, title: String) -> some View {
        let active = selectedSpeciesHint == species
        return Button {
            selectedSpeciesHint = species
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .bold : .semibold))
                .foregroundStyle(active ? Color(hex: 0x3B2314) : woodInkPrimary)
                .padding(.horizontal, 8.5)
                .frame(height: 26)
                .background(active ? Color(hex: 0xFBBF24) : woodCardBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(active ? Color(hex: 0x7A4F30) : woodBorder.opacity(0.8), lineWidth: 1)
                )
                .pawInteractive(cornerRadius: 6)
        }
        .buttonStyle(.plain)
    }

    private func openPetPhotoPicker() {
        let panel = NSOpenPanel()
        panel.title = L("选择自家猫狗照片（本机离线识别 · 照片不上传不保存）", "Choose a Pet Photo (On-device only · Never uploaded or saved)")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .heic]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let rawData = try? Data(contentsOf: url) else {
            controller.aiStudioStatusMessage = L("无法读取所选图片文件", "Could not read the selected image file")
            return
        }

        if let nsImg = NSImage(data: rawData) {
            selectedPhotoPreview = nsImg
        }
        let preparedData = Self.compressImageDataIfNeeded(rawData, maxBytes: 2_097_152)
        let trimmedName = petNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? controller.genome.name : trimmedName
        let species = selectedSpeciesHint

        Task {
            _ = await controller.customizePetFromPhoto(
                imageData: preparedData,
                petName: finalName,
                preferredSpecies: species
            )
        }
    }

    /// Downscales oversized photos in memory so local Vision analysis stays fast and lightweight.
    static func compressImageDataIfNeeded(_ data: Data, maxBytes: Int) -> Data {
        guard data.count > maxBytes else { return data }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return data }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else {
            return data
        }
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return data
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.82]
        CGImageDestinationAddImage(dest, thumb, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return data }
        return outData as Data
    }
}
#endif
