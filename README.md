# BioLook

**Press the spacebar on a bioinformatics file in Finder and see what's inside.**

BioLook is a small native macOS app that adds Quick Look previews for common bioinformatics files, plus sequence tools in every app's right-click menu. No terminal, no opening a 5 GB file in a text editor.

| Format | Extensions | What the preview shows |
|---|---|---|
| FASTA | `.fa` `.fasta` `.fna` `.faa` `.ffn` | Sequences, lengths, GC, start of each sequence |
| FASTQ | `.fq` `.fastq` | Reads, length range, mean base quality, GC |
| VCF | `.vcf` | Sample names, records, single-base vs other changes, FILTER counts |
| GTF / GFF | `.gtf` `.gff` `.gff3` | Features by type, coordinates, attributes |
| BED | `.bed` `.bedgraph` `.narrowPeak` `.broadPeak` | Regions, lengths, extra columns |
| SAM | `.sam` | Header summary, alignments, unmapped count |

Gzip and bgzip files (`.fastq.gz`, `.vcf.gz`, ...) are decompressed on the fly. Only the beginning of the file is read, so previews open instantly even for huge files; the numbers shown describe the part that was read, and the preview says so.

## Right-click sequence tools

Select a DNA or RNA sequence in any app (Mail, Safari, Word, Notes, a terminal), right-click, and choose **Services**:

- **BioLook: Reverse Complement** (IUPAC codes, keeps case, RNA-aware)
- **BioLook: Translate (6 frames)** (standard genetic code)
- **BioLook: Sequence Stats** (length and base composition)

The result opens in a small window with a Copy button. FASTA headers, spaces and line numbers in the selection are ignored.

## Install

1. Download **BioLook.zip** from the [latest release](../../releases/latest) and unzip it.
2. Move **BioLook.app** to your **Applications** folder and open it once.
3. The app is not signed with a paid Apple Developer ID, so macOS will block the first launch. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to BioLook. (Or run `xattr -dr com.apple.quarantine /Applications/BioLook.app` in Terminal.)
4. Turn on the preview: **System Settings → General → Login Items & Extensions → Quick Look → BioLook Preview**.
5. Select a file in Finder and press the spacebar.

If the Services entries don't appear, enable them under **System Settings → Keyboard → Keyboard Shortcuts → Services → Text**. Logging out and back in also helps macOS pick them up.

Requires macOS 13 Ventura or later. Runs natively on Apple Silicon and Intel.

Want something to try it on? Download **BioLook-sample-files.zip** from the same release, or run `python3 Samples/make_samples.py`.

## Known limitations

- `.vcf` is also the extension for contact cards (vCard). If Contacts' own preview shows up instead of BioLook, that is macOS choosing its built-in previewer for that extension.
- BioLook registers for all `.gz` files so it can preview `.fastq.gz` and friends. Other gzip files are shown as plain text.
- Binary formats (BAM, CRAM, BCF, bigWig) are not supported.

## Build from source

The release is built by GitHub Actions ([`.github/workflows/build.yml`](.github/workflows/build.yml)). To build locally you need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open BioLook.xcodeproj
```

The parsing code lives in `Shared/` and has no dependencies beyond Foundation; `Tests/main.swift` renders the sample files with it.

## Privacy

BioLook only reads files to display them. It never modifies, copies or uploads anything, and it has no network access (it runs in the macOS App Sandbox).

## Disclaimer

BioLook is a convenience viewer. Previews summarise only the beginning of a file and may be incomplete or wrong for unusual or malformed files; do not use them as a substitute for proper validation of your data. The software is used entirely at your own risk. The authors and contributors accept no responsibility for any damage, data loss or other problems resulting from its use.

## License

MIT. The software is provided "as is", without warranty of any kind; see [LICENSE](LICENSE) for the full terms, including the limitation of liability.
