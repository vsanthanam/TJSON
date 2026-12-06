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

@usableFromInline
enum PtrMsg: UInt8 {
    case none
    case parameterNull
    case nullRoot
    case noPrefix
    case setDocRoot
    case setRoot
    case createValue
    case resolve
    case syntax

    @usableFromInline
    var text: String {
        switch self {
        case .none: ""
        case .parameterNull: "input parameter is NULL"
        case .nullRoot: "document's root is NULL"
        case .noPrefix: "no prefix '/'"
        case .setDocRoot: "cannot set document's root"
        case .setRoot: "cannot set root"
        case .createValue: "failed to create value"
        case .resolve: "JSON pointer cannot be resolved"
        case .syntax: "invalid escaped character"
        }
    }
}

@usableFromInline
struct RawPtrErr {
    @usableFromInline var code: UInt32
    @usableFromInline var msg: PtrMsg
    @usableFromInline var pos: Int

    @inlinable @inline(__always)
    init() {
        code = 0
        msg = .none
        pos = 0
    }

    @inlinable @inline(__always)
    init(code: UInt32, msg: PtrMsg, pos: Int) {
        self.code = code
        self.msg = msg
        self.pos = pos
    }
}

@usableFromInline
struct RawPtrCtx {
    @usableFromInline var ctn: MutValPtr?
    @usableFromInline var pre: MutValPtr?
    @usableFromInline var old: MutValPtr?

    @inlinable @inline(__always)
    init() {
        ctn = nil
        pre = nil
        old = nil
    }
}

let ptrErrNone: UInt32 = 0
let ptrErrParameter: UInt32 = 1
let ptrErrSyntax: UInt32 = 2
let ptrErrResolve: UInt32 = 3
let ptrErrNullRoot: UInt32 = 4
let ptrErrSetRoot: UInt32 = 5
let ptrErrMemoryAllocation: UInt32 = 6

@inline(__always)
private func ptrNextToken(
    _ ptr: inout UnsafePointer<UInt8>,
    _ end: UnsafePointer<UInt8>,
    _ len: inout Int,
    _ esc: inout Int
) -> UnsafePointer<UInt8>? {
    let hdr = ptr + 1
    var cur = hdr
    while cur < end && cur.pointee != 0x2F && cur.pointee != 0x7E { cur += 1 }
    if _fastPath(cur == end || cur.pointee != 0x7E) {
        ptr = cur
        len = cur - hdr
        esc = 0
        return hdr
    } else {
        var escNum = 0
        while cur < end && cur.pointee != 0x2F {
            let c = cur.pointee
            cur += 1
            if c == 0x7E {
                if cur == end || (cur.pointee != 0x30 && cur.pointee != 0x31) {
                    ptr = cur - 1
                    return nil
                }
                escNum &+= 1
            }
        }
        ptr = cur
        len = (cur - hdr) &- escNum
        esc = escNum
        return hdr
    }
}

@inline(__always)
private func ptrTokenToIdx(_ token: UnsafePointer<UInt8>, _ len: Int, _ idx: inout UInt) -> Bool {
    var cur = token
    let end = cur + len
    var num: UInt = 0
    let safeDig = MemoryLayout<UInt>.size == 8 ? 19 : 9
    if _slowPath(len == 0 || UInt(bitPattern: len) > UInt(bitPattern: safeDig)) { return false }
    if cur.pointee == 0x30 {
        if _slowPath(UInt(bitPattern: len) > 1) { return false }
        idx = 0
        return true
    }
    if cur.pointee == 0x2D {
        if _slowPath(UInt(bitPattern: len) > 1) { return false }
        idx = UInt.max
        return true
    }
    while cur < end {
        let add = UInt(truncatingIfNeeded: cur.pointee) &- 0x30
        if add > 9 { break }
        num = num &* 10 &+ add
        cur += 1
    }
    if _slowPath(num == 0 || cur < end) { return false }
    idx = num
    return true
}

@inline(__always)
private func ptrBytesEq(_ lhs: UnsafePointer<UInt8>, _ rhs: UnsafePointer<UInt8>, _ len: Int) -> Bool {
    let a = UnsafeRawPointer(lhs)
    let b = UnsafeRawPointer(rhs)
    if len >= 8 {
        let last = len &- 8
        var ofs = 0
        while ofs < last {
            if load64(a + ofs) != load64(b + ofs) { return false }
            ofs &+= 8
        }
        return load64(a + last) == load64(b + last)
    }
    if len >= 4 {
        return load32(a) == load32(b) && load32(a + (len &- 4)) == load32(b + (len &- 4))
    }
    if len >= 2 {
        return load16(a) == load16(b) && load16(a + (len &- 2)) == load16(b + (len &- 2))
    }
    return lhs.pointee == rhs.pointee
}

