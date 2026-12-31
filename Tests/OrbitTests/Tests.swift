import Foundation
import XCTest

@testable import Orbit

final class CatalogTests: XCTestCase {
  var root: URL!
  var store: Catalog!
  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    store = Catalog(root)
  }
  override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
  func testReadyAndStandalone() throws {
    let project = try store.save(Record(.project, "Alpha"))
    var a = try store.save(Record(.todo, "First", project: project.id))
    var b = Record(.todo, "Second")
    b.requires = [a.id]
    try store.save(b)
    XCTAssertEqual(try store.read().ready.map(\.title), ["First"])
    a.stage = .done
    try store.save(a)
    XCTAssertEqual(try store.read().ready.map(\.title), ["Second"])
  }
  func testLoopsAndDanglingIDs() throws {
    var a = try store.save(Record(.todo, "A"))
    var b = Record(.todo, "B")
    b.requires = [a.id]
    try store.save(b)
    a.requires = [b.id]
    XCTAssertThrowsError(try store.save(a))
    a.requires = ["missing"]
    XCTAssertThrowsError(try store.save(a))
    XCTAssertEqual(try store.read().count, 2)
  }
  func testSearchAndHistory() throws {
    var r = Record(.activity, "Observe")
    r.keywords = "coarse oracles"
    let saved = try store.save(r)
    XCTAssertThrowsError(try store.save(saved))
    XCTAssertEqual(try store.read().search("COAr Oracle").first?.id, r.id)
    XCTAssertTrue(try store.read().search("\" OR *").isEmpty)
  }
  func testRevisionAndDate() throws {
    var item = try store.save(Record(.tool, "Compare"))
    item.due = "2023-02-29"
    XCTAssertThrowsError(try store.save(item))
    item.due = "2000-01-01"
    XCTAssertTrue(try store.save(item).dueNow)
    XCTAssertThrowsError(try store.save(item))
  }
  func testBadPathAndLink() throws {
    var a = Record(.project, "X")
    a.id = "../x"
    XCTAssertThrowsError(try store.save(a))
    a.id = "safe"
    a.repos = ["host/.."]
    XCTAssertThrowsError(try store.save(a))
    XCTAssertNil("file:///etc/hosts".safeLink)
    XCTAssertNotNil("codex://threads/abcd".safeLink)
  }
  func testDiscovery() throws {
    try "---\nid: alpha\nname: Alpha\nrepo: test/alpha\n---\nPurpose".write(
      to: root.appendingPathComponent("PROJECT.md"), atomically: true, encoding: .utf8)
    XCTAssertEqual(Discovery.scan(root).first?.repos, ["test/alpha"])
  }
  func testInboxReceipts() throws {
    let url = root.appendingPathComponent("test.inbox")
    try Data(
      #"{"title":"Review","text":"Check","thread":"demo","date":"today","kind":"review"}"#.utf8
    ).write(to: url)
    XCTAssertEqual(LocalReview.pending([root]).count, 1)
    try Data().write(to: url.appendingPathExtension("result"))
    XCTAssertTrue(LocalReview.pending([root]).isEmpty)
  }
}

final class ReviewTests: XCTestCase {
  let sample =
    #"{"number":12,"headRefOid":"abc","baseRefName":"main","headRefName":"work","title":"Fix","url":"https://github.com/test/demo/pull/12","state":"OPEN","isDraft":false,"mergeStateStatus":"CLEAN","reviewDecision":"","statusCheckRollup":[{"status":"COMPLETED","conclusion":"SUCCESS"}]}"#
  func testListReviewAndMerge() throws {
    var calls = [[String]]()
    let gh = GitHub { args in
      calls.append(args)
      switch args[1] {
      case "list": return Data(("[" + self.sample + "]").utf8)
      case "diff": return Data("diff".utf8)
      case "view": return Data(self.sample.utf8)
      default: return Data(#"{"merged":true,"sha":"xyz"}"#.utf8)
      }
    }
    let p = try XCTUnwrap(gh.list("test/demo").first)
    let (reviewed, diff) = try gh.review(p)
    XCTAssertEqual(diff, "diff")
    XCTAssertEqual(try gh.merge(reviewed), "xyz")
    XCTAssertEqual(calls.filter { $0.contains("PUT") }.count, 1)
    XCTAssertTrue(calls.last!.contains("sha=abc"))
    XCTAssertTrue(calls.last!.contains("repos/test/demo/pulls/12/merge"))
  }
  func testNoMutationOnChange() throws {
    let original = try GitHub { _ in Data(("[" + self.sample + "]").utf8) }.list("test/demo")[0]
    for (from, to) in [
      ("abc", "new"), ("main", "other"), ("SUCCESS", "FAILURE"), ("CLEAN", "UNKNOWN"),
      ("false", "true"), (#""reviewDecision":"""#, #""reviewDecision":"CHANGES_REQUESTED""#),
    ] {
      let client = GitHub { args in
        XCTAssertFalse(args.contains("PUT"))
        return Data(self.sample.replacingOccurrences(of: from, with: to).utf8)
      }
      XCTAssertThrowsError(try client.merge(original))
    }
  }
  func testNoFalseReceipt() throws {
    let original = try GitHub { _ in Data(("[" + self.sample + "]").utf8) }.list("test/demo")[0]
    let client = GitHub { args in
      Data((args.contains("PUT") ? #"{"merged":false}"# : self.sample).utf8)
    }
    XCTAssertThrowsError(try client.merge(original))
  }
}
