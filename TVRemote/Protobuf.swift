import Foundation

/// Tiny protobuf encoder/decoder – just enough for the Android TV Remote v2 protocol,
/// so the project has no package dependencies.

struct ProtoWriter {
    private(set) var data = Data()

    mutating func varint(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            data.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        data.append(UInt8(v))
    }

    mutating func int(_ field: Int, _ value: Int) {
        varint(UInt64(field << 3))
        varint(UInt64(bitPattern: Int64(value)))
    }

    mutating func bytes(_ field: Int, _ value: Data) {
        varint(UInt64(field << 3 | 2))
        varint(UInt64(value.count))
        data.append(value)
    }

    mutating func string(_ field: Int, _ value: String) {
        bytes(field, Data(value.utf8))
    }

    mutating func message(_ field: Int, _ build: (inout ProtoWriter) -> Void) {
        var inner = ProtoWriter()
        build(&inner)
        bytes(field, inner.data)
    }

    static func build(_ build: (inout ProtoWriter) -> Void) -> Data {
        var w = ProtoWriter()
        build(&w)
        return w.data
    }
}

/// Reads a varint from `bytes` starting at `index`. Returns nil if the buffer ends first.
func readVarint(_ bytes: [UInt8], _ index: inout Int) -> UInt64? {
    var result: UInt64 = 0
    var shift: UInt64 = 0
    while index < bytes.count {
        let b = bytes[index]
        index += 1
        result |= UInt64(b & 0x7F) << shift
        if b & 0x80 == 0 { return result }
        shift += 7
        if shift > 63 { return nil }
    }
    return nil
}

struct ProtoMessage {
    enum Value {
        case varint(UInt64)
        case bytes(Data)
    }

    private(set) var fields: [Int: [Value]] = [:]

    init?(_ data: Data) {
        let b = [UInt8](data)
        var i = 0
        while i < b.count {
            guard let key = readVarint(b, &i) else { return nil }
            let field = Int(key >> 3)
            switch key & 7 {
            case 0:
                guard let v = readVarint(b, &i) else { return nil }
                fields[field, default: []].append(.varint(v))
            case 1:
                guard i + 8 <= b.count else { return nil }
                i += 8
            case 2:
                guard let len = readVarint(b, &i), i + Int(len) <= b.count else { return nil }
                fields[field, default: []].append(.bytes(Data(b[i..<(i + Int(len))])))
                i += Int(len)
            case 5:
                guard i + 4 <= b.count else { return nil }
                i += 4
            default:
                return nil
            }
        }
    }

    func has(_ field: Int) -> Bool { fields[field] != nil }

    func int(_ field: Int) -> Int? {
        if case .varint(let v)? = fields[field]?.last { return Int(truncatingIfNeeded: v) }
        return nil
    }

    func bytes(_ field: Int) -> Data? {
        if case .bytes(let d)? = fields[field]?.last { return d }
        return nil
    }

    func message(_ field: Int) -> ProtoMessage? {
        guard let d = bytes(field) else { return nil }
        return ProtoMessage(d)
    }
}
