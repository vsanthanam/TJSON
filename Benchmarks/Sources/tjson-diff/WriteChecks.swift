import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func describeBytes(_ p: UnsafePointer<UInt8>, _ n: Int, around pos: Int) -> String {
    let lo = max(0, pos - 24)
    let hi = min(n, pos + 24)
    guard lo < hi else { return "" }
    return String(decoding: UnsafeBufferPointer(start: p + lo, count: hi - lo), as: UTF8.self)
}

func checkWrite(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>, _ sdoc: UnsafeJSONDocument, _ flags: UInt32) {
    checkWriteOnce(name, cdoc, sdoc, flags)
    spiWritesWithLongStringWriters = true
    checkWriteOnce(name + " (long-string writers)", cdoc, sdoc, flags)
    spiWritesWithLongStringWriters = false
}

func checkWriteOnce(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>, _ sdoc: UnsafeJSONDocument, _ flags: UInt32) {
    checks += 1
    var cerr = yyjson_write_err()
    var clen = 0
    let cout = yyjson_write_opts(cdoc, flags, nil, &clen, &cerr)
    defer { free(cout) }
    do {
        let sout = try sdoc.write(options: JSONWriteOptions(rawValue: flags))
        defer { free(sout.baseAddress) }
        guard let cout else {
            report(name, flags, "write: C failed (\(cerr.code) \(String(cString: cerr.msg))) but Swift succeeded")
            return
        }
        totalBytes += Int64(clen)
        if clen != sout.count {
            report(name, flags, "write: length \(clen) != \(sout.count)")
            return
        }
        if memcmp(cout, sout.baseAddress!, clen + 1) != 0 {
            var pos = 0
            let cp = UnsafeRawPointer(cout).assumingMemoryBound(to: UInt8.self)
            while pos < clen, cp[pos] == sout[pos] { pos += 1 }
            report(name, flags, "write: bytes differ at \(pos): C[\(describeBytes(cp, clen, around: pos))] Swift[\(describeBytes(UnsafePointer(sout.baseAddress!), clen, around: pos))]")
        }
    } catch {
        if cout != nil {
            report(name, flags, "write: Swift failed (\(error.code.rawValue) \(error.message)) but C succeeded")
            return
        }
        let cmsg = String(cString: cerr.msg)
        if cerr.code != error.code.rawValue || cmsg != error.message {
            report(name, flags, "write: error differs: C(\(cerr.code), \(cmsg)) Swift(\(error.code.rawValue), \(error.message))")
        }
    }
}

func checkWriteBuf(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>, _ sdoc: UnsafeJSONDocument, _ flags: UInt32, _ size: Int) {
    checkWriteBufOnce(name, cdoc, sdoc, flags, size)
    spiWritesWithLongStringWriters = true
    checkWriteBufOnce(name + " (long-string writers)", cdoc, sdoc, flags, size)
    spiWritesWithLongStringWriters = false
}

func checkWriteBufOnce(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>, _ sdoc: UnsafeJSONDocument, _ flags: UInt32, _ size: Int) {
    checks += 1
    let cbuf = UnsafeMutablePointer<CChar>.allocate(capacity: size + 16)
    let sbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: size + 16)
    defer {
        cbuf.deallocate()
        sbuf.deallocate()
    }
    memset(cbuf, 0x55, size + 16)
    memset(sbuf, 0x55, size + 16)
    var cerr = yyjson_write_err()
    let clen = yyjson_write_buf(cbuf, size, cdoc, flags, &cerr)
    var slen = 0
    var scode: UInt32 = 0
    var smsg = ""
    do {
        slen = try sdoc.write(into: UnsafeMutableRawBufferPointer(start: sbuf, count: size), options: JSONWriteOptions(rawValue: flags))
    } catch {
        scode = error.code.rawValue
        smsg = error.message
    }
    let cmsg = cerr.msg.map { String(cString: $0) } ?? ""
    if cerr.code != scode || cmsg != smsg || clen != slen {
        report(name, flags, "write_buf(\(size)): C(len \(clen), \(cerr.code), \(cmsg)) Swift(len \(slen), \(scode), \(smsg))")
        return
    }
    if scode == 0, memcmp(cbuf, sbuf, clen + 1) != 0 {
        report(name, flags, "write_buf(\(size)): bytes differ")
    }
    for i in size ..< size + 16 where sbuf[i] != 0x55 {
        report(name, flags, "write_buf(\(size)): wrote past the end of the buffer at +\(i - size)")
        break
    }
}

