import AppKit
import MetalKit

/// The independent transparent panel is never hit tested. One drawable pixel
/// per point keeps the soft edge inexpensive even on Retina displays.
@MainActor final class Aura: NSObject, MTKViewDelegate {
    private let view: MTKView
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var panel: ScreenPanel
    private var hue: Hue = .blue
    private var overdue = false
    private var still = false
    private var strength: Float = 1
    private var visible = false
    private var epoch = CACurrentMediaTime()
    private var fadeStart = 0.0
    private var from: Float = 0
    private var fade: Float = 0
    private var lastPointer = CGPoint(x: -1000, y: -1000)
    private var redrawStill = true
    private var menuHeight: Float = 24
    private var pointerTail = SIMD2<Float>.zero
    private var previousFrame: CFTimeInterval = 0
    private(set) var frameCount = 0

    init(frame: CGRect) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let q = device.makeCommandQueue(),
            let url = Bundle.main.url(forResource: "Aura", withExtension: "msl")
        else {
            throw CueError("Metal is unavailable. The notch still works.")
        }
        let lib = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        let config = MTLRenderPipelineDescriptor()
        config.vertexFunction = lib.makeFunction(name: "cueVertex")
        config.fragmentFunction = lib.makeFunction(name: "cueFragment")
        config.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: config)
        queue = q
        panel = ScreenPanel(frame: frame, interactive: false)
        view = MTKView(frame: CGRect(origin: .zero, size: frame.size), device: device)
        super.init()
        panel.contentView = view
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.layer?.isOpaque = false
        view.isPaused = true
        view.autoResizeDrawable = false
        view.drawableSize = frame.size
        view.delegate = self
    }

    func update(_ moment: Moment, screen: NSScreen, prefs: Preferences, sleeping: Bool) {
        var frame = screen.frame
        // A hidden menu can report a zero inset. Use the camera-safe area or
        // standard menu thickness in that case, measured on the chosen display.
        let topInset = max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top)
        let bar = topInset > 0 ? topInset : NSStatusBar.system.thickness
        menuHeight = Float(min(48, max(20, bar)))
        if prefs.inset { frame.size.height -= CGFloat(menuHeight) }
        if frame != panel.frame {
            panel.setFrame(frame, display: false)
            view.drawableSize = frame.size
        }
        let active = moment.glowing && !prefs.paused && !sleeping && prefs.strength > 0
        if active {
            hue = Hue.elapsed(moment.fraction)
            overdue = moment.fraction >= 1
        }
        strength = Float(prefs.strength)
        still = prefs.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        view.preferredFramesPerSecond = still ? 12 : (ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30)
        if sleeping {
            visible = false
            fade = 0
            view.isPaused = true
            panel.orderOut(nil)
        } else if active != visible {
            from = fade
            fadeStart = CACurrentMediaTime()
            visible = active
            if active { panel.orderFrontRegardless() }
            redrawStill = true
            view.isPaused = false
        } else if active && still {
            redrawStill = true
            view.draw()
        }
    }

    func hide() {
        view.isPaused = true
        panel.orderOut(nil)
    }

    nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    nonisolated func draw(in view: MTKView) {
        MainActor.assumeIsolated { render() }
    }
    private func render() {
        let now = CACurrentMediaTime()
        let progress = still ? 1 : min(1, Float((now - fadeStart) / 1.2))
        fade = from + ((visible ? 1 : 0) - from) * progress
        if !visible && progress >= 1 {
            view.isPaused = true
            panel.orderOut(nil)
            return
        }
        let f = panel.frame
        let mouse = NSEvent.mouseLocation
        let pointer = CGPoint(x: mouse.x - f.minX, y: f.maxY - mouse.y)
        if still && !redrawStill && lastPointer == pointer { return }
        redrawStill = false
        lastPointer = pointer
        let time: Float = still ? 0 : Float((now - epoch).truncatingRemainder(dividingBy: 65536))
        let pulse: Float = overdue && !still ? sin(time * 3.5) * 0.25 : 0
        // The live cursor clears the menu immediately. Follow it with a short
        // tail, capped so a display change or a fast jump cannot erase the bar.
        let cursor = SIMD2(Float(pointer.x), Float(pointer.y))
        let dt = Float(now - previousFrame)
        previousFrame = now
        let offset = pointerTail - cursor
        let follow = still || dt > 0.2 ? Float(0) : exp(-dt / 0.075)
        pointerTail = cursor + offset * min(follow, 52 / max(1, simd_length(offset)))
        // Match AuraUniforms in Aura.msl. Brightness and entrance fade apply
        // to both layers. The clock's intensity and pulse drive the wisps.
        let u: [SIMD4<Float>] = [
            .init(Float(f.width), Float(f.height), time, hue.intensity + pulse),
            .init(hue.a / 255, 1), .init(hue.b / 255, 1), .init(hue.c / 255, 1),
            .init(
                Float(pointer.x), Float(pointer.y), Float(f.width / view.drawableSize.width),
                Float(f.height / view.drawableSize.height)),
            .init(hue.accent / 255, strength * fade),
            .init(menuHeight, pointerTail.x, pointerTail.y, 0),
        ]
        guard let desc = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
            let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: desc)
        else { return }
        encoder.setRenderPipelineState(pipeline)
        u.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
        frameCount += 1
    }
}
