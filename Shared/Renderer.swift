import Foundation

enum BioFormat: String {
    case fasta = "FASTA", fastq = "FASTQ", vcf = "VCF", gtf = "GTF", gff = "GFF", bed = "BED", sam = "SAM", text = "Text"
}

/// Turns the head of a file into a self-contained HTML preview.
/// Everything shown is read directly from the file; numbers describe only the part that was read.
enum Renderer {
    static let maxRows = 500

    // MARK: entry point

    static func render(url: URL) -> String {
        do {
            let head = try FileReader.head(of: url)
            return render(head: head, fileName: url.lastPathComponent)
        } catch {
            return page(title: url.lastPathComponent, badge: "Error", meta: [],
                        body: "<p class=\"note\">Could not read this file: \(esc(error.localizedDescription))</p>")
        }
    }

    static func render(head: FileHead, fileName: String) -> String {
        let lines = splitLines(head.text)
        let format = detect(lines: lines, fileName: fileName)
        var meta: [String] = [formatBytes(head.fileSize)]
        if head.gzipped { meta.append("gzip") }
        if head.partial {
            meta.append("preview of the first \(formatBytes(Int64(head.text.utf8.count))) of text")
        }
        let body: String
        switch format {
        case .fasta: body = fasta(lines)
        case .fastq: body = fastq(lines)
        case .vcf: body = vcf(lines)
        case .gtf, .gff: body = features(lines, gtf: format == .gtf)
        case .bed: body = bed(lines)
        case .sam: body = sam(lines)
        case .text: body = plain(lines)
        }
        return page(title: fileName, badge: format.rawValue, meta: meta, body: body)
    }

    // MARK: detection

    static func detect(lines: [Substring], fileName: String) -> BioFormat {
        var name = fileName.lowercased()
        if name.hasSuffix(".gz") { name = String(name.dropLast(3)) }
        if name.hasSuffix(".bgz") { name = String(name.dropLast(4)) }
        let ext = (name as NSString).pathExtension

        let content = lines.filter { !$0.isEmpty }
        if let first = content.first {
            if first.hasPrefix(">") { return .fasta }
            if first.hasPrefix("##fileformat=VCF") { return .vcf }
            if first.hasPrefix("##gff-version") { return ext == "gtf" ? .gtf : .gff }
            if first.hasPrefix("@HD") || first.hasPrefix("@SQ") || first.hasPrefix("@PG") || first.hasPrefix("@RG") || first.hasPrefix("@CO") {
                return .sam
            }
            if first.hasPrefix("@"), content.count >= 3, content[2].hasPrefix("+") { return .fastq }
            if first.hasPrefix("BEGIN:VCARD") { return .text }
        }
        switch ext {
        case "fa", "fasta", "fna", "faa", "ffn", "frn", "fas": return .fasta
        case "fq", "fastq": return .fastq
        case "vcf": return .vcf
        case "gtf": return .gtf
        case "gff", "gff3": return .gff
        case "bed", "bedgraph", "narrowpeak", "broadpeak": return .bed
        case "sam": return .sam
        default: break
        }
        // tab-separated with 9 columns and integer start/end looks like GTF/GFF
        if let row = content.first(where: { !$0.hasPrefix("#") }) {
            let cols = row.split(separator: "\t", omittingEmptySubsequences: false)
            if cols.count == 9, Int(cols[3]) != nil, Int(cols[4]) != nil {
                return cols[8].contains("gene_id \"") ? .gtf : .gff
            }
        }
        return .text
    }

    // MARK: formats

    static func fasta(_ lines: [Substring]) -> String {
        var records = 0, bases = 0, gc = 0, minLen = Int.max, maxLen = 0
        var rows: [String] = []
        var header: Substring? = nil
        var len = 0, recGC = 0
        var snippet = ""

        func finish() {
            guard let h = header else { return }
            records += 1; bases += len; gc += recGC
            minLen = min(minLen, len); maxLen = max(maxLen, len)
            if rows.count < maxRows {
                let pct = len > 0 ? percent(recGC, len) : "–"
                rows.append(tr([esc(String(h.dropFirst())), num(len), pct, "<code>\(esc(snippet))</code>"]))
            }
        }
        for line in lines {
            if line.hasPrefix(">") {
                finish()
                header = line; len = 0; recGC = 0; snippet = ""
            } else if header != nil {
                let s = line.trimmingCharacters(in: .whitespaces)
                len += s.count
                for c in s.utf8 where c == 71 || c == 67 || c == 103 || c == 99 { recGC += 1 }
                if snippet.count < 80 { snippet += String(s.prefix(80 - snippet.count)) }
            }
        }
        finish()
        if records == 0 { return plain(lines) }
        let stats = [
            ("Sequences", num(records)),
            ("Total length", num(bases)),
            ("Length range", "\(num(minLen)) – \(num(maxLen))"),
            ("Mean length", num(bases / records)),
            ("GC", bases > 0 ? percent(gc, bases) : "–"),
        ]
        return cards(stats) + table(["Header", "Length", "GC", "Start of sequence"], rows, total: records)
    }

