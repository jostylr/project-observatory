import Foundation
import SQLite3

package struct Problem: LocalizedError {
  package let errorDescription: String?
  package init(_ message: String) { errorDescription = message }
}

package enum Kind: String, Codable, CaseIterable {
  case project, todo, direction, activity, tool, idea, decision, workflow
}

package enum Stage: String, Codable, CaseIterable {
  case proposed, ready, active, blocked, review, deferred, done
}

extension String {
  package var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  package var parts: [String] {
    split(separator: ",").map { String($0).clean }.filter { !$0.isEmpty }
  }
  package var validID: Bool {
    range(of: #"^[a-zA-Z0-9][a-zA-Z0-9_-]{0,95}\z"#, options: .regularExpression) != nil
  }
  package var validRepo: Bool {
    range(of: #"^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+\z"#, options: .regularExpression) != nil
      && !hasSuffix("/.") && !hasSuffix("/..")
  }
  package var safeLink: URL? {
    guard let url = URL(string: self), let host = url.host, !host.isEmpty else { return nil }
    if url.scheme == "https" { return url }
    return url.scheme == "codex" && host == "threads" && url.lastPathComponent.validID
      && url.query == nil ? url : nil
  }
}

package func day(_ date: Date = Date()) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.dateFormat = "yyyy-MM-dd"
  return f.string(from: date)
}

package struct Record: Identifiable, Codable, Equatable {
  package var id = UUID().uuidString.lowercased()
  package var kind: Kind
  package var title = ""
  package var detail = ""
  package var project = ""
  package var repos = [String]()
  package var requires = [String]()
  package var related = [String]()
  package var stage = Stage.ready
  package var next = ""
  package var actor = ""
  package var link = ""
  package var keywords = ""
  package var due = ""
  package var updated = ISO8601DateFormatter().string(from: Date())
  package var revision = 0
  package init(_ kind: Kind, _ title: String = "", project: String = "") {
    self.kind = kind
    self.title = title
    self.project = project
    if kind == .project { stage = .active }
    if kind == .activity { stage = .done }
  }
  package var searchable: String {
    ([id, kind.rawValue, title, detail, project, stage.rawValue, next, actor, link, keywords, due]
      + repos + requires + related).joined(separator: " ")
  }
  package var dueNow: Bool { !due.isEmpty && due <= day() && stage != .done }
  package func data() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(self) + Data([10])
  }
}

