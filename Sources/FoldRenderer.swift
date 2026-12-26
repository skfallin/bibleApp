import MetalKit
import UIKit

/// Draws a book at rest or with one sheet in the air, from the pictures of its pages.
final class FoldRenderer {
    // Keep in step with Shaders.metal.
    private struct Uniforms {
        var page = SIMD2<Float>.zero
        var normal = SIMD2<Float>(1, 0)
        var tangent = SIMD2<Float>.zero
        var origin = SIMD2<Float>.zero
        var originX: Float = 0
        var radius: Float = 0
        var maxRadius: Float = 1
        var side: Float = 1
        var corner: Float = 38
        var pixel: Float = 1
        var crease: Float = 1
        var turning: Float = 0
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    init() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { fatalError("Metal is required") }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "bookVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "bookFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.device = device
        self.queue = queue
        pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)
    }

    func prepare(_ view: MTKView) {
        view.colorPixelFormat = .bgra8Unorm
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.isPaused = true
        view.enableSetNeedsDisplay = true
    }

    /// `texture` gives the page some leaves away from the first visible one, or blank paper for nil.
    /// With `inStep` the frame appears together with the changes made to the views around it.
    func draw(in view: MTKView, page: CGSize, spread: Bool, zoom: Zoom = Zoom(), turn: PageTurn?,
              inStep: Bool = false, texture: (Int?) -> MTLTexture?) {
        view.presentsWithTransaction = inStep
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        let maxRadius = Float(page.width * 0.07)
        var u = Uniforms()
        u.page = SIMD2(Float(page.width), Float(page.height))
        u.originX = spread ? Float(page.width) : 0
        u.pixel = Float(1 / (view.contentScaleFactor * zoom.scale))
        u.origin = SIMD2(Float(zoom.origin.x), Float(zoom.origin.y))
        u.crease = spread ? 1 : 0.35
        u.maxRadius = maxRadius

        // Distances in the order the shader wants them: still, front, back, under. A lone sheet has a blank back.
        var order: [Int?] = spread ? [0, 1, 2, 3] : [0, 0, nil, 1]
        if let turn {
            if turn.direction == .backward {
                order = spread ? [1, 0, -1, -2] : [0, -1, nil, 0]
            }
            u.side = turn.side
            let held = Fold.clamp(finger: turn.finger, edge: turn.edge, height: u.page.y, maxRadius: maxRadius)
            if let fold = Fold.make(edge: turn.edge, finger: held, height: u.page.y, maxRadius: maxRadius) {
                u.normal = fold.normal
                u.tangent = fold.tangent
                u.radius = fold.radius
                u.turning = 1
            }
        }

        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        for (i, distance) in order.enumerated() where u.turning > 0 || i < 2 {
            encoder.setFragmentTexture(texture(distance), index: i)
        }
        if u.turning == 0 {
            let filler = texture(order[1])
            encoder.setFragmentTexture(filler, index: 2)
            encoder.setFragmentTexture(filler, index: 3)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        if inStep {
            buffer.commit()
            buffer.waitUntilScheduled()
            drawable.present()
        } else {
            buffer.present(drawable)
            buffer.commit()
        }
    }

    /// Whatever `draw` leaves in the current UIKit context.
    func texture(_ size: CGSize, scale: CGFloat, draw: () -> Void) -> MTLTexture? {
        let w = Int((size.width * scale).rounded()), h = Int((size.height * scale).rounded())
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            let data = context.data else { return nil }
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(context)
        draw()
        UIGraphicsPopContext()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * 4)
        return texture
    }
}