    static func fastq(_ lines: [Substring]) -> String {
        var reads = 0, bases = 0, gc = 0, qualSum = 0, qualCount = 0, minLen = Int.max, maxLen = 0
        var rows: [String] = []
        var i = 0
        while i + 3 < lines.count {
            let id = lines[i], seq = lines[i + 1], plus = lines[i + 2], qual = lines[i + 3]
            guard id.hasPrefix("@"), plus.hasPrefix("+") else { i += 1; continue }
            reads += 1
            let len = seq.count
            bases += len; minLen = min(minLen, len); maxLen = max(maxLen, len)
            var readGC = 0
            for c in seq.utf8 where c == 71 || c == 67 || c == 103 || c == 99 { readGC += 1 }
            gc += readGC
            var q = 0
            for c in qual.utf8 { q += Int(c) - 33 }
            qualSum += q; qualCount += qual.utf8.count
            if rows.count < maxRows {
                let meanQ = qual.isEmpty ? "–" : String(format: "%.1f", Double(q) / Double(qual.utf8.count))
                rows.append(tr([esc(String(id.dropFirst())), num(len), meanQ, "<code>\(esc(String(seq.prefix(80))))</code>"]))
            }
            i += 4
        }
        if reads == 0 { return plain(lines) }
        let stats = [
            ("Reads", num(reads)),
            ("Length range", "\(num(minLen)) – \(num(maxLen))"),
            ("Mean length", num(bases / reads)),
            ("Mean base quality", qualCount > 0 ? String(format: "%.1f", Double(qualSum) / Double(qualCount)) : "–"),
            ("GC", bases > 0 ? percent(gc, bases) : "–"),
        ]
        return cards(stats) + "<p class=\"note\">Quality assumes Phred+33 encoding.</p>"
            + table(["Read", "Length", "Mean quality", "Start of sequence"], rows, total: reads)
    }

    static func vcf(_ lines: [Substring]) -> String {
        var metaLines = 0, contigs = 0, samples: [String] = []
        var records = 0, snv = 0, other = 0, passCount = 0
        var chroms = Set<Substring>()
        var rows: [String] = []
        for line in lines {
            if line.hasPrefix("##") {
                metaLines += 1
                if line.hasPrefix("##contig=") { contigs += 1 }
                continue
            }
            if line.hasPrefix("#CHROM") {
                let cols = line.split(separator: "\t")
                if cols.count > 9 { samples = cols[9...].map(String.init) }
                continue
            }
            if line.isEmpty { continue }
            let c = line.split(separator: "\t", maxSplits: 8, omittingEmptySubsequences: false)
            guard c.count >= 8 else { continue }
            records += 1
            chroms.insert(c[0])
            let ref = c[3]
            let alts = c[4].split(separator: ",")
            if ref.count == 1 && !alts.isEmpty && alts.allSatisfy({ $0.count == 1 && $0 != "." && $0 != "*" }) { snv += 1 } else { other += 1 }
            if c[6] == "PASS" { passCount += 1 }
            if rows.count < maxRows {
                rows.append(tr([esc(String(c[0])), esc(String(c[1])), esc(String(c[2])), "<code>\(esc(String(ref.prefix(30))))</code>",
                                "<code>\(esc(String(c[4].prefix(30))))</code>", esc(String(c[5])), esc(String(c[6])),
                                "<span class=\"dim\">\(esc(String(c[7].prefix(120))))</span>"]))
            }
        }
        var stats = [
            ("Records", num(records)),
            ("Samples", num(samples.count)),
            ("Chromosomes seen", num(chroms.count)),
            ("Single-base changes", num(snv)),
            ("Other changes", num(other)),
            ("FILTER = PASS", num(passCount)),
        ]
        if contigs > 0 { stats.append(("Contigs in header", num(contigs))) }
        var html = cards(stats)
        if !samples.isEmpty {
            let shown = samples.prefix(40).map { "<code>\(esc($0))</code>" }.joined(separator: " ")
            html += "<p class=\"note\"><b>Samples:</b> \(shown)\(samples.count > 40 ? " … and \(samples.count - 40) more" : "")</p>"
        }
        html += "<p class=\"note\">\(num(metaLines)) header lines</p>"
        return html + table(["CHROM", "POS", "ID", "REF", "ALT", "QUAL", "FILTER", "INFO"], rows, total: records)
    }

