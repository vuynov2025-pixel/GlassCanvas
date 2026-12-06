import SwiftUI
import UIKit

// MARK: - Refraction pane

/// Renders the slice of the background photo that sits under the panel and
/// bends it with the Metal `refract` shader. Refraction and edge softness are
/// independent, and `zoom` pushes the sample window slightly outward so the
/// lens never samples thin air at the border.
struct RefractionPane: View {
    var image: UIImage
    var canvasSize: CGSize
    var panelCenter: CGPoint
    var width: CGFloat
    var height: CGFloat
    var radius: CGFloat
    var refraction: Double
    var softness: Double

    var body: some View {
        let originX = panelCenter.x - width / 2
        let originY = panelCenter.y - height / 2

        Color.clear
            .frame(width: width, height: height)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: canvasSize.width, height: canvasSize.height)
                    .offset(x: -originX, y: -originY)
                    .frame(width: width, height: height, alignment: .topLeading)
            }
            .clipped()
            .distortionEffect(
                ShaderLibrary.refract(
                    .float2(Float(width), Float(height)),
                    .float(Float(radius)),
                    .float(Float(refraction)),
                    .float(Float(softness))
                ),
                maxSampleOffset: CGSize(width: 60, height: 60)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Glass chrome

struct GlassChrome: View {
    var radius: CGFloat
    var tint: Color
    var edgeGlow: Double = 1.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(tint.opacity(0.16))

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.30 * edgeGlow), .clear, .white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .mask {
                    LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)
                }

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.85 * edgeGlow),
                            .white.opacity(0.10),
                            .white.opacity(0.55 * edgeGlow)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        }
        .allowsHitTesting(false)
    }
}
