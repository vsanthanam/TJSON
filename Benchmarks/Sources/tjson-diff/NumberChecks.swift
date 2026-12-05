import CYYJSON
import Foundation
import TJSON

struct BigDecimal {
    var limbs: [UInt32]

    init(_ value: UInt64) {
        limbs = []
        var v = value
        repeat {
            limbs.append(UInt32(v % 1_000_000_000))
            v /= 1_000_000_000
        } while v != 0
    }

    mutating func multiply(by m: UInt32) {
        var carry: UInt64 = 0
        for i in limbs.indices {
            let x = UInt64(limbs[i]) * UInt64(m) + carry
            limbs[i] = UInt32(x % 1_000_000_000)
            carry = x / 1_000_000_000
        }
        while carry != 0 {
            limbs.append(UInt32(carry % 1_000_000_000))
            carry /= 1_000_000_000
        }
    }

    var digits: String {
        var s = String(limbs[limbs.count - 1])
        for limb in limbs.dropLast().reversed() {
            let part = String(limb)
            s += String(repeating: "0", count: 9 - part.count) + part
        }
        return s
    }
}

func halfwayDigits(above bits: UInt64) -> (digits: String, exp10: Int) {
    let rawExp = Int((bits >> 52) & 0x7FF)
    let frac = bits & 0x000F_FFFF_FFFF_FFFF
    let sig = rawExp == 0 ? frac : frac | (1 << 52)
    let exp2 = (rawExp == 0 ? -1074 : rawExp - 1075) - 1
    var big = BigDecimal(sig * 2 + 1)
    if exp2 >= 0 {
        var left = exp2
        while left >= 16 {
            big.multiply(by: 1 << 16)
            left -= 16
        }
        big.multiply(by: 1 << UInt32(left))
        return (big.digits, 0)
    }
    var left = -exp2
    while left >= 13 {
        big.multiply(by: 1_220_703_125)
        left -= 13
    }
    for _ in 0 ..< left {
        big.multiply(by: 5)
    }
    return (big.digits, exp2)
}

func renderDecimal(_ digits: String, _ exp10: Int, _ rng: inout SplitMix64) -> String {
    switch rng.below(3) {
    case 0:
        return exp10 == 0 ? digits : "\(digits)e\(exp10)"
    case 1:
        let point = 1 + rng.below(digits.count)
        if point >= digits.count {
            return "\(digits)e\(exp10)"
        }
        let head = digits.prefix(point)
        let tail = digits.dropFirst(point)
        return "\(head).\(tail)e\(exp10 + tail.count)"
    default:
        let head = digits.prefix(1)
        let tail = digits.dropFirst(1)
        let e = exp10 + tail.count
        return tail.isEmpty ? "\(head)E\(e >= 0 ? "+" : "")\(e)" : "\(head).\(tail)E\(e >= 0 ? "+" : "")\(e)"
    }
}

func checkNumberWrite(_ name: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>, _ sdoc: UnsafeJSONDocument) {
    guard let croot = yyjson_doc_get_root(cdoc) else { return }
    checks += 1
    var cbuf = [CChar](repeating: 0x55, count: 48)
    var sbuf = [UInt8](repeating: 0x55, count: 48)
    let cend = cbuf.withUnsafeMutableBufferPointer { buf -> Int? in
        guard let end = yyjson_write_number(croot, buf.baseAddress) else { return nil }
        return end - buf.baseAddress!
    }
    let send = sbuf.withUnsafeMutableBytes { sdoc.root.writeNumber(into: UnsafeMutableRawBufferPointer(rebasing: $0[0 ..< 40])) }
    if cend != send {
        report(name, 0, "write_number length \(String(describing: cend)) != \(String(describing: send))")
        return
    }
    guard let cend else { return }
    for i in 0 ... cend where UInt8(bitPattern: cbuf[i]) != sbuf[i] {
        report(name, 0, "write_number bytes differ")
        return
    }
    for i in 40 ..< 48 where sbuf[i] != 0x55 {
        report(name, 0, "write_number wrote past 40 bytes")
        return
    }
}

let numberReadFlags: [UInt32] = [
    0, 1 << 4, 1 << 5, 1 << 7, 1 << 9, (1 << 4) | (1 << 9), (1 << 4) | (1 << 7), (1 << 4) | (1 << 5),
    (1 << 9) | (1 << 7), (1 << 9) | (1 << 5), (1 << 4) | (1 << 9) | (1 << 7), (1 << 4) | (1 << 9) | (1 << 5),
    (1 << 1) | (1 << 4) | (1 << 9), 0x7FFE, 0x7FFE & ~(1 << 5),
]

let numberWriteFlags: [UInt32] = [
    0, 1 << 3, 1 << 4, 1 << 27, (1 << 27) | (1 << 3), 1 << 28, 2 << 28, 3 << 28, 6 << 28, 9 << 28, 12 << 28,
    15 << 28, (15 << 28) | (1 << 3), (4 << 28) | (1 << 27) | (1 << 4),
]

