import SwiftUI
import UIKit

// MARK: - Refraction pane (a real lens, not a blur)

/// Shows the slice of the background photo that sits under the panel and bends
/// it with a Metal shader. Refraction strength and edge softness are separate
/// controls, so the glass can be sharp in the middle and soft at the rim.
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

        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: canvasSize.width, height: canvasSize.height)
            .offset(x: -originX, y: -originY)
            .frame(width: width, height: height, alignment: .topLeading)
            .clipped()
            .distortionEffect(
                ShaderLibrary.refract(
                    .float2(Float(width), Float(height)),
                    .float(Float(radius)),
                    .float(Float(refraction)),
                    .float(Float(softness))
                ),
                maxSampleOffset: CGSize(width: 44, height: 44)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Glass chrome drawn on top of the lens

struct GlassChrome: View {
    var radius: CGFloat
    var tint: Color
    var edgeGlow: Double = 1.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(tint.opacity(0.18))

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.35 * edgeGlow), .clear, .white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .mask {
                    LinearGradient(
                        colors: [.white, .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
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