@inline(__always)
private func ptrTokenEq(
    _ keyLen: Int,
    _ keyStr: UnsafePointer<UInt8>?,
    _ token: UnsafePointer<UInt8>,
    _ len: Int,
    _ esc: Int
) -> Bool {
    if keyLen != len { return false }
    if _fastPath(esc == 0) {
        if len == 0 { return true }
        return ptrBytesEq(keyStr.unsafelyUnwrapped, token, len)
    } else {
        var str = keyStr.unsafelyUnwrapped
        var token = token
        var len = len
        while len > 0 {
            len &-= 1
            if token.pointee == 0x7E {
                token += 1
                if str.pointee != (token.pointee == 0x30 ? 0x7E : 0x2F) { return false }
            } else {
                if str.pointee != token.pointee { return false }
            }
            token += 1
            str += 1
        }
        return true
    }
}

@inline(__always)
private func ptrArrStep(_ val: ValPtr) -> ValPtr {
    let ofs = Int(truncatingIfNeeded: val.pointee.uni)
    let step = val.isContainer ? ofs : MemoryLayout<RawValue>.stride
    return UnsafeMutableRawPointer(val).advanced(by: step).assumingMemoryBound(to: RawValue.self)
}

@inline(never) @_optimize(size)
private func ptrArrWalkShort(_ first: ValPtr, _ idx: UInt) -> ValPtr {
    var val = first
    var idx = idx
    while idx > 0 {
        idx &-= 1
        val = ptrArrStep(val)
    }
    return val
}

@inline(never)
private func ptrArrWalkLong(_ first: ValPtr, _ idx: UInt) -> ValPtr {
    var val = first
    var idx = idx
    while idx > 0 {
        idx &-= 1
        val = ptrArrStep(val)
    }
    return val
}

@inline(__always)
private func ptrArrGet(_ arr: ValPtr, _ token: UnsafePointer<UInt8>, _ len: Int, _ esc: Int) -> ValPtr? {
    let val = arr.first
    let num = UInt(bitPattern: arr.len)
    var idx: UInt = 0
    if _slowPath(num == 0) { return nil }
    if _slowPath(!ptrTokenToIdx(token, len, &idx)) { return nil }
    if _slowPath(idx >= num) { return nil }
    if arr.isFlatArray {
        return val + Int(bitPattern: idx)
    } else if idx == 0 {
        return val
    } else if idx < 8 {
        return ptrArrWalkShort(val, idx)
    } else {
        // The walk is a chain of dependent loads. Unrolled, each load takes its address straight
        // from the previous one, which saves a cycle per element on long arrays; size-optimized,
        // the loop stays a few instructions with no remainder handling, which wins on short ones.
        return ptrArrWalkLong(val, idx)
    }
}

@inline(__always)
private func ptrObjGet(_ obj: ValPtr, _ token: UnsafePointer<UInt8>, _ len: Int, _ esc: Int) -> ValPtr? {
    var key = obj.first
    var num = obj.len
    if _slowPath(num == 0) { return nil }
    while true {
        let val = key + 1
        if _slowPath(key.len == len) {
            if ptrTokenEq(len, key.str, token, len, esc) { return val }
        }
        num &-= 1
        if num == 0 { return nil }
        if val.isContainer {
            key = UnsafeMutableRawPointer(val)
                .advanced(by: Int(truncatingIfNeeded: val.pointee.uni))
                .assumingMemoryBound(to: RawValue.self)
        } else {
            key = val + 1
        }
    }
}

@inline(__always)
private func ptrMutWalk(_ from: MutValPtr, _ count: UInt) -> MutValPtr {
    // A plain `val = val.next` walk is bound by load latency. Array elements are usually laid out
    // back to back, so this guesses each next node by address and only checks the guess against
    // the link, which lets the loads overlap. The first wrong guess falls back to the plain walk.
    var val = from
    var num = count
    while num >= 4 {
        if _slowPath(val.next != val + 1) { break }
        if _slowPath((val + 1).next != val + 2) { break }
        if _slowPath((val + 2).next != val + 3) { break }
        if _slowPath((val + 3).next != val + 4) { break }
        val += 4
        num &-= 4
    }
    if num >= 8 {
        // Elements that are not single values, as in an array of arrays, fail the guess above at
        // once. If they are all of one shape they are still a constant distance apart, so a long
        // walk takes the distance to the next element as the guess for all that follow.
        let step = Int(bitPattern: val.next) &- Int(bitPattern: val)
        while num > 0 {
            let guess = UnsafeMutableRawPointer(val).advanced(by: step).assumingMemoryBound(to: RawMutableValue.self)
            if _slowPath(val.next != guess) { break }
            val = guess
            num &-= 1
        }
    }
    while num > 0 {
        num &-= 1
        val = val.next
    }
    return val
}

