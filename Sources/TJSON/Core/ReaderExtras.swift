#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(WASILibc)
import WASILibc
#elseif os(Windows)
import ucrt
#endif

#if canImport(Glibc)
private let fopenReadMode: StaticString = "rbe"
#else
private let fopenReadMode: StaticString = "rb"
#endif

func readFile(
    _ path: UnsafePointer<CChar>?,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    guard let path else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputPathNull, pos: 0)
        return nil
    }
    let mode = UnsafeRawPointer(fopenReadMode.utf8Start).assumingMemoryBound(to: CChar.self)
    guard let file = fopen(path, mode) else {
        err.pointee = RawReadError(code: rcFileOpen, msg: .fread, pos: 0)
        return nil
    }
    let doc = readFP(file, flg, alc, err)
    fclose(file)
    return doc
}

func readFP(
    _ fp: JSONFileStream?,
    _ flg: UInt32,
    _ alc: JSONAllocator,
    _ err: UnsafeMutablePointer<RawReadError>
) -> DocPtr? {
    guard let file = fp else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputFileNull, pos: 0)
        return nil
    }

    var fileSize = 0
    var buf: UnsafeMutableRawPointer?
    var bufSize = 0
    var datSize = 0

    let filePos = ftell(file)
    if filePos != -1 {
        if fseek(file, 0, SEEK_END) == 0 {
            fileSize = Int(ftell(file))
            if fileSize == -1 { fileSize = 0 }
        }
        if fseek(file, filePos, SEEK_SET) != 0 { fileSize = 0 }
        if fileSize > 0 { fileSize &-= Int(filePos) }
    }

    if fileSize > 0 {
        datSize = fileSize
        bufSize = datSize &+ paddingSize
        buf = alc.malloc(alc.context, bufSize)
        guard let buf else {
            err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
            return nil
        }
        if fread(buf, 1, datSize, file) != datSize {
            alc.free(alc.context, buf)
            err.pointee = RawReadError(code: rcFileRead, msg: .fread, pos: 0)
            return nil
        }
    } else {
        let chunkMin = 64
        let chunkMax = 512 * 1024 * 1024
        var chunkNow = chunkMin

        bufSize = paddingSize
        while true {
            if UInt(bitPattern: bufSize) &+ UInt(bitPattern: chunkNow) < UInt(bitPattern: bufSize) {
                if let buf { alc.free(alc.context, buf) }
                err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
                return nil
            }
            bufSize &+= chunkNow
            if let old = buf {
                guard let tmp = alc.realloc(alc.context, old, bufSize &- chunkNow, bufSize) else {
                    alc.free(alc.context, old)
                    err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
                    return nil
                }
                buf = tmp
            } else {
                buf = alc.malloc(alc.context, bufSize)
                if buf == nil {
                    err.pointee = RawReadError(code: rcMemoryAllocation, msg: .malloc, pos: 0)
                    return nil
                }
            }
            let dst = buf.unsafelyUnwrapped + (bufSize &- paddingSize &- chunkNow)
            let readSize = fread(dst, 1, chunkNow, file)
            datSize &+= readSize
            if readSize != chunkNow {
                if ferror(file) != 0 {
                    alc.free(alc.context, buf)
                    err.pointee = RawReadError(code: rcFileRead, msg: .fread, pos: 0)
                    return nil
                }
                break
            }

            chunkNow &*= 2
            if chunkNow > chunkMax { chunkNow = chunkMax }
        }
    }

    let dat = buf.unsafelyUnwrapped
    store32(dat + datSize, 0)
    guard let doc = readDocument(dat, datSize, flg | rfInsitu, alc, err) else {
        alc.free(alc.context, dat)
        return nil
    }
    doc.pointee.strPool = dat.assumingMemoryBound(to: UInt8.self)
    return doc
}

func locatePos(
    _ str: UnsafePointer<UInt8>?,
    _ len: Int,
    _ pos: Int,
    _ line: inout Int,
    _ col: inout Int,
    _ chr: inout Int
) -> Bool {
    guard let str, UInt(bitPattern: pos) <= UInt(bitPattern: len) else {
        line = 0
        col = 0
        chr = 0
        return false
    }

    var lineSum = 0
    var linePos = 0
    var chrSum = 0
    var cur = str
    let end = cur + pos

    if UInt(bitPattern: pos) >= 3 && isUTF8BOM(cur) { cur += 3 }
    while cur < end {
        let c = cur.pointee
        chrSum &+= 1
        if _fastPath(c < 0x80) {
            if c == 0x0A {
                lineSum &+= 1
                linePos = chrSum
            }
            cur += 1
        } else if c < 0xC0 {
            cur += 1
        } else if c < 0xE0 {
            cur += 2
        } else if c < 0xF0 {
            cur += 3
        } else if c < 0xF8 {
            cur += 4
        } else {
            cur += 1
        }
    }
    line = lineSum &+ 1
    col = chrSum &- linePos &+ 1
    chr = chrSum
    return true
}

