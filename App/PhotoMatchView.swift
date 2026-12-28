import PhotosUI
import SwiftUI
import UIKit

/// Take or pick a photo, drag the loupe onto a color, and mix that color.
struct PhotoMatchView: View {
    /// A picture to start on (CI screenshots, since the simulator has no camera).
    var demoImage: UIImage?
    let onPick: (SRGB) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var photo: PixelImage?
    /// Where the loupe sits, as a fraction of the picture's width and height.
    @State private var spot = CGPoint(x: 0.5, y: 0.5)
    @State private var libraryItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var isLoading = false
    @State private var loadFailed = false

    private var canUseCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    private var sample: SRGB? { photo?.sample(at: spot) }

    var body: some View {
        NavigationStack {
            Group {
                if let photo {
                    picker(photo)
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.canvas.ignoresSafeArea())
            .navigationTitle("Match a photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if photo != nil {
                    ToolbarItem(placement: .primaryAction) {
                        sourceMenu
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { load(image) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            isLoading = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                isLoading = false
                libraryItem = nil
                if let data, let image = UIImage(data: data) {
                    load(image)
                } else {
                    loadFailed = true
                }
            }
        }
        .onAppear {
            if photo == nil, let demoImage {
                load(demoImage, spot: CGPoint(x: 0.33, y: 0.5))
            }
        }
    }

    private func load(_ image: UIImage, spot start: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        isLoading = true
        Task.detached(priority: .userInitiated) {
            let pixels = PixelImage(image)
            await MainActor.run {
                isLoading = false
                loadFailed = pixels == nil
                if let pixels {
                    photo = pixels
                    spot = start
                }
            }
        }
    }

    // MARK: - No photo yet

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(theme.accent)
            VStack(spacing: 6) {
                Text("Mix a color from real life")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(theme.ink)
                Text("Snap a photo of a flower, a wall, a sunset, anything. Then drag the loupe onto the color you want to mix.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)
            if isLoading {
                ProgressView().padding()
            }
            if loadFailed {
                Text("Couldn't open that photo. Try another one.")
                    .font(.footnote)
                    .foregroundStyle(theme.warning)
            }
            Spacer()
            VStack(spacing: 10) {
                if canUseCamera {
                    Button {
                        showCamera = true
                    } label: {
                        Label("Take a photo", systemImage: "camera.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BouncyButtonStyle(prominent: true))
                }
                PhotosPicker(selection: $libraryItem, matching: .images) {
                    Label("Choose from Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(BouncyButtonStyle(prominent: !canUseCamera))
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private var sourceMenu: some View {
        Menu {
            if canUseCamera {
                Button {
                    showCamera = true
                } label: {
                    Label("Take a photo", systemImage: "camera.fill")
                }
            }
            PhotosPicker(selection: $libraryItem, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }
        } label: {
            Image(systemName: "photo.badge.plus")
        }
        .accessibilityLabel("Another photo")
    }

    // MARK: - Picking a color

    private func picker(_ photo: PixelImage) -> some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                let frame = fittedFrame(imageSize: photo.preview.size, in: geo.size)
                ZStack(alignment: .topLeading) {
                    Image(uiImage: photo.preview)
                        .resizable()
                        .frame(width: frame.width, height: frame.height)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .offset(x: frame.minX, y: frame.minY)
                    Loupe(color: sample?.swiftUIColor ?? .clear)
                        .position(x: frame.minX + spot.x * frame.width, y: frame.minY + spot.y * frame.height)
                        .allowsHitTesting(false)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            spot = CGPoint(
                                x: min(max((value.location.x - frame.minX) / frame.width, 0), 1),
                                y: min(max((value.location.y - frame.minY) / frame.height, 0), 1)
                            )
                        }
                )
                .accessibilityLabel("Photo. Drag to pick a color.")
            }
            .padding(.horizontal)
            sampleCard
                .padding(.horizontal)
                .padding(.bottom, 8)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var sampleCard: some View {
        let color = sample ?? SRGB(r: 0.5, g: 0.5, b: 0.5)
        let name = GameModel.colorNames.nearest(to: color)
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(color.swiftUIColor)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.1)))
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    if let name {
                        Text(name.deltaE < 1.5 ? name.named.name : "Close to \(name.named.name)")
                            .font(.headline)
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Text(color.hex)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(.secondary)
                    Text("Drag on the photo to pick a color")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Button {
                onPick(color)
                dismiss()
            } label: {
                Label("Mix this color", systemImage: "paintbrush.pointed.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(BouncyButtonStyle(prominent: true))
            .disabled(sample == nil)
        }
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// Where an aspect-fit picture lands inside the available space.
    private func fittedFrame(imageSize: CGSize, in space: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(space.width / imageSize.width, space.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (space.width - size.width) / 2, y: (space.height - size.height) / 2, width: size.width, height: size.height)
    }
}

/// A ring showing the color under it, with a crosshair dot at the exact spot.
private struct Loupe: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(color)
                .frame(width: 56, height: 56)
                .overlay(Circle().strokeBorder(.white, lineWidth: 4))
                .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
                .offset(y: -62)
            Circle()
                .strokeBorder(.white, lineWidth: 2.5)
                .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1))
                .frame(width: 26, height: 26)
        }
        .frame(width: 60, height: 150)
    }
}

/// A photo turned upright, shrunk, and read into sRGB pixels so colors can be sampled from it.
struct PixelImage {
    let preview: UIImage
    let width: Int
    let height: Int
    let rgba: [UInt8]

    /// Phone photos are huge and often in Display P3. Draw into a modest sRGB bitmap: that applies
    /// the photo's rotation and color profile, so the hex you see is the hex the game uses.
    init?(_ image: UIImage, maxSide: CGFloat = 1024) {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cg = upright.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        preview = upright
        width = w
        height = h
        rgba = bytes
    }

    /// The average color of a small spot (about 2% of the picture across) around a point given as fractions.
    func sample(at point: CGPoint) -> SRGB? {
        let x = Int((point.x * CGFloat(width - 1)).rounded())
        let y = Int((point.y * CGFloat(height - 1)).rounded())
        let radius = max(2, min(width, height) / 100)
        return PixelSampler.average(rgba: rgba, width: width, height: height, x: x, y: y, radius: radius)
    }
}

/// The system camera, for taking a photo to match.
private struct CameraPicker: UIViewControllerRepresentable {
    let onDone: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onDone: (UIImage?) -> Void
        init(onDone: @escaping (UIImage?) -> Void) { self.onDone = onDone }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onDone(nil)
        }
    }
}

extension PhotoMatchView {
    /// A painted-looking still life (sky, hills, a few fruit) for the CI screenshot.
    static func samplePhoto() -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            func color(_ hex: UInt32) -> CGColor {
                CGColor(colorSpace: space, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, 1])!
            }
            // Wall and table.
            let wall = CGGradient(colorsSpace: space, colors: [color(0xD9C7A8), color(0xA78F6E)] as CFArray, locations: [0, 1])!
            cg.drawLinearGradient(wall, start: .zero, end: CGPoint(x: 0, y: 700), options: [.drawsAfterEndLocation])
            let table = CGGradient(colorsSpace: space, colors: [color(0x6B4A33), color(0x3E2A1D)] as CFArray, locations: [0, 1])!
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: 700, width: size.width, height: size.height - 700))
            cg.drawLinearGradient(table, start: CGPoint(x: 0, y: 700), end: CGPoint(x: 0, y: size.height), options: [])
            cg.restoreGState()
            // Shaded fruit: lit from the top left.
            let fruit: [(CGPoint, CGFloat, UInt32, UInt32)] = [
                (CGPoint(x: 330, y: 640), 150, 0xF2A33A, 0x9A4A12), // orange
                (CGPoint(x: 600, y: 690), 120, 0xC8D64A, 0x5E7A1E), // pear-green
                (CGPoint(x: 470, y: 820), 105, 0xC9303A, 0x5C0E1A), // red apple
                (CGPoint(x: 210, y: 850), 80, 0x6A3D8F, 0x2A1240),  // plum
            ]
            for (center, radius, light, dark) in fruit {
                let shadow = CGRect(x: center.x - radius * 0.9, y: center.y + radius * 0.7, width: radius * 2, height: radius * 0.5)
                cg.setFillColor(color(0x24170F).copy(alpha: 0.45)!)
                cg.fillEllipse(in: shadow)
                cg.saveGState()
                cg.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                cg.clip()
                let shade = CGGradient(colorsSpace: space, colors: [color(light), color(dark)] as CFArray, locations: [0.15, 1])!
                cg.drawRadialGradient(shade, startCenter: CGPoint(x: center.x - radius * 0.35, y: center.y - radius * 0.35), startRadius: 0,
                                      endCenter: center, endRadius: radius * 1.1, options: [.drawsAfterEndLocation])
                cg.restoreGState()
            }
        }
    }
}