@inline(__always)
private func ptrMutArrGet(
    _ arr: MutValPtr,
    _ token: UnsafePointer<UInt8>,
    _ len: Int,
    _ esc: Int,
    _ pre: inout MutValPtr?,
    _ last: inout Bool
) -> MutValPtr? {
    let tail = arr.child
    let num = UInt(bitPattern: arr.len)
    var idx: UInt = 0
    last = false
    pre = nil
    if _slowPath(num == 0) {
        if len == 1 && (token.pointee == 0x30 || token.pointee == 0x2D) { last = true }
        return nil
    }
    if _slowPath(!ptrTokenToIdx(token, len, &idx)) { return nil }
    last = idx == num || idx == UInt.max
    if _slowPath(idx >= num) { return nil }
    var val = tail.unsafelyUnwrapped
    if idx != 0 { val = ptrMutWalk(val.next, idx &- 1) }
    pre = val
    return val.pointee.next
}

@_transparent
private func ptrMutObjGet(
    _ obj: MutValPtr,
    _ token: UnsafePointer<UInt8>,
    _ len: Int,
    _ esc: Int,
    _ pre: inout MutValPtr?
) -> MutValPtr? {
    // This is `@_transparent` because `@inline(__always)` left it a function of its own that both
    // callers called, with six registers saved and restored for every token of a pointer.
    var num = obj.len
    pre = nil
    if _slowPath(num == 0) { return nil }
    var preKey = obj.child.unsafelyUnwrapped
    if num >= 64 {
        // Long objects are often regular, with every key the same distance after the previous one.
        // This takes the distance between the first two keys as a guess for all the others and
        // only checks each guess against the links, so that no load waits for the previous key's
        // and the walk is no longer bound by how fast one cache line after another arrives. The
        // first wrong guess falls back to the loops below.
        let first = preKey.next.next
        if ptrTokenEq(first.len, first.str, token, len, esc) {
            pre = preKey
            return first.pointee.next
        }
        let second = first.next.next
        if ptrTokenEq(second.len, second.str, token, len, esc) {
            pre = first
            return second.pointee.next
        }
        num &-= 2
        preKey = second
        let step = Int(bitPattern: second) &- Int(bitPattern: first)
        while num > 0 {
            let key = UnsafeMutableRawPointer(preKey).advanced(by: step).assumingMemoryBound(to: RawMutableValue.self)
            if _slowPath(preKey.next.next != key) { break }
            if ptrTokenEq(key.len, key.str, token, len, esc) {
                pre = preKey
                return key.pointee.next
            }
            num &-= 1
            preKey = key
        }
    }
    // Same idea as `ptrMutWalk`: a key's value usually sits right after it, so the value's address
    // is guessed and checked instead of followed, which halves the dependent loads per key.
    while num > 0 {
        if _slowPath(preKey.next != preKey + 1) { break }
        let key = (preKey + 1).next
        if ptrTokenEq(key.len, key.str, token, len, esc) {
            pre = preKey
            return key.pointee.next
        }
        num &-= 1
        preKey = key
    }
    while num > 0 {
        let key = preKey.next.next
        if ptrTokenEq(key.len, key.str, token, len, esc) {
            pre = preKey
            return key.pointee.next
        }
        num &-= 1
        preKey = key
    }
    return nil
}

@inline(__always)
private func ptrNewKey(_ token: UnsafePointer<UInt8>, _ len: Int, _ esc: Int, _ doc: MutDocPtr) -> MutValPtr? {
    var src = token
    if _fastPath(esc == 0) {
        return mutStrncpy(doc, src, len)
    } else {
        let end = src + (len &+ esc)
        guard let str = mutStrAlc(doc, len &+ esc) else { return nil }
        var dst = str
        while src < end {
            if src.pointee != 0x7E {
                dst.pointee = src.pointee
            } else {
                src += 1
                dst.pointee = src.pointee == 0x30 ? 0x7E : 0x2F
            }
            src += 1
            dst += 1
        }
        dst.pointee = 0
        return mutStrn(doc, str, len)
    }
}

@inline(__always)
private func ptrReturnErr(_ err: UnsafeMutablePointer<RawPtrErr>?, _ code: UInt32, _ msg: PtrMsg, _ pos: Int) {
    if let err {
        err.pointee.code = code
        err.pointee.msg = msg
        err.pointee.pos = pos
    }
}

