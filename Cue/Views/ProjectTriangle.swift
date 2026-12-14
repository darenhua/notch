import SwiftUI

extension ProjectPart {
    var accent: Color {
        switch self {
        case .mind: .lilac
        case .product: .sky
        case .people: .mintCue
        case .realization: Color(hex: 0xABB0FF)
        case .communication: Color(hex: 0xC1B7F5)
        case .experience: Color(hex: 0x7FCEDE)
        case .root: .ink
        }
    }
}

struct ProjectTriangle: View {
    let project: CueProject
    let selected: ProjectPart
    var targets = Set<ProjectPart>()
    var watches = Set<ProjectPart>()
    var gaps = Set<ProjectPart>()
    var supported = Set<ProjectPart>()
    let choose: (ProjectPart) -> Void
    @State private var hover: ProjectPart?
    @FocusState private var focus: ProjectPart?

    var body: some View {
        GeometryReader { bounds in
            let w = bounds.size.width
            let h = bounds.size.height
            let width = min(w, h * 1.32, 720)
            let height = min(h, width * 1.02)
            let cx = w / 2
            let cy = h / 2
            let top = CGPoint(x: cx, y: cy - height * 0.31)
            let left = CGPoint(x: cx - width * 0.31, y: cy + height * 0.26)
            let right = CGPoint(x: cx + width * 0.31, y: left.y)
            let labelWidth = min(width * 0.30, 166)
            ZStack {
                backdrop
                Path { path in
                    path.move(to: top)
                    path.addLines([left, right])
                    path.closeSubpath()
                }.fill(
                    LinearGradient(
                        colors: [.lilac.opacity(0.065), .sky.opacity(0.02), .mintCue.opacity(0.065)],
                        startPoint: .top, endPoint: .bottom))
                edge(.realization, top, left)
                edge(.communication, top, right)
                edge(.experience, left, right)
                control(.root) {
                    VStack(spacing: 6) {
                        CueMark().frame(width: 22, height: 22)
                        Text(project.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    }.frame(width: min(118, width * 0.177)).padding(.vertical, 8)
                        .background(
                            Color.white.opacity(emphasized(.root) ? 0.04 : 0),
                            in: RoundedRectangle(cornerRadius: 12))
                }.position(x: cx, y: cy + height * 0.055)
                vertex(.mind, width: labelWidth, above: true).position(top)
                vertex(.product, width: labelWidth).position(left)
                vertex(.people, width: labelWidth).position(right)
                sideLabel(.realization, width: labelWidth).position(x: cx - width * 0.246, y: cy - height * 0.033)
                sideLabel(.communication, width: labelWidth).position(
                    x: cx + width * 0.246, y: cy - height * 0.033)
                sideLabel(.experience, width: labelWidth).position(x: cx, y: left.y)
            }.frame(width: w, height: h)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Project map")
    }

    private var backdrop: some View {
        Canvas { context, size in
            var dots = Path()
            for x in stride(from: 8.0, to: size.width, by: 22) {
                for y in stride(from: 8.0, to: size.height, by: 22) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                }
            }
            context.fill(dots, with: .color(Color.white.opacity(0.065)))
        }.background(
            RadialGradient(
                colors: [Color(hex: 0x222634), Color(hex: 0x16171C)], center: .center, startRadius: 0,
                endRadius: 320)
        )
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func emphasized(_ p: ProjectPart) -> Bool { selected == p || hover == p || focus == p }
    private func finding(_ p: ProjectPart) -> String { project.mapLabel(p) }

    private func edge(_ p: ProjectPart, _ a: CGPoint, _ b: CGPoint) -> some View {
        let length = max(1, hypot(b.x - a.x, b.y - a.y) - 48)
        let active = emphasized(p) || targets.contains(p)
        let dash: [CGFloat] = gaps.contains(p) ? [8, 6] : supported.contains(p) ? [] : [2, 6]
        return ZStack {
            Path { path in
                path.move(to: a)
                path.addLine(to: b)
            }.stroke(
                LinearGradient(
                    colors: p.endpoints.map(\.accent), startPoint: .topLeading, endPoint: .bottomTrailing),
                style: StrokeStyle(lineWidth: active ? 3 : 2, lineCap: .round, dash: dash)
            )
            .opacity(active ? 1 : 0.6).allowsHitTesting(false)
            // The label is the keyboard and VoiceOver control. The line shares its action.
            Color.clear.frame(width: length, height: 26).contentShape(Rectangle())
                .onTapGesture { choose(p) }.onHover { setHover($0, p) }
                .rotationEffect(.radians(atan2(b.y - a.y, b.x - a.x)))
                .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2).accessibilityHidden(true)
        }
    }
    private func setHover(_ inside: Bool, _ part: ProjectPart) {
        if inside { hover = part } else if hover == part { hover = nil }
    }
    private func control<V: View>(_ part: ProjectPart, @ViewBuilder label: () -> V) -> some View {
        Button {
            choose(part)
        } label: {
            label().contentShape(Rectangle())
        }
        .buttonStyle(.plain).focused($focus, equals: part)
        .onHover { setHover($0, part) }
        .accessibilityLabel(part == .root ? "\(project.name) overview" : part.label)
        .accessibilityValue(
            finding(part) + (watches.contains(part) ? ", watch" : targets.contains(part) ? ", target" : "")
        )
        .accessibilityAddTraits(selected == part ? [.isSelected] : [])
    }
    private func text(_ p: ProjectPart, width: CGFloat) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                if watches.contains(p) { Circle().stroke(p.accent, lineWidth: 1).frame(width: 7, height: 7) }
                Text(p.label).font(.system(size: 13, weight: .semibold)).foregroundStyle(
                    emphasized(p) ? p.accent : Color.ink)
            }
            Text(finding(p)).font(.system(size: 11.5)).foregroundStyle(Color.sub)
        }.lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.86).frame(width: width)
    }
    private func vertex(_ p: ProjectPart, width: CGFloat, above: Bool = false) -> some View {
        let active = emphasized(p)
        return control(p) {
            ZStack {
                Circle().fill(p.accent.opacity(active ? 0.30 : 0.12)).background(Color.bg, in: Circle())
                    .overlay(Circle().stroke(p.accent.opacity(active ? 1 : 0.52), lineWidth: active ? 2 : 1.2))
                    .shadow(color: p.accent.opacity(active ? 0.35 : 0.14), radius: 12)
                if targets.contains(p) { Circle().stroke(p.accent, lineWidth: 1).padding(-5) }
                Image(systemName: p.icon).font(.system(size: 19, weight: .medium)).foregroundStyle(p.accent)
            }.frame(width: 46, height: 46)
                .overlay(alignment: .center) { text(p, width: width).offset(y: above ? -49 : 49) }
                .frame(width: width, height: 94, alignment: above ? .bottom : .top)
        }.offset(y: above ? -24 : 24)
    }
    private func sideLabel(_ p: ProjectPart, width: CGFloat) -> some View {
        control(p) {
            text(p, width: width - 10).padding(.vertical, 8)
                .background(
                    emphasized(p) ? Color(hex: 0x283040) : Color(hex: 0x1B1E26),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12).strokeBorder(
                        emphasized(p) || targets.contains(p) ? p.accent : Color.hairline,
                        lineWidth: selected == p ? 1.6 : 1))
        }
    }
}