func checkNumberText(_ name: String, _ text: String, deep: Bool) {
    let forms = deep ? [text, "[\(text)]", "[\(text),\(text)]", " \(text) ", "{\"a\":\(text)}", "[\(text)\n]", "\(text),"] : [text, "[\(text)]"]
    for (index, form) in forms.enumerated() {
        let bytes = Array(form.utf8)
        bytes.withUnsafeBytes { raw in
            for rf in deep ? numberReadFlags : [0, 1 << 7, 1 << 5] {
                checkRead(name, raw, rf)
            }
            guard index <= 1 else { return }
            for rf in deep ? [0, (1 << 4) | (1 << 9), 1 << 7] as [UInt32] : [0] {
                withBothDocs(name, raw, rf) { cdoc, sdoc in
                    for wf in deep ? numberWriteFlags : [0, 1 << 27, 5 << 28] {
                        checkWrite(name, cdoc, sdoc, wf)
                    }
                    if index == 0 {
                        checkNumberWrite(name, cdoc, sdoc)
                    }
                }
            }
        }
    }
}

func expectBits(_ text: String, _ bits: UInt64, _ round: Int) {
    checks += 1
    let doc = Array(text.utf8).withUnsafeBytes { try? UnsafeJSONDocument.read($0) }
    defer { doc?.free() }
    if doc?.root.uncheckedUInt64 != bits {
        report("random-\(round): \(text.prefix(60))", 0, "halfway rounding: expected bits \(bits), got \(String(describing: doc?.root.uncheckedUInt64))")
    }
}

func runNumberChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff numbers <num-dir> [random-rounds]")
        exit(2)
    }
    let rounds = args.count >= 2 ? Int(args[1]) ?? 20000 : 20000
    let files = collectFiles(args[0]).filter { $0.hasSuffix(".txt") }
    print("files: \(files.count)")
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let name = String(path.dropFirst(args[0].count + 1))
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: true) {
            var text = String(line)
            if text.hasSuffix("\r") { text.removeLast() }
            if text.isEmpty || text.hasPrefix("#") { continue }
            checkNumberText("\(name): \(text)", text, deep: true)
        }
    }

    var rng = SplitMix64(state: 0x5EED_0F0F_1234_ABCD)
    for round in 0 ..< rounds {
        var bits = rng.next()
        switch rng.below(8) {
        case 0: bits &= 0x000F_FFFF_FFFF_FFFF
        case 1: bits = (bits & 0x000F_FFFF_FFFF_FFFF) | (UInt64(rng.below(4)) << 52)
        case 2: bits = (bits & 0x000F_FFFF_FFFF_FFFF) | (UInt64(0x7FE - rng.below(3)) << 52)
        case 3: bits &= 0xFFF0_0000_0000_0000 | (UInt64(1) << UInt64(rng.below(52)))
        case 4: bits |= 0x000F_FFFF_FFFF_FFFF >> UInt64(rng.below(52))
        default: break
        }
        bits &= 0x7FFF_FFFF_FFFF_FFFF
        if (bits >> 52) == 0x7FF { bits &= 0x7FEF_FFFF_FFFF_FFFF }
        let value = Double(bitPattern: bits)
        let sign = rng.below(2) == 0 ? "" : "-"
        var texts: [String] = []

        let (digits, exp10) = halfwayDigits(above: bits)
        if bits < 0x7FEF_FFFF_FFFF_FFFF {
            let even = bits & 1 == 0 ? bits : bits + 1
            expectBits("\(digits)e\(exp10)", even, round)
            expectBits("\(digits)1e\(exp10 - 1)", bits + 1, round)
            if digits.hasSuffix("5") {
                expectBits("\(digits.dropLast())4e\(exp10)", bits, round)
            }
        }
        texts.append(sign + renderDecimal(digits, exp10, &rng))
        texts.append(sign + renderDecimal(digits + "1", exp10 - 1, &rng))
        texts.append(sign + renderDecimal(digits + "000000000000000000001", exp10 - 21, &rng))
        if digits.hasSuffix("5") {
            texts.append(sign + renderDecimal(digits.dropLast() + "4999999999999999999", exp10 - 18, &rng))
            texts.append(sign + renderDecimal(digits.dropLast() + "4", exp10, &rng))
        }
        let cut = 17 + rng.below(8)
        if digits.count > cut {
            texts.append(sign + renderDecimal(String(digits.prefix(cut)), exp10 + digits.count - cut, &rng))
        }

        for format in ["%.17g", "%.16g", "%.15g", "%.20e", "%.40e", "%.19e", "%.18e", "%.767e", "%.25f"] {
            if format == "%.25f", value > 1e25 { continue }
            texts.append(sign + String(format: format, value))
        }

        let count = 1 + rng.below(rng.below(4) == 0 ? 700 : 40)
        var random = ""
        for i in 0 ..< count {
            random.append(Character(UnicodeScalar(UInt8(0x30 + (i == 0 ? 1 + rng.below(9) : rng.below(10))))))
        }
        texts.append(sign + renderDecimal(random, rng.below(700) - 350 - (rng.below(2) == 0 ? count : 0), &rng))
        texts.append(sign + random.prefix(1 + rng.below(25)))
        texts.append(sign + "0." + String(repeating: "0", count: rng.below(330)) + random)

        let edge: [UInt64] = [1 << 63, UInt64.max, 9_007_199_254_740_992, 1 << 62, 10_000_000_000_000_000_000, 1 << 53, 9_999_999_999_999_999_999]
        let near = edge[rng.below(edge.count)] &+ UInt64(bitPattern: Int64(rng.below(5) - 2))
        texts.append(sign + String(near))
        texts.append(sign + String(near) + String(rng.below(10)))
        texts.append(sign + String(near) + ".0")
        texts.append(sign + String(near) + "e0")

        for text in texts {
            checkNumberText("random-\(round): \(text.prefix(60))", text, deep: false)
        }
    }
}
