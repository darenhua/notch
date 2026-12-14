import AppKit
import SwiftUI

extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255)
    }
    init(rgb: SIMD3<Float>) {
        self.init(.sRGB, red: Double(rgb.x) / 255, green: Double(rgb.y) / 255, blue: Double(rgb.z) / 255)
    }
    static let muted = Color(hex: 0x8A8F98)
}

enum NotchAction {
    case plan(PlanningTarget)
    case show(Block)
    case complete(Block)
    case reflect(Block)
    case issue(Issue)
    case capture
    case pin
}

struct Notch: View {
    let moment: Moment
    let data: Workspace
    let act: (NotchAction) -> Void
    private var b: Block { moment.block }
    private var accent: Color { moment.glowing ? Color(rgb: Hue.elapsed(moment.fraction).accent) : .muted }
    private var tab: Color { moment.glowing ? accent.opacity(0.18) : Color.white.opacity(0.08) }
    private var main: Color { moment.glowing ? accent : Color(hex: 0x3D7BFF) }
    private var plan: DayPlan { data.day(b.planningTarget?.targetDate ?? b.day) }
    private var tickets: [Issue] { b.issueIDs.compactMap { data.issues[$0] } }
    private var isLater: Bool { moment.mode == .empty || moment.mode == .tomorrow }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 7) {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    Text(moment.status).font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11).frame(width: 300, height: 26)
                .background(tab, in: Capsule())
                Spacer()
                Text(b.type.name).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xC7CBD3))
                    .frame(width: 90, height: 24).background(.white.opacity(0.08), in: Capsule())
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(b.title).font(.system(size: 22, weight: .bold)).frame(height: 28).lineLimit(1)
                Text(isLater ? "\(Day.weekday(b.day))  ·  \(b.purpose)" : b.purpose)
                    .font(.system(size: 12)).foregroundStyle(Color.muted).frame(height: 16).lineLimit(1)
            }.frame(width: 432, alignment: .leading).help(b.purpose)
            switch b.type {
            case .planning: planning
            case .research: research
            case .execution: execution
            }
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            Text(isLater ? "Up next tomorrow" : "Up next today")
                .foregroundStyle(Color.muted).font(.system(size: 12, weight: .semibold)).frame(height: 16)
            if moment.next.isEmpty {
                HStack {
                    Text("No other blocks").foregroundStyle(Color.muted)
                    Spacer()
                    Button("Add research") { act(.capture) }
                }.frame(height: 30)
            } else {
                ForEach(moment.next) { next in
                    Button {
                        act(.show(next))
                    } label: {
                        HStack(spacing: 10) {
                            Circle().fill(.white.opacity(0.25)).frame(width: 6, height: 6)
                            Text(next.title).lineLimit(1)
                            Spacer()
                            Text(Day.time(next.start)).font(.system(size: 12)).foregroundStyle(Color.muted)
                        }.frame(height: 30).contentShape(Rectangle())
                    }
                }
            }
        }
        .frame(width: 432, alignment: .topLeading).frame(maxHeight: .infinity, alignment: .top)
        .font(.system(size: 13)).foregroundStyle(.white)
        .buttonStyle(NotchControlStyle(tint: main, reduceMotion: data.preferences.reduceMotion))
        .environment(\.colorScheme, .dark)
    }

    private var planning: some View {
        Group {
            VStack(spacing: 8) {
                context(
                    "Day", "\(Day.weekday(plan.date))  ·  \(plan.types.map(\.name).joined(separator:" + ")) day")
                context("Milestone", plan.milestone.title.nonempty ?? "Choose an outcome")
                let chosen = plan.picked.compactMap { data.issues[$0]?.label }.joined(separator: ", ")
                context("Picked", chosen.nonempty ?? "No tickets selected")
                let free = data.slots(plan.date, now: moment.now)
                context(
                    "Free",
                    free.isEmpty ? "No free hours" : free.prefix(4).map { Day.time($0) }.joined(separator: "  ·  ")
                )
            }.frame(width: 432, height: 120).background(
                .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                let week = b.planningTarget?.kind == .week
                pill(week ? "Plan the week" : "Plan my day", "sparkles", 274, 44, main, true) {
                    act(.plan(.init(kind: week ? .week : .day, targetDate: plan.date)))
                }
                pill(week ? "Plan my day" : "Plan the week", nil, 150, 44, .white.opacity(0.08)) {
                    act(.plan(.init(kind: week ? .day : .week, targetDate: plan.date)))
                }
            }
        }
    }
    private func context(_ name: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.muted).frame(
                width: 84, alignment: .leading)
            Text(value).lineLimit(1).frame(width: 308, alignment: .leading)
        }.frame(height: 18).help(value)
    }
    private var research: some View {
        Group {
            VStack(alignment: .leading, spacing: 4) {
                Text("Trying to learn").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.muted).frame(height: 14)
                Text(b.question?.nonempty ?? b.purpose).font(.system(size: 14)).lineLimit(2)
                    .frame(width: 404, height: 38, alignment: .leading)
            }.frame(width: 432, height: 80).background(
                .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                pill("Reflect", "sparkles", 284, 40, .white.opacity(0.08)) { act(.reflect(b)) }
                done
            }
        }
    }
    private var done: some View {
        pill(
            moment.glowing ? "Done" : "View", "\(moment.glowing ? "checkmark" : "arrow.right")", 140, 40, .white,
            true
        ) {
            act(moment.glowing ? .complete(b) : .show(b))
        }
    }
    private var execution: some View {
        Group {
            Group {
                if tickets.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Finish line").foregroundStyle(Color.muted).fontWeight(.semibold)
                        Text(b.notes?.nonempty ?? b.purpose).lineLimit(3)
                    }.frame(width: 404, alignment: .leading)
                } else if tickets.count > 2 {
                    ScrollView { rows }.frame(width: 408, height: 96)
                } else {
                    rows
                }
            }.frame(width: 432, height: 116).background(
                .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                let issue = tickets.first(where: { $0.url.webURL != nil })
                pill(
                    issue == nil ? "Open details" : "Open in " + data.preferences.projectProvider.name,
                    "arrow.up.right.square", 284, 40,
                    .white.opacity(0.08)
                ) {
                    if let issue { act(.issue(issue)) } else { act(.show(b)) }
                }
                done
            }
        }
    }
    private var rows: some View {
        VStack(spacing: 8) {
            ForEach(tickets) { issue in
                Button {
                    act(.issue(issue))
                } label: {
                    let blocks = data.blockers(issue)
                    let text =
                        blocks.first.map { "Blocked by " + ($0.split(separator: "-").last.map(String.init) ?? $0) }
                        ?? issue.status
                    let color = Color(hex: blocks.isEmpty ? (issue.closed ? 0x60D8AA : 0xF5C542) : 0xFF6B73)
                    HStack(spacing: 10) {
                        Text(issue.label).font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.muted).frame(width: 64, alignment: .leading)
                        Text(issue.title).frame(maxWidth: .infinity, alignment: .leading)
                        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
                            .frame(width: 92, height: 22).background(color.opacity(0.18), in: Capsule())
                        Image(systemName: "arrow.up.right").foregroundStyle(Color.muted).frame(width: 14)
                    }.lineLimit(1).frame(width: 408, height: 44).contentShape(Rectangle())
                }.help(([issue.title, issue.status] + data.blockers(issue)).joined(separator: " · "))
            }
        }
    }

    private func pill(
        _ title: String, _ icon: String?, _ w: CGFloat, _ h: CGFloat, _ fill: Color, _ dark: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }.font(.system(size: h == 40 ? 13 : 14, weight: .semibold)).foregroundStyle(
                dark ? Color.black : .white
            )
            .frame(width: w, height: h)
            .contentShape(Rectangle())
        }
        .buttonStyle(
            NotchControlStyle(
                tint: main, reduceMotion: data.preferences.reduceMotion, fill: fill,
                primary: dark, radius: h == 40 ? 10 : 12))
    }
}