package struct Catalog {
  package let root: URL
  package init(_ root: URL) { self.root = root.standardizedFileURL.resolvingSymlinksInPath() }
  package var folder: URL { root.appendingPathComponent("records") }
  package func read() throws -> [Record] {
    let fm = FileManager.default
    guard fm.fileExists(atPath: root.path) else {
      throw Problem("Catalog unavailable. Choose its folder again.")
    }
    if !fm.fileExists(atPath: folder.path) { return [] }
    guard folder.resolvingSymlinksInPath().path == folder.path else {
      throw Problem("Use a real records directory.")
    }
    let rows = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter {
      $0.pathExtension == "json"
    }.map { url -> Record in
      let flags = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard flags.isRegularFile == true, flags.isSymbolicLink != true else {
        throw Problem("Unexpected link at \(url.lastPathComponent)")
      }
      do {
        let item = try JSONDecoder().decode(Record.self, from: Data(contentsOf: url))
        guard item.id.validID, url.lastPathComponent == item.id + ".json" else {
          throw Problem("Filename must match ID")
        }
        return item
      } catch { throw Problem("\(url.lastPathComponent) • \(error)") }
    }
    try Self.validate(rows)
    return rows.sorted { ($0.updated, $0.id) > ($1.updated, $1.id) }
  }

  package static func validate(_ rows: [Record]) throws {
    let map = Dictionary(grouping: rows, by: \.id)
    var visiting = Set<String>()
    var seen = Set<String>()
    func visit(_ r: Record) throws {
      if seen.contains(r.id) { return }
      guard visiting.insert(r.id).inserted else { throw Problem("Circular dependency at \(r.id)") }
      for id in r.requires + (r.project.isEmpty ? [] : [r.project]) {
        guard let target = map[id]?.first else { throw Problem("Unknown dependency \(id)") }
        try visit(target)
      }
      visiting.remove(r.id)
      seen.insert(r.id)
    }
    for r in rows {
      guard r.id.validID, map[r.id]?.count == 1, !r.title.clean.isEmpty,
        r.repos.allSatisfy(\.validRepo),
        r.related.allSatisfy({ map[$0] != nil && $0 != r.id }),
        r.project.isEmpty || map[r.project]?.first?.kind == .project
      else {
        throw Problem("Check ID, title, owner/repo, project and related IDs for \(r.id)")
      }
      if !r.due.isEmpty {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: r.due), day(d) == r.due else {
          throw Problem("Use YYYY-MM-DD for the reminder.")
        }
      }
      try visit(r)
    }
  }

  @discardableResult package func save(_ item: Record) throws -> Record {
    let fd = open(root.path, O_RDONLY | O_DIRECTORY)
    guard fd >= 0 else { throw Problem("Cannot open catalog.") }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw Problem("Cannot lock catalog.") }
    let rows = try read()
    let old = rows.first { $0.id == item.id }
    guard (old?.revision ?? 0) == item.revision,
      old == nil || (old!.kind == item.kind && old!.kind != .activity && item.revision > 0)
    else {
      throw Problem("Stale revision or immutable report. Reload and retry, or append a correction.")
    }
    if item.kind == .todo && item.stage == .done && old?.stage != .done
      && !rows.unresolved(item).isEmpty
    {
      throw Problem("Finish the prerequisites before marking this to-do complete.")
    }
    var result = item
    result.title = result.title.clean
    result.updated = ISO8601DateFormatter().string(from: Date())
    result.revision += 1
    try Self.validate(rows.filter { $0.id != item.id } + [result])
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent(item.id + ".json")
    if old == nil && FileManager.default.fileExists(atPath: file.path) {
      throw Problem("ID already in use")
    }
    try result.data().write(to: file, options: .atomic)
    return result
  }
}

extension Array where Element == Record {
  package func unresolved(_ r: Record) -> [Record] {
    filter { r.requires.contains($0.id) && $0.stage != .done }
  }
  package var ready: [Record] {
    filter { $0.kind == .todo && $0.stage == .ready && unresolved($0).isEmpty }.sorted {
      ($0.due.isEmpty ? "~" : $0.due) < ($1.due.isEmpty ? "~" : $1.due)
    }
  }
  package func search(_ query: String) -> [Record] {
    if query.clean.isEmpty { return self }
    let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
    func fallback() -> [Record] {
      filter { r in words.allSatisfy { r.searchable.localizedCaseInsensitiveContains($0) } }
    }
    var db: OpaquePointer?
    var insert: OpaquePointer?
    var select: OpaquePointer?
    defer {
      sqlite3_finalize(insert)
      sqlite3_finalize(select)
      sqlite3_close(db)
    }
    guard words.allSatisfy({ $0.count >= 3 }), sqlite3_open(":memory:", &db) == SQLITE_OK,
      sqlite3_exec(
        db, "CREATE VIRTUAL TABLE docs USING fts5(body, tokenize='trigram')", nil, nil, nil)
        == SQLITE_OK,
      sqlite3_prepare_v2(db, "INSERT INTO docs(rowid,body) VALUES (?,?)", -1, &insert, nil)
        == SQLITE_OK
    else { return fallback() }
    let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for (i, r) in enumerated() {
      sqlite3_reset(insert)
      sqlite3_bind_int64(insert, 1, Int64(i))
      sqlite3_bind_text(insert, 2, r.searchable, -1, copy)
      if sqlite3_step(insert) != SQLITE_DONE { return fallback() }
    }
    guard
      sqlite3_prepare_v2(
        db, "SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid", -1, &select, nil)
        == SQLITE_OK
    else { return fallback() }
    let match = words.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(
      separator: " AND ")
    sqlite3_bind_text(select, 1, match, -1, copy)
    var hits = [Record]()
    while sqlite3_step(select) == SQLITE_ROW {
      hits.append(self[Int(sqlite3_column_int64(select, 0))])
    }
    return hits
  }
}
