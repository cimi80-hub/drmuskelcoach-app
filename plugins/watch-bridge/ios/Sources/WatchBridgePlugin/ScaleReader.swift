import CoreBluetooth
import Foundation

/// Verbindung zu Körperwaagen per Bluetooth. Kennt selbst keine Marke: Funkpakete und Rohdaten gehen als Ereignis an die
/// Web-App (index.html, WG_FAM), dort wird die Waage erkannt und ausgewertet. So brauchen neue Waagen keine neue App-Version.
/// Der Bluetooth-Zugriff wird erst beim ersten start() angefragt. Alles auf dem Haupt-Thread aufrufen.
final class ScaleReader: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private var central: CBCentralManager?
    private var scale: CBPeripheral?
    private var seen: [String: CBPeripheral] = [:], lastAd: [String: String] = [:]
    private var active = false, wanted: Set<CBUUID> = [], open = 0, services = 0, ready = false, timeout: DispatchWorkItem?
    var emit: ([String: Any]) -> Void = { _ in }

    func start() {
        active = true
        lastAd = [:]
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) } else { scan() }
    }

    func stop() {
        active = false
        timeout?.cancel()
        seen = [:]
        lastAd = [:]
        let s = scale
        scale = nil
        guard let c = central, c.state == .poweredOn else { return }
        c.stopScan()
        if let s { c.cancelPeripheralConnection(s) }
    }

    /// Mit einem gefundenen Gerät verbinden und die genannten Kennungen (16 Bit, z. B. „FFF4“) mithören
    func connect(id: String, notify: [String]) -> Bool {
        guard active, scale == nil, let c = central, c.state == .poweredOn, let p = seen[id] else { return false }
        c.stopScan()
        scale = p
        p.delegate = self
        wanted = Set(notify.filter { $0.range(of: "^[0-9A-Fa-f]{4}$", options: .regularExpression) != nil }.map { CBUUID(string: $0) })
        open = 0; services = 0; ready = false
        emit(["state": "found"])
        c.connect(p)
        let t = DispatchWorkItem { [weak self] in
            guard let self, self.scale === p, !self.ready else { return }
            c.cancelPeripheralConnection(p)
            self.drop(p)
        }
        timeout = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: t)
        return true
    }

    func write(_ data: Data, to: String) -> Bool {
        guard let p = scale, ready, data.count <= 20,
              let ch = p.services?.flatMap({ $0.characteristics ?? [] }).first(where: { $0.uuid.uuidString == to.uppercased() }) else { return false }
        if ch.properties.contains(.write) { p.writeValue(data, for: ch, type: .withResponse) }
        else if ch.properties.contains(.writeWithoutResponse) { p.writeValue(data, for: ch, type: .withoutResponse) }
        else { return false }
        return true
    }

    private func scan() {
        guard active, scale == nil, let c = central else { return }
        switch c.state {
        // Manche Waagen senden das Gewicht nur im Funkpaket: deshalb auch Wiederholungen ansehen
        case .poweredOn: c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]); emit(["state": "scan"])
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
        ready = false
        emit(["state": "gone"])
        scan()
    }

    private func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state != .poweredOn { timeout?.cancel(); scale = nil; ready = false }
        scan()
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        guard active, scale == nil else { return }
        let id = p.identifier.uuidString
        let m = (ad[CBAdvertisementDataManufacturerDataKey] as? Data).map(hex) ?? ""
        let n = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        let s = ((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map { $0.uuidString }.sorted()
        var d: [String: String] = [:]
        for (k, v) in (ad[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]) ?? [:] { d[k.uuidString] = hex(v) }
        // Gleiche Pakete nur einmal weitergeben
        let key = [n, m, s.joined(separator: ","), d.sorted { $0.key < $1.key }.map { $0.key + $0.value }.joined()].joined(separator: "|")
        guard lastAd[id] != key else { return }
        lastAd[id] = key
        seen[id] = p
        emit(["ad": ["id": id, "n": n, "m": m, "s": s, "d": d] as [String: Any]])
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices(nil) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { drop(p) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { drop(p) }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === scale else { return }
        services = p.services?.count ?? 0
        for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard p === scale else { return }
        services -= 1
        guard services == 0 else { return }
        let hits = (p.services ?? []).flatMap { $0.characteristics ?? [] }
            .filter { wanted.contains($0.uuid) && !$0.properties.isDisjoint(with: [.notify, .indicate]) }
        open = hits.count
        for ch in hits { p.setNotifyValue(true, for: ch) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard p === scale, !ready else { return }
        open -= 1
        guard open <= 0, (p.services ?? []).contains(where: { ($0.characteristics ?? []).contains { $0.isNotifying } }) else { return }
        timeout?.cancel()
        ready = true
        emit(["state": "ready", "ch": (p.services ?? []).flatMap { $0.characteristics ?? [] }.map { $0.uuid.uuidString }])
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard p === scale, let v = ch.value else { return }
        emit(["hex": hex(v), "ch": ch.uuid.uuidString])
    }
}
