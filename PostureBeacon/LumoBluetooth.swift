import Foundation
import CoreBluetooth
import Combine

@MainActor
final class LumoBluetooth: NSObject, ObservableObject {
    @Published var devices: [DiscoveredLumo] = []
    @Published var connected = false
    @Published var status = "Bluetooth starting"
    var eventHandler: ((UInt16, Data) -> Void)?
    var ownerLookup: ((UUID) -> String?)?
    var knownIdentifierProvider: (() -> UUID?)?
    var knownAssociationProvider: ((UUID) -> KnownLumoAssociation?)?
    var connectionReadyHandler: ((UUID) -> Void)?
    private var readyNotifiedForPeripheralID: UUID?
    private var automaticReconnectAttempted = false
    @Published private(set) var connectedPeripheralID: UUID?
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var chars: [CBUUID:CBCharacteristic] = [:]
    private var responseControl: (id: UInt8, length: Int, crc: UInt16)?
    private var responseData = Data()
    private var ackWaiters: [UInt8:CheckedContinuation<Void,Error>] = [:]
    private var packets: AsyncStream<(UInt16,Data)>.Continuation?
    private lazy var packetStream = AsyncStream<(UInt16,Data)> { packets = $0 }
    private var streamDecoder = FrameStreamDecoder()
    private var identifier: UInt8 = 0
    private var scanRequested = false
    private let operationGate = LumoOperationGate()

    override init() { super.init(); central = CBCentralManager(delegate: self, queue: nil) }
    func scan() {
        devices = []
        scanRequested = true
        guard central.state == .poweredOn else {
            status = "Waiting for Bluetooth (state: \(stateName(central.state)))"
            return
        }
        beginScan()
    }

