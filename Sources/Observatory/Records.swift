import Orbit
import SwiftUI

extension View {
  func panel() -> some View {
    padding(16).frame(maxWidth: .infinity, alignment: .leading)
      .background(.background, in: RoundedRectangle(cornerRadius: 13))
      .overlay(RoundedRectangle(cornerRadius: 13).stroke(.secondary.opacity(0.16)))
  }
}

struct Records: View {
  @Environment(Desk.self) var d
  @State private var hideDone = true
  @FocusState private var focused: Bool
  var items: [Record] {
    var rows = d.rows
    if d.page == .ready {
      rows = rows.ready
    } else if d.page == .chart {
      rows = rows.filter { !$0.requires.isEmpty || $0.kind == .todo }
    } else if let kind = d.page.kind {
      rows = rows.filter { $0.kind == kind }
    }
    if d.page == .todos && hideDone { rows = rows.filter { $0.stage != .done } }
    if !d.scope.isEmpty { rows = rows.filter { $0.project == d.scope || $0.id == d.scope } }
    return rows.search(d.query)
  }
  var body: some View {
    @Bindable var d = d
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 12) {
        if d.page == .today {
          Today()
        } else {
          HStack {
            TextField("Filter titles, notes, IDs, actors and keywords", text: $d.query)
              .textFieldStyle(.roundedBorder).focused($focused)
            if d.page == .todos { Toggle("Open only", isOn: $hideDone) }
            Picker("Scope", selection: $d.scope) {
              Text("All projects").tag("")
              ForEach(d.projects) { Text($0.title).tag($0.id) }
            }.labelsHidden().frame(width: 185)
          }.padding(.bottom, 6)
          if d.page == .workflows {
            let groups = Dictionary(grouping: d.rows.filter { !$0.actor.isEmpty }, by: \.actor)
            ForEach(groups.keys.sorted(), id: \.self) { actor in
              Button {
                d.navigate(.search)
                d.query = actor
              } label: {
                Label("\(actor)  ·  \(groups[actor]!.count) records", systemImage: "person.circle")
              }
            }
          }
          if d.page == .chart {
            Text("Prerequisites on the left  →  dependent work on the right").foregroundStyle(
              .secondary)
          }
          let filtered = items
          ForEach(filtered) { r in
            if d.page == .chart {
              HStack {
                VStack(alignment: .leading) {
                  if r.requires.isEmpty { Text("No prerequisites").foregroundStyle(.secondary) }
                  ForEach(r.requires, id: \.self) { id in
                    Button {
                      d.selected = d.rows.first { $0.id == id }
                    } label: {
                      Label(
                        d.name(id),
                        systemImage: d.rows.first { $0.id == id }?.stage == .done
                          ? "checkmark.circle.fill" : "clock")
                    }.buttonStyle(.link)
                  }
                }.frame(width: 205, alignment: .leading)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                Row(r: r)
              }
            } else {
              Row(r: r)
            }
          }
          if filtered.isEmpty {
            ContentUnavailableView(
              "No matching records", systemImage: d.page.icon,
              description: Text("Change the filters or use + to create a record."))
          }
        }
      }.padding(26).frame(maxWidth: 1050)
    }.background(Color(nsColor: .windowBackgroundColor))
      .onAppear { focused = d.page == .search }
  }
}

