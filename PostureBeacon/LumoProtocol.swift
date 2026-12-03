import Foundation
import CoreBluetooth

enum LumoProtocolError: Error, LocalizedError {
    case badFrame, badCRC, invalidPayload(String), timeout(String), unsupportedCommand(String)
    var errorDescription: String? {
        switch self {
        case .badFrame: "Invalid Lumo frame"
        case .badCRC: "Lumo CRC mismatch"
        case .invalidPayload(let value): value
        case .timeout(let operation): "Timed out while waiting for \(operation)"
        case .unsupportedCommand(let command): "This Lumo Lift does not support \(command)"
        }
    }
}

enum LumoProtocol {
    static let service = CBUUID(string: "AF120101-31D4-48E8-A1F8-5C09C020AE42")
    static let serverControl = CBUUID(string: "AF120201-31D4-48E8-A1F8-5C09C020AE42")
    static let serverData = CBUUID(string: "AF120202-31D4-48E8-A1F8-5C09C020AE42")
    static let clientControl = CBUUID(string: "AF120203-31D4-48E8-A1F8-5C09C020AE42")
    static let clientData = CBUUID(string: "AF120204-31D4-48E8-A1F8-5C09C020AE42")

    static func crc16(_ data: Data) -> UInt16 {
        var crc: UInt16 = 0xffff
        for byte in data {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 { crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1 }
        }
        return crc
    }
    static func frame(type: UInt16, payload: Data = Data()) -> Data {
        var data = Data([0x5a,0x4f]); data.appendBE(type); data.appendBE(UInt16(payload.count)); data.append(payload); data.appendBE(crc16(data)); return data
    }
    static func property(_ id: UInt8) -> Data { frame(type: 1, payload: Data([id])) }
    static func setProperty(_ id: UInt8, _ value: UInt8) -> Data { frame(type: 2, payload: Data([id,value])) }
    static func command(_ name: String, _ args: [String] = []) throws -> Data {
        let value = args.isEmpty ? name : name + ":" + args.joined(separator: ",")
        let text = " {\"CMD\":\"\(value)\"}"
        guard text.count <= 100 else { throw LumoProtocolError.invalidPayload("Command exceeds 100 characters") }
        return frame(type: 0x8000, payload: Data(text.utf8) + Data([0]))
    }
    static func decodeFrame(_ frame: Data) throws -> (UInt16, Data) {
        guard frame.count >= 8, frame[0] == 0x5a, frame[1] == 0x4f else { throw LumoProtocolError.badFrame }
        guard crc16(frame) == 0 else { throw LumoProtocolError.badCRC }
        let type = frame.beUInt16(at: 2), length = Int(frame.beUInt16(at: 4))
        guard frame.count == 8 + length else { throw LumoProtocolError.badFrame }
        return (type, frame.subdata(in: 6..<(6+length)))
    }
    static func decodeDeviceInfo(_ payload: Data) throws -> DeviceInfo {
        guard payload.count >= 13, payload[0] == 1 else { throw LumoProtocolError.invalidPayload("Property 1 response is incomplete") }
        let revision = payload.beUInt32(at: 5)
        let capabilities = payload.beUInt32(at: 9)
        return DeviceInfo(major: Int(payload[1]), minor: Int(payload[2]), revision: revision, capabilities: capabilities)
    }
    static func decodeBattery(_ payload: Data) throws -> BatteryState {
        guard payload.count == 19, payload[0] == 23 else { throw LumoProtocolError.invalidPayload("Property 23 must contain 18 data bytes") }
        return BatteryState(voltage: Double(payload.half(at: 1)), hasUSBPower: payload[3] != 0, isCharging: payload[4] != 0,
                            chargeCurrent: Double(payload.half(at: 5)), systemCurrent: Double(payload.half(at: 7)),
                            reportedCharge: payload.doubleBE(at: 9), temperature: Double(payload.half(at: 17)))
    }
}

struct FrameStreamDecoder {
    private var buffer = Data()
    mutating func clear() { buffer.removeAll(keepingCapacity: true) }
    mutating func feed(_ incoming: Data) -> [(UInt16, Data)] {
        buffer.append(incoming); buffer = Data(buffer)
        var output: [(UInt16, Data)] = []; let magic = Data([0x5a,0x4f])
        while true {
            guard let range = buffer.range(of: magic) else { buffer = buffer.last == 0x5a ? Data([0x5a]) : Data(); return output }
            let prefixCount = buffer.distance(from: buffer.startIndex, to: range.lowerBound)
            if prefixCount > 0 { buffer = Data(buffer.dropFirst(prefixCount)) }
            guard buffer.count >= 6 else { return output }
            let payloadLength = Int(buffer.beUInt16(at: 4))
            if payloadLength > 500 { buffer = Data(buffer.dropFirst(1)); continue }
            let totalLength = 8 + payloadLength
            guard buffer.count >= totalLength else { return output }
            let raw = Data(buffer.prefix(totalLength)); buffer = Data(buffer.dropFirst(totalLength))
            if let decoded = try? LumoProtocol.decodeFrame(raw) { output.append(decoded) }
        }
    }
}

private extension Data {
    mutating func appendBE(_ value: UInt16) { append(UInt8(value >> 8)); append(UInt8(value & 255)) }
    func byte(at offset: Int) -> UInt8 { self[index(startIndex, offsetBy: offset)] }
    func beUInt16(at offset: Int) -> UInt16 { UInt16(byte(at: offset)) << 8 | UInt16(byte(at: offset + 1)) }
    func beUInt32(at offset: Int) -> UInt32 { (0..<4).reduce(UInt32(0)) { ($0 << 8) | UInt32(byte(at: offset + $1)) } }
    func half(at offset: Int) -> Float {
        let bits = beUInt16(at: offset)

        let sign = UInt32(bits & 0x8000) << 16
        var exponent = UInt32((bits >> 10) & 0x1f)
        var fraction = UInt32(bits & 0x03ff)

        let floatBits: UInt32

        if exponent == 0 {
            if fraction == 0 {
                floatBits = sign
            } else {
                var shift: UInt32 = 0

                while (fraction & 0x0400) == 0 {
                    fraction <<= 1
                    shift += 1
                }

                fraction &= 0x03ff
                exponent = 113 - shift

                floatBits =
                    sign |
                    (exponent << 23) |
                    (fraction << 13)
            }
        } else if exponent == 31 {
            floatBits =
                sign |
                0x7f800000 |
                (fraction << 13)
        } else {
            exponent += 112

            floatBits =
                sign |
                (exponent << 23) |
                (fraction << 13)
        }

        return Float(bitPattern: floatBits)
    }
    func doubleBE(at offset: Int) -> Double { Double(bitPattern: (0..<8).reduce(UInt64(0)) { ($0 << 8) | UInt64(byte(at: offset + $1)) }) }
}
