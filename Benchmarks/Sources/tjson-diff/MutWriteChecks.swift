import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func compareWritten(
    _ name: String,
    _ flags: UInt32,
    _ label: String,
    _ cout: UnsafeMutablePointer<CChar>?,
    _ clen: Int,
    _ cerr: yyjson_write_err,
    _ swift: () throws(JSONWriteError) -> UnsafeMutableBufferPointer<UInt8>
) {
    checks += 1
    do {
        let sout = try swift()
        defer { free(sout.baseAddress) }
        guard let cout else {
            report(name, flags, "\(label): C failed (\(cerr.code) \(String(cString: cerr.msg))) but Swift succeeded")
            return
        }
        totalBytes += Int64(clen)
        if clen != sout.count {
            report(name, flags, "\(label): length \(clen) != \(sout.count)")
            return
        }
        if memcmp(cout, sout.baseAddress!, clen + 1) != 0 {
            var pos = 0
            let cp = UnsafeRawPointer(cout).assumingMemoryBound(to: UInt8.self)
            while pos < clen, cp[pos] == sout[pos] { pos += 1 }
            report(name, flags, "\(label): bytes differ at \(pos): C[\(describeBytes(cp, clen, around: pos))] Swift[\(describeBytes(UnsafePointer(sout.baseAddress!), clen, around: pos))]")
        }
    } catch {
        if cout != nil {
            report(name, flags, "\(label): Swift failed (\(error.code.rawValue) \(error.message)) but C succeeded")
            return
        }
        let cmsg = String(cString: cerr.msg)
        if cerr.code != error.code.rawValue || cmsg != error.message {
            report(name, flags, "\(label): error differs: C(\(cerr.code), \(cmsg)) Swift(\(error.code.rawValue), \(error.message))")
        }
    }
}

func checkMutWrite(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_mut_doc>, _ sdoc: UnsafeMutableJSONDocument, _ flags: UInt32) {
    checkMutWriteOnce(name, cdoc, sdoc, flags)
    spiWritesWithLongStringWriters = true
    checkMutWriteOnce(name + " (long-string writers)", cdoc, sdoc, flags)
    spiWritesWithLongStringWriters = false
}

func checkMutWriteOnce(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_mut_doc>, _ sdoc: UnsafeMutableJSONDocument, _ flags: UInt32) {
    let options = JSONWriteOptions(rawValue: flags)
    var cerr = yyjson_write_err()
    var clen = 0
    let cout = yyjson_mut_write_opts(cdoc, flags, nil, &clen, &cerr)
    compareWritten(name, flags, "mut_write", cout, clen, cerr) { () throws(JSONWriteError) in
        try sdoc.write(options: options)
    }
    free(cout)

    guard let croot = yyjson_mut_doc_get_root(cdoc), let sroot = sdoc.root else { return }
    cerr = yyjson_write_err()
    clen = 0
    let vout = yyjson_mut_val_write_opts(croot, flags, nil, &clen, &cerr)
    compareWritten(name, flags, "mut_val_write", vout, clen, cerr) { () throws(JSONWriteError) in
        try sroot.write(options: options)
    }
    free(vout)
}

func checkMutWriteBuf(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_mut_doc>, _ sdoc: UnsafeMutableJSONDocument, _ flags: UInt32, _ size: Int) {
    checkMutWriteBufOnce(name, cdoc, sdoc, flags, size)
    spiWritesWithLongStringWriters = true
    checkMutWriteBufOnce(name + " (long-string writers)", cdoc, sdoc, flags, size)
    spiWritesWithLongStringWriters = false
}

func checkMutWriteBufOnce(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_mut_doc>, _ sdoc: UnsafeMutableJSONDocument, _ flags: UInt32, _ size: Int) {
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
    let clen = yyjson_mut_write_buf(cbuf, size, cdoc, flags, &cerr)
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
        report(name, flags, "mut_write_buf(\(size)): C(len \(clen), \(cerr.code), \(cmsg)) Swift(len \(slen), \(scode), \(smsg))")
        return
    }
    if scode == 0, memcmp(cbuf, sbuf, clen + 1) != 0 {
        report(name, flags, "mut_write_buf(\(size)): bytes differ")
    }
    for i in size ..< size + 16 where sbuf[i] != 0x55 {
        report(name, flags, "mut_write_buf(\(size)): wrote past the end of the buffer at +\(i - size)")
        break
    }
}

