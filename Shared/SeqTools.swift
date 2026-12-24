import Foundation

/// Simple sequence utilities used by the right-click services and the app window.
enum SeqTools {
    /// Removes FASTA header lines, spaces, digits and line breaks; keeps letters, '-' and '*'.
    static func clean(_ input: String) -> String {
        var out = ""
        for line in input.split(whereSeparator: \.isNewline) where !line.hasPrefix(">") {
            for ch in line where ch.isLetter || ch == "-" || ch == "*" {
                out.append(ch)
            }
        }
        return out
    }

    private static let complementMap: [Character: Character] = [
        "A": "T", "T": "A", "G": "C", "C": "G", "U": "A",
        "R": "Y", "Y": "R", "S": "S", "W": "W", "K": "M", "M": "K",
        "B": "V", "V": "B", "D": "H", "H": "D", "N": "N", "-": "-",
    ]

    /// Reverse complement using IUPAC codes; keeps the letter case of the input.
    /// RNA input (containing U and no T) gets U instead of T.
    static func reverseComplement(_ input: String) -> String {
        let seq = clean(input)
        let upper = seq.uppercased()
        let isRNA = upper.contains("U") && !upper.contains("T")
        var out = ""
        out.reserveCapacity(seq.count)
        for ch in seq.reversed() {
            let up = Character(ch.uppercased())
            var comp = complementMap[up] ?? up
            if isRNA && comp == "T" { comp = "U" }
            out.append(ch.isLowercase ? Character(comp.lowercased()) : comp)
        }
        return out
    }

    private static let bases: [Character] = ["T", "C", "A", "G"]
    private static let aminoAcids = Array("FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG")

    /// Translates with the standard genetic code. Codons with other letters become X.
    static func translate(_ input: String, frame: Int = 0) -> String {
        let seq = Array(clean(input).uppercased().replacingOccurrences(of: "U", with: "T"))
        var out = ""
        var i = frame
        while i + 2 < seq.count {
            if let a = bases.firstIndex(of: seq[i]), let b = bases.firstIndex(of: seq[i + 1]), let c = bases.firstIndex(of: seq[i + 2]) {
                out.append(aminoAcids[a * 16 + b * 4 + c])
            } else {
                out.append("X")
            }
            i += 3
        }
        return out
    }

    /// Translation in the three forward and three reverse frames.
    static func sixFrames(_ input: String) -> String {
        let rc = reverseComplement(input)
        var lines: [String] = []
        for f in 0..<3 { lines.append("+\(f + 1)  \(translate(input, frame: f))") }
        for f in 0..<3 { lines.append("-\(f + 1)  \(translate(rc, frame: f))") }
        return lines.joined(separator: "\n")
    }

    /// Length and base composition.
    static func stats(_ input: String) -> String {
        let seq = clean(input).uppercased()
        guard !seq.isEmpty else { return "No sequence letters found." }
        var counts: [Character: Int] = [:]
        for ch in seq { counts[ch, default: 0] += 1 }
        let gc = (counts["G"] ?? 0) + (counts["C"] ?? 0)
        let acgt = gc + (counts["A"] ?? 0) + (counts["T"] ?? 0) + (counts["U"] ?? 0)
        var lines = ["Length: \(seq.count)"]
        if acgt > 0 {
            lines.append(String(format: "GC: %.2f%% (of A/C/G/T/U)", Double(gc) * 100 / Double(acgt)))
        }
        let order = counts.sorted { $0.value > $1.value }
        lines.append(order.map { "\($0.key): \($0.value)" }.joined(separator: "   "))
        return lines.joined(separator: "\n")
    }
}