    private func beginScan() {
        scanRequested = false
        status = "Scanning for Lumo devices"
        central.stopScan()
        central.scanForPeripherals(withServices: [LumoProtocol.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    private func stateName(_ state: CBManagerState) -> String {
        switch state {
        case .unknown: return "unknown"
        case .resetting: return "resetting"
        case .unsupported: return "unsupported"
        case .unauthorized: return "unauthorized"
        case .poweredOff: return "powered off"
        case .poweredOn: return "ready"
        @unknown default: return "unrecognized"
        }
    }
    func connect(_ item: DiscoveredLumo) { connect(identifier:item.id) }
    func connect(identifier:UUID) {
        guard central.state == .poweredOn, let p=central.retrievePeripherals(withIdentifiers:[identifier]).first else { return }
        ensureKnownDeviceListed(identifier: identifier, peripheralName: p.name)
        readyNotifiedForPeripheralID = nil
        peripheral=p;p.delegate=self;status="Connecting to known Lumo Lift";central.connect(p)
    }
    private func ensureKnownDeviceListed(identifier:UUID, peripheralName:String?) {
        guard !devices.contains(where: { $0.id == identifier }) else { return }
        let cached = knownAssociationProvider?(identifier)
        devices.append(DiscoveredLumo(
            id: identifier,
            name: cached?.advertisedName ?? peripheralName ?? "LUMO",
            rssi: cached?.lastRSSI ?? -90,
            knownOwnerEmail: cached?.ownerEmail ?? ownerLookup?(identifier)
        ))
    }
    private func notifyConnectionReadyIfPossible(_ peripheral:CBPeripheral) {
        let required = [LumoProtocol.serverControl, LumoProtocol.serverData, LumoProtocol.clientControl, LumoProtocol.clientData]
        guard connected, required.allSatisfy({ chars[$0] != nil }), readyNotifiedForPeripheralID != peripheral.identifier else { return }
        readyNotifiedForPeripheralID = peripheral.identifier
        connectionReadyHandler?(peripheral.identifier)
    }
    func reconnectKnown(identifier:UUID?) -> Bool {
        guard let identifier, central.state == .poweredOn, !central.retrievePeripherals(withIdentifiers:[identifier]).isEmpty else { return false }
        connect(identifier:identifier);return true
    }
    func disconnect() { if let p=peripheral { central.cancelPeripheralConnection(p) } }

    func send(_ frame: Data) async throws {
        guard let p=peripheral, let sc=chars[LumoProtocol.serverControl], let sd=chars[LumoProtocol.serverData] else { throw LumoProtocolError.invalidPayload("Not connected") }
        identifier &+= 1; if identifier == 0 { identifier = 1 }; let id=identifier
        var control=Data([2,0,0,id]);control.appendLE(UInt16(frame.count));control.appendLE(LumoProtocol.crc16(frame));control.append(contentsOf:[0,0,0,0])
        try await withCheckedThrowingContinuation { (c:CheckedContinuation<Void,Error>) in ackWaiters[id]=c;p.writeValue(control,for:sc,type:.withoutResponse);for off in stride(from:0,to:frame.count,by:20){var chunk=frame.subdata(in:off..<min(off+20,frame.count));chunk.append(Data(repeating:0,count:20-chunk.count));p.writeValue(chunk,for:sd,type:.withResponse)} }
    }
    func queryProperty(_ id: UInt8) async throws -> Data {
        await operationGate.acquire()
        defer { Task { await operationGate.release() } }
        try await send(LumoProtocol.property(id))
        return try await awaitPacket(timeoutName: "property \(id)") { $0 == 1 && $1.first == id }.1
    }
    func query(_ name: String) async throws -> [String: Any] {
        await operationGate.acquire()
        defer { Task { await operationGate.release() } }
        try await activateUnlocked()
        try await send(LumoProtocol.command(name))
        let packet = try await awaitPacket(timeoutName: name) { type, payload in
            guard type == 0x8000, !payload.isEmpty else { return false }
            let jsonData = payload.last == 0 ? Data(payload.dropLast()) : payload
            guard let object = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return false }
            let typeName = object["type"] as? String
            return typeName == name || (typeName == "UNC" && (object["str"] as? String) == name)
        }
        let jsonData = packet.1.last == 0 ? Data(packet.1.dropLast()) : packet.1
        guard let object = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw LumoProtocolError.invalidPayload("Unexpected JSON response for \(name)")
        }
        if object["type"] as? String == "UNC" { throw LumoProtocolError.unsupportedCommand(name) }
        return object
    }
    func set(_ name:String,_ args:[String]=[]) async throws {
        await operationGate.acquire()
        defer { Task { await operationGate.release() } }
        try await activateUnlocked();try await send(LumoProtocol.command(name,args));try await Task.sleep(for:.milliseconds(350))
    }
    func activate() async throws {
        await operationGate.acquire()
        defer { Task { await operationGate.release() } }
        try await activateUnlocked()
    }
    private func activateUnlocked() async throws { try await send(LumoProtocol.setProperty(6,0x06));try await Task.sleep(for:.milliseconds(350)) }
    func restore() async {
        await operationGate.acquire()
        defer { Task { await operationGate.release() } }
        try? await send(LumoProtocol.setProperty(6,0x00))
    }
    private func awaitPacket(timeoutName:String,_ predicate:@escaping @Sendable (UInt16,Data)->Bool) async throws -> (UInt16,Data) {
        try await withThrowingTaskGroup(of:(UInt16,Data).self) { group in
            let stream = packetStream
            group.addTask { for await packet in stream { if predicate(packet.0,packet.1){ return packet } }; throw CancellationError() }
            group.addTask { try await Task.sleep(for:.seconds(6)); throw LumoProtocolError.timeout(timeoutName) }
            guard let result = try await group.next() else { throw CancellationError() }
            group.cancelAll();return result
        }
    }
}

extension LumoBluetooth: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in
            status = "Bluetooth \(stateName(state))"
            if state == .poweredOn {
                if scanRequested {
                    beginScan()
                } else if !automaticReconnectAttempted {
                    automaticReconnectAttempted = true
                    if !reconnectKnown(identifier: knownIdentifierProvider?()) {
                        status = "Bluetooth ready"
                    }
                }
            } else if state == .poweredOff || state == .resetting {
                automaticReconnectAttempted = false
            }
        }
    }
    nonisolated func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        Task { @MainActor in
            let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
            let item = DiscoveredLumo(id:p.identifier,name:advertisedName ?? p.name ?? "LUMO",rssi:rssi.intValue,knownOwnerEmail:ownerLookup?(p.identifier))
            if !devices.contains(where: { $0.id == item.id }) { devices.append(item) }
            status = "Found \(devices.count) Lumo device\(devices.count == 1 ? "" : "s")"
        }
    }
    nonisolated func centralManager(_ central:CBCentralManager,didConnect p:CBPeripheral){Task{@MainActor in ensureKnownDeviceListed(identifier:p.identifier,peripheralName:p.name);connected=true;connectedPeripheralID=p.identifier;status="Connected";p.discoverServices(nil)}}
    nonisolated func centralManager(_ central:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?){Task{@MainActor in connected=false;connectedPeripheralID=nil;readyNotifiedForPeripheralID=nil;status="Disconnected";chars.removeAll()}}
    nonisolated func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?){for s in p.services ?? []{p.discoverCharacteristics(nil,for:s)}}
    nonisolated func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor s:CBService,error:Error?){Task{@MainActor in for c in s.characteristics ?? []{chars[c.uuid]=c;if [LumoProtocol.serverControl,LumoProtocol.clientControl,LumoProtocol.clientData].contains(c.uuid){p.setNotifyValue(true,for:c)}};notifyConnectionReadyIfPossible(p)}}
    nonisolated func peripheral(_ p:CBPeripheral,didUpdateValueFor c:CBCharacteristic,error:Error?){guard let d=c.value else{return};Task{@MainActor in
        if c.uuid == LumoProtocol.serverControl,d.count>=4 { let id=d[3];ackWaiters.removeValue(forKey:id)?.resume() }
        else if c.uuid == LumoProtocol.clientControl,d.count>=12,d[0]==1 { responseControl=(d[3],Int(d.leUInt16(at:4)),d.leUInt16(at:6));responseData.removeAll() }
        else if c.uuid == LumoProtocol.clientData,let ctrl=responseControl { responseData.append(d);if responseData.count>=ctrl.length{let content=responseData.prefix(ctrl.length);responseControl=nil;if let cc=chars[LumoProtocol.clientControl]{p.writeValue(Data([1,0,1,ctrl.id,0,0,0,0,0,0,0,0]),for:cc,type:.withoutResponse)};for packet in streamDecoder.feed(Data(content)) {
                    packets?.yield(packet)
                    eventHandler?(packet.0, packet.1)
                }} }
    }}
}
private extension Data { mutating func appendLE(_ v:UInt16){append(UInt8(v&255));append(UInt8(v>>8))};func leUInt16(at i:Int)->UInt16{UInt16(self[i])|UInt16(self[i+1])<<8} }


private actor LumoOperationGate {
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func acquire() async { if !locked { locked = true; return }; await withCheckedContinuation { waiters.append($0) } }
    func release() { if waiters.isEmpty { locked = false } else { waiters.removeFirst().resume() } }
}