func decorate(_ c: UnsafeMutablePointer<yyjson_mut_val>, _ s: UnsafeMutableJSONValue, _ rng: inout SplitMix64) {
    switch s.type {
    case .array:
        var ci = yyjson_mut_arr_iter()
        yyjson_mut_arr_iter_init(c, &ci)
        var si = s.array!.makeIterator()
        while let cv = yyjson_mut_arr_iter_next(&ci), let sv = si.next() {
            decorate(cv, sv, &rng)
        }
    case .object:
        var ci = yyjson_mut_obj_iter()
        yyjson_mut_obj_iter_init(c, &ci)
        var si = s.object!.makeIterator()
        while let ck = yyjson_mut_obj_iter_next(&ci), let (sk, sv) = si.next() {
            decorate(yyjson_mut_obj_iter_get_val(ck), sv, &rng)
            if rng.below(24) == 0 {
                yyjson_mut_set_str_noesc(ck, true)
                sk.setStringNeedsNoEscaping(true)
            }
        }
    case .string:
        if rng.below(24) == 0 {
            yyjson_mut_set_str_noesc(c, true)
            s.setStringNeedsNoEscaping(true)
        }
    case .number where s.isReal:
        switch rng.below(6) {
        case 0:
            let digits = rng.below(16)
            yyjson_mut_set_fp_to_fixed(c, Int32(digits))
            s.setFixedPrecision(digits)
        case 1:
            yyjson_mut_set_fp_to_float(c, true)
            s.setSinglePrecision(true)
        case 2:
            let digits = rng.below(16)
            yyjson_mut_set_fp_to_fixed(c, Int32(digits))
            s.setFixedPrecision(digits)
            yyjson_mut_set_fp_to_float(c, true)
            s.setSinglePrecision(true)
        default:
            break
        }
    default:
        break
    }
}

func runMutWriteChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff mutwrite <data-dir>")
        exit(2)
    }
    let files = collectFiles(args[0])
    print("files: \(files.count)")
    var rng = SplitMix64(state: 0x5EED_0F0F_1234_ABCD)
    let wflags = writeFlagSets(&rng)
    let rflags: [UInt32] = [0, 0x7FFE & ~(1 << 5), 1 << 5, (1 << 7) | (1 << 4), (1 << 6) | (1 << 4) | (1 << 13), 0x7FFE]

    for (name, bytes, readFlags) in writeInputs(args[0], files, rflags) {
        for rf in readFlags {
            bytes.withUnsafeBytes { raw in
                withBothDocs(name, raw, rf) { cdoc, sdoc in
                    guard let cmut = yyjson_doc_mut_copy(cdoc, nil), let smut = UnsafeMutableJSONDocument.make(copying: sdoc) else {
                        report(name, rf, "mut_write: mutable copy failed")
                        return
                    }
                    defer {
                        yyjson_mut_doc_free(cmut)
                        smut.free()
                    }
                    for wf in wflags {
                        checkMutWrite(name, cmut, smut, wf)
                    }
                    if bytes.count <= 65536 {
                        var clen = 0
                        free(yyjson_mut_write_opts(cmut, 0, nil, &clen, nil))
                        let sizes = [0, 1, 7, 8, 9, 15, 16, 17, 24, 31, 32, 33, 40, 48, 64, clen, clen + 1, clen + 2, clen + 8, clen + 9, clen + 16, clen + 17, clen + 24, clen + 40, clen + 64, clen * 2 + 64, clen * 6 + 64, clen * 32 + 256]
                        for size in sizes {
                            for wf in [0, 1, 1 << 7, (1 << 7) | 1, 1 << 9, 1 << 1] as [UInt32] {
                                checkMutWriteBuf(name, cmut, smut, wf, size)
                            }
                        }
                    }
                    if let croot = yyjson_mut_doc_get_root(cmut), let sroot = smut.root {
                        decorate(croot, sroot, &rng)
                        for wf in wflags {
                            checkMutWrite(name + " (decorated)", cmut, smut, wf)
                        }
                    }
                }
            }
        }
    }

    let cempty = yyjson_mut_doc_new(nil)!
    let sempty = UnsafeMutableJSONDocument.make()!
    for wf in wflags {
        checkMutWrite("empty document", cempty, sempty, wf)
        checkMutWriteBuf("empty document", cempty, sempty, wf, 64)
    }
    yyjson_mut_doc_free(cempty)
    sempty.free()

    let cbad = yyjson_mut_doc_new(nil)!
    let sbad = UnsafeMutableJSONDocument.make()!
    let cobj = yyjson_mut_obj(cbad)
    yyjson_mut_doc_set_root(cbad, cobj)
    let ckey = yyjson_mut_strcpy(cbad, "key")
    yyjson_mut_obj_add(cobj, ckey, yyjson_mut_uint(cbad, 1))
    yyjson_mut_obj_add(cobj, yyjson_mut_strcpy(cbad, "other"), yyjson_mut_arr(cbad))
    yyjson_mut_set_uint(ckey, 7)
    let sobj = sbad.makeObject()!
    sbad.root = sobj.value
    let skey = sbad.makeString("key" as String)!
    sobj.add(key: skey, value: sbad.makeUnsignedInteger(1)!)
    sobj.add(key: sbad.makeString("other" as String)!, value: sbad.makeArray()!.value)
    skey.set(UInt64(7))
    for wf in wflags {
        checkMutWrite("non-string key", cbad, sbad, wf)
        checkMutWriteBuf("non-string key", cbad, sbad, wf, 256)
    }
    yyjson_mut_doc_free(cbad)
    sbad.free()
}
