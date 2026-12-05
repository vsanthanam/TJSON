import CYYJSON
import Foundation
import TJSON

func runVersionChecks() {
    checks += 5
    if yyjson_version() != YYJSONVersion.hex {
        report("version", 0, "yyjson_version: C \(yyjson_version()) != Swift \(YYJSONVersion.hex)")
    }
    if UInt32(YYJSON_VERSION_HEX) != YYJSONVersion.hex {
        report("version", 0, "hex: C \(YYJSON_VERSION_HEX) != Swift \(YYJSONVersion.hex)")
    }
    if Int(YYJSON_VERSION_MAJOR) != YYJSONVersion.major || Int(YYJSON_VERSION_MINOR) != YYJSONVersion.minor {
        report("version", 0, "major.minor: C \(YYJSON_VERSION_MAJOR).\(YYJSON_VERSION_MINOR) != Swift \(YYJSONVersion.major).\(YYJSONVersion.minor)")
    }
    if Int(YYJSON_VERSION_PATCH) != YYJSONVersion.patch {
        report("version", 0, "patch: C \(YYJSON_VERSION_PATCH) != Swift \(YYJSONVersion.patch)")
    }
    if YYJSON_VERSION_STRING != YYJSONVersion.string {
        report("version", 0, "string: C \(YYJSON_VERSION_STRING) != Swift \(YYJSONVersion.string)")
    }
}

private func written(_ val: CVal?) -> [UInt8]? {
    var len = 0
    guard let out = yyjson_val_write(val, 0, &len) else { return nil }
    defer { free(out) }
    return Array(UnsafeRawBufferPointer(start: out, count: len))
}

private func written(_ val: CMutVal?) -> [UInt8]? {
    var len = 0
    guard let out = yyjson_mut_val_write(val, 0, &len) else { return nil }
    defer { free(out) }
    return Array(UnsafeRawBufferPointer(start: out, count: len))
}

private func written(_ val: UnsafeJSONValue?) -> [UInt8]? {
    guard let val, let out = try? val.write() else { return nil }
    defer { free(out.baseAddress) }
    return Array(out)
}

private func written(_ val: UnsafeMutableJSONValue?) -> [UInt8]? {
    guard let val, let out = try? val.write() else { return nil }
    defer { free(out.baseAddress) }
    return Array(out)
}

private protocol LegacyPointerChecking {
    func check(_ name: String, _ bytes: [UInt8], _ rng: inout SplitMix64)
}

private struct LegacyPointerChecker: LegacyPointerChecking {

    @available(*, deprecated)
    func check(_ name: String, _ bytes: [UInt8], _ rng: inout SplitMix64) {
        bytes.withUnsafeBytes { raw in
            let text = UnsafeMutablePointer(mutating: raw.baseAddress?.assumingMemoryBound(to: CChar.self))
            guard let cdoc = yyjson_read_opts(text, raw.count, 0, nil, nil) else { return }
            defer { yyjson_doc_free(cdoc) }
            guard let sdoc = try? UnsafeJSONDocument.read(raw) else {
                report(name, 0, "legacy pointer: Swift failed to read a document that C read")
                return
            }
            defer { sdoc.free() }
            let cmut = yyjson_doc_mut_copy(cdoc, nil)
            defer { yyjson_mut_doc_free(cmut) }
            let smut = UnsafeMutableJSONDocument.make(copying: sdoc)
            defer { smut?.free() }
            let croot = yyjson_doc_get_root(cdoc)
            let cmroot = yyjson_mut_doc_get_root(cmut)

            for _ in 0 ..< 12 {
                var pathBytes = walkImmutablePath(croot, &rng)
                if rng.chance(40) { mutatePath(&pathBytes, &rng) }
                guard !pathBytes.contains(0), let path = String(bytes: pathBytes, encoding: .utf8) else { continue }
                let len = pathBytes.count
                let shown = "legacy pointer \(path.debugDescription)"
                checks += 1

                let expected = written(yyjson_ptr_get(croot, path))
                var results: [(String, [UInt8]?)] = [
                    ("yyjson_get_pointer", written(yyjson_get_pointer(croot, path))),
                    ("yyjson_get_pointern", written(yyjson_get_pointern(croot, path, len))),
                    ("yyjson_doc_get_pointer", written(yyjson_doc_get_pointer(cdoc, path))),
                    ("yyjson_doc_get_pointern", written(yyjson_doc_get_pointern(cdoc, path, len))),
                    ("UnsafeJSONValue.getPointer", written(sdoc.root.getPointer(path))),
                    ("UnsafeJSONDocument.getPointer", written(sdoc.getPointer(path))),
                    ("yyjson_mut_get_pointer", written(yyjson_mut_get_pointer(cmroot, path))),
                    ("yyjson_mut_get_pointern", written(yyjson_mut_get_pointern(cmroot, path, len))),
                    ("yyjson_mut_doc_get_pointer", written(yyjson_mut_doc_get_pointer(cmut, path))),
                    ("yyjson_mut_doc_get_pointern", written(yyjson_mut_doc_get_pointern(cmut, path, len))),
                    ("UnsafeMutableJSONValue.getPointer", written(smut?.root?.getPointer(path))),
                    ("UnsafeMutableJSONDocument.getPointer", written(smut?.getPointer(path)))
                ]
                if pathBytes.first == 0x2F {
                    results.append(("unsafe_yyjson_get_pointer", written(unsafe_yyjson_get_pointer(croot, path, len))))
                    results.append(("unsafe_yyjson_mut_get_pointer", written(unsafe_yyjson_mut_get_pointer(cmroot, path, len))))
                }
                for (what, result) in results where result != expected {
                    report(name, 0, "\(shown): \(what) gave \(result.map { String(decoding: $0, as: UTF8.self) } ?? "nil"), expected \(expected.map { String(decoding: $0, as: UTF8.self) } ?? "nil")")
                }
            }
        }
    }
}

func runLegacyPointerChecks(_ inputs: [(String, [UInt8])]) {
    let checker: any LegacyPointerChecking = LegacyPointerChecker()
    var rng = SplitMix64(state: 0x1E6A_C7F0_1D7E_2025)
    for (name, bytes) in inputs where bytes.count <= 1 << 16 {
        checker.check(name, bytes, &rng)
    }
}
