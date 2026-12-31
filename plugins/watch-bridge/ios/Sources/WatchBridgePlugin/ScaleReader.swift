import CoreBluetooth
import Foundation

/// Hört bei Renpho-Waagen mit dem Bluetooth-Dienst 0x1A10 (z. B. R-A012) direkt mit. Gibt nur die Rohdaten
/// weiter, ausgewertet werden sie in der Web-App (index.html, wgFrames). Der Bluetooth-Zugriff wird erst beim
/// ersten start() angefragt. Auf die Waage geschrieben wird höchstens die Anzeige-Einheit (Befehl 0x90).
final class ScaleReader: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let service = CBUUID(string: "1A10"), notify = CBUUID(string: "2A10"), command = CBUUID(string: "2A11")
    private var central: CBCentralManager?
    private var scale: CBPeripheral?
    private var active = false, models: [Int] = [], initFrame: Data?, timeout: DispatchWorkItem?
    var emit: ([String: Any]) -> Void = { _ in }

    /// Auf dem Haupt-Thread aufrufen
    func start(models: [Int], initFrame: Data?) {
        self.models = models
        // Nur 55 AA 90 00 04 [Einheit, 0, 0, 0] Prüfsumme zulassen – alles andere könnte die Waage verstellen
        if let f = initFrame.map({ [UInt8]($0) }), f.count == 10, Array(f[0..<5]) == [0x55, 0xAA, 0x90, 0, 4], f[6] == 0, f[7] == 0, f[8] == 0 { self.initFrame = Data(f) } else { self.initFrame = nil }
        active = true
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) } else { scan() }
    }

    func stop() {
        active = false
        timeout?.cancel()
        guard let c = central, c.state == .poweredOn else { scale = nil; return }
        c.stopScan()
        if let s = scale { c.cancelPeripheralConnection(s) }
        scale = nil
    }

    private func scan() {
        guard active, scale == nil, let c = central else { return }
        switch c.state {
        case .poweredOn: c.scanForPeripherals(withServices: nil); emit(["state": "scan"])
        case .unauthorized: emit(["state": "denied"])
        case .poweredOff: emit(["state": "off"])
        case .unsupported: emit(["state": "unsupported"])
        default: break
        }
    }

    private func drop(_ p: CBPeripheral) {
        guard p === scale else { return }
        timeout?.cancel()
        scale = nil
        emit(["state": "gone"])
        scan()
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state != .poweredOn { timeout?.cancel(); scale = nil }
        scan()
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        // Hersteller 0x1A10 (kleines Byte zuerst), dann 00 04 und die Modellnummer
        guard active, scale == nil, let d = (ad[CBAdvertisementDataManufacturerDataKey] as? Data).map({ [UInt8]($0) }), d.count >= 6,
              d[0] == 0x10, d[1] == 0x1A, d[2] == 0, d[3] == 4, models.contains(Int(d[4]) << 8 | Int(d[5])) else { return }
        c.stopScan()
        scale = p
        p.delegate = self
        emit(["state": "found"])
        c.connect(p)
        let t = DispatchWorkItem { [weak self] in
            guard let self, self.scale === p else { return }
            c.cancelPeripheralConnection(p)
            self.drop(p)
        }
        timeout = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: t)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([service]) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { drop(p) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { drop(p) }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == service }) else { return }
        p.discoverCharacteristics([notify, command], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let n = s.characteristics?.first(where: { $0.uuid == notify }) else { return }
        p.setNotifyValue(true, for: n)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard error == nil, ch.isNotifying else { return }
        timeout?.cancel()
        emit(["state": "ready"])
        if let f = initFrame, let w = ch.service?.characteristics?.first(where: { $0.uuid == command }) { p.writeValue(f, for: w, type: .withResponse) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard ch.uuid == notify, let v = ch.value else { return }
        emit(["hex": v.map { String(format: "%02x", $0) }.joined()])
    }
}
