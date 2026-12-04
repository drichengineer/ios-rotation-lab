import MetalKit
import UIKit

struct MetalMenuFrame {
    struct Action {
        let title: String
        let rect: CGRect
        let opacity: CGFloat
        let pressed: Bool
    }

    let layout: MenuLayout
    let title: String
    let modeTitles: [String]
    let handoffTitles: [String]
    let selectedMode: String
    let diagnostics: String
    let diagnosticsWarning: Bool
    let duration: String
    let hint: String
    let previousHint: String
    let hintBlend: CGFloat
    let actions: [Action]
    let sliderTrack: CGRect
    let sliderThumb: CGRect
}

/// The controls have UIKit hit regions. This renderer draws their visible
/// counterparts into the same render pass as the road.
final class MetalMenuRenderer {
    private struct Quad {
        var rect: SIMD4<Float>
        var rgba: SIMD4<Float>
        // Drawable width/height, corner radius and text-mask flag.
        var parameters: SIMD4<Float>
    }

    private struct Text {
        let content: String
        let texture: MTLTexture
        let size: CGSize
    }

    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let whiteMask: MTLTexture
    private var texts: [String: Text] = [:]

    init?(device: MTLDevice, library: MTLLibrary) {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "menuVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "menuFragment")
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = .bgra8Unorm
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .sourceAlpha
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let maskDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm, width: 1, height: 1, mipmapped: false)
        maskDescriptor.usage = .shaderRead
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
              let mask = device.makeTexture(descriptor: maskDescriptor) else { return nil }
        var white: UInt8 = 255
        mask.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &white, bytesPerRow: 1)
        self.device = device
        self.pipeline = pipeline
        self.whiteMask = mask
    }

    func draw(_ frame: MetalMenuFrame, viewport: SIMD2<Float>, encoder: MTLRenderCommandEncoder) {
        let layout = frame.layout
        let gold = SIMD4<Float>(1, 0.81, 0.12, 1)
        let white = SIMD4<Float>(0.97, 0.98, 1, 1)
        let ink = SIMD4<Float>(0.06, 0.06, 0.05, 1)
        let panel = SIMD4<Float>(0.065, 0.075, 0.078, 0.92)
        encoder.setRenderPipelineState(pipeline)

        func quad(_ rect: CGRect, color: SIMD4<Float>, radius: CGFloat = 0, mask: MTLTexture? = nil) {
            guard color.w > 0, rect.width > 0, rect.height > 0 else { return }
            let scale = layout.scale
            var uniforms = Quad(
                rect: SIMD4(Float((rect.minX - layout.size.width / 2) * scale),
                            Float((rect.minY - layout.size.height / 2) * scale),
                            Float(rect.width * scale), Float(rect.height * scale)),
                rgba: color,
                parameters: SIMD4(viewport.x, viewport.y, Float(radius * scale), mask == nil ? 0 : 1))
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Quad>.stride, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Quad>.stride, index: 0)
            encoder.setFragmentTexture(mask ?? whiteMask, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }

        func label(_ id: String, _ content: String, in rect: CGRect, font: UIFont, color: SIMD4<Float>) {
            guard color.w > 0, let text = text(id, content: content, font: font) else { return }
            let fit = min(1, (rect.width - 8) / text.size.width, (rect.height - 2) / text.size.height)
            let w = text.size.width * fit, h = text.size.height * fit
            quad(CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h),
                 color: color, mask: text.texture)
        }

        func segments(_ titles: [String], in rect: CGRect) {
            quad(rect, color: panel, radius: 8)
            let width = rect.width / CGFloat(titles.count)
            for (index, title) in titles.enumerated() {
                let cell = CGRect(x: rect.minX + CGFloat(index) * width, y: rect.minY,
                                  width: width, height: rect.height)
                let selected = title == frame.selectedMode
                if selected {
                    quad(cell.insetBy(dx: 2, dy: 2), color: gold, radius: 6)
                }
                label(title, title, in: cell, font: .systemFont(ofSize: 12, weight: .semibold),
                      color: selected ? ink : white)
            }
        }

        quad(layout.title, color: panel, radius: 8)
        label("title", frame.title, in: layout.title, font: .boldSystemFont(ofSize: 16), color: gold)
        segments(frame.modeTitles, in: layout.mode)
        segments(frame.handoffTitles, in: layout.handoffMode)
        quad(layout.readout, color: panel, radius: 8)
        label("diagnostics", frame.diagnostics, in: layout.readout, font: .monospacedSystemFont(ofSize: 11, weight: .medium),
              color: frame.diagnosticsWarning ? SIMD4(1, 0.64, 0.24, 1) : white)

        let hintOpacity = Float(layout.hintOpacity)
        quad(layout.hint, color: SIMD4(panel.x, panel.y, panel.z, panel.w * hintOpacity), radius: 8)
        var hintColor = white
        hintColor.w = hintOpacity * Float(1 - frame.hintBlend)
        label("previous hint", frame.previousHint, in: layout.hint,
              font: .systemFont(ofSize: 12, weight: .medium), color: hintColor)
        hintColor.w = hintOpacity * Float(frame.hintBlend)
        label("hint", frame.hint, in: layout.hint, font: .systemFont(ofSize: 12, weight: .medium), color: hintColor)

        quad(layout.speedLabel, color: panel, radius: 8)
        label("duration", frame.duration, in: layout.speedLabel,
              font: .monospacedSystemFont(ofSize: 12, weight: .semibold), color: white)
        quad(frame.sliderTrack, color: panel, radius: frame.sliderTrack.height / 2)
        var progress = frame.sliderTrack
        progress.size.width = max(0, min(progress.width, frame.sliderThumb.midX - progress.minX))
        quad(progress, color: gold, radius: progress.height / 2)
        quad(frame.sliderThumb, color: white, radius: frame.sliderThumb.height / 2)

        for (index, action) in frame.actions.enumerated() {
            let opacity = Float(action.opacity)
            let background = action.pressed ? gold : panel
            quad(action.rect, color: SIMD4(background.x, background.y, background.z, 0.52 + background.w * 0.48 * opacity),
                 radius: 7)
            let foreground = action.pressed ? ink : gold
            label("action \(index)", action.title, in: action.rect, font: .boldSystemFont(ofSize: 12),
                  color: SIMD4(foreground.x, foreground.y, foreground.z, 0.34 + 0.66 * opacity))
        }
    }

    /// Rasterize each changed string once. Metal uses its alpha as a text mask.
    private func text(_ id: String, content: String, font: UIFont) -> Text? {
        if let cached = texts[id], cached.content == content { return cached }
        guard !content.isEmpty else { return nil }
        let lines = content.components(separatedBy: .newlines).map { $0 as NSString }
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
        let widths = lines.map { $0.size(withAttributes: attributes).width }
        let size = CGSize(width: ceil(widths.max() ?? 0) + 4,
                          height: ceil(font.lineHeight * CGFloat(lines.count)) + 4)
        let rasterScale: CGFloat = 2
        let w = Int(size.width * rasterScale), h = Int(size.height * rasterScale)
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: w, height: h))
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: rasterScale, y: -rasterScale)
        UIGraphicsPushContext(context)
        for (index, line) in lines.enumerated() {
            line.draw(at: CGPoint(x: (size.width - widths[index]) / 2, y: 2 + CGFloat(index) * font.lineHeight),
                      withAttributes: attributes)
        }
        UIGraphicsPopContext()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: w * 4)
        let text = Text(content: content, texture: texture, size: size)
        texts[id] = text
        return text
    }
}
