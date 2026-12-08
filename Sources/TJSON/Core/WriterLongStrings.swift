@inline(never)
func copyPlainRun(_ cur: BytePtr, _ src: UnsafePointer<UInt8>, _ count: Int, _ enc: UnsafePointer<UInt8>) -> Int {
    let ones: UInt64 = 0x0101_0101_0101_0101
    let solidus: UInt64 = enc[0x2F] != 0 ? 0x2F2F_2F2F_2F2F_2F2F : 0x2222_2222_2222_2222
    var done = 0
    while count &- done >= 8 {
        let raw = load64(src + done)
        store64(cur + done, raw)
        let word = UInt64(littleEndian: raw)
        let control = word &- 0x2020_2020_2020_2020
        let quote = (word ^ 0x2222_2222_2222_2222) &- ones
        let backslash = (word ^ 0x5C5C_5C5C_5C5C_5C5C) &- ones
        let slash = (word ^ solidus) &- ones
        let escaped = (control | quote | backslash | slash | word) & 0x8080_8080_8080_8080
        if escaped != 0 {
            return done &+ escaped.trailingZeroBitCount >> 3
        }
        done &+= 8
    }
    return done
}

private let longStringSample = 128
private let longStringValues = 1024

@inline(never)
func valuesStartWithLongStrings(_ root: ValPtr) -> Bool {
    if root.pointee.uni / UInt64(valSize) <= UInt64(longStringValues) { return false }
    var strings = 0
    var bytes = 0
    var val = root + 1
    for _ in 0 ..< longStringSample {
        if val.typeBits == typeStr {
            strings &+= 1
            bytes &+= val.len
        }
        val += 1
    }
    return strings >= 16 && bytes >= strings &* 48
}

@inline(never)
func mutValuesStartWithLongStrings(_ root: ValPtr, _ estimatedValNum: Int) -> Bool {
    if estimatedValNum <= longStringValues { return false }
    var strings = 0
    var bytes = 0
    var val = root
    for _ in 0 ..< longStringSample {
        if val.isContainer, val.len != 0 {
            let tail = mutTail(val)
            val = val.typeBits == typeObj ? mutNext(mutNext(tail)) : mutNext(tail)
        } else {
            val = mutNext(val)
        }
        if val.typeBits == typeStr {
            strings &+= 1
            bytes &+= val.len
        }
    }
    return strings >= 16 && bytes >= strings &* 48
}