struct Today: View {
  @Environment(Desk.self) var d
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        VStack(alignment: .leading, spacing: 7) {
          Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased()).font(
            .caption.weight(.semibold)
          ).tracking(2).foregroundStyle(.cyan)
          Text("Project Observatory").font(.system(size: 29, weight: .medium, design: .rounded))
          Text("\(d.projects.count) projects   /   \(d.repos.count) repositories").foregroundStyle(
            .white.opacity(0.72))
        }
        Spacer()
        Button {
          d.navigate(.sky)
        } label: {
          Label("Explore sky", systemImage: "sparkles")
        }.buttonStyle(.bordered)
      }.padding(24).foregroundStyle(.white).background {
        ZStack {
          LinearGradient(
            colors: [
              Color(red: 0.06, green: 0.11, blue: 0.21), Color(red: 0.11, green: 0.24, blue: 0.32),
            ], startPoint: .leading, endPoint: .trailing)
          Stars().opacity(0.65)
        }.clipShape(RoundedRectangle(cornerRadius: 17))
      }
      HStack(spacing: 14) {
        metric("Ready to start", d.rows.ready.count, .ready)
        metric("Reviews", d.pulls.count + d.local.count, .reviews)
        metric("Open to-dos", d.rows.filter { $0.kind == .todo && $0.stage != .done }.count, .todos)
      }
      if !d.issues.isEmpty {
        Button("GitHub unavailable for \(d.issues.count) repositories • See reviews") {
          d.navigate(.reviews)
        }.buttonStyle(.link)
      }
      let attention = d.rows.filter { $0.dueNow || $0.stage == .review || $0.stage == .blocked }
      if !attention.isEmpty {
        Text("Needs attention").font(.title2.bold())
        ForEach(attention) { Row(r: $0) }
      }
      heading("Next steps", .ready)
      if d.rows.ready.isEmpty { Button("Add a to-do") { d.edit = Record(.todo) } }
      ForEach(d.rows.ready.prefix(4)) { Row(r: $0) }
      heading("Recent activity", .activity)
      ForEach(d.rows.filter { $0.kind == .activity }.prefix(5)) { Row(r: $0) }
    }
  }
  func heading(_ title: String, _ target: SectionID) -> some View {
    HStack {
      Text(title).font(.title2.bold())
      Spacer()
      Button("See all") { d.navigate(target) }.buttonStyle(.link)
    }
  }
  func metric(_ label: String, _ n: Int, _ page: SectionID) -> some View {
    Button {
      d.navigate(page)
    } label: {
      HStack {
        Image(systemName: page.icon).foregroundStyle(.teal)
        Text(label)
        Spacer()
        Text("\(n)").font(.title.bold()).monospacedDigit()
      }.panel()
    }.buttonStyle(.plain)
  }
}

struct Row: View {
  @Environment(Desk.self) var d
  let r: Record
  var body: some View {
    let blocked = d.rows.unresolved(r)
    HStack(alignment: .top, spacing: 12) {
      if r.kind == .todo {
        Button {
          d.toggle(r)
        } label: {
          Image(systemName: r.stage == .done ? "checkmark.circle.fill" : "circle").font(.title3)
        }.buttonStyle(.plain).help("Toggle completion")
      }
      Button {
        d.selected = r
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text(r.title).font(.headline)
            Spacer()
            if !r.due.isEmpty {
              Text(r.due).foregroundStyle(r.dueNow ? Color.orange : Color.secondary)
            }
            Text(blocked.isEmpty || r.stage == .done ? r.stage.rawValue : "waiting").font(
              .caption.weight(.semibold)
            ).foregroundStyle(blocked.isEmpty ? Color.teal : Color.orange)
          }
          let meta = [r.kind.rawValue, d.name(r.project), r.actor, String(r.updated.prefix(10))]
            .filter { !$0.isEmpty }
          Text(meta.joined(separator: "   ·   ")).font(.caption).foregroundStyle(.secondary)
          if !r.detail.isEmpty { Text(r.detail).lineLimit(2) }
          if !r.next.isEmpty {
            Label(r.next, systemImage: "arrow.right").foregroundStyle(.secondary)
          }
          if !blocked.isEmpty {
            Text("Requires " + blocked.map(\.title).joined(separator: ", ")).foregroundStyle(
              .orange)
          }
          if r.kind == .project {
            let tasks = d.rows.filter { $0.project == r.id && $0.kind == .todo }
            let done = tasks.filter { $0.stage == .done }.count
            HStack {
              ProgressView(value: Double(done), total: Double(max(1, tasks.count))).tint(.teal)
                .frame(maxWidth: 160)
              Text("\(done) of \(tasks.count) to-dos complete  ·  \(r.repos.count) repos").font(
                .caption)
            }
          }
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if r.kind != .activity {
        Button {
          d.edit = r
        } label: {
          Image(systemName: "pencil")
        }.buttonStyle(.plain).help("Edit")
      }
    }.panel()
  }
}

