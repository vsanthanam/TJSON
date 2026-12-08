import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func checkRead(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32) {
    checkReadOnce(name, bytes, flags)
    spiReadsWithLongStringReaders = true
    checkReadOnce(name + " (long-string readers)", bytes, flags)
    spiReadsWithLongStringReaders = false
}

func checkReadOnce(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32) {
    checks += 1
    var cerr = yyjson_read_err()
    var dummy: CChar = 0
    let cdoc = bytes.count == 0
        ? yyjson_read_opts(&dummy, 0, flags, nil, &cerr)
        : yyjson_read_opts(UnsafeMutablePointer(mutating: bytes.baseAddress!.assumingMemoryBound(to: CChar.self)), bytes.count, flags, nil, &cerr)
    totalBytes += Int64(bytes.count)
    defer { yyjson_doc_free(cdoc) }

    do {
        let sdoc = try UnsafeJSONDocument.read(bytes, options: JSONReadOptions(rawValue: flags))
        defer { sdoc.free() }
        guard let cdoc else {
            report(name, flags, "C failed (code \(cerr.code) pos \(cerr.pos) \(String(cString: cerr.msg))) but Swift succeeded")
            return
        }
        if yyjson_doc_get_read_size(cdoc) != sdoc.readSize {
            report(name, flags, "read size \(yyjson_doc_get_read_size(cdoc)) != \(sdoc.readSize)")
            return
        }
        if yyjson_doc_get_val_count(cdoc) != sdoc.valueCount {
            report(name, flags, "value count \(yyjson_doc_get_val_count(cdoc)) != \(sdoc.valueCount)")
            return
        }
        if let d = compareValues(yyjson_doc_get_root(cdoc), sdoc.root) {
            report(name, flags, d)
        }
    } catch {
        if cdoc != nil {
            report(name, flags, "Swift failed (\(error.code) pos \(error.position) \(error.message)) but C succeeded")
            return
        }
        let cmsg = String(cString: cerr.msg)
        if cerr.code != error.code.rawValue || cerr.pos != error.position || cmsg != error.message {
            report(name, flags, "error differs: C(\(cerr.code), \(cerr.pos), \(cmsg)) Swift(\(error.code.rawValue), \(error.position), \(error.message))")
        }
    }
}

func checkReadInPlace(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32) {
    checkReadInPlaceOnce(name, bytes, flags)
    spiReadsWithLongStringReaders = true
    checkReadInPlaceOnce(name + " (long-string readers)", bytes, flags)
    spiReadsWithLongStringReaders = false
}

func checkReadInPlaceOnce(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32) {
    guard bytes.count > 0 else { return }
    checks += 1
    let size = bytes.count + 4
    let cbuf = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: 1)
    let sbuf = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: 1)
    defer {
        cbuf.deallocate()
        sbuf.deallocate()
    }
    memset(cbuf.baseAddress!, 0, size)
    memset(sbuf.baseAddress!, 0xAA, size)
    memcpy(cbuf.baseAddress!, bytes.baseAddress!, bytes.count)
    memcpy(sbuf.baseAddress!, bytes.baseAddress!, bytes.count)

    var cerr = yyjson_read_err()
    let cdoc = yyjson_read_opts(cbuf.baseAddress!.assumingMemoryBound(to: CChar.self), bytes.count, flags | 1, nil, &cerr)
    defer { yyjson_doc_free(cdoc) }
    do {
        let sdoc = try UnsafeJSONDocument.read(inPlace: sbuf, count: bytes.count, options: JSONReadOptions(rawValue: flags))
        defer { sdoc.free() }
        guard let cdoc else {
            report(name, flags, "in place: C failed (code \(cerr.code) pos \(cerr.pos)) but Swift succeeded")
            return
        }
        if yyjson_doc_get_read_size(cdoc) != sdoc.readSize || yyjson_doc_get_val_count(cdoc) != sdoc.valueCount {
            report(name, flags, "in place: read size or value count differs")
            return
        }
        if let d = compareValues(yyjson_doc_get_root(cdoc), sdoc.root) {
            report(name, flags, "in place: " + d)
            return
        }
    } catch {
        if cdoc != nil {
            report(name, flags, "in place: Swift failed (\(error.code) pos \(error.position) \(error.message)) but C succeeded")
            return
        }
        let cmsg = String(cString: cerr.msg)
        if cerr.code != error.code.rawValue || cerr.pos != error.position || cmsg != error.message {
            report(name, flags, "in place: error differs: C(\(cerr.code), \(cerr.pos), \(cmsg)) Swift(\(error.code.rawValue), \(error.position), \(error.message))")
            return
        }
    }
    if memcmp(cbuf.baseAddress!, sbuf.baseAddress!, size) != 0 {
        report(name, flags, "in place: buffers differ after reading")
    }
}

func runReadChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff read <data-dir> [mutations-per-file]")
        exit(2)
    }
    let mutationsPerFile = args.count >= 2 ? Int(args[1]) ?? 200 : 200
    let files = collectFiles(args[0])
    print("files: \(files.count)")

    let allFlags: UInt32 = 0x7FFE
    var flagSets: [UInt32] = [0, allFlags, allFlags & ~(1 << 5), 0x7E1C, 0x7E1C | (1 << 7), (1 << 5) | (1 << 4), (1 << 7) | (1 << 4)]
    for bit in 1 ... 14 {
        flagSets.append(1 << UInt32(bit))
    }
    var rng = SplitMix64(state: 0x1234_5678_9ABC_DEF0)
    for _ in 0 ..< 24 {
        flagSets.append(UInt32(truncatingIfNeeded: rng.next()) & allFlags)
    }

    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let name = String(path.dropFirst(args[0].count + 1))
        var bytes = [UInt8](data)

        for flags in flagSets {
            bytes.withUnsafeBytes { checkRead(name, $0, flags) }
            bytes.withUnsafeBytes { checkReadInPlace(name, $0, flags) }
        }

        if bytes.count <= 4096 {
            for end in 0 ..< bytes.count {
                for flags in [0, allFlags, allFlags & ~(1 << 5)] as [UInt32] {
                    bytes.withUnsafeBytes { checkRead(name + "[..<\(end)]", UnsafeRawBufferPointer(rebasing: $0[0 ..< end]), flags) }
                }
            }
        }

        if !bytes.isEmpty {
            let interesting: [UInt8] = [
                0x22, 0x5C, 0x7B, 0x7D, 0x5B, 0x5D, 0x2C, 0x3A, 0x20, 0x0A, 0x30, 0x31, 0x39, 0x2E, 0x65, 0x45, 0x2D, 0x2B,
                0x74, 0x66, 0x6E, 0x75, 0x00, 0x80, 0xC2, 0xE2, 0xF0, 0xFF, 0x27, 0x2F, 0x2A, 0x78, 0x49, 0x4E, 0x61
            ]
            for _ in 0 ..< mutationsPerFile {
                let saved = bytes
                let edits = 1 + rng.below(3)
                for _ in 0 ..< edits {
                    let pos = rng.below(bytes.count)
                    switch rng.below(4) {
                    case 0: bytes[pos] = interesting[rng.below(interesting.count)]
                    case 1: bytes[pos] = UInt8(truncatingIfNeeded: rng.next())
                    case 2: bytes.remove(at: pos)
                    default: bytes.insert(interesting[rng.below(interesting.count)], at: pos)
                    }
                    if bytes.isEmpty { break }
                }
                let flags = flagSets[rng.below(flagSets.count)]
                bytes.withUnsafeBytes { checkRead(name + "[mutated]", $0, flags) }
                bytes.withUnsafeBytes { checkReadInPlace(name + "[mutated]", $0, flags) }
                bytes = saved
            }
        }
    }
}