// The dropdown stays non-key even when another app owns the menu bar. AppKit
// can track the pointer there without taking clicks away from SwiftUI.
private struct NotchControlStyle: ButtonStyle {
    let tint: Color
    let reduceMotion: Bool
    var fill: Color = .clear
    var primary = false
    var radius: CGFloat = 8
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                NotchButtonBackground(
                    tint: tint, fill: fill, primary: primary, pressed: configuration.isPressed,
                    enabled: enabled, radius: radius, reduced: reduceMotion || systemReduced)
            )
            .contentShape(RoundedRectangle(cornerRadius: radius))
            .opacity(enabled ? (configuration.isPressed ? 0.84 : 1) : 0.45)
    }
}

private struct NotchButtonBackground: NSViewRepresentable {
    let tint, fill: Color
    let primary, pressed, enabled: Bool
    let radius: CGFloat
    let reduced: Bool
    func makeNSView(context: Context) -> ButtonSurface {
        let surface = ButtonSurface()
        surface.wantsLayer = true
        surface.layer?.cornerCurve = .continuous
        surface.setAccessibilityElement(false)
        surface.trackPointer()
        return surface
    }
    func updateNSView(_ surface: ButtonSurface, context: Context) {
        surface.style = self
        surface.refresh(animated: false)
    }