@usableFromInline
func unsafePtrGetx(
    _ val: ValPtr,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> ValPtr? {
    let hdr = ptr
    let end = ptr + ptrLen
    var ptr = ptr
    var val = val
    var len = 0
    var esc = 0

    while true {
        guard let token = ptrNextToken(&ptr, end, &len, &esc) else {
            ptrReturnErr(err, ptrErrSyntax, .syntax, ptr - hdr)
            return nil
        }
        let type = val.typeBits
        let next: ValPtr?
        if type == typeObj {
            next = ptrObjGet(val, token, len, esc)
        } else if type == typeArr {
            next = ptrArrGet(val, token, len, esc)
        } else {
            next = nil
        }
        guard let next else {
            ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
            return nil
        }
        val = next
        if ptr == end { return val }
    }
}

@usableFromInline
func unsafeMutPtrGetx(
    _ val: MutValPtr,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    let hdr = ptr
    let end = ptr + ptrLen
    var ptr = ptr
    var val = val
    var len = 0
    var esc = 0
    var pre: MutValPtr? = nil
    var idxIsLast = false

    while true {
        guard let token = ptrNextToken(&ptr, end, &len, &esc) else {
            ptrReturnErr(err, ptrErrSyntax, .syntax, ptr - hdr)
            return nil
        }
        let ctn = val
        let type = val.typeBits
        let next: MutValPtr?
        if type == typeObj {
            next = ptrMutObjGet(val, token, len, esc, &pre)
        } else if type == typeArr {
            next = ptrMutArrGet(val, token, len, esc, &pre, &idxIsLast)
        } else {
            next = nil
        }
        if let ctx, ptr == end {
            if type == typeObj || (type == typeArr && (next != nil || idxIsLast)) {
                ctx.pointee.ctn = ctn
                ctx.pointee.pre = pre
            }
        }
        guard let next else {
            ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
            return nil
        }
        val = next
        if ptr == end { return val }
    }
}

@usableFromInline
func mutPtrPutx(
    _ val: MutValPtr,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ newVal: MutValPtr,
    _ doc: MutDocPtr,
    _ createParent: Bool,
    _ insertNew: Bool,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> Bool {
    let hdr = ptr
    let end = ptr + ptrLen
    var ptr = ptr
    var token: UnsafePointer<UInt8>
    var tokenLen = 0
    var esc = 0
    var ctn: MutValPtr
    var val: MutValPtr? = val
    var pre: MutValPtr? = nil
    var sepCtn: MutValPtr? = nil
    var sepKey: MutValPtr? = nil
    var sepVal: MutValPtr? = nil
    var ctnType: UInt8
    var idxIsLast = false

    while true {
        guard let t = ptrNextToken(&ptr, end, &tokenLen, &esc) else {
            ptrReturnErr(err, ptrErrSyntax, .syntax, ptr - hdr)
            return false
        }
        token = t
        ctn = val.unsafelyUnwrapped
        ctnType = ctn.typeBits
        if ctnType == typeObj {
            val = ptrMutObjGet(ctn, token, tokenLen, esc, &pre)
        } else if ctnType == typeArr {
            val = ptrMutArrGet(ctn, token, tokenLen, esc, &pre, &idxIsLast)
        } else {
            ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
            return false
        }
        if val == nil { break }
        if ptr == end { break }
    }

    if _slowPath(ptr != end) {
        if !createParent {
            ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
            return false
        }

        if ctnType == typeArr {
            if !idxIsLast || !insertNew {
                ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
                return false
            }
            guard let obj = mutObj(doc) else {
                ptrReturnErr(err, ptrErrMemoryAllocation, .createValue, 0)
                return false
            }

            sepCtn = ctn
            sepKey = nil
            sepVal = obj

            ctn = obj
            val = nil
            ctnType = typeObj
            guard let t = ptrNextToken(&ptr, end, &tokenLen, &esc) else {
                ptrReturnErr(err, ptrErrSyntax, .syntax, ptr - hdr)
                return false
            }
            token = t
        }

        while ptr != end {
            guard let key = ptrNewKey(token, tokenLen, esc, doc) else {
                ptrReturnErr(err, ptrErrMemoryAllocation, .createValue, 0)
                return false
            }
            guard let obj = mutObj(doc) else {
                ptrReturnErr(err, ptrErrMemoryAllocation, .createValue, 0)
                return false
            }

            if sepCtn == nil {
                sepCtn = ctn
                sepKey = key
                sepVal = obj
            } else {
                mutObjAdd(ctn, key, obj)
            }

            ctn = obj
            val = nil
            guard let t = ptrNextToken(&ptr, end, &tokenLen, &esc) else {
                ptrReturnErr(err, ptrErrSyntax, .syntax, ptr - hdr)
                return false
            }
            token = t
        }
    }

    let ctnLen = ctn.len
    if ctnType == typeObj {
        if let ctx { ctx.pointee.ctn = ctn }
        if val == nil || insertNew {
            guard let key = ptrNewKey(token, tokenLen, esc, doc) else {
                ptrReturnErr(err, ptrErrMemoryAllocation, .createValue, 0)
                return false
            }
            if let ctx { ctx.pointee.pre = ctnLen != 0 ? ctn.child : key }
            unsafeMutObjAdd(ctn, key, newVal, ctnLen)
        } else {
            let key = pre.unsafelyUnwrapped.next.next
            mutObjPut(ctn, key, newVal)
            if let ctx {
                if ctn.child.unsafelyUnwrapped.next.next == key {
                    pre = ctn.child
                }
                ctx.pointee.pre = pre
                ctx.pointee.old = val
            }
        }
    } else {
        if let ctx, val != nil || idxIsLast { ctx.pointee.ctn = ctn }
        if insertNew {
            if let val {
                pre.unsafelyUnwrapped.pointee.next = newVal
                newVal.pointee.next = val
                if let ctx { ctx.pointee.pre = pre }
                ctn.setLen(ctnLen &+ 1)
            } else if idxIsLast {
                if let ctx { ctx.pointee.pre = ctnLen != 0 ? ctn.child : newVal }
                mutArrAppend(ctn, newVal)
            } else {
                ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
                return false
            }
        } else {
            guard let val else {
                ptrReturnErr(err, ptrErrResolve, .resolve, token - hdr)
                return false
            }
            if UInt(bitPattern: ctnLen) > 1 {
                newVal.pointee.next = val.pointee.next
                pre.unsafelyUnwrapped.pointee.next = newVal
                if ctn.child == val { ctn.child = newVal }
            } else {
                newVal.pointee.next = newVal
                ctn.child = newVal
                pre = newVal
            }
            if let ctx {
                ctx.pointee.pre = pre
                ctx.pointee.old = val
            }
        }
    }

    if _slowPath(sepCtn != nil) {
        if sepKey != nil {
            mutObjAdd(sepCtn, sepKey, sepVal)
        } else {
            mutArrAppend(sepCtn, sepVal)
        }
    }
    return true
}

@usableFromInline
func unsafeMutPtrReplacex(
    _ val: MutValPtr,
    _ ptr: UnsafePointer<UInt8>,
    _ len: Int,
    _ newVal: MutValPtr,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    var cur = RawPtrCtx()
    if let ctx { cur = ctx.pointee }
    let curVal = unsafeMutPtrGetx(val, ptr, len, &cur, err)
    if let curVal {
        if mutIsObj(cur.ctn) {
            let ctn = cur.ctn.unsafelyUnwrapped
            let key = cur.pre.unsafelyUnwrapped.next.next
            mutObjPut(ctn, key, newVal)
            if ctn.child.unsafelyUnwrapped.next.next == key {
                cur.pre = ctn.child
            }
        } else {
            _ = ptrCtxReplace(&cur, newVal)
        }
        cur.old = curVal
    }
    if let ctx { ctx.pointee = cur }
    return curVal
}

@usableFromInline
func unsafeMutPtrRemovex(
    _ val: MutValPtr,
    _ ptr: UnsafePointer<UInt8>,
    _ len: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    var cur = RawPtrCtx()
    if let ctx { cur = ctx.pointee }
    let curVal = unsafeMutPtrGetx(val, ptr, len, &cur, err)
    if let curVal {
        if mutIsObj(cur.ctn) {
            let key = cur.pre.unsafelyUnwrapped.next.next
            mutObjPut(cur.ctn, key, nil)
        } else {
            _ = ptrCtxRemove(&cur)
        }
        cur.pre = nil
        cur.old = curVal
    }
    if let ctx { ctx.pointee = cur }
    return curVal
}

@inlinable @inline(__always)
func ptrSetErr(_ err: UnsafeMutablePointer<RawPtrErr>?, _ code: UInt32, _ msg: PtrMsg) {
    if let err { err.pointee = RawPtrErr(code: code, msg: msg, pos: 0) }
}

@inlinable @inline(__always)
func docPtrGet(_ doc: DocPtr?, _ ptr: UnsafePointer<UInt8>?) -> ValPtr? {
    guard let ptr else { return nil }
    return docPtrGetn(doc, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func docPtrGetn(_ doc: DocPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> ValPtr? {
    docPtrGetx(doc, ptr, len, nil)
}

@inlinable @inline(__always)
func docPtrGetx(
    _ doc: DocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> ValPtr? {
    ptrSetErr(err, 0, .none)
    guard let doc, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    guard let root = doc.pointee.root else {
        ptrSetErr(err, 4, .nullRoot)
        return nil
    }
    if _slowPath(len == 0) {
        return root
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafePtrGetx(root, ptr, len, err)
}

@inlinable @inline(__always)
func ptrGet(_ val: ValPtr?, _ ptr: UnsafePointer<UInt8>?) -> ValPtr? {
    guard let ptr else { return nil }
    return ptrGetn(val, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func ptrGetn(_ val: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> ValPtr? {
    ptrGetx(val, ptr, len, nil)
}

@inlinable @inline(__always)
func ptrGetx(
    _ val: ValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> ValPtr? {
    ptrSetErr(err, 0, .none)
    guard let val, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    if _slowPath(len == 0) {
        return val
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafePtrGetx(val, ptr, len, err)
}

@inlinable @inline(__always)
func mutDocPtrGet(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutDocPtrGetn(doc, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func mutDocPtrGetn(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutDocPtrGetx(doc, ptr, len, nil, nil)
}

@inlinable @inline(__always)
func mutDocPtrGetx(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let doc, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    guard let root = doc.pointee.root else {
        ptrSetErr(err, 4, .nullRoot)
        return nil
    }
    if _slowPath(len == 0) {
        return root
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrGetx(root, ptr, len, ctx, err)
}

@inlinable @inline(__always)
func mutPtrGet(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutPtrGetn(val, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func mutPtrGetn(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutPtrGetx(val, ptr, len, nil, nil)
}

@inlinable @inline(__always)
func mutPtrGetx(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let val, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    if _slowPath(len == 0) {
        return val
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrGetx(val, ptr, len, ctx, err)
}

@inlinable @inline(__always)
func mutDocPtrAdd(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?) -> Bool {
    guard let ptr else { return false }
    return mutDocPtrAddn(doc, ptr, cStringLength(ptr), newVal)
}

@inlinable @inline(__always)
func mutDocPtrAddn(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int, _ newVal: MutValPtr?) -> Bool {
    mutDocPtrAddx(doc, ptr, len, newVal, true, nil, nil)
}

@inlinable @inline(__always)
func mutDocPtrAddx(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ createParent: Bool,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> Bool {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let doc, let ptr, let newVal else {
        ptrSetErr(err, 1, .parameterNull)
        return false
    }
    if _slowPath(len == 0) {
        if doc.pointee.root != nil {
            ptrSetErr(err, 5, .setDocRoot)
            return false
        } else {
            doc.pointee.root = newVal
            return true
        }
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return false
    }
    if _slowPath(doc.pointee.root == nil && !createParent) {
        ptrSetErr(err, 4, .nullRoot)
        return false
    }
    guard let docRoot = doc.pointee.root else {
        guard let root = mutObj(doc) else {
            ptrSetErr(err, 6, .createValue)
            return false
        }
        if mutPtrPutx(root, ptr, len, newVal, doc, createParent, true, ctx, err) {
            doc.pointee.root = root
            return true
        }
        return false
    }
    return mutPtrPutx(docRoot, ptr, len, newVal, doc, createParent, true, ctx, err)
}

@inlinable @inline(__always)
func mutPtrAdd(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?, _ doc: MutDocPtr?) -> Bool {
    guard let ptr else { return false }
    return mutPtrAddn(val, ptr, cStringLength(ptr), newVal, doc)
}

@inlinable @inline(__always)
func mutPtrAddn(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ doc: MutDocPtr?
) -> Bool {
    mutPtrAddx(val, ptr, len, newVal, doc, true, nil, nil)
}

@inlinable @inline(__always)
func mutPtrAddx(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ doc: MutDocPtr?,
    _ createParent: Bool,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> Bool {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let val, let ptr, let newVal, let doc else {
        ptrSetErr(err, 1, .parameterNull)
        return false
    }
    if _slowPath(len == 0) {
        ptrSetErr(err, 5, .setRoot)
        return false
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return false
    }
    return mutPtrPutx(val, ptr, len, newVal, doc, createParent, true, ctx, err)
}

@inlinable @inline(__always)
func mutDocPtrSet(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?) -> Bool {
    guard let ptr else { return false }
    return mutDocPtrSetn(doc, ptr, cStringLength(ptr), newVal)
}

@inlinable @inline(__always)
func mutDocPtrSetn(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int, _ newVal: MutValPtr?) -> Bool {
    mutDocPtrSetx(doc, ptr, len, newVal, true, nil, nil)
}

@inlinable @inline(__always)
func mutDocPtrSetx(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ createParent: Bool,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> Bool {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let doc, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return false
    }
    if _slowPath(len == 0) {
        if let ctx { ctx.pointee.old = doc.pointee.root }
        doc.pointee.root = newVal
        return true
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return false
    }
    guard let newVal else {
        guard let root = doc.pointee.root else {
            ptrSetErr(err, 3, .resolve)
            return false
        }
        return unsafeMutPtrRemovex(root, ptr, len, ctx, err) != nil
    }
    if _slowPath(doc.pointee.root == nil && !createParent) {
        ptrSetErr(err, 4, .nullRoot)
        return false
    }
    guard let docRoot = doc.pointee.root else {
        guard let root = mutObj(doc) else {
            ptrSetErr(err, 6, .createValue)
            return false
        }
        if mutPtrPutx(root, ptr, len, newVal, doc, createParent, false, ctx, err) {
            doc.pointee.root = root
            return true
        }
        return false
    }
    return mutPtrPutx(docRoot, ptr, len, newVal, doc, createParent, false, ctx, err)
}

@inlinable @inline(__always)
func mutPtrSet(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?, _ doc: MutDocPtr?) -> Bool {
    guard let ptr else { return false }
    return mutPtrSetn(val, ptr, cStringLength(ptr), newVal, doc)
}

@inlinable @inline(__always)
func mutPtrSetn(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ doc: MutDocPtr?
) -> Bool {
    mutPtrSetx(val, ptr, len, newVal, doc, true, nil, nil)
}

@inlinable @inline(__always)
func mutPtrSetx(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ doc: MutDocPtr?,
    _ createParent: Bool,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> Bool {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let val, let ptr, let doc else {
        ptrSetErr(err, 1, .parameterNull)
        return false
    }
    if _slowPath(len == 0) {
        ptrSetErr(err, 5, .setRoot)
        return false
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return false
    }
    guard let newVal else {
        return unsafeMutPtrRemovex(val, ptr, len, ctx, err) != nil
    }
    return mutPtrPutx(val, ptr, len, newVal, doc, createParent, false, ctx, err)
}

@inlinable @inline(__always)
func mutDocPtrReplace(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutDocPtrReplacen(doc, ptr, cStringLength(ptr), newVal)
}

@inlinable @inline(__always)
func mutDocPtrReplacen(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?
) -> MutValPtr? {
    mutDocPtrReplacex(doc, ptr, len, newVal, nil, nil)
}

@inlinable @inline(__always)
func mutDocPtrReplacex(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let doc, let ptr, let newVal else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    if _slowPath(len == 0) {
        guard let root = doc.pointee.root else {
            ptrSetErr(err, 3, .resolve)
            return nil
        }
        if let ctx { ctx.pointee.old = root }
        doc.pointee.root = newVal
        return root
    }
    guard let root = doc.pointee.root else {
        ptrSetErr(err, 4, .nullRoot)
        return nil
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrReplacex(root, ptr, len, newVal, ctx, err)
}

@inlinable @inline(__always)
func mutPtrReplace(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?, _ newVal: MutValPtr?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutPtrReplacen(val, ptr, cStringLength(ptr), newVal)
}

@inlinable @inline(__always)
func mutPtrReplacen(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?
) -> MutValPtr? {
    mutPtrReplacex(val, ptr, len, newVal, nil, nil)
}

@inlinable @inline(__always)
func mutPtrReplacex(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: MutValPtr?,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let val, let ptr, let newVal else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    if _slowPath(len == 0) {
        ptrSetErr(err, 5, .setRoot)
        return nil
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrReplacex(val, ptr, len, newVal, ctx, err)
}

@inlinable @inline(__always)
func mutDocPtrRemove(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutDocPtrRemoven(doc, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func mutDocPtrRemoven(_ doc: MutDocPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutDocPtrRemovex(doc, ptr, len, nil, nil)
}

@inlinable @inline(__always)
func mutDocPtrRemovex(
    _ doc: MutDocPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let doc, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    guard let root = doc.pointee.root else {
        ptrSetErr(err, 4, .nullRoot)
        return nil
    }
    if _slowPath(len == 0) {
        if let ctx { ctx.pointee.old = root }
        doc.pointee.root = nil
        return root
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrRemovex(root, ptr, len, ctx, err)
}

@inlinable @inline(__always)
func mutPtrRemove(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let ptr else { return nil }
    return mutPtrRemoven(val, ptr, cStringLength(ptr))
}

@inlinable @inline(__always)
func mutPtrRemoven(_ val: MutValPtr?, _ ptr: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutPtrRemovex(val, ptr, len, nil, nil)
}

@inlinable @inline(__always)
func mutPtrRemovex(
    _ val: MutValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutablePointer<RawPtrCtx>?,
    _ err: UnsafeMutablePointer<RawPtrErr>?
) -> MutValPtr? {
    ptrSetErr(err, 0, .none)
    if let ctx { ctx.pointee = RawPtrCtx() }
    guard let val, let ptr else {
        ptrSetErr(err, 1, .parameterNull)
        return nil
    }
    if _slowPath(len == 0) {
        ptrSetErr(err, 5, .setRoot)
        return nil
    }
    if _slowPath(ptr.pointee != 0x2F) {
        ptrSetErr(err, 2, .noPrefix)
        return nil
    }
    return unsafeMutPtrRemovex(val, ptr, len, ctx, err)
}

@inlinable @inline(__always)
func ptrCtxAppend(_ ctx: UnsafeMutablePointer<RawPtrCtx>?, _ key: MutValPtr?, _ val: MutValPtr?) -> Bool {
    guard let ctx, let ctn = ctx.pointee.ctn, let val else { return false }
    if ctn.isObj {
        guard let key else { return false }
        key.pointee.next = val
        if ctn.len == 0 {
            val.pointee.next = key
            ctn.child = key
            ctx.pointee.pre = key
        } else if let preKey = ctx.pointee.pre {
            let curKey = preKey.next.next
            let curVal = curKey.next
            val.pointee.next = curVal.pointee.next
            curVal.pointee.next = key
            if ctn.child == curKey { ctn.child = key }
            ctx.pointee.pre = curKey
        } else {
            let preKey = ctn.child.unsafelyUnwrapped
            let preVal = preKey.next
            val.pointee.next = preVal.pointee.next
            preVal.pointee.next = key
            ctn.child = key
            ctx.pointee.pre = preKey
        }
    } else {
        if ctn.len == 0 {
            val.pointee.next = val
            ctn.child = val
            ctx.pointee.pre = val
        } else if let preVal = ctx.pointee.pre {
            let curVal = preVal.next
            val.pointee.next = curVal.pointee.next
            curVal.pointee.next = val
            if ctn.child == curVal { ctn.child = val }
            ctx.pointee.pre = curVal
        } else {
            let preVal = ctn.child.unsafelyUnwrapped
            val.pointee.next = preVal.pointee.next
            preVal.pointee.next = val
            ctn.child = val
            ctx.pointee.pre = preVal
        }
    }
    ctn.incLen()
    return true
}

@inlinable @inline(__always)
func ptrCtxReplace(_ ctx: UnsafeMutablePointer<RawPtrCtx>?, _ val: MutValPtr?) -> Bool {
    guard let ctx, let ctn = ctx.pointee.ctn, let pre = ctx.pointee.pre, let val else { return false }
    if ctn.isObj {
        let preVal = pre.next
        let curKey = preVal.next
        let curVal = curKey.next
        curKey.pointee.next = val
        val.pointee.next = curVal.pointee.next
        ctx.pointee.old = curVal
    } else {
        let curVal = pre.next
        if pre != curVal {
            val.pointee.next = curVal.pointee.next
            pre.pointee.next = val
            if ctn.child == curVal { ctn.child = val }
        } else {
            val.pointee.next = val
            ctn.child = val
            ctx.pointee.pre = val
        }
        ctx.pointee.old = curVal
    }
    return true
}

@inlinable @inline(__always)
func ptrCtxRemove(_ ctx: UnsafeMutablePointer<RawPtrCtx>?) -> Bool {
    guard let ctx, let ctn = ctx.pointee.ctn, let pre = ctx.pointee.pre else { return false }
    if ctn.isObj {
        let preVal = pre.next
        let curKey = preVal.next
        let curVal = curKey.next
        preVal.pointee.next = curVal.pointee.next
        if ctn.child == curKey { ctn.child = pre }
        ctx.pointee.pre = nil
        ctx.pointee.old = curVal
    } else {
        let curVal = pre.next
        pre.pointee.next = curVal.pointee.next
        if ctn.child == curVal { ctn.child = pre }
        ctx.pointee.pre = nil
        ctx.pointee.old = curVal
    }
    let len = ctn.len &- 1
    if len == 0 { ctn.child = nil }
    ctn.setLen(len)
    return true
}

@inlinable @inline(__always)
func ptrGetBool(_ root: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ value: UnsafeMutablePointer<Bool>?) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val, val.typeBits == 3 {
        value.pointee = val.subtypeBits != 0
        return true
    }
    return false
}

@inlinable @inline(__always)
func ptrGetUInt(_ root: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ value: UnsafeMutablePointer<UInt64>?) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val {
        let ret = val.u64
        if val.tagBits == 4 || (val.tagBits == 12 && ret >> 63 == 0) {
            value.pointee = ret
            return true
        }
    }
    return false
}

@inlinable @inline(__always)
func ptrGetSInt(_ root: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ value: UnsafeMutablePointer<Int64>?) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val {
        let ret = val.i64
        if val.tagBits == 12 || (val.tagBits == 4 && ret >= 0) {
            value.pointee = ret
            return true
        }
    }
    return false
}

@inlinable @inline(__always)
func ptrGetReal(_ root: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ value: UnsafeMutablePointer<Double>?) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val, val.tagBits == 20 {
        value.pointee = val.f64
        return true
    }
    return false
}

@inlinable @inline(__always)
func ptrGetNum(_ root: ValPtr?, _ ptr: UnsafePointer<UInt8>?, _ value: UnsafeMutablePointer<Double>?) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val, val.typeBits == 4 {
        let tag = val.tagBits
        if tag == 20 {
            value.pointee = val.f64
        } else if tag == 12 {
            value.pointee = Double(val.i64)
        } else if tag == 4 {
            value.pointee = Double(val.u64)
        } else {
            value.pointee = 0.0
        }
        return true
    }
    return false
}

@inlinable @inline(__always)
func ptrGetStr(
    _ root: ValPtr?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<UnsafePointer<UInt8>?>?
) -> Bool {
    let val = ptrGet(root, ptr)
    if let value, let val, val.typeBits == 5 {
        value.pointee = val.str
        return true
    }
    return false
}
