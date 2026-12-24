// Ask Launch Services to send real open-documents events to a separate test instance.
import AppKit
import UniformTypeIdentifiers

let app = URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/FullBleed.app")
let cli = app.appendingPathComponent("Contents/Resources/fullbleed")
let folder = URL(fileURLWithPath: "/private/tmp/fb-" + UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
defer { try? FileManager.default.removeItem(at: folder) }
let files = try ["md","markdown","mdown","mkd"].map { ext -> URL in
    let file = folder.appendingPathComponent("Example file." + ext)
    try Data("# Test \(ext)".utf8).write(to: file)
    let apps = NSWorkspace.shared.urlsForApplications(toOpen: file)
    guard apps.contains(where: { $0.path == app.path }) else { throw NSError(domain:"No Open With for \(ext)",code:1) }
    return file
}
let env = ["FULLBLEED_SOCKET":folder.appendingPathComponent("test.sock").path,"FULLBLEED_TEST":"1","FULLBLEED_TEST_ACCESS":"1"]
func send(_ files: [URL], new: Bool) throws -> NSRunningApplication {
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = new
    config.activates = false
    config.environment = env
    var result: Result<NSRunningApplication, Error>?
    NSWorkspace.shared.open(files,withApplicationAt:app,configuration:config) { application,error in
        if let error = error { result = .failure(error) }
        else { result = .success(application!) }
    }
    while result == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow:0.05)) }
    return try result!.get()
}
let existing = Set(NSWorkspace.shared.runningApplications.map { $0.processIdentifier })
let launched = try send(files,new:true)
precondition(!existing.contains(launched.processIdentifier))
defer { launched.terminate() }
func list() throws -> [String] {
    let proc = Process()
    proc.executableURL = cli
    proc.environment = ProcessInfo.processInfo.environment.merging(env) { _,v in v }
    proc.arguments = ["list"]
    let out = Pipe()
    proc.standardOutput = out
    proc.standardError = FileHandle.nullDevice
    try proc.run()
    proc.waitUntilExit()
    if proc.terminationStatus != 0 { return [] }
    let response = try JSONSerialization.jsonObject(with:out.fileHandleForReading.readDataToEndOfFile()) as! [String:Any]
    return (response["tabs"] as! [[String:Any]]).compactMap { $0["name"] as? String }
}
var opened: [String] = []
for _ in 0..<25 {
    Thread.sleep(forTimeInterval:0.2)
    opened = try list()
    if opened.count >= 4 { break }
}
print("Finder opened",opened)
if Set(opened) != Set(files.map { $0.lastPathComponent }) {
    FileHandle.standardError.write(Data("Unexpected Markdown tabs\n".utf8))
    launched.terminate()
    try? FileManager.default.removeItem(at: folder)
    exit(1)
}