    static func features(_ lines: [Substring], gtf: Bool) -> String {
        var records = 0
        var types: [Substring: Int] = [:]
        var seqids = Set<Substring>()
        var rows: [String] = []
        for line in lines where !line.hasPrefix("#") && !line.isEmpty {
            let c = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard c.count >= 9 else { continue }
            records += 1
            types[c[2], default: 0] += 1
            seqids.insert(c[0])
            if rows.count < maxRows {
                rows.append(tr([esc(String(c[0])), esc(String(c[1])), esc(String(c[2])), num(Int(c[3]) ?? 0), num(Int(c[4]) ?? 0),
                                esc(String(c[6])), "<span class=\"dim\">\(esc(String(c[8].prefix(140))))</span>"]))
            }
        }
        if records == 0 { return plain(lines) }
        let top = types.sorted { $0.value > $1.value }.prefix(8)
        var stats = [("Features", num(records)), ("Sequences", num(seqids.count))]
        for (t, n) in top { stats.append((String(t), num(n))) }
        return cards(stats) + table(["Seq", "Source", "Type", "Start", "End", "Strand", "Attributes"], rows, total: records)
    }

    static func bed(_ lines: [Substring]) -> String {
        var records = 0, span = 0, maxCols = 0
        var chroms = Set<Substring>()
        var rows: [String] = []
        for line in lines {
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("track") || line.hasPrefix("browser") { continue }
            let c = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard c.count >= 3, let s = Int(c[1]), let e = Int(c[2]) else { continue }
            records += 1; span += max(0, e - s); maxCols = max(maxCols, c.count)
            chroms.insert(c[0])
            if rows.count < maxRows {
                let extra = c.count > 3 ? c[3...].prefix(4).joined(separator: "  ") : ""
                rows.append(tr([esc(String(c[0])), num(s), num(e), num(e - s), "<span class=\"dim\">\(esc(String(extra.prefix(120))))</span>"]))
            }
        }
        if records == 0 { return plain(lines) }
        let stats = [("Regions", num(records)), ("Chromosomes", num(chroms.count)), ("Total span (bp)", num(span)), ("Columns", num(maxCols))]
        return cards(stats) + table(["Chrom", "Start", "End", "Length", "Other columns"], rows, total: records)
    }

    static func sam(_ lines: [Substring]) -> String {
        var sq = 0, rg = 0, programs: [String] = []
        var records = 0, unmapped = 0
        var rows: [String] = []
        for line in lines {
            if line.hasPrefix("@") {
                if line.hasPrefix("@SQ") { sq += 1 }
                if line.hasPrefix("@RG") { rg += 1 }
                if line.hasPrefix("@PG") {
                    let fields = line.split(separator: "\t")
                    if let f = fields.first(where: { $0.hasPrefix("PN:") }) ?? fields.first(where: { $0.hasPrefix("ID:") }) {
                        programs.append(String(f.dropFirst(3)))
                    }
                }
                continue
            }
            if line.isEmpty { continue }
            let c = line.split(separator: "\t", maxSplits: 10, omittingEmptySubsequences: false)
            guard c.count >= 10 else { continue }
            records += 1
            let flag = Int(c[1]) ?? 0
            if flag & 4 != 0 { unmapped += 1 }
            if rows.count < maxRows {
                rows.append(tr([esc(String(c[0])), String(flag), esc(String(c[2])), esc(String(c[3])), esc(String(c[4])),
                                "<code>\(esc(String(c[5].prefix(40))))</code>", "<code>\(esc(String(c[9].prefix(60))))</code>"]))
            }
        }
        var stats = [("Alignments", num(records)), ("Unmapped (flag 4)", num(unmapped)), ("@SQ lines", num(sq)), ("Read groups", num(rg))]
        if !programs.isEmpty { stats.append(("Programs", esc(programs.prefix(4).joined(separator: ", ")))) }
        return cards(stats) + table(["Read", "Flag", "Ref", "Pos", "MAPQ", "CIGAR", "Sequence"], rows, total: records)
    }

