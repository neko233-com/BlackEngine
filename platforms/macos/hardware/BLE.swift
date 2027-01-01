import Foundation
import CoreBluetooth

// One explicit discovery window or one user-selected CoreBluetooth UUID.
// Reconnect always re-discovers GATT services, never reusing characteristic handles.
final class BLEDevice: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let service = CBUUID(string:"b1ac0001-4f57-4e47-8000-6e656b6f3233")
    private let input = CBUUID(string:"b1ac0002-4f57-4e47-8000-6e656b6f3233")
    private let output = CBUUID(string:"b1ac0003-4f57-4e47-8000-6e656b6f3233")
    private let target: UUID?
    private let wire: Wire?
    private var central: CBCentralManager!
    private var device: CBPeripheral?
    private var rx: CBCharacteristic?
    private var tx: CBCharacteristic?
    private var listening = false
    private var waiting = false
    private var pending = PendingPulse()
    private var seen = Set<UUID>()

    init(wire: Wire?, target: UUID?) {
        self.wire = wire
        self.target = target
        super.init()
        central = CBCentralManager(delegate:self,queue:.main,options:[CBCentralManagerOptionShowPowerAlertKey:false])
        if target == nil { DispatchQueue.main.asyncAfter(deadline:.now()+10) { self.central.stopScan(); exit(0) } }
    }

    private func clear() {
        wire?.detach()
        device?.delegate = nil
        device = nil
        rx = nil
        tx = nil
        listening = false
        waiting = false
        pending = PendingPulse()
    }

    func centralManagerDidUpdateState(_ manager: CBCentralManager) {
        if manager.state == .poweredOn {
            manager.scanForPeripherals(withServices:[service])
        } else {
            clear()
            if manager.state == .unauthorized || manager.state == .unsupported {
                fail("Bluetooth permission denied or BLE unavailable")
            }
            if manager.state == .poweredOff { log("Bluetooth is off") }
        }
    }

    func centralManager(_ manager: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String:Any], rssi: NSNumber) {
        guard let target else {
            if seen.insert(p.identifier).inserted { print(p.identifier.uuidString) }
            return
        }
        guard device == nil, p.identifier == target else { return }
        manager.stopScan()
        device = p
        p.delegate = self
        manager.connect(p)
    }

    func centralManager(_ manager: CBCentralManager, didConnect p: CBPeripheral) {
        if device === p { p.discoverServices([service]) }
    }

    private func retry(_ p: CBPeripheral) {
        guard p === device else { return }
        clear()
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in
            guard let self, self.device == nil, self.central.state == .poweredOn else { return }
            self.central.scanForPeripherals(withServices:[self.service])
        }
    }

    func centralManager(_ manager: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { retry(p) }
    func centralManager(_ manager: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { retry(p) }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === device else { return }
        guard error == nil, let s = p.services?.first(where:{$0.uuid == service}) else {
            central.cancelPeripheralConnection(p); return
        }
        p.discoverCharacteristics([input,output],for:s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard p === device, s.uuid == service else { return }
        guard error == nil, let inputChar = s.characteristics?.first(where:{$0.uuid == input}),
              !inputChar.properties.intersection([.notify,.indicate]).isEmpty else {
            central.cancelPeripheralConnection(p); return
        }
        rx = inputChar
        tx = s.characteristics?.first { $0.uuid == output && !$0.properties.intersection([.write,.writeWithoutResponse]).isEmpty }
        p.setNotifyValue(true,for:inputChar)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === device, c === rx else { return }
        guard error == nil, c.isNotifying else { central.cancelPeripheralConnection(p); return }
        if listening { return }
        listening = true
        wire?.attach("ble",rumble:tx == nil ? nil : { [weak self] pulse in self?.write(pulse) })
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === device, c === rx, listening, error == nil, let data = c.value, data.count == 5 else { return }
        wire?.report(Array(data))
    }

    private func write(_ pulse: Pulse) {
        guard let device, device.state == .connected, let tx else { return }
        if tx.properties.contains(.writeWithoutResponse) {
            guard device.canSendWriteWithoutResponse else { pending.replace(pulse); return }
            device.writeValue(Data(pulse.packet),for:tx,type:.withoutResponse)
        } else if !waiting {
            waiting = true
            device.writeValue(Data(pulse.packet),for:tx,type:.withResponse)
        } else { pending.replace(pulse) }
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) {
        if p === device, let pulse = pending.take() { write(pulse) }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === device, c === tx else { return }
        waiting = false
        if error != nil { pending = PendingPulse(); wire?.outputFailed(); return }
        if let pulse = pending.take() { write(pulse) }
    }

    func peripheral(_ p: CBPeripheral, didModifyServices invalidated: [CBService]) {
        if p === device && invalidated.contains(where: { $0.uuid == service }) {
            listening = false
            wire?.detach()
            central.cancelPeripheralConnection(p)
        }
    }
}
