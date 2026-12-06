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

    func lens(for image: UIImage, size: CGSize, radius: CGFloat, refraction: Double, softness: Double) -> UIImage? {
        guard size.width > 4, size.height > 4, let cg = image.cgImage else { return nil }

        let key = "\(ObjectIdentifier(image).hashValue)-\(Int(size.width))x\(Int(size.height))-\(Int(radius))-\(Int(refraction * 100))-\(Int(softness * 100))"
        lock.lock()
        if let hit = cache[key] { lock.unlock(); return hit }
        lock.unlock()

        let ci = CIImage(cgImage: cg)

        // 1. The lens: pinch toward the centre, strongest near the rim.
        let pinch = CIFilter.pinchDistortion()
        pinch.inputImage = ci
        pinch.center = CGPoint(x: ci.extent.midX, y: ci.extent.midY)
        pinch.radius = Float(min(ci.extent.width, ci.extent.height) * 0.62)
        pinch.scale = Float(max(0, refraction) * 0.9)
        guard let distorted = pinch.outputImage else { return nil }

        // 2. A slight overall magnification so the rim never reveals the edge.
        let zoom = distorted.transformed(by: CGAffineTransform(scaleX: 1.06, y: 1.06))
        let cropped = zoom.cropped(to: ci.extent)

        // 3. Optional softness — applied to the whole slice but kept small, so
        //    the middle still reads as sharp glass, not as a frosted blur.
        var result = cropped
        if softness > 0.01 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = cropped
            blur.radius = Float(min(softness, 1) * 3.2)
            if let blurred = blur.outputImage {
                result = blurred.cropped(to: ci.extent)
            }
        }

        // 4. Glass tint + specular boost for the "thick glass" look.
        let overlay = CIFilter.colorControls()
        overlay.inputImage = result
        overlay.saturation = 1.08
        overlay.brightness = 0.012
        overlay.contrast = 1.04
        guard let tinted = overlay.outputImage,
              let out = context.createCGImage(tinted, from: ci.extent) else { return nil }

        let ui = UIImage(cgImage: out, scale: image.scale, orientation: image.imageOrientation)

        lock.lock()
        if cache.count > 48 { cache.removeAll() }
        cache[key] = ui
        lock.unlock()
        return ui
    }
}

// MARK: - Refraction pane

/// Shows the pre-baked lens slice of the background that belongs under the
/// panel. Because the warp is baked, it is identical on signed and unsigned
/// builds and needs no Metal runtime.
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

    var body: some View {
        Group {
            if let baked {
                Image(uiImage: baked)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
            } else {
                // First frame: the plain slice, so nothing flickers.
                Color.clear
                    .frame(width: width, height: height)
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: canvasSize.width, height: canvasSize.height)
                            .offset(x: -(panelCenter.x - width / 2), y: -(panelCenter.y - height / 2))
                            .frame(width: width, height: height, alignment: .topLeading)
                    }
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: "\(width)-\(height)-\(refraction)-\(softness)") {
            let target = CGSize(width: width, height: height)
            baked = await Task.detached(priority: .userInitiated) {
                LensBaker.shared.lens(
                    for: image,
                    size: target,
                    radius: radius,
                    refraction: refraction,
                    softness: softness
                )
            }.value
        }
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