    static func plain(_ lines: [Substring]) -> String {
        let shown = lines.prefix(maxRows).map { esc(String($0.prefix(400))) }.joined(separator: "\n")
        return "<pre>\(shown)</pre>"
    }

    // MARK: HTML helpers

    static func splitLines(_ text: String) -> [Substring] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.hasSuffix("\r") ? $0.dropLast() : $0 }
    }

    static func esc(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s {
            switch ch {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default: out.append(ch)
            }
        }
        return out
    }

    static func num(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }

    static func percent(_ a: Int, _ b: Int) -> String {
        String(format: "%.1f%%", Double(a) * 100 / Double(b))
    }

    static func formatBytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }

    static func tr(_ cells: [String]) -> String {
        "<tr>" + cells.map { "<td>\($0)</td>" }.joined() + "</tr>"
    }

    static func cards(_ items: [(String, String)]) -> String {
        "<div class=\"cards\">" + items.map { "<div class=\"card\"><b>\($0.1)</b><span>\(esc($0.0))</span></div>" }.joined() + "</div>"
    }

    static func table(_ head: [String], _ rows: [String], total: Int) -> String {
        var html = "<table><thead><tr>" + head.map { "<th>\(esc($0))</th>" }.joined() + "</tr></thead><tbody>"
        html += rows.joined()
        html += "</tbody></table>"
        if total > rows.count {
            html += "<p class=\"note\">Showing the first \(num(rows.count)) of \(num(total)) in this preview.</p>"
        }
        return html
    }

    static func page(title: String, badge: String, meta: [String], body: String) -> String {
        """
        <!DOCTYPE html><html><head><meta charset="utf-8"><style>
        :root { color-scheme: light dark; --bg:#fbfaf7; --fg:#1d1d1b; --muted:#6b6a64; --line:#e4e1d8; --card:#fff; --accent:#1f7a4d; }
        @media (prefers-color-scheme: dark) { :root { --bg:#1b1b1a; --fg:#ecebe6; --muted:#9c9b94; --line:#33322f; --card:#232321; --accent:#4cc38a; } }
        body { margin:0; padding:18px 20px 28px; font:13px/1.45 -apple-system, system-ui, sans-serif; background:var(--bg); color:var(--fg); }
        h1 { font-size:16px; margin:0 0 4px; font-weight:600; word-break:break-all; }
        .badge { display:inline-block; font-size:11px; font-weight:700; letter-spacing:.04em; color:var(--accent); border:1px solid var(--accent); border-radius:4px; padding:1px 6px; margin-right:8px; vertical-align:2px; }
        .meta { color:var(--muted); margin-bottom:14px; }
        .cards { display:flex; flex-wrap:wrap; gap:8px; margin-bottom:12px; }
        .card { background:var(--card); border:1px solid var(--line); border-radius:8px; padding:8px 12px; min-width:110px; }
        .card b { display:block; font-size:16px; font-variant-numeric:tabular-nums; }
        .card span { font-size:11px; color:var(--muted); }
        table { border-collapse:collapse; width:100%; background:var(--card); border:1px solid var(--line); }
        th, td { text-align:left; padding:4px 8px; border-bottom:1px solid var(--line); vertical-align:top; white-space:nowrap; }
        td:last-child { white-space:normal; word-break:break-all; }
        th { position:sticky; top:0; background:var(--card); font-size:11px; color:var(--muted); text-transform:uppercase; letter-spacing:.04em; }
        code, pre { font:12px ui-monospace, Menlo, monospace; }
        pre { background:var(--card); border:1px solid var(--line); padding:10px; overflow:auto; }
        .dim { color:var(--muted); }
        .note { color:var(--muted); margin:6px 0 10px; }
        </style></head><body>
        <h1><span class="badge">\(esc(badge))</span>\(esc(title))</h1>
        <div class="meta">\(meta.map(esc).joined(separator: " · "))</div>
        \(body)
        </body></html>
        """
    }
}
