import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func soloWrite(_ path: String, _ flags: UInt32, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw)
        if impl == "c" {
            for _ in 0 ..< iterations {
                var len = 0
                let out = yyjson_write_opts(cdoc, flags, nil, &len, nil)
                free(out)
            }
        } else if impl == "s" {
            for _ in 0 ..< iterations {
                let out = try! sdoc.write(options: JSONWriteOptions(rawValue: flags))
                free(out.baseAddress)
            }
        }
    }
}

func crossCopy(_ path: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw)
        let cm = yyjson_doc_mut_copy(cdoc, nil)!
        let sm = spiDocMutCopy(sdoc.spiPointer, nil)!
        let croot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(cm)!)
        let sroot = spiMutDocGetRoot(sm)!
        func time(_ label: String, _ body: () -> Void) {
            for _ in 0 ..< 20 { body() }
            let start = now()
            for _ in 0 ..< iterations { body() }
            let ns = Double(now() - start) / Double(iterations)
            print("\(label): \(String(format: "%.1f", ns / 1000)) us/iter")
        }
        for _ in 0 ..< 2 {
            time("C code, C-made doc    ") { yyjson_doc_free(yyjson_mut_val_imut_copy(croot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
            time("C code, Swift-made doc") { yyjson_doc_free(yyjson_mut_val_imut_copy(sroot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
            time("Swift code, C-made doc") { spiFreeDocument(spiMutValImutCopy(croot, nil)) }
            time("Swift code, Swift doc ") { spiFreeDocument(spiMutValImutCopy(sroot, nil)) }
        }
    }
}

func soloCopy(_ path: String, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let cm = yyjson_doc_mut_copy(cdoc, nil)!
        let croot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(cm)!)
        let start = now()
        if impl == "c" {
            for _ in 0 ..< iterations { yyjson_doc_free(yyjson_mut_val_imut_copy(croot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
        } else {
            for _ in 0 ..< iterations { spiFreeDocument(spiMutValImutCopy(croot, nil)) }
        }
        print("\(impl): \(String(format: "%.1f", Double(now() - start) / Double(iterations) / 1000)) us/iter")
    }
}

func soloGet(_ impl: String, _ size: Int, _ iterations: Int) {
    let keyLength = CommandLine.arguments.count > 5 ? Int(CommandLine.arguments[5])! : 9
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: size * (keyLength + 1))
    for i in 0 ..< size {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    let cdoc = yyjson_mut_doc_new(nil)
    let sdoc = spiMutDocNew(nil)
    let cobj = yyjson_mut_obj(cdoc)
    let sobj = spiMutObj(sdoc)
    for i in 0 ..< size {
        yyjson_mut_obj_add(cobj, yyjson_mut_strn(cdoc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(cdoc, UInt64(i)))
        _ = spiMutObjAdd(sobj, spiMutStrn(sdoc, keys + i * (keyLength + 1), keyLength), spiMutUInt(sdoc, UInt64(i)))
    }
    var found = 0
    let start = now()
    if impl == "c" {
        for _ in 0 ..< iterations {
            for i in 0 ..< size {
                if yyjson_mut_obj_getn(cobj, ckeys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
            }
        }
    } else {
        for _ in 0 ..< iterations {
            for i in 0 ..< size {
                if spiMutObjGetn(sobj, keys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
            }
        }
    }
    print("\(impl): \(String(format: "%.2f", Double(now() - start) / Double(iterations * size))) ns/op found \(found)")
}

func soloBuild(_ impl: String, _ iterations: Int) {
    let keyLength = 9
    let keyCount = 200_000
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: keyCount * (keyLength + 1))
    for i in 0 ..< keyCount {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    let start = now()
    for _ in 0 ..< iterations {
        if impl == "c" {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, ckeys + i * (keyLength + 1), keyLength))
                }
            }
            yyjson_mut_doc_free(doc)
        } else {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    _ = spiMutArrAppend(arr, spiMutStrncpy(doc, keys + i * (keyLength + 1), keyLength))
                }
            }
            spiMutDocFree(doc)
        }
    }
    print("\(impl): \(String(format: "%.2f", Double(now() - start) / Double(iterations * keyCount * 5))) ns/op")
}
