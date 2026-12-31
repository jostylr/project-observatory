import Foundation
import Orbit

let usage = """
  observe CATALOG command [arguments]
    list [project] | next [project] | activity [project] | search text | get id
    add KIND TITLE [options] | log TITLE [options] | update ID REVISION [options]
    claim ID REVISION --actor NAME | complete ID REVISION [options] | mcp
  Options: --project ID --detail TEXT --next TEXT --actor NAME --link URL --keywords TEXT
           --due YYYY-MM-DD --stage STAGE --requires IDS --related IDS --repos OWNER/REPO
  Lists take comma-separated values. Use --id on creation only. Use --title on edits.
  """

func perform(_ catalog: Catalog, _ args: [String]) throws -> String {
  guard let command = args.first else { throw Problem(usage) }
  let rows = try catalog.read()
  var a = Array(args.dropFirst())
  func pop() throws -> String {
    guard !a.isEmpty else { throw Problem(usage) }
    return a.removeFirst()
  }
  func find(_ id: String) throws -> Record {
    guard let r = rows.first(where: { $0.id == id }) else { throw Problem("Unknown ID " + id) }
    return r
  }
  func json<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
  }
  var r: Record
  switch command {
  case "list", "activity", "next":
    let items =
      command == "next"
      ? rows.ready : command == "activity" ? rows.filter { $0.kind == .activity } : rows
    return try json(items.filter { a.isEmpty || $0.project == a.first || $0.id == a.first })
  case "get": return try json(find(pop()))
  case "search": return try json(rows.search(a.joined(separator: " ")))
  case "add":
    guard let kind = try Kind(rawValue: pop()) else { throw Problem("Unknown record kind") }
    r = try Record(kind, pop())
  case "log": r = try Record(.activity, pop())
  case "update", "claim", "complete":
    r = try find(pop())
    guard try Int(pop()) == r.revision else { throw Problem("Stale revision. Read again.") }
  default: throw Problem(usage)
  }
  while !a.isEmpty {
    let key = try pop()
    let value = try pop()
    switch key {
    case "--id" where r.revision == 0: r.id = value
    case "--title": r.title = value
    case "--project": r.project = value
    case "--detail": r.detail = value
    case "--actor": r.actor = value
    case "--next": r.next = value
    case "--keywords": r.keywords = value
    case "--link": r.link = value
    case "--due": r.due = value
    case "--requires": r.requires = value.parts
    case "--related": r.related = value.parts
    case "--repos": r.repos = value.parts
    case "--stage":
      guard let stage = Stage(rawValue: value) else { throw Problem("Unknown stage") }
      r.stage = stage
    default: throw Problem("Unknown option " + key)
    }
  }
  if command == "claim" {
    guard rows.ready.contains(where: { $0.id == r.id }), !r.actor.clean.isEmpty,
      rows.unresolved(r).isEmpty
    else { throw Problem("Claim needs a ready to-do and an actor") }
    r.stage = .active
  }
  if command == "complete" {
    guard rows.unresolved(r).isEmpty else { throw Problem("Unfinished prerequisites") }
    r.stage = .done
  }
  return try json(catalog.save(r))
}

typealias Object = [String: Any]
func serve(_ catalog: Catalog) {
  let schema: Object = [
    "type": "object",
    "properties": ["args": ["type": "array", "items": ["type": "string"] as Object] as Object],
    "required": ["args"], "additionalProperties": false,
  ]
  let read = ["list", "next", "activity", "search", "get"]
  let tools: [Object] = ["query", "record"].map { name in
    [
      "name": name,
      "description":
        (name == "query"
        ? "Read only: list, next, activity, search, get."
        : "Write: add, log, update, claim, complete. Use current revision. No Git or merge access.")
        + " Pass arguments as separate strings after CATALOG. " + usage, "inputSchema": schema,
    ]
  }
  while let line = readLine() {
    var reply: Object = ["jsonrpc": "2.0", "id": NSNull()]
    if let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object,
      let method = request["method"] as? String
    {
      guard let id = request["id"] else { continue }
      reply["id"] = id
      let params = request["params"] as? Object ?? [:]
      switch method {
      case "initialize":
        let requested = params["protocolVersion"] as? String ?? ""
        let version =
          ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"].contains(requested)
          ? requested : "2025-06-18"
        reply["result"] =
          [
            "protocolVersion": version, "capabilities": ["tools": Object()],
            "serverInfo": ["name": "observatory", "version": "0.1.0"],
          ] as Object
      case "ping": reply["result"] = Object()
      case "tools/list": reply["result"] = ["tools": tools]
      case "tools/call":
        guard let args = (params["arguments"] as? Object)?["args"] as? [String],
          let cmd = args.first,
          let name = params["name"] as? String, ["query", "record"].contains(name),
          (name == "query") == read.contains(cmd)
        else {
          reply["error"] = ["code": -32602, "message": "Check tool name and args"] as Object
          break
        }
        do {
          reply["result"] = ["content": [["type": "text", "text": try perform(catalog, args)]]]
        } catch {
          reply["result"] =
            ["isError": true, "content": [["type": "text", "text": error.localizedDescription]]]
            as Object
        }
      default: reply["error"] = ["code": -32601, "message": "Method not found"] as Object
      }
    } else {
      reply["error"] = ["code": -32700, "message": "Invalid request"] as Object
    }
    if let data = try? JSONSerialization.data(withJSONObject: reply) {
      FileHandle.standardOutput.write(data + Data([10]))
    }
  }
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
  print(usage)
  exit(args.first == "--help" ? 0 : 1)
}
let catalog = Catalog(URL(fileURLWithPath: args[0]))
if args[1] == "mcp" {
  serve(catalog)
} else {
  do { print(try perform(catalog, Array(args.dropFirst()))) } catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
  }
}
