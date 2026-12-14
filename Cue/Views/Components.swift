import SwiftUI

extension Color {
    static let bg = Color(hex: 0x131417)
    static let tile = Color(hex: 0x1D1F24)
    static let rail = Color(hex: 0x191A1F)
    static let hairline = Color.white.opacity(0.085)
    static let ink = Color(hex: 0xF1F2F5)
    static let sub = Color(hex: 0xA1A5AF)
    static let sky = Color(hex: 0x89ADFF)
    static let mintCue = Color(hex: 0x68D9BC)
    static let peach = Color(hex: 0xFFA572)
    static let lilac = Color(hex: 0xB6A2FF)
    static let danger = Color(hex: 0xFF858B)
}
extension WorkType {
    var tint: Color {
        switch self {
        case .research: .lilac
        case .planning: .sky
        case .execution: .mintCue
        }
    }
}

struct CueMark: View {
    var body: some View {
        Canvas { context, size in
            let u = size.width / 32
            var p = Path()
            p.addArc(
                center: CGPoint(x: 16 * u, y: 16 * u), radius: 11 * u, startAngle: .degrees(45),
                endAngle: .degrees(315), clockwise: false)
            let g = Gradient(colors: [.mintCue, .sky, .lilac])
            context.stroke(
                p, with: .linearGradient(g, startPoint: .zero, endPoint: CGPoint(x: 24 * u, y: 30 * u)),
                style: .init(lineWidth: 4.7 * u, lineCap: .round))
            context.fill(
                Path(ellipseIn: CGRect(x: 13 * u, y: 13 * u, width: 6 * u, height: 6 * u)), with: .color(.white))
        }.aspectRatio(1, contentMode: .fit)
    }
}
struct ActionStyle: ButtonStyle {
    enum Kind { case primary, soft, quiet, destructive }
    let kind: Kind
    var size: CGFloat
    @Environment(\.isEnabled) private var enabled
    init(_ kind: Kind = .soft, _ size: CGFloat = 32) {
        self.kind = kind
        self.size = size
    }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size > 30 ? 13 : 12, weight: .medium))
            .foregroundStyle(
                kind == .primary
                    ? Color(hex: 0x121418) : kind == .destructive ? .danger : kind == .quiet ? .sub : .ink
            )
            .padding(.horizontal, size > 30 ? 13 : 9).frame(height: size)
            .background(
                kind == .primary ? Color.ink : kind == .quiet ? .clear : Color.white.opacity(0.075),
                in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.60 : 1)
    }
}
struct Tap: View {
    let title: String
    let icon: String?
    let kind: ActionStyle.Kind
    let size: CGFloat
    let action: () -> Void
    init(
        _ title: String, _ icon: String? = nil, _ kind: ActionStyle.Kind = .soft, size: CGFloat = 32,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.size = size
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                if !title.isEmpty { Text(title).lineLimit(1) }
            }
        }.buttonStyle(ActionStyle(kind, size))
    }
}
struct Caption: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title.uppercased()).tracking(1.15).font(.system(size: 10, weight: .semibold)).foregroundStyle(
            Color.sub)
    }
}
struct Tag: View {
    let title: String
    let color: Color
    var icon: String?
    init(_ title: String, _ color: Color = .sub, icon: String? = nil) {
        self.title = title
        self.color = color
        self.icon = icon
    }
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon) }
            Text(title).lineLimit(1)
        }.font(.system(size: 11, weight: .medium)).foregroundStyle(color).padding(.horizontal, 8).padding(
            .vertical, 4
        )
        .background(color.opacity(0.105), in: RoundedRectangle(cornerRadius: 6))
    }
}
struct Note: View {
    let text: String
    var icon: String?
    init(_ text: String, _ icon: String? = nil) {
        self.text = text
        self.icon = icon
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if let icon { Image(systemName: icon) }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 12)).lineSpacing(2).foregroundStyle(Color.sub)
    }
}
struct Rule: View {
    var body: some View { Rectangle().fill(Color.hairline).frame(height: 1) }
}
extension View {
    func surface(_ inset: CGFloat = 16, color: Color = .tile, radius: CGFloat = 13) -> some View {
        padding(inset).background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.hairline))
    }
    func cueInput() -> some View {
        self.textFieldStyle(.plain).font(.system(size: 14)).padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.12)))
    }
    func editor(_ min: CGFloat = 135) -> some View {
        self.scrollContentBackground(.hidden).font(.system(size: 14)).lineSpacing(4)
            .frame(maxWidth: .infinity, minHeight: min, alignment: .topLeading).cueInput()
    }
}
struct FormRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.sub)
            content()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct Empty: View {
    let icon: String
    let title: String
    let hint: String
    init(_ icon: String, _ title: String, _ hint: String) {
        self.icon = icon
        self.title = title
        self.hint = hint
    }
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 25, weight: .light)).foregroundStyle(Color.sky)
            Text(title).font(.system(size: 16, weight: .semibold))
            Note(hint).multilineTextAlignment(.center).frame(maxWidth: 300)
        }.padding(25).frame(maxWidth: .infinity)
    }
}

