import SwiftUI
import AppKit

@main
struct BioLookApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup("BioLook") {
            ContentView()
                .frame(minWidth: 640, minHeight: 600)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let services = SequenceServices()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = services
        NSUpdateDynamicServices()
    }
}

/// Right-click > Services entries. Each one shows the result in a small window with a Copy button,
/// so it also works with read-only text such as a web page.
final class SequenceServices: NSObject {
    @objc func reverseComplement(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        run(pboard, title: "Reverse complement") { SeqTools.reverseComplement($0) }
    }

    @objc func translate(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        run(pboard, title: "Translation (standard code, 6 frames)") { SeqTools.sixFrames($0) }
    }

    @objc func sequenceStats(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        run(pboard, title: "Sequence stats") { SeqTools.stats($0) }
    }

    private func run(_ pboard: NSPasteboard, title: String, transform: (String) -> String) {
        guard let text = pboard.string(forType: .string), !text.isEmpty else { return }
        let result = transform(text)
        DispatchQueue.main.async { ResultPanel.show(title: title, text: result) }
    }
}

enum ResultPanel {
    static func show(title: String, text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "Copy")
        alert.addButton(withTitle: "Close")
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 480, height: 200))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.string = text
        textView.autoresizingMask = [.width]
        scroll.documentView = textView
        alert.accessoryView = scroll
        if alert.runModal() == .alertFirstButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }
}
