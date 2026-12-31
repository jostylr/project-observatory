import Orbit
import SwiftUI

struct Stars: View {
  var body: some View {
    Canvas { ctx, size in
      for i in 1...480 {
        let x = abs(sin(Double(i) * 384.71) * 4874.11).truncatingRemainder(dividingBy: 1)
        let y = abs(sin(Double(i) * 67.01) * 7889.21).truncatingRemainder(dividingBy: 1)
        let radius: CGFloat = i % 19 == 0 ? 2.1 : 1.1
        ctx.fill(
          Path(
            ellipseIn: CGRect(x: size.width * x, y: size.height * y, width: radius, height: radius)),
          with: .color(.white.opacity(0.16 + Double(i % 6) * 0.09)))
      }
    }.allowsHitTesting(false)
  }
}

private struct StarSystem: Identifiable {
  var id: String
  var center: CGPoint
  var project: Record
  var planets: [Record]
  var pulls: [Pull]
}
private struct Galaxy: Identifiable {
  var id: String
  var center: CGPoint
  var systems: [StarSystem]
}

struct Sky: View {
  @Environment(Desk.self) var d
  @State var zoom: CGFloat = 1
  @GestureState private var pinch: CGFloat = 1
  @State var pan: CGSize = .zero
  @GestureState private var drag: CGSize = .zero
  @State var routes = true
  var scale: CGFloat { min(5, max(0.18, zoom * pinch)) }
  private func layout() -> [Galaxy] {
    let groups = Dictionary(grouping: d.repos) { String($0.split(separator: "/")[0]) }
    let owners = groups.keys.sorted()
    let columns = max(1, Int(ceil(sqrt(Double(owners.count)))))
    let largest = groups.values.map(\.count).max() ?? 1
    let stride = max(900, CGFloat(largest) * 140 + 430)
    return owners.enumerated().map { i, owner in
      let repos = groups[owner] ?? []
      let center = CGPoint(
        x: (CGFloat(i % columns) - CGFloat(columns - 1) / 2) * stride,
        y: (CGFloat(i / columns) - CGFloat((owners.count - 1) / columns) / 2) * stride)
      let systems = repos.enumerated().compactMap { j, repo -> StarSystem? in
        guard let project = d.projects.first(where: { $0.repos.contains(repo) }) else { return nil }
        let angle = Double(j) * 2 * Double.pi / Double(repos.count) - Double.pi / 2
        let r: CGFloat = repos.count == 1 ? 0 : max(207, CGFloat(repos.count) * 68)
        let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r * 0.84)
        let planets = d.rows.filter {
          $0.kind == .direction
            && ($0.repos.contains(repo) || ($0.repos.isEmpty && $0.project == project.id))
        }
        return StarSystem(
          id: repo, center: pt, project: project, planets: planets,
          pulls: d.pulls.filter { $0.repo == repo })
      }
      return Galaxy(id: owner, center: center, systems: systems)
    }
  }
  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let galaxies = layout()
      let origin = CGPoint(
        x: size.width / 2 + pan.width + drag.width, y: size.height / 2 + pan.height + drag.height)
      ZStack {
        RadialGradient(
          colors: [
            Color(red: 0.075, green: 0.14, blue: 0.24), Color(red: 0.022, green: 0.034, blue: 0.08),
          ], center: .center, startRadius: 10, endRadius: size.width * 0.7)
        Stars()
        let all = galaxies.flatMap(\.systems)
        if routes && scale >= 0.48 { connections(all, origin) }
        ForEach(galaxies) { galaxy in
          let c = screen(galaxy.center, origin)
          if scale < 0.48 {
            Button {
              focus(galaxy.center, 1)
            } label: {
              VStack {
                Image(systemName: "hurricane").font(.system(size: 48)).foregroundStyle(.cyan)
                  .shadow(color: .cyan, radius: 15)
                Text(galaxy.id).font(.headline)
                Text("\(galaxy.systems.count) systems").font(.caption)
              }
            }.position(c)
          } else {
            ForEach(galaxy.systems) { s in system(s, origin) }
            Text(galaxy.id.uppercased()).font(.caption2.monospaced()).tracking(3).foregroundStyle(
              .white.opacity(0.62)
            )
            .position(
              x: c.x,
              y: c.y
                - (galaxy.systems.count == 1
                  ? 145 : max(207, CGFloat(galaxy.systems.count) * 68) * 0.84 + 138) * scale)
          }
        }
        if galaxies.isEmpty { Text("Add a repository to a project to start mapping.") }
      }.foregroundStyle(.white).buttonStyle(.plain)
        .frame(width: size.width, height: size.height).clipped().contentShape(Rectangle())
        .gesture(
          DragGesture().updating($drag) { v, state, _ in state = v.translation }.onEnded { v in
            pan.width += v.translation.width
            pan.height += v.translation.height
          }
        )
        .simultaneousGesture(
          MagnifyGesture().updating($pinch) { v, state, _ in state = v.magnification }.onEnded {
            v in setScale(zoom * v.magnification)
          }
        )
        .overlay(alignment: .bottom) {
          HStack(spacing: 14) {
            Text(scale < 0.48 ? "Galaxies" : "★  Repository     ●  Direction     ◦  Pull request")
              .font(.caption)
            Spacer()
            Toggle("Routes", isOn: $routes)
            Button {
              setScale(zoom / 1.4)
            } label: {
              Image(systemName: "minus")
            }
            Text("\(Int(zoom*100))%").monospacedDigit()
            Button {
              setScale(zoom * 1.4)
            } label: {
              Image(systemName: "plus")
            }
            Button("Reset") { focus(.zero, 1) }
          }.padding(12).background(.ultraThinMaterial, in: Capsule()).padding()
        }.preferredColorScheme(.dark)
    }
  }
  func setScale(_ value: CGFloat) {
    let new = min(5, max(0.18, value))
    pan = CGSize(width: pan.width * new / zoom, height: pan.height * new / zoom)
    zoom = new
  }
  func focus(_ point: CGPoint, _ value: CGFloat) {
    withAnimation(.easeInOut(duration: 0.35)) {
      zoom = value
      pan = CGSize(width: -point.x * value, height: -point.y * value)
    }
  }
  func screen(_ pt: CGPoint, _ origin: CGPoint) -> CGPoint {
    CGPoint(x: origin.x + pt.x * scale, y: origin.y + pt.y * scale)
  }
  private func connections(_ systems: [StarSystem], _ origin: CGPoint) -> some View {
    Canvas { ctx, _ in
      for (i, a) in systems.enumerated() {
        for b in systems.dropFirst(i + 1) {
          let left = Set(d.rows.filter { $0.project == a.project.id }.map(\.id) + [a.project.id])
          let right = Set(d.rows.filter { $0.project == b.project.id }.map(\.id) + [b.project.id])
          let cross = d.rows.contains { r in
            let links = Set(r.related + r.requires)
            return (left.contains(r.id) && !links.isDisjoint(with: right))
              || (right.contains(r.id) && !links.isDisjoint(with: left))
          }
          let same = a.project.id == b.project.id
          guard same || cross else { continue }
          let start = screen(a.center, origin)
          let end = screen(b.center, origin)
          var line = Path()
          line.move(to: start)
          line.addLine(to: end)
          ctx.stroke(
            line, with: .color(.cyan.opacity(0.42)), style: StrokeStyle(lineWidth: 1, dash: [3, 6]))
          if !same && cross {
            let hub = CGPoint(x: (start.x + end.x) / 2, y: max(start.y, end.y) + 87 * scale)
            for n in -3...3 {
              var path = Path()
              path.move(to: start)
              path.addQuadCurve(
                to: hub, control: CGPoint(x: start.x + CGFloat(n) * 12 * scale, y: hub.y))
              path.addQuadCurve(
                to: end, control: CGPoint(x: end.x - CGFloat(n) * 12 * scale, y: hub.y))
              ctx.stroke(path, with: .color(.purple.opacity(0.32)), lineWidth: 1)
            }
            ctx.fill(
              Path(ellipseIn: CGRect(x: hub.x - 4, y: hub.y - 2, width: 8, height: 4)),
              with: .color(.purple))
          }
        }
      }
    }.allowsHitTesting(false)
  }
  private func system(_ s: StarSystem, _ origin: CGPoint) -> some View {
    let center = screen(s.center, origin)
    return ZStack {
      ForEach([77, 119], id: \.self) { radius in
        Circle().stroke(.white.opacity(0.15), lineWidth: 1).frame(
          width: CGFloat(radius * 2) * scale
        ).position(center)
      }
      Button {
        if scale < 1.35 { focus(s.center, 1.65) } else { d.selected = s.project }
      } label: {
        Circle().fill(
          RadialGradient(
            colors: [.white, .yellow, .orange], center: .center, startRadius: 0, endRadius: 16)
        ).frame(width: 29, height: 29).shadow(color: .orange, radius: 14)
      }.position(center).help("Zoom to " + s.id)
      Button {
        d.selected = s.project
      } label: {
        Text(String(s.id.split(separator: "/").last ?? "")).font(.headline).shadow(radius: 2)
      }
      .position(x: center.x, y: center.y + 32)
      ForEach(Array(s.planets.enumerated()), id: \.element.id) { i, p in
        let angle = 2 * Double.pi * Double(i) / Double(s.planets.count) - 1.03
        Button {
          d.selected = p
        } label: {
          Circle().fill(p.stage == .done ? Color.mint : Color.cyan).frame(width: 15, height: 15)
            .shadow(color: .cyan, radius: 6)
            .overlay(alignment: .bottom) {
              if scale >= 0.92 { Text(p.title).font(.caption).fixedSize().offset(y: 18) }
            }
        }.help(p.title).position(
          x: center.x + cos(angle) * 77 * scale, y: center.y + sin(angle) * 77 * scale)
      }
      ForEach(Array(s.pulls.enumerated()), id: \.element.id) { i, p in
        let angle = 2 * Double.pi * Double(i) / Double(s.pulls.count) + 0.92
        Button {
          d.review = p
        } label: {
          Circle().fill(.white).frame(width: 10, height: 10).overlay(alignment: .top) {
            Text("#\(p.number)").font(.caption2.monospaced()).fixedSize().offset(y: -15)
          }
        }.help(p.title).position(
          x: center.x + cos(angle) * 119 * scale, y: center.y + sin(angle) * 119 * scale)
      }
    }
  }
}
