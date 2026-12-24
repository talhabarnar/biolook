import Foundation
import Compression

/// Reads the beginning of a file as text. Gzip and bgzip files are decompressed on the fly.
/// Only the head of the file is read, so previews stay fast even for very large files.
struct FileHead {
    let text: String
    let gzipped: Bool
    /// True when only part of the file was read.
    let partial: Bool
    let fileSize: Int64
}

enum FileReader {
    static let maxRead = 16 << 20      // bytes read from disk
    static let maxText = 4 << 20       // bytes of text handed to the parsers

    static func head(of url: URL) throws -> FileHead {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maxRead) ?? Data()
        let bytes = [UInt8](data)

        if bytes.count >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b {
            let (out, complete) = gunzip(bytes, limit: maxText)
            let partial = !complete || Int64(bytes.count) < size
            return FileHead(text: decode(out, dropLastLine: partial), gzipped: true, partial: partial, fileSize: size)
        }
        let partial = Int64(bytes.count) < size || bytes.count > maxText
        let slice = Array(bytes.prefix(maxText))
        return FileHead(text: decode(slice, dropLastLine: partial), gzipped: false, partial: partial, fileSize: size)
    }

    private static func decode(_ bytes: [UInt8], dropLastLine: Bool) -> String {
        var s = String(decoding: bytes, as: UTF8.self)
        if dropLastLine, let i = s.lastIndex(of: "\n") {
            s = String(s[..<i])
        }
        return s
    }

    /// Decompresses gzip members one after another (bgzip files are many small members)
    /// until `limit` bytes of output. Returns the output and whether the whole input was decoded.
    static func gunzip(_ bytes: [UInt8], limit: Int) -> ([UInt8], Bool) {
        var output = [UInt8]()
        let n = bytes.count
        var candidate: Int? = 0
        var scanFrom = 0
        var complete = false
        while output.count < limit {
            // Next member: first try where the previous one should have ended, otherwise scan for a header.
            var hdr: Int? = nil
            if let c = candidate, isHeader(bytes, at: c) { hdr = c }
            if hdr == nil { hdr = findHeader(bytes, from: scanFrom) }
            guard let h = hdr, let dataStart = headerEnd(bytes, at: h) else { complete = output.count > 0; break }
            let result = inflate(bytes, from: dataStart, maxOut: limit - output.count)
            switch result.state {
            case .ended(let end):
                output.append(contentsOf: result.out)
                candidate = end + 8          // skip CRC32 and ISIZE
                scanFrom = dataStart + 1
            case .needMore:
                output.append(contentsOf: result.out)
                return (output, false)       // read limit or output limit reached
            case .failed:
                candidate = nil              // not a real member header; keep scanning
                scanFrom = h + 1
            }
        }
        return (output, complete)
    }

    private static func isHeader(_ b: [UInt8], at i: Int) -> Bool {
        i >= 0 && i + 10 <= b.count && b[i] == 0x1f && b[i + 1] == 0x8b && b[i + 2] == 8 && b[i + 3] & 0xE0 == 0
    }

    private static func findHeader(_ b: [UInt8], from start: Int) -> Int? {
        var i = max(0, start)
        while i + 10 <= b.count {
            if isHeader(b, at: i) { return i }
            i += 1
        }
        return nil
    }

    private static func headerEnd(_ b: [UInt8], at pos: Int) -> Int? {
        let n = b.count
        let flags = b[pos + 3]
        var p = pos + 10
        if flags & 0x04 != 0 {
            guard p + 2 <= n else { return nil }
            p += 2 + (Int(b[p]) | (Int(b[p + 1]) << 8))
        }
        if flags & 0x08 != 0 { while p < n && b[p] != 0 { p += 1 }; p += 1 }
        if flags & 0x10 != 0 { while p < n && b[p] != 0 { p += 1 }; p += 1 }
        if flags & 0x02 != 0 { p += 2 }
        return p < n ? p : nil
    }

    private enum InflateState { case ended(Int), needMore, failed }

    /// Inflates one raw deflate stream starting at `start`.
    private static func inflate(_ bytes: [UInt8], from start: Int, maxOut: Int) -> (out: [UInt8], state: InflateState) {
        var out = [UInt8]()
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            return (out, .failed)
        }
        defer { compression_stream_destroy(stream) }
        let dstSize = 1 << 16
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: dstSize)
        defer { dst.deallocate() }

        return bytes.withUnsafeBufferPointer { buf -> ([UInt8], InflateState) in
            guard let base = buf.baseAddress else { return (out, .failed) }
            stream.pointee.src_ptr = base + start
            stream.pointee.src_size = buf.count - start
            while true {
                stream.pointee.dst_ptr = dst
                stream.pointee.dst_size = dstSize
                let status = compression_stream_process(stream, 0)
                let produced = dstSize - stream.pointee.dst_size
                if produced > 0 {
                    out.append(contentsOf: UnsafeBufferPointer(start: dst, count: produced))
                }
                if status == COMPRESSION_STATUS_END {
                    return (out, .ended(buf.count - stream.pointee.src_size))
                }
                if status == COMPRESSION_STATUS_ERROR { return (out, .failed) }
                if out.count >= maxOut { return (out, .needMore) }
                if stream.pointee.src_size == 0 && produced == 0 { return (out, .needMore) }
            }
        }
    }
}
