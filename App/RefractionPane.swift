import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

// MARK: - Baked "real glass" texture
//
// Important: on iOS an unsigned (Sideloadly) build gets no Metal shader
// library at runtime — `ShaderLibrary` fails silently and every
// `distortionEffect` / `colorEffect` becomes a no-op. So the lens is baked on
// the CPU with Core Image instead: the whole photo is warped once, cached,
// and the panel simply shows its window. No shader dependency at all.

final class LensBaker {
    static let shared = LensBaker()

    private let context = CIContext(options: [.useSoftwareRenderer: false])
    private var cache: [String: UIImage] = [:]
    private let lock = NSLock()

    /// Warps the *already cropped slice* so the result is small and fast.
    /// `slice` must be the photo cut to the panel rectangle at display scale.
    func lens(slice cgImage: CGImage, index: CGFloat, refraction: Double, softness: Double) -> UIImage? {
        let key = "\(index)-\(Int(refraction * 100))-\(Int(softness * 100))"
        lock.lock()
        if let hit = cache[key] { lock.unlock(); return hit }
        lock.unlock()

        let ci = CIImage(cgImage: cgImage)
        let extent = ci.extent

        let pinch = CIFilter.pinchDistortion()
        pinch.inputImage = ci
        pinch.center = CGPoint(x: extent.midX, y: extent.midY)
        pinch.radius = Float(min(extent.width, extent.height) * 0.62)
        pinch.scale = Float(max(0, refraction) * 0.95)
        guard let distorted = pinch.outputImage else { return nil }

        var result = distorted
            .transformed(by: CGAffineTransform(scaleX: 1.05, y: 1.05))
            .cropped(to: extent)

        if softness > 0.01 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = result
            blur.radius = Float(min(softness, 1) * 3.2)
            if let blurred = blur.outputImage {
                result = blurred.cropped(to: extent)
            }
        }

        guard let out = context.createCGImage(result, from: extent) else { return nil }
        let ui = UIImage(cgImage: out, scale: 1, orientation: .up)

        lock.lock()
        if cache.count > 60 { cache.removeAll() }
        cache[key] = ui
        lock.unlock()
        return ui
    }
}
// MARK: - Refraction pane

/// Shows the lens slice of the photo that belongs under the panel.
/// The slice is cropped first (small image), then warped with Core Image, so
/// the work is cheap enough to keep up with dragging and resizing.
struct RefractionPane: View {
    var image: UIImage
    var canvasSize: CGSize
    var panelCenter: CGPoint
    var width: CGFloat
    var height: CGFloat
    var radius: CGFloat
    var refraction: Double
    var softness: Double

    @State private var baked: UIImage?
    @State private var sourceSlice: UIImage?

    var body: some View {
        ZStack {
            if let baked {
                Image(uiImage: baked)
                    .resizable()
                    .frame(width: width, height: height)
            } else if let sourceSlice {
                Image(uiImage: sourceSlice)
                    .resizable()
                    .frame(width: width, height: height)
            }

            // Always-on glass edge so the panel never looks empty while the
            // lens is being rendered.
            GlassChrome(radius: radius, tint: .clear, edgeGlow: 0.8 + refraction)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: sliceKey) {
            let slice = await Task.detached(priority: .userInitiated) {
                RefractionPane.crop(
                    image: image,
                    canvas: canvasSize,
                    center: panelCenter,
                    size: CGSize(width: width, height: height)
                )
            }.value
            sourceSlice = slice
            guard let slice, let cg = slice.cgImage else { return }
            let refr = refraction
            let soft = softness
            let index = CGFloat(String(describing: sliceKey.hashValue).hashValue)
            baked = await Task.detached(priority: .userInitiated) {
                LensBaker.shared.lens(slice: cg, index: index, refraction: refr, softness: soft)
            }.value
        }
    }

    struct SliceKey: Hashable {
        let w: Int
        let h: Int
        let x: Int
        let y: Int
        let r: Int
        let s: Int
    }

    private var sliceKey: SliceKey {
        SliceKey(
            w: Int(width.rounded()),
            h: Int(height.rounded()),
            x: Int(panelCenter.x.rounded()),
            y: Int(panelCenter.y.rounded()),
            r: Int((refraction * 100).rounded()),
            s: Int((softness * 100).rounded())
        )
    }
    static func crop(image: UIImage, canvas: CGSize, center: CGPoint, size: CGSize) -> UIImage? {
        guard canvas.width > 1, canvas.height > 1, size.width > 1, size.height > 1,
              let cg = image.cgImage else { return nil }

        // The photo is drawn scaledToFill over the canvas: match that framing.
        let imageAspect = CGFloat(cg.width) / CGFloat(cg.height)
        let canvasAspect = canvas.width / canvas.height
        var drawSize = canvas
        if imageAspect > canvasAspect {
            drawSize.height = canvas.height
            drawSize.width = canvas.height * imageAspect
        } else {
            drawSize.width = canvas.width
            drawSize.height = canvas.width / imageAspect
        }
        let drawOrigin = CGPoint(
            x: (canvas.width - drawSize.width) / 2,
            y: (canvas.height - drawSize.height) / 2
        )

        let rectInView = CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        let rectInImage = CGRect(
            x: (rectInView.minX - drawOrigin.x) / drawSize.width,
            y: (rectInView.minY - drawOrigin.y) / drawSize.height,
            width: rectInView.width / drawSize.width,
            height: rectInView.height / drawSize.height
        )

        let pixelWidth = CGFloat(cg.width) * rectInImage.width
        let pixelHeight = CGFloat(cg.height) * rectInImage.height
        guard pixelWidth > 1, pixelHeight > 1 else { return nil }

        // Render just that region at the panel's display resolution.
        let renderScale = UIScreen.main.scale
        let targetW = max(8, Int(size.width * renderScale))
        let targetH = max(8, Int(size.height * renderScale))

        UIGraphicsBeginImageContextWithOptions(CGSize(width: targetW, height: targetH), false, 1)
        defer { UIGraphicsEndImageContext() }
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

        let srcX = rectInImage.minX * CGFloat(cg.width)
        let srcY = rectInImage.minY * CGFloat(cg.height)
        let srcW = pixelWidth
        let srcH = pixelHeight
        guard let cropped = cg.cropping(to: CGRect(x: srcX, y: srcY, width: srcW, height: srcH)) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}
// MARK: - Glass chrome on top

struct GlassChrome: View {
    var radius: CGFloat
    var tint: Color
    var edgeGlow: Double = 1.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(tint.opacity(0.16))

            // Edge sheen: bright rim on the top-left, dark hint on the bottom.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.85 * edgeGlow),
                            .white.opacity(0.12),
                            .black.opacity(0.15),
                            .white.opacity(0.55 * edgeGlow)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.4
                )

            // Specular band along the upper rim.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.42 * edgeGlow), .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
                .mask {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.clear)
                        .overlay {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(.white, lineWidth: 26)
                        }
                }
                .blur(radius: 5)
        }
        .allowsHitTesting(false)
    }
}
