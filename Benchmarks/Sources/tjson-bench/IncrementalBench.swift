import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func benchIncremental(
    _ name: String, _ bytes: [UInt8], chunk: Int, budget: Double, group: String,
    allocatorC: UnsafePointer<yyjson_alc>? = nil, allocator: JSONAllocator? = nil
) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let sptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!)
        let cptr = sptr.assumingMemoryBound(to: CChar.self)
        let (c, s) = race(
            budget: budget,
            {
                let state = yyjson_incr_new(cptr, len, 0, allocatorC)
                var err = yyjson_read_err()
                var readLen = 0
                var doc: UnsafeMutablePointer<yyjson_doc>?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = yyjson_incr_read(state, readLen, &err)
                } while doc == nil && err.code == YYJSON_READ_ERROR_MORE
                precondition(doc != nil)
                yyjson_doc_free(doc)
                yyjson_incr_free(state)
            },
            {
                let state = spiIncrNew(sptr, len, 0, allocator)
                var err = SPIReadError()
                var readLen = 0
                var doc: UnsafeJSONDocument?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = spiIncrRead(state, readLen, &err)
                } while doc == nil && err.code == 14
                precondition(doc != nil)
                doc!.free()
                spiIncrFree(state)
            }
        )
        line(group, name, len, c, s)
    }
}
