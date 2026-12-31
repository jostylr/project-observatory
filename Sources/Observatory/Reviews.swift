import Orbit
import SwiftUI

struct Reviews: View {
  @Environment(Desk.self) var d
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("GitHub pull requests").font(.title2.bold())
          Spacer()
          if let time = d.lastCheck {
            Text("Checked " + time.formatted(date: .omitted, time: .shortened)).foregroundStyle(
              .secondary)
          }
        }
        ForEach(d.issues, id: \.self) { issue in
          Text(issue).foregroundStyle(.orange).textSelection(.enabled)
        }
        if d.pulls.isEmpty && d.issues.isEmpty {
          Text(
            d.refreshing || d.lastCheck == nil
              ? "Checking repositories…" : "No open pull requests found."
          ).foregroundStyle(.secondary)
        }
        ForEach(d.pulls) { p in
          Button {
            d.review = p
          } label: {
            VStack(alignment: .leading, spacing: 7) {
              HStack {
                Text(p.id).font(.caption.monospaced())
                Spacer()
                Text(p.reason ?? "Ready to review").foregroundStyle(
                  p.reason == nil ? Color.teal : Color.orange)
              }
              Text(p.title).font(.headline)
              Text(
                "\(p.headRefName)  →  \(p.baseRefName)   ·   \(p.checks.count) checks   ·   \(p.reviewDecision?.isEmpty == false ? p.reviewDecision! : "No review decision")"
              ).foregroundStyle(.secondary)
            }.panel().contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
        Divider()
        HStack {
          Text("Git Inbox").font(.title2.bold())
          Spacer()
          Button("Open Git Inbox") {
            if let url = NSWorkspace.shared.urlForApplication(
              withBundleIdentifier: "com.jostylr.git-inbox")
            {
              NSWorkspace.shared.open(url)
            } else if let url = d.choose("Select the folder containing GitInbox.app") {
              NSWorkspace.shared.open(url.appendingPathComponent("GitInbox.app"))
            }
          }
        }
        if d.local.isEmpty {
          Text(
            "No pending items found in the monitored queues. Add another folder in Workspace settings."
          ).foregroundStyle(.secondary)
        }
        ForEach(d.local) { r in
          DisclosureGroup(r.title) {
            VStack(alignment: .leading) {
              Text(r.thread + "  ·  " + r.date).foregroundStyle(.secondary)
              Text(r.text).textSelection(.enabled)
            }
          }.panel()
        }
      }.padding(26)
    }
  }
}

struct ReviewSheet: View {
  @Environment(Desk.self) var d
  @Environment(\.dismiss) var dismiss
  @State var p: Pull
  @State var diff = ""
  @State var error = ""
  @State var tab = 0
  @State var busy = false
  @State var confirm = false
  @State var receipt = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(p.id).font(.headline.monospaced())
        Spacer()
        Link(
          "Open on GitHub",
          destination: URL(string: "https://github.com/\(p.repo)/pull/\(p.number)")!)
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
      }
      Text(p.title).font(.title2.bold())
      Text("\(p.headRefName)  →  \(p.baseRefName)  •  \(p.headRefOid)").font(.caption.monospaced())
        .textSelection(.enabled)
      if !error.isEmpty { Text(error).foregroundStyle(.orange).textSelection(.enabled) }
      Picker("Review", selection: $tab) {
        Text("Overview").tag(0)
        Text("Commits & files").tag(1)
        Text("Diff").tag(2)
      }.pickerStyle(.segmented).labelsHidden()
      if tab == 2 {
        TextEditor(text: .constant(diff)).font(.system(.caption, design: .monospaced))
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            if tab == 0 {
              Text(
                "Review decision  ·  "
                  + ((p.reviewDecision ?? "").isEmpty ? "None" : p.reviewDecision!)
              ).bold()
              if p.checks.isEmpty { Text("No checks reported").foregroundStyle(.secondary) }
              ForEach(p.checks.indices, id: \.self) { i in
                let check = p.checks[i]
                Text((check.name ?? check.context ?? "Check") + "   ·   " + check.result)
              }
              Divider()
              Text(p.body ?? "")
            } else {
              ForEach(p.commits ?? [], id: \.oid) { c in
                Text(String(c.oid.prefix(8)) + "    " + c.messageHeadline)
              }
              Divider()
              ForEach(p.files ?? [], id: \.path) { f in
                Text("+\(f.additions)   −\(f.deletions)    \(f.path)")
              }
            }
          }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding()
        }.background(.background)
      }
      HStack {
        if busy { ProgressView().controlSize(.small) }
        Text(
          receipt.isEmpty ? p.reason ?? "Merge commit  ·  keeps all commits" : "Merged " + receipt
        ).foregroundStyle(.secondary)
        Spacer()
        Button("Merge…") { confirm = true }.disabled(
          busy || diff.isEmpty || p.reason != nil || !error.isEmpty || !receipt.isEmpty)
      }
    }.padding(24).frame(width: 820, height: 620).interactiveDismissDisabled(busy)
      .task {
        let original = p
        do {
          let pair = try await Task.detached { try GitHub().review(original) }.value
          p = pair.0
          diff = pair.1
        } catch let failure { error = failure.localizedDescription }
      }
      .alert("Merge \(p.id) into \(p.baseRefName)?", isPresented: $confirm) {
        Button("Cancel", role: .cancel) {}
        Button("Merge on GitHub", role: .destructive) { merge() }
      } message: {
        Text(
          "Create a merge commit for \(p.headRefOid). This changes the remote repository immediately. Local checkouts stay unchanged."
        )
      }
  }
  func merge() {
    let reviewed = p
    busy = true
    Task {
      defer { busy = false }
      do {
        receipt = try await Task.detached { try GitHub().merge(reviewed) }.value
        var report = Record(
          .activity, "Merged " + reviewed.id,
          project: d.projects.first { $0.repos.contains(reviewed.repo) }?.id ?? "")
        report.link = reviewed.url
        report.detail = reviewed.title + "\nGitHub merge commit " + receipt
        report.actor = "GitHub"
        try d.save(report)
      } catch let failure {
        error =
          (receipt.isEmpty ? "" : "Merge succeeded. Could not log activity. ")
          + failure.localizedDescription
      }
      await d.refresh()
    }
  }
}
