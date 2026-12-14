import AppKit
import SwiftUI

private final class TouchHost: NSHostingView<Notch> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
private final class Surface: NSView {
    override var isFlipped: Bool { true }
    var click: (() -> Void)?
    override func mouseDown(with event: NSEvent) { click?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class Dropdown {
    private let panel: ScreenPanel
    private let surface = Surface()
    private let host: TouchHost
    private var screen: NSScreen
    private var mode: WorkType
    private var model: Moment
    private var callback: (NotchAction) -> Void
    private var monitors: [Any] = []
    private var pointerTimer: Timer?
    private var motionTimer: Timer?
    private var pinned = false
    private var hover = false
    private var suspended = false
    private var inset = false
    private var reduced = false
    private var progress = 0.0
    private var target = 0.0
    private var startTime = 0.0
    private var initial = 0.0
    private var ignoreUntilLeave = false
    private var latestData: Workspace
    var isOpen: Bool { target > 0 }
    var onExpand: (() -> Void)?

    init(screen: NSScreen, moment: Moment, data: Workspace, act: @escaping (NotchAction) -> Void) {
        self.screen = screen
        self.mode = moment.block.type
        self.model = moment
        self.latestData = data
        self.callback = act
        panel = ScreenPanel(frame: .zero, interactive: true)
        host = TouchHost(rootView: Notch(moment: moment, data: data, act: act))
        panel.contentView = surface
        surface.wantsLayer = true
        surface.layer?.masksToBounds = true
        surface.layer?.backgroundColor = NSColor.black.cgColor
        surface.layer?.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        surface.layer?.cornerCurve = .continuous
        surface.addSubview(host)
        host.sizingOptions = []
        surface.click = { [weak self] in self?.backgroundClick() }
        configure()
        update(screen: screen, moment: moment, data: data, sleeping: false)
    }

    #if DEBUG
        func checkHover() throws { try Notch.checkHover(host) }
    #endif

    private func configure() {
        let menu = NSMenu()
        for (index, title) in ["Open day", "Plan the week", "Add research"].enumerated() {
            let item = menu.addItem(withTitle: title, action: #selector(command(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
        }
        surface.menu = menu
        host.menu = menu
        if let m = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown],
            handler: { [weak self] _ in
                self?.outside()
            })
        {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown],
            handler: { [weak self] event in
                guard let self else { return event }
                if event.type == .keyDown {
                    if event.keyCode == 53 && self.isOpen {
                        self.dismiss()
                        return nil
                    }
                } else if event.window !== self.panel {
                    self.outside()
                } else if event.type == .leftMouseDown {
                    if self.progress < 0.65 {
                        self.backgroundClick()
                        return nil
                    }
                    self.pinned = true
                }
                return event
            })
        {
            monitors.append(m)
        }
        let timer = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.008
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    @objc private func command(_ sender: NSMenuItem) {
        if sender.tag == 2 {
            callback(.capture)
        } else {
            callback(.plan(.init(kind: sender.tag == 0 ? .day : .week, targetDate: model.block.day)))
        }
    }

    private func backgroundClick() {
        if model.block.type == .planning, let t = model.block.planningTarget {
            callback(.plan(t))
            return
        }
        pinned = true
        spring(true)
    }

    private func outside() {
        if !panel.frame.contains(NSEvent.mouseLocation) {
            pinned = false
            hover = false
            spring(false)
        }
    }
    private func poll() {
        guard !suspended else { return }
        let mouse = NSEvent.mouseLocation
        let inside = panel.frame.insetBy(dx: 0, dy: -1).contains(mouse)
        if ignoreUntilLeave {
            if !inside { ignoreUntilLeave = false }
            return
        }
        if hover != inside {
            hover = inside
            spring(hover || pinned)
        }
    }
    func dismiss() {
        pinned = false
        hover = false
        ignoreUntilLeave = panel.frame.contains(NSEvent.mouseLocation)
        spring(false)
    }
    func reveal() {
        pinned = true
        spring(true)
    }
    func update(screen: NSScreen, moment: Moment, data: Workspace, sleeping: Bool) {
        let p = data.preferences
        let changed = screen.frame != self.screen.frame || mode != moment.block.type || inset != p.inset
        self.screen = screen
        reduced = p.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        inset = p.inset
        let refresh =
            moment.block != model.block || model.mode != moment.mode || model.status != moment.status
            || moment.next != model.next || latestData.revision != data.revision
            || latestData.preferences.reduceMotion != p.reduceMotion
            || latestData.preferences.projectProvider != p.projectProvider
            || Hue.elapsed(model.fraction) != Hue.elapsed(moment.fraction)
        mode = moment.block.type
        model = moment
        latestData = data
        let stop = p.paused || sleeping
        if suspended != stop { pointerTimer?.fireDate = stop ? .distantFuture : Date() }
        suspended = stop
        if refresh { host.rootView = Notch(moment: moment, data: data, act: callback) }
        if suspended {
            panel.orderOut(nil)
            dismiss()
            return
        }
        if changed || !panel.isVisible {
            layout()
            panel.orderFrontRegardless()
        }
    }

    private func spring(_ open: Bool) {
        guard target != (open ? 1 : 0) else { return }
        initial = progress
        target = open ? 1 : 0
        if open && !suspended { onExpand?() }
        startTime = CACurrentMediaTime()
        motionTimer?.invalidate()
        if reduced {
            progress = target
            layout()
            return
        }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else {
                    timer.invalidate()
                    return
                }
                let elapsed = CACurrentMediaTime() - self.startTime
                let z = 0.73
                let w = 2.0 * Double.pi / 0.44
                let wd = w * sqrt(1 - z * z)
                let decay = exp(-z * w * elapsed) * (cos(wd * elapsed) + z * w / wd * sin(wd * elapsed))
                self.progress = self.target + (self.initial - self.target) * decay
                if elapsed >= 0.66 {
                    self.progress = self.target
                    timer.invalidate()
                }
                self.layout()
            }
        }
        motionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func layout() {
        let screenFrame = screen.frame
        let safe = inset ? 0 : screen.safeAreaInsets.top
        let top = inset ? screen.visibleFrame.maxY : screenFrame.maxY
        let compact = max(
            200, (screen.auxiliaryTopRightArea?.minX ?? 0) - (screen.auxiliaryTopLeftArea?.maxX ?? 0) + 15)
        let h: CGFloat = mode == .research ? 411 : (mode == .planning ? 455 : 447)
        let extra = max(0, safe - 12)
        let p = max(0, progress)
        let width = (compact + (480 - compact) * p).rounded()
        let height = (max(32, safe + 2) + (h + extra - max(32, safe + 2)) * p).rounded()
        let frame = CGRect(x: screenFrame.midX - width / 2, y: top - height, width: width, height: height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(frame, display: false)
        surface.layer?.cornerRadius = 16 + 14 * p
        host.frame = CGRect(x: (width - 432) / 2, y: 20 + extra, width: 432, height: h - 32)
        host.alphaValue = min(1, max(0, (progress - 0.55) / 0.45))
        host.isHidden = progress <= 0.55
        CATransaction.commit()
    }
    func stop() {
        pointerTimer?.invalidate()
        motionTimer?.invalidate()
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors = []
        panel.orderOut(nil)
    }
}
