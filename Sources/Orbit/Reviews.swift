import Foundation

package struct Pull: Decodable, Identifiable, Equatable {
  package var repo = ""
  package var number: Int
  package var title, url, headRefOid, baseRefName, headRefName, state, mergeStateStatus: String
  package var isDraft: Bool
  package var reviewDecision: String?
  package var statusCheckRollup: [Check]?
  package var body: String?
  package var commits: [Commit]?
  package var files: [File]?
  package struct File: Decodable, Equatable {
    package let path: String
    package let additions, deletions: Int
  }
  package struct Commit: Decodable, Equatable { package let oid, messageHeadline: String }
  package struct Check: Decodable, Equatable {
    package var name, context, status, state, conclusion: String?
    package var result: String {
      [conclusion, state, status].compactMap { $0 }.first { !$0.isEmpty } ?? "UNKNOWN"
    }
  }
  enum CodingKeys: String, CodingKey {
    case number, title, url, headRefOid, baseRefName, headRefName, state, mergeStateStatus, isDraft,
      reviewDecision, statusCheckRollup, body, commits, files
  }
  package var id: String { "\(repo)#\(number)" }
  package var checks: [Check] { statusCheckRollup ?? [] }
  package var reason: String? {
    if isDraft || state != "OPEN" { return "Draft or closed" }
    if ["REVIEW_REQUIRED", "CHANGES_REQUESTED"].contains(reviewDecision ?? "") {
      return "Review required"
    }
    if mergeStateStatus != "CLEAN" { return "Merge state • " + mergeStateStatus }
    if checks.contains(where: { !["SUCCESS", "SKIPPED", "NEUTRAL"].contains($0.result) }) {
      return "Check results need attention"
    }
    return nil
  }
}

package struct GitHub {
  package typealias Run = ([String]) throws -> Data
  private let run: Run
  package init(run: @escaping Run = GitHub.command) { self.run = run }
  static let fields =
    "number,title,url,headRefOid,baseRefName,headRefName,state,mergeStateStatus,isDraft,reviewDecision,statusCheckRollup"
  package static func command(_ args: [String]) throws -> Data {
    guard
      let path = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh"].first(
        where: FileManager.default.isExecutableFile)
    else { throw Problem("Install GitHub CLI and run gh auth login.") }
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    var env = ProcessInfo.processInfo.environment
    env["GH_PROMPT_DISABLED"] = "1"
    env["GH_HOST"] = "github.com"
    env["GH_NO_UPDATE_NOTIFIER"] = "1"
    p.environment = env
    p.currentDirectoryURL = URL(fileURLWithPath: "/")
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = pipe
    let stderr = Pipe()
    p.standardError = stderr
    try p.run()
    DispatchQueue.global().asyncAfter(deadline: .now() + 45) { if p.isRunning { p.terminate() } }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    let error = stderr.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else {
      throw Problem(
        String(decoding: error.prefix(600), as: UTF8.self).clean
          + " • Check gh auth status or refresh.")
    }
    return data
  }
  package func list(_ repo: String) throws -> [Pull] {
    guard repo.validRepo else { throw Problem("Invalid repository") }
    let data = try run(["pr", "list", "-R", repo, "--limit", "100", "--json", Self.fields])
    return try JSONDecoder().decode([Pull].self, from: data).map {
      var p = $0
      p.repo = repo
      return p
    }
  }
  package func refresh(_ p: Pull) throws -> Pull {
    guard p.repo.validRepo else { throw Problem("Invalid repository") }
    let data = try run([
      "pr", "view", String(p.number), "-R", p.repo, "--json", Self.fields + ",body,commits,files",
    ])
    var fresh = try JSONDecoder().decode(Pull.self, from: data)
    fresh.repo = p.repo
    guard p.id == fresh.id, p.headRefOid == fresh.headRefOid, p.baseRefName == fresh.baseRefName
    else { throw Problem("The pull request changed. Refresh and review again.") }
    return fresh
  }
  package func review(_ p: Pull) throws -> (Pull, String) {
    guard p.repo.validRepo else { throw Problem("Invalid repository") }
    let diff = try run(["pr", "diff", String(p.number), "-R", p.repo, "--color", "never"])
    let fresh = try refresh(p)
    guard !diff.isEmpty, diff.count <= 600000 else {
      throw Problem("Review this empty or large diff on GitHub.")
    }
    return (fresh, String(decoding: diff, as: UTF8.self))
  }
  package func merge(_ p: Pull) throws -> String {
    if let reason = p.reason { throw Problem(reason) }
    let fresh = try refresh(p)
    if let reason = fresh.reason { throw Problem(reason) }
    let data = try run([
      "api", "--hostname", "github.com", "--method", "PUT",
      "repos/\(p.repo)/pulls/\(p.number)/merge", "-f", "sha=" + p.headRefOid, "-f",
      "merge_method=merge",
    ])
    struct Receipt: Decodable {
      let merged: Bool
      let sha: String?
    }
    let result = try JSONDecoder().decode(Receipt.self, from: data)
    guard result.merged, let sha = result.sha else {
      throw Problem("Merge unconfirmed. Refresh GitHub before retrying.")
    }
    return sha
  }
}

package struct LocalReview: Decodable, Identifiable, Equatable {
  package var id = ""
  package var title, text, thread, date, kind: String
  enum CodingKeys: String, CodingKey { case title, text, thread, date, kind }
  package static func pending(_ dirs: [URL]) -> [LocalReview] {
    let fm = FileManager.default
    return dirs.flatMap { dir in
      ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap {
        file -> LocalReview? in
        guard file.pathExtension == "inbox",
          !fm.fileExists(atPath: file.appendingPathExtension("result").path),
          let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
          values.isRegularFile == true, (values.fileSize ?? Int.max) <= 131072,
          let data = try? Data(contentsOf: file),
          var entry = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        entry.id = file.path
        return entry
      }
    }.sorted { $0.date > $1.date }
  }
}

package enum Discovery {
  package static func scan(_ root: URL) -> [Record] {
    guard
      let paths = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: [.isDirectoryKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants])
    else { return [] }
    var found = [Record]()
    for case let file as URL in paths {
      if ["node_modules", "vendor", "build", "DerivedData"].contains(file.lastPathComponent) {
        paths.skipDescendants()
        continue
      }
      guard file.lastPathComponent == "PROJECT.md",
        let doc = try? String(contentsOf: file, encoding: .utf8), doc.hasPrefix("---\n")
      else { continue }
      var fields = [String: String]()
      for line in doc.dropFirst(4).split(separator: "\n") {
        if line == "---" { break }
        let pair = line.split(separator: ":", maxSplits: 1)
        if pair.count == 2 { fields[String(pair[0]).clean] = String(pair[1]).clean }
      }
      guard let id = fields["id"], id.validID, let name = fields["name"] else { continue }
      var r = Record(.project, name)
      r.id = id
      r.repos = fields["repo"]?.parts ?? []
      r.detail = doc.components(separatedBy: "\n---\n").dropFirst().joined().clean
      found.append(r)
    }
    return found
  }
}