// Keep drags within the planner. Converting every card and destination to
// one coordinate space makes scrolling, overlapping events and retina scale
// independent of AppKit's pasteboard and the window's screen position.
enum DropZone: Equatable {
    case anyTime(String)
    case day(String)
    case hour(Date)
    case viewport
    var placement: Placement? {
        switch self {
        case .day(let key), .anyTime(let key): return .anytime(key)
        case .hour(let start): return .timed(start)
        case .viewport: return nil
        }
    }
}
private struct DropArea: Equatable {
    let zone: DropZone
    let frame: CGRect
}
private struct DropAreas: PreferenceKey {
    static let defaultValue: [DropArea] = []
    static func reduce(value: inout [DropArea], nextValue: () -> [DropArea]) { value += nextValue() }
}
private struct CardMovement {
    var label: String
    var location: CGPoint
}
@MainActor private final class CardDrag: ObservableObject {
    @Published var moving: CardMovement?
    var areas = [DropArea]()
    func destination(at point: CGPoint) -> DropArea? {
        if let day = areas.first(where: { a in
            if case .day = a.zone { return a.frame.contains(point) }
            return false
        }) {
            return day
        }
        guard areas.contains(where: { $0.zone == .viewport && $0.frame.contains(point) }) else { return nil }
        return areas.first(where: { $0.zone != .viewport && $0.frame.contains(point) })
    }
}
private struct DragSurface: ViewModifier {
    @StateObject private var coordinator = CardDrag()
    func body(content: Content) -> some View {
        content.environmentObject(coordinator)
            .onPreferenceChange(DropAreas.self) { coordinator.areas = $0 }
            .overlay {
                GeometryReader { g in
                    if let moving = coordinator.moving {
                        let target = coordinator.destination(at: moving.location)
                        if let rect = target?.frame {
                            RoundedRectangle(cornerRadius: 10).fill(Color.sky.opacity(0.12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10).strokeBorder(Color.sky, lineWidth: 1.5)
                                )
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(moving.label).lineLimit(1).font(.system(size: 13, weight: .semibold))
                            Text(target?.zone.placement?.description ?? "Move onto a date or hour")
                                .lineLimit(1).font(.system(size: 11)).foregroundStyle(Color.sky)
                        }.frame(width: 209, alignment: .leading).surface(11, color: Color(hex: 0x2A303D))
                            .shadow(color: .black.opacity(0.33), radius: 9, y: 4)
                            .position(
                                x: min(g.size.width - 122, max(122, moving.location.x + 30)),
                                y: min(g.size.height - 36, max(36, moving.location.y - 44)))
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .coordinateSpace(name: "Schedule")
            .onDisappear { coordinator.moving = nil }
    }
}
private struct MovingCard: ViewModifier {
    @EnvironmentObject private var planner: Planner
    @EnvironmentObject private var coordinator: CardDrag
    let id: String
    let label: String
    let issue: Bool
    let enabled: Bool
    @GestureState private var active = false
    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .named("Schedule"))
                .updating($active) { _, state, _ in state = true }
                .onChanged { value in
                    guard enabled else { return }
                    coordinator.moving = CardMovement(label: label, location: value.location)
                }
                .onEnded { value in
                    coordinator.moving = nil
                    guard enabled, let placement = coordinator.destination(at: value.location)?.zone.placement
                    else { return }
                    if issue, var ticket = planner.data.tickets[id], let date = placement.day {
                        guard date != ticket.milestoneDate else { return }
                        ticket.milestoneDate = date
                        planner.markEdit()
                        planner.data.stageIssue(ticket, daily: false)
                    } else {
                        _ = planner.drop([id], placement)
                    }
                }
        )
        .onChange(of: active) { _, dragging in if !dragging { coordinator.moving = nil } }
    }
}

extension View {
    func schedulingSurface() -> some View { modifier(DragSurface()) }
    func dropArea(_ zone: DropZone) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: DropAreas.self, value: [DropArea(zone: zone, frame: geo.frame(in: .named("Schedule")))])
            })
    }
    func movable(_ b: Block) -> some View {
        modifier(MovingCard(id: b.id, label: b.title, issue: false, enabled: !b.isMorning && !b.isDone))
    }
    func movable(_ i: Issue) -> some View {
        modifier(MovingCard(id: i.id, label: i.title, issue: true, enabled: true))
    }
}