    final class ButtonSurface: NSView {
        var style: NotchButtonBackground?
        private var hovering = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        // The host starts hidden and never becomes key. AppKit can defer
        // updateTrackingAreas until after the first reveal. Register once
        // when created and let inVisibleRect follow the expanding panel.
        func trackPointer() {
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                    owner: self, userInfo: nil))
        }
        override func viewDidUnhide() {
            super.viewDidUnhide()
            reconcilePointer()
        }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            reconcilePointer()
        }
        private func reconcilePointer() {
            let inside = window.map {
                visibleRect.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil))
            }
            setHover(inside == true && !isHiddenOrHasHiddenAncestor)
        }
        override func mouseEntered(with event: NSEvent) { setHover(true) }
        override func mouseExited(with event: NSEvent) { setHover(false) }
        override func viewDidHide() {
            super.viewDidHide()
            setHover(false)
        }
        fileprivate func setHover(_ value: Bool) {
            guard value != hovering else { return }
            hovering = value
            refresh(animated: true)
        }
        func refresh(animated: Bool) {
            guard let style, let layer else { return }
            let active = style.enabled && (hovering || style.pressed)
            let base = NSColor(style.fill).usingColorSpace(.sRGB) ?? .clear
            let tint = NSColor(style.tint).usingColorSpace(.sRGB) ?? .systemBlue
            let effect: NSColor
            if style.primary {
                let target: NSColor =
                    base.brightnessComponent > 0.95 && base.saturationComponent < 0.1 ? tint : .white
                effect = base.blended(withFraction: style.pressed ? 0.50 : 0.28, of: target) ?? base
            } else {
                effect = tint.withAlphaComponent(style.pressed ? 0.45 : 0.26)
            }
            let next = (active ? effect : base).cgColor
            let outline = (active ? tint.withAlphaComponent(0.60) : NSColor.clear).cgColor
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.cornerRadius = style.radius
            layer.borderWidth = 1
            layer.borderColor = outline
            if animated && !style.reduced {
                let transition = CABasicAnimation(keyPath: "backgroundColor")
                transition.fromValue = layer.presentation()?.backgroundColor ?? layer.backgroundColor
                transition.toValue = next
                transition.duration = 0.12
                layer.add(transition, forKey: "cueHover")
            } else {
                layer.removeAnimation(forKey: "cueHover")
            }
            layer.backgroundColor = next
            CATransaction.commit()
        }
    }
}

#if DEBUG
    extension Notch {
        // Exercise the actual background views hosted in the inactive panel.
        @MainActor static func checkHover(_ root: NSView) throws {
            typealias Surface = NotchButtonBackground.ButtonSurface
            func buttons(_ view: NSView) -> [Surface] {
                if let button = view as? Surface { return [button] }
                return view.subviews.flatMap { buttons($0) }
            }
            let all = buttons(root).filter { !$0.visibleRect.isEmpty && !$0.isHiddenOrHasHiddenAncestor }
            try Checks.require(
                all.contains(where: { $0.style?.primary == true })
                    && all.contains(where: { $0.style?.primary == false }),
                "primary and secondary controls are visible")
            for button in all {
                try Checks.require(
                    button.trackingAreas.contains(where: {
                        $0.options.contains([.activeAlways, .mouseEnteredAndExited, .inVisibleRect])
                    }) && button.hitTest(.zero) == nil, "pointer tracking over clickable labels")
                button.setHover(false)
                let idle = button.layer?.backgroundColor
                button.setHover(true)
                let active = button.layer?.backgroundColor
                button.setHover(false)
                try Checks.require(
                    idle != nil && active != nil && idle != active && button.layer?.backgroundColor == idle,
                    "hover color changes and resets")
            }
            print("PASS notch hover, reset and click-through tracking on \(all.count) visible controls")
        }
    }
#endif
