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
        var pos = 0
        let n = bytes.count
        while pos < n && output.count < limit {
            // find a member header (allow a few stray bytes)
            var found = false
            var scan = pos
            while scan + 10 <= n && scan < pos + 64 {
                if bytes[scan] == 0x1f && bytes[scan + 1] == 0x8b && bytes[scan + 2] == 8 { found = true; break }
                scan += 1
            }
            if !found { break }
            pos = scan
            let flags = bytes[pos + 3]
            var p = pos + 10
            if flags & 0x04 != 0 {
                guard p + 2 <= n else { break }
                let xlen = Int(bytes[p]) | (Int(bytes[p + 1]) << 8)
                p += 2 + xlen
            }
            if flags & 0x08 != 0 { while p < n && bytes[p] != 0 { p += 1 }; p += 1 }
            if flags & 0x10 != 0 { while p < n && bytes[p] != 0 { p += 1 }; p += 1 }
            if flags & 0x02 != 0 { p += 2 }
            guard p < n else { break }
            let (out, end) = inflate(bytes, from: p, maxOut: limit - output.count)
            output.append(contentsOf: out)
            guard let e = end else { return (output, false) }
            pos = e + 8   // skip CRC32 and ISIZE
        }
        return (output, pos >= n)
    }

    /// Inflates one raw deflate stream. Returns the output and the index just past the stream,
    /// or nil if the stream did not end within the available input or output budget.
    private static func inflate(_ bytes: [UInt8], from start: Int, maxOut: Int) -> ([UInt8], Int?) {
        var out = [UInt8]()
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            return (out, nil)
        }
        defer { compression_stream_destroy(stream) }
        let dstSize = 1 << 16
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: dstSize)
        defer { dst.deallocate() }

        return bytes.withUnsafeBufferPointer { buf -> ([UInt8], Int?) in
            guard let base = buf.baseAddress else { return (out, nil) }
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
                    return (out, buf.count - stream.pointee.src_size)
                }
                if status == COMPRESSION_STATUS_ERROR { return (out, nil) }
                if out.count >= maxOut { return (out, nil) }
                if stream.pointee.src_size == 0 && produced == 0 { return (out, nil) }
            }
        }
    }
}