struct Inspector: View {
  @Environment(Desk.self) var d
  @Environment(\.dismiss) var dismiss
  @State var r: Record
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(r.kind.rawValue.capitalized + "   /   " + r.stage.rawValue).foregroundStyle(.secondary)
        Spacer()
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      Text(r.title).font(.title.bold())
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("\(r.id)   •   revision \(r.revision)   •   \(r.updated)").font(
            .caption.monospaced())
          if !r.project.isEmpty { Text(d.name(r.project)).bold() }
          if !r.detail.isEmpty { Text(r.detail) }
          if !r.next.isEmpty { Label(r.next, systemImage: "arrow.right") }
          if !r.actor.isEmpty { Text("By " + r.actor) }
          if !r.due.isEmpty { Text("Revisit " + r.due) }
          if !r.keywords.isEmpty { Text("Search for “" + r.keywords + "”") }
          if let link = r.link.safeLink {
            Link(r.link, destination: link)
          } else if !r.link.isEmpty {
            Text(r.link)
          }
          ForEach(r.repos, id: \.self) { repo in
            Link(repo, destination: URL(string: "https://github.com/" + repo)!)
          }
          links("Prerequisites", d.rows.filter { r.requires.contains($0.id) })
          links("Unlocks", d.rows.filter { $0.requires.contains(r.id) })
          links("Related", d.rows.filter { r.related.contains($0.id) || $0.related.contains(r.id) })
          links("In this project", d.rows.filter { $0.project == r.id })
          ForEach(d.pulls.filter { r.repos.contains($0.repo) }) { p in
            Link(
              p.id + "  " + p.title,
              destination: URL(string: "https://github.com/\(p.repo)/pull/\(p.number)")!)
          }
        }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }
      HStack {
        Button("Start Codex chat") { d.startChat(r) }
        if r.kind == .project { Button("Add to-do") { replace(Record(.todo, project: r.id)) } }
        Button("Log activity") {
          var item = Record(.activity, project: r.kind == .project ? r.id : r.project)
          item.related = [r.id]
          replace(item)
        }
        Spacer()
        if r.kind != .activity { Button("Edit") { replace(r) }.buttonStyle(.borderedProminent) }
      }
    }.padding(25).frame(width: 660, height: 535)
  }
  func replace(_ item: Record) {
    dismiss()
    Task { @MainActor in d.edit = item }
  }
  @ViewBuilder func links(_ title: String, _ items: [Record]) -> some View {
    if !items.isEmpty {
      Divider()
      Text(title).font(.headline)
      ForEach(items) { item in
        Button(item.title + "  ·  " + item.stage.rawValue) { r = item }.buttonStyle(.link)
      }
    }
  }
}

struct Editor: View {
  @Environment(Desk.self) var d
  @Environment(\.dismiss) var dismiss
  @State var r: Record
  @State var error = ""
  var body: some View {
    VStack(alignment: .leading) {
      Text((r.revision == 0 ? "New " : "Edit ") + r.kind.rawValue).font(.title2.bold())
      Form {
        TextField("Title", text: $r.title)
        if r.revision == 0 {
          TextField("ID", text: $r.id)
        } else {
          Text(r.id).textSelection(.enabled)
        }
        Picker("Project", selection: $r.project) {
          Text("None • standalone").tag("")
          ForEach(d.projects.filter { $0.id != r.id }) { Text($0.title).tag($0.id) }
        }
        Picker("Status", selection: $r.stage) {
          ForEach(Stage.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
        }
        TextField("Details and evidence", text: $r.detail, axis: .vertical).lineLimit(3...8)
        TextField("Next step", text: $r.next, axis: .vertical)
        TextField("Actor or owner", text: $r.actor)
        TextField("Revisit", text: $r.due, prompt: Text("YYYY-MM-DD"))
        TextField(
          "Source or conversation", text: $r.link, prompt: Text("https://… or codex://threads/…"))
        TextField("Search terms", text: $r.keywords)
        TextField(
          "Repositories",
          text: Binding(
            get: { r.repos.joined(separator: ",") },
            set: { r.repos = $0.components(separatedBy: ",") }),
          prompt: Text("owner/repo, owner/repo"))
        picker("Requires", $r.requires)
        picker("Related", $r.related)
      }.formStyle(.grouped)
      if !error.isEmpty { Text(error).foregroundStyle(.red) }
      HStack {
        Text("Saves to the local catalog").foregroundStyle(.secondary)
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          do {
            r.repos = r.repos.joined(separator: ",").parts
            try d.save(r)
            dismiss()
          } catch let failure { error = failure.localizedDescription }
        }.keyboardShortcut(.defaultAction).disabled(r.title.clean.isEmpty)
      }
    }.padding(20).frame(width: 660, height: 630)
  }
  func picker(_ label: String, _ ids: Binding<[String]>) -> some View {
    LabeledContent(label) {
      Text(ids.wrappedValue.map(d.name).joined(separator: ", ")).lineLimit(2)
      Menu("Choose") {
        ForEach(d.rows.filter { $0.id != r.id }) { item in
          Toggle(
            item.title,
            isOn: Binding(
              get: { ids.wrappedValue.contains(item.id) },
              set: { on in
                ids.wrappedValue.removeAll { $0 == item.id }
                if on { ids.wrappedValue.append(item.id) }
              }))
        }
      }.fixedSize()
    }
  }
}
