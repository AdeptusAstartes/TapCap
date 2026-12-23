//
//  ProtobufFields.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// The fields of one protobuf message, in the order they were written. It reads the wire format
/// only, so whoever uses it has to know the message's field numbers. A message that's cut short
/// ends at its last whole field.
struct ProtobufFields: Sequence, IteratorProtocol {

    enum Value {
        case number(UInt64)
        case fixed32(UInt32)
        case fixed64(UInt64)

        // Text, raw bytes, or another message: the format doesn't say which.
        case bytes(Data)
    }

    struct Field {
        var id: Int
        var value: Value

        /// The value as a number, if it's a varint.
        var number: UInt64? {
            guard case .number(let number) = self.value else {
                return nil
            }

            return number
        }

        /// The value as a `float`.
        var float: Double? {
            guard case .fixed32(let bits) = self.value else {
                return nil
            }

            return Double(Float(bitPattern: bits))
        }

        /// The value as bytes.
        var data: Data? {
            guard case .bytes(let data) = self.value else {
                return nil
            }

            return data
        }

        /// The value as a message.
        var message: ProtobufFields? {
            return self.data.map { data in
                return ProtobufFields(data: data)
            }
        }
    }

    private let data: Data
    private var position: Data.Index

    init(data: Data) {
        self.data = data
        self.position = data.startIndex
    }

    mutating func next() -> Field? {
        guard let key = self.varint(), let value = self.value(wireType: key & 7) else {
            return nil
        }

        return Field(id: Int(key >> 3), value: value)
    }

    /// The messages in every field with this number.
    func messages(id: Int) -> [ProtobufFields] {
        return self.compactMap { field in
            return field.id == id ? field.message : nil
        }
    }

    private mutating func value(wireType: UInt64) -> Value? {
        switch wireType {
        case 0:
            return self.varint().map(Value.number)

        case 1:
            return self.littleEndian(count: 8).map(Value.fixed64)

        case 2:
            guard let count = self.varint(), let bytes = self.bytes(count: count) else {
                return nil
            }

            return .bytes(bytes)

        case 5:
            return self.littleEndian(count: 4).map { bits in
                return .fixed32(UInt32(bits))
            }

        default:
            return nil
        }
    }

    /// A number written seven bits to a byte, lowest first. Every byte but the last has its top bit set.
    private mutating func varint() -> UInt64? {
        var result: UInt64 = 0

        for shift in stride(from: 0, to: 70, by: 7) {
            guard self.position < self.data.endIndex else {
                return nil
            }

            let byte = self.data[self.position]
            self.position += 1
            result |= UInt64(byte & 0x7F) << UInt64(shift)

            if byte & 0x80 == 0 {
                return result
            }
        }

        return nil
    }

    private mutating func littleEndian(count: UInt64) -> UInt64? {
        return self.bytes(count: count)?.reversed().reduce(0) { result, byte in
            return result << 8 | UInt64(byte)
        }
    }

    private mutating func bytes(count: UInt64) -> Data? {
        guard count <= UInt64(self.data.endIndex - self.position) else {
            return nil
        }

        let start = self.position
        self.position += Int(count)
        return self.data[start..<self.position]
    }
}
