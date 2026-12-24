import SwiftUI
import AppKit

struct ContentView: View {
    @State private var input = ""
    @State private var output = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("BioLook").font(.largeTitle).bold()
            Text("Spacebar previews for FASTA, FASTQ, VCF, GTF/GFF, BED and SAM files in Finder, plus sequence tools in every app's right-click menu.")
                .foregroundStyle(.secondary)

            GroupBox("1. Turn on the Finder preview") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Open System Settings → General → Login Items & Extensions → Quick Look, and switch on BioLook Preview. Then select a file in Finder and press the spacebar.")
                    Button("Open Extensions settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("2. Right-click sequence tools") {
                Text("Select a DNA or RNA sequence in any app, right-click, and choose Services → BioLook: Reverse Complement, Translate or Sequence Stats. If you don't see them, enable them in System Settings → Keyboard → Keyboard Shortcuts → Services → Text.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
            }

            GroupBox("Try it here") {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $input)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 90)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
                    HStack {
                        Button("Reverse complement") { output = SeqTools.reverseComplement(input) }
                        Button("Translate (6 frames)") { output = SeqTools.sixFrames(input) }
                        Button("Stats") { output = SeqTools.stats(input) }
                        Spacer()
                        Button("Copy result") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(output, forType: .string)
                        }
                        .disabled(output.isEmpty)
                    }
                    ScrollView {
                        Text(output.isEmpty ? "Result appears here." : output)
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(output.isEmpty ? .secondary : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 90)
                }
                .padding(4)
            }

            Text("BioLook only reads files to show them; it never changes or uploads them. Provided as is, without warranty.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(22)
    }
}