func withBothDocs(_ name: String, _ bytes: UnsafeRawBufferPointer, _ readFlags: UInt32, _ body: (UnsafeMutablePointer<yyjson_doc>, UnsafeJSONDocument) -> Void) {
    guard bytes.count > 0 else { return }
    let cdoc = yyjson_read_opts(UnsafeMutablePointer(mutating: bytes.baseAddress!.assumingMemoryBound(to: CChar.self)), bytes.count, readFlags, nil, nil)
    let sdoc = try? UnsafeJSONDocument.read(bytes, options: JSONReadOptions(rawValue: readFlags))
    defer {
        yyjson_doc_free(cdoc)
        sdoc?.free()
    }
    guard let cdoc, let sdoc else {
        if (cdoc == nil) != (sdoc == nil) {
            report(name, readFlags, "write: read results differ")
        }
        return
    }
    body(cdoc, sdoc)
}

func writeFlagSets(_ rng: inout SplitMix64) -> [UInt32] {
    var sets: [UInt32] = [0, 1 << 0, 1 << 6, 1 << 9]
    for bit in 1 ... 10 {
        sets.append(1 << UInt32(bit))
        sets.append(1 << UInt32(bit) | 1)
    }
    sets.append(0x7FF)
    sets.append(0x7FF & ~(1 << 4))
    sets.append(1 << 27)
    sets.append((1 << 27) | 1)
    for prec in 1 ... 15 {
        sets.append(UInt32(prec) << 28)
    }
    sets.append((7 << 28) | (1 << 27))
    for _ in 0 ..< 24 {
        var f = UInt32(truncatingIfNeeded: rng.next()) & 0x7FF
        if rng.below(4) == 0 { f |= 1 << 27 }
        if rng.below(4) == 0 { f |= UInt32(rng.below(16)) << 28 }
        sets.append(f)
    }
    return sets
}

func longStringDocuments() -> [(name: String, bytes: [UInt8])] {
    let sentence = Array("The quick brown fox jumps over the lazy dog, then keeps on running. ".utf8)
    let plain = (0 ..< 200).map { sentence[$0 % sentence.count] }
    let specials: [(String, [UInt8])] = [
        ("quote", [0x5C, 0x22]),
        ("backslash", [0x5C, 0x5C]),
        ("slash", [0x2F]),
        ("newline", [0x5C, 0x6E]),
        ("control", Array("\\u0001".utf8)),
        ("delete", [0x7F]),
        ("two-byte", [0xC3, 0xA9]),
        ("three-byte", [0xE4, 0xB8, 0xAD]),
        ("four-byte", [0xF0, 0x9F, 0x98, 0x80]),
        ("invalid", [0xFF]),
        ("continuation", [0x80]),
    ]
    var docs: [(name: String, bytes: [UInt8])] = []
    for (label, special) in specials {
        func string(_ index: Int) -> [UInt8] {
            let offset = index % 190
            return [0x22] + plain[..<offset] + special + plain[offset...] + [0x22]
        }
        var array: [UInt8] = [0x5B]
        for index in 0 ..< 1100 {
            if index != 0 { array.append(0x2C) }
            array += string(index)
        }
        array.append(0x5D)
        docs.append(("long strings (\(label), array)", array))
        var object: [UInt8] = [0x7B]
        for index in 0 ..< 570 {
            if index != 0 { object.append(0x2C) }
            object += string(index * 2)
            object.append(0x3A)
            object += string(index * 2 + 1)
        }
        object.append(0x7D)
        docs.append(("long strings (\(label), object)", object))
    }
    return docs
}

func writeInputs(_ dir: String, _ files: [String], _ rflags: [UInt32]) -> [(name: String, bytes: [UInt8], readFlags: [UInt32])] {
    var inputs: [(name: String, bytes: [UInt8], readFlags: [UInt32])] = []
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        inputs.append((String(path.dropFirst(dir.count + 1)), [UInt8](data), rflags))
    }
    for doc in longStringDocuments() {
        inputs.append((doc.name, doc.bytes, [0, 0x7FFE]))
    }
    return inputs
}

func runWriteChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff write <data-dir> [random-number-rounds]")
        exit(2)
    }
    let rounds = args.count >= 2 ? Int(args[1]) ?? 200 : 200
    let files = collectFiles(args[0])
    print("files: \(files.count)")
    var rng = SplitMix64(state: 0x0BAD_C0FF_EE12_3456)
    let wflags = writeFlagSets(&rng)
    let rflags: [UInt32] = [0, 0x7FFE & ~(1 << 5), 1 << 5, (1 << 7) | (1 << 4), (1 << 6) | (1 << 4) | (1 << 13), 0x7FFE]

    for (name, bytes, readFlags) in writeInputs(args[0], files, rflags) {
        for rf in readFlags {
            bytes.withUnsafeBytes { raw in
                withBothDocs(name, raw, rf) { cdoc, sdoc in
                    for wf in wflags {
                        checkWrite(name, cdoc, sdoc, wf)
                    }
                    if bytes.count <= 65536 {
                        var clen = 0
                        let cout = yyjson_write_opts(cdoc, 0, nil, &clen, nil)
                        free(cout)
                        let sizes = [0, 1, 7, 8, 9, 15, 16, 17, 24, 31, 32, 33, 40, 48, 64, clen, clen + 1, clen + 2, clen + 8, clen + 9, clen + 16, clen + 17, clen + 24, clen + 40, clen + 64, clen * 2 + 64, clen * 6 + 64, clen * 32 + 256]
                        for size in sizes {
                            for wf in [0, 1, 1 << 7, (1 << 7) | 1, 1 << 9, 1 << 1] as [UInt32] {
                                checkWriteBuf(name, cdoc, sdoc, wf, size)
                            }
                        }
                    }
                }
            }
        }
    }

    for round in 0 ..< rounds {
        let mdoc = yyjson_mut_doc_new(nil)
        let arr = yyjson_mut_arr(mdoc)
        yyjson_mut_doc_set_root(mdoc, arr)
        for _ in 0 ..< 512 {
            var bits = rng.next()
            switch rng.below(12) {
            case 0: bits &= 0x800F_FFFF_FFFF_FFFF
            case 1: bits = (bits & 0x8000_0000_0000_0000) | 0x7FF0_0000_0000_0000
            case 2: bits = (bits & 0xFFF0_0000_0000_0000)
            case 3: bits = Double(Int64(bitPattern: bits) >> Int64(rng.below(60))).bitPattern
            case 4: bits = Double(Float(bitPattern: UInt32(truncatingIfNeeded: bits))).bitPattern
            case 5: bits = (Double(Int64(bitPattern: bits) >> 20) / Double([1, 10, 100, 1000, 1e6, 1e9, 1e15, 1e22][rng.below(8)])).bitPattern
            case 6: bits = (Double(rng.below(100000)) * pow(10, Double(rng.below(640)) - 320)).bitPattern
            default: break
            }
            switch rng.below(10) {
            case 0: yyjson_mut_arr_add_uint(mdoc, arr, rng.next() >> UInt64(rng.below(64)))
            case 1: yyjson_mut_arr_add_sint(mdoc, arr, Int64(bitPattern: rng.next()) >> Int64(rng.below(64)))
            default: yyjson_mut_arr_add_real(mdoc, arr, Double(bitPattern: bits))
            }
        }
        var len = 0
        let text = yyjson_mut_write_opts(mdoc, YYJSON_WRITE_ALLOW_INF_AND_NAN, nil, &len, nil)!
        yyjson_mut_doc_free(mdoc)
        let raw = UnsafeRawBufferPointer(start: text, count: len)
        withBothDocs("random-numbers-\(round)", raw, YYJSON_READ_ALLOW_INF_AND_NAN) { cdoc, sdoc in
            for wf in wflags {
                checkWrite("random-numbers-\(round)", cdoc, sdoc, wf)
            }
        }
        free(text)
    }
}
