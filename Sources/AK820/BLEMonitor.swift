import CoreBluetooth
import Foundation

/// Reads the keyboard's battery level over Bluetooth (standard Battery Service 0x180F).
final class BLEMonitor: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    /// (connected over Bluetooth, battery percent)
    var onUpdate: ((Bool, Int?) -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var timer: Timer?
    private let batteryService = CBUUID(string: "180F")
    private let batteryLevel = CBUUID(string: "2A19")

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        guard central.state == .poweredOn else { return }
        let found = central.retrieveConnectedPeripherals(withServices: [batteryService])
            .first { ($0.name ?? "").contains("AK820") }
        guard let p = found else {
            peripheral = nil
            onUpdate?(false, nil)
            return
        }
        if peripheral?.identifier != p.identifier || p.state != .connected {
            peripheral = p
            p.delegate = self
            onUpdate?(true, nil)
            central.connect(p, options: nil)
        } else if let c = p.services?.first(where: { $0.uuid == batteryService })?
                    .characteristics?.first(where: { $0.uuid == batteryLevel }) {
            p.readValue(for: c)
        }
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { refresh() } else { onUpdate?(false, nil) }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        p.discoverServices([batteryService])
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if p.identifier == peripheral?.identifier { peripheral = nil; onUpdate?(false, nil) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == batteryService }) else { return }
        p.discoverCharacteristics([batteryLevel], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let c = s.characteristics?.first(where: { $0.uuid == batteryLevel }) else { return }
        p.readValue(for: c)
        p.setNotifyValue(true, for: c)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == batteryLevel, let v = c.value?.first else { return }
        onUpdate?(true, Int(v))
    }
}
