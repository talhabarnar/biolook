import Foundation

// Renders each file given on the command line with the same code the Quick Look extension uses,
// writes <file>.html next to it, and checks that the expected text appears.
// Arguments: path=expected1|expected2 ...

var failed = false
for arg in CommandLine.arguments.dropFirst() {
    let parts = arg.split(separator: "=", maxSplits: 1).map(String.init)
    let path = parts[0]
    let expected = parts.count > 1 ? parts[1].split(separator: "|").map(String.init) : []
    let html = Renderer.render(url: URL(fileURLWithPath: path))
    try? html.write(toFile: path + ".html", atomically: true, encoding: .utf8)
    let missing = expected.filter { !html.contains($0) }
    if missing.isEmpty {
        print("ok    \(path)")
    } else {
        print("FAIL  \(path): missing \(missing)")
        failed = true
    }
}
exit(failed ? 1 : 0)
