import CoreBluetooth
import Combine
import UIKit

/// The phone is a Bluetooth LE peripheral with one service and one characteristic.
/// The game (a web page in Chrome or Edge, Web Bluetooth) connects and subscribes; every change of the buttons
/// is sent as 3 bytes: [player 1|2, button bits 0–7, button bits 8–15]. A copy goes out every 250 ms
/// too, so the game can tell a phone that went quiet and let go of its buttons.
/// The UUIDs and bit order must match web/phonepad.js.
enum Pad {
    static let service = CBUUID(string: "A5F0F001-6A1C-4E4B-9A55-AF0000000001")
    static let state = CBUUID(string: "A5F0F002-6A1C-4E4B-9A55-AF0000000001")
    /// Pairing by QR: the game shows phonepad://pair?c=1a2b&p=2. The phone then advertises this UUID with the
    /// code as its last 4 hex digits, so the game can ask Chrome for exactly this phone.
    static func coded(_ c: String) -> CBUUID { CBUUID(string: "A5F0F003-6A1C-4E4B-9A55-AF000000" + c.uppercased()) }
    static let buttons = ["left", "right", "up", "down", "x", "y", "a", "b", "c", "z", "l", "r", "start", "select"]
}

final class PadLink: NSObject, ObservableObject, CBPeripheralManagerDelegate {
    @Published var status = "Starting Bluetooth…"
    @Published var linked = false
    @Published var player: Int = UserDefaults.standard.integer(forKey: "player") == 2 ? 2 : 1 {
        didSet { UserDefaults.standard.set(player, forKey: "player"); restartAdvertising(); send() }
    }

    private var code: String?          // from the last QR scanned; kept until the app quits
    private var pm: CBPeripheralManager!
    private var chr: CBMutableCharacteristic?
    private var subscribers: [CBCentral] = []
    private var held = Set<String>()
    private var lifted = Set<String>()   // a direction let go for a moment by dash()
    private var pending = false
    private var timer: Timer?

    override init() {
        super.init()
        pm = CBPeripheralManager(delegate: self, queue: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.send() }
    }

    // MARK: QR
    /// phonepad://pair?c=<4 hex>&p=<1|2>, from the iPhone camera.
    func open(_ url: URL) {
        guard url.scheme == "phonepad", let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let c = q.first(where: { $0.name == "c" })?.value, c.count == 4, UInt16(c, radix: 16) != nil else { return }
        code = c.lowercased()
        if let p = q.first(where: { $0.name == "p" })?.value, p == "1" || p == "2" { player = Int(p)! } else { restartAdvertising() }
        if !linked { status = "Code scanned. Now press Pair in the game." }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: buttons
    func set(_ name: String, _ down: Bool) {
        let changed = down ? held.insert(name).inserted : held.remove(name) != nil
        if changed { send() }
    }
    /// DASH: taps the direction the stick is holding twice, quickly (release, press, release, press, 60 ms apart).
    /// Games that read a double tap of a direction as a dash or run get it from one press.
    func dash() {
        guard lifted.isEmpty, let dir = ["left", "right", "up", "down"].first(where: { held.contains($0) }) else { return }
        for (i, up) in [true, false, true, false].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06 * Double(i)) { [weak self] in
                guard let self else { return }
                if up { self.lifted.insert(dir) } else { self.lifted.remove(dir) }
                self.send()
            }
        }
    }
    func setDirections(left: Bool, right: Bool, up: Bool, down: Bool) {
        var changed = false
        for (n, on) in [("left", left), ("right", right), ("up", up), ("down", down)] {
            if on { changed = held.insert(n).inserted || changed } else { changed = (held.remove(n) != nil) || changed }
        }
        if changed { send() }
    }

    private var packet: Data {
        var bits: UInt16 = 0
        for (i, n) in Pad.buttons.enumerated() where held.contains(n) && !lifted.contains(n) { bits |= 1 << UInt16(i) }
        return Data([UInt8(player), UInt8(bits & 0xFF), UInt8(bits >> 8)])
    }

    private func send() {
        guard let chr, !subscribers.isEmpty else { return }
        chr.value = packet
        // false = the outgoing queue is full; peripheralManagerIsReady says when to try again
        pending = !pm.updateValue(packet, for: chr, onSubscribedCentrals: nil)
    }

    // MARK: Bluetooth
    func peripheralManagerDidUpdateState(_ p: CBPeripheralManager) {
        switch p.state {
        case .poweredOn:
            let c = CBMutableCharacteristic(type: Pad.state, properties: [.notify, .read], value: nil, permissions: [.readable])
            let s = CBMutableService(type: Pad.service, primary: true)
            s.characteristics = [c]
            chr = c
            p.removeAllServices()
            p.add(s)
        case .poweredOff: status = "Bluetooth is off. Turn it on in Control Center."; linked = false
        case .unauthorized: status = "Allow Bluetooth for PhonePad in Settings › Privacy › Bluetooth."
        case .unsupported: status = "This device has no Bluetooth LE."
        default: status = "Starting Bluetooth…"
        }
    }
    func peripheralManager(_ p: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error { status = "Bluetooth error: \(error.localizedDescription)"; return }
        restartAdvertising()
    }
    private func restartAdvertising() {
        guard let pm, pm.state == .poweredOn, chr != nil else { return }
        pm.stopAdvertising()
        // one 128-bit UUID is all that fits in the packet Chrome reads: the scanned code's, else the plain one
        pm.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [code.map(Pad.coded) ?? Pad.service],
                             CBAdvertisementDataLocalNameKey: "PhonePad P\(player)"])
    }
    func peripheralManagerDidStartAdvertising(_ p: CBPeripheralManager, error: Error?) {
        if let error { status = "Couldn't advertise: \(error.localizedDescription)"; return }
        if !linked && code == nil { status = "Ready. Scan the game's pairing code with the Camera app." }
    }
    func peripheralManager(_ p: CBPeripheralManager, central: CBCentral, didSubscribeTo c: CBCharacteristic) {
        if !subscribers.contains(where: { $0.identifier == central.identifier }) { subscribers.append(central) }
        linked = true; status = "Connected to the game"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        send()
    }
    func peripheralManager(_ p: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom c: CBCharacteristic) {
        subscribers.removeAll { $0.identifier == central.identifier }
        linked = !subscribers.isEmpty
        if !linked { status = "Game disconnected. Pair again from the game." }
    }
    func peripheralManager(_ p: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        let d = packet
        guard request.offset <= d.count else { p.respond(to: request, withResult: .invalidOffset); return }
        request.value = d.subdata(in: request.offset..<d.count)
        p.respond(to: request, withResult: .success)
    }
    func peripheralManagerIsReady(toUpdateSubscribers p: CBPeripheralManager) {
        if pending { send() }
    }
}
