import CYYJSON
import Foundation
import TJSON

func exceedsAllocationLimit(_ size: Int) -> Bool {
    size < 0 || size >= 1 << 30
}

struct SplitMix64 {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func below(_ n: Int) -> Int {
        Int(next() % UInt64(n))
    }
}

func compareValues(_ c: UnsafeMutablePointer<yyjson_val>, _ s: UnsafeJSONValue) -> String? {
    let ctag = UInt8(truncatingIfNeeded: c.pointee.tag)
    if ctag != s.tag { return "tag \(ctag) != \(s.tag)" }
    let clen = Int(truncatingIfNeeded: c.pointee.tag >> 8)
    if clen != s.count { return "len \(clen) != \(s.count)" }
    switch s.type {
    case .raw, .string:
        let sp = s.type == .raw ? s.rawUTF8! : s.utf8!
        if clen > 0, memcmp(c.pointee.uni.str, sp.baseAddress!, clen) != 0 { return "bytes differ" }
        if c.pointee.uni.str[clen] != 0 || sp.baseAddress![clen] != 0 { return "missing terminator" }
    case .number:
        if c.pointee.uni.u64 != s.uncheckedUInt64 {
            return "number bits \(c.pointee.uni.u64) != \(s.uncheckedUInt64)"
        }
    case .array:
        var ci = yyjson_arr_iter_with(c)
        var si = s.array!.makeIterator()
        while let cv = yyjson_arr_iter_next(&ci) {
            guard let sv = si.next() else { return "array shorter" }
            if let d = compareValues(cv, sv) { return d }
        }
        if si.next() != nil { return "array longer" }
    case .object:
        var ci = yyjson_obj_iter_with(c)
        var si = s.object!.makeIterator()
        while let ck = yyjson_obj_iter_next(&ci) {
            guard let (sk, sv) = si.next() else { return "object shorter" }
            if let d = compareValues(ck, sk) { return d }
            if let d = compareValues(yyjson_obj_iter_get_val(ck), sv) { return d }
        }
        if si.next() != nil { return "object longer" }
    default:
        break
    }
    return nil
}

var checks = 0
var totalBytes: Int64 = 0
var failures = 0

func report(_ name: String, _ flags: UInt32, _ what: String) {
    failures += 1
    if failures <= 40 {
        print("MISMATCH \(name) flags=0x\(String(flags, radix: 16)): \(what)")
    }
}

func collectFiles(_ root: String) -> [String] {
    var result: [String] = []
    var pending = [root]
    let fm = FileManager.default
    while let dir = pending.popLast() {
        for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
            let full = dir + "/" + name
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                pending.append(full)
            } else {
                result.append(full)
            }
        }
    }
    if result.isEmpty {
        print("no files under \(root)")
        exit(2)
    }
    return result.sorted()
}

func finish() -> Never {
    if statsEnabled { opStats.dump() }
    print("checks: \(checks), bytes: \(totalBytes), failures: \(failures)")
    exit(failures == 0 ? 0 : 1)
}