func readNumber(
    _ dat: UnsafePointer<UInt8>?,
    _ val: ValPtr?,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> UnsafePointer<UInt8>? {
    err.pointee = RawReadError()
    guard let dat else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .inputDataNull, pos: 0)
        return nil
    }
    guard let val else {
        err.pointee = RawReadError(code: rcInvalidParameter, msg: .outputValueNull, pos: 0)
        return nil
    }

    let hdr = BytePtr(mutating: dat)
    var cur = hdr
    var msg = Msg.none
    var rawEnd: UInt8 = 0
    let ok = withUnsafeMutablePointer(to: &rawEnd) { rawEnd in
        var pre = rawEnd
        return readNum(tables, &cur, &pre, flg, val, &msg)
    }
    if !ok {
        err.pointee = RawReadError(code: rcInvalidNumber, msg: msg, pos: hdr < cur ? cur - hdr : 0)
        return nil
    }
    return UnsafePointer(cur)
}

func readNumber(
    _ dat: UnsafePointer<UInt8>?,
    _ val: MutValPtr?,
    _ flg: UInt32,
    _ err: UnsafeMutablePointer<RawReadError>
) -> UnsafePointer<UInt8>? {
    readNumber(dat, val?.asVal, flg, err)
}

func readMaxMemoryUsage(_ len: Int, _ flg: UInt32) -> Int {
    let mul: UInt = flg & rfInsitu != 0 ? 12 : 13
    let pad: UInt = 256
    let max = UInt.max
    var len = UInt(bitPattern: len)
    if flg & rfStopWhenDone != 0 { len = len < 256 ? 256 : len }
    if len >= (max &- pad &- mul) / mul { return 0 }
    return Int(bitPattern: len &* mul &+ pad)
}

private struct ObjIter {
    var idx: Int
    var max: Int
    var cur: ValPtr
    var obj: ValPtr
}

@inline(__always)
private func objIterGet(_ iter: inout ObjIter, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> ValPtr? {
    guard let key else { return nil }
    var idx = iter.idx
    var max = iter.max
    var cur = iter.cur
    if _slowPath(idx == max && max != 0) {
        idx = 0
        cur = iter.obj.first
    }
    while idx < max {
        idx &+= 1
        let next = (cur + 1).nextSibling
        if cur.len == keyLen && memcmp(cur.str.unsafelyUnwrapped, key, keyLen) == 0 {
            iter.idx = idx
            iter.cur = next
            return cur + 1
        }
        cur = next
        if idx == iter.max && iter.idx < iter.max {
            idx = 0
            max = iter.idx
            cur = iter.obj.first
        }
    }
    return nil
}

@inline(__always)
private func numEquals(_ lhs: ValPtr, _ rhs: ValPtr) -> Bool {
    let lt = lhs.subtypeBits
    let rt = rhs.subtypeBits
    if lt == rt { return lhs.pointee.uni == rhs.pointee.uni }
    if lt == subtypeSInt && rt == subtypeUInt {
        return lhs.i64 >= 0 && lhs.pointee.uni == rhs.pointee.uni
    }
    if lt == subtypeUInt && rt == subtypeSInt {
        return rhs.i64 >= 0 && lhs.pointee.uni == rhs.pointee.uni
    }
    return false
}

@inline(__always)
private func strEquals(_ lhs: ValPtr, _ rhs: ValPtr) -> Bool {
    let len = lhs.len
    if len != rhs.len { return false }
    return memcmp(lhs.str.unsafelyUnwrapped, rhs.str.unsafelyUnwrapped, len) == 0
}

func valEquals(_ lhs: ValPtr, _ rhs: ValPtr) -> Bool {
    let type = lhs.typeBits
    if type != rhs.typeBits { return false }

    switch type {
    case typeObj:
        var len = lhs.len
        if len != rhs.len { return false }
        if len > 0 {
            var iter = ObjIter(idx: 0, max: len, cur: rhs.first, obj: rhs)
            var key = lhs.first
            while len > 0 {
                len &-= 1
                guard let found = objIterGet(&iter, key.str, key.len) else { return false }
                if !valEquals(key + 1, found) { return false }
                key = (key + 1).nextSibling
            }
        }
        return true

    case typeArr:
        var len = lhs.len
        if len != rhs.len { return false }
        if len > 0 {
            var l = lhs.first
            var r = rhs.first
            while len > 0 {
                len &-= 1
                if !valEquals(l, r) { return false }
                l = l.nextSibling
                r = r.nextSibling
            }
        }
        return true

    case typeNum:
        return numEquals(lhs, rhs)

    case typeRaw, typeStr:
        return strEquals(lhs, rhs)

    case typeNull, typeBool:
        return lhs.pointee.tag == rhs.pointee.tag

    default:
        return false
    }
}
