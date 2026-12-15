import AppKit

/// Intercepta los clics en el Dock. Solo retiene los que DockToggle va a manejar; el resto llega al Dock
/// como siempre. Si el usuario mantiene presionado o arrastra el ícono, el clic retenido se le devuelve al Dock.
/// Corre en su propio hilo para que una app lenta nunca frene el mouse.
final class DockClickTap {
    /// Al presionar: devuelve lo que hay que hacer al soltar, o nil para dejar pasar el clic.
    typealias Decide = (_ point: CGPoint, _ flags: CGEventFlags) -> (() -> Void)?

    private let longPress: TimeInterval = 0.45
    private let dragDistance: CGFloat = 6

    private let decide: Decide
    private var tap: CFMachPort?
    private var pending: (down: CGEvent, action: () -> Void, timer: Timer)?
    /// Clics devueltos al Dock que todavía no han vuelto a pasar por aquí.
    private var replaysInFlight = 0

    init(decide: @escaping Decide) {
        self.decide = decide
    }

    /// Necesita el permiso de Accesibilidad: devuelve false si todavía no se puede crear.
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                Unmanaged<DockClickTap>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap

        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "DockToggle.tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass

        case .leftMouseDown:
            if replaysInFlight > 0 {
                replaysInFlight -= 1
                return pass
            }
            // Si se perdió el «soltar» de un clic anterior, ese clic ya no vale: se descarta.
            pending?.timer.invalidate()
            pending = nil
            guard let action = decide(event.location, event.flags), let down = event.copy() else { return pass }
            let timer = Timer(timeInterval: longPress, repeats: false) { [weak self] _ in self?.giveBack() }
            RunLoop.current.add(timer, forMode: .common)
            debugLog("retenido")
            pending = (down, action, timer)
            return nil

        case .leftMouseDragged:
            guard let pending else { return pass }
            let from = pending.down.location, to = event.location
            guard hypot(to.x - from.x, to.y - from.y) > dragDistance else { return nil }
            giveBack()
            return nil

        case .leftMouseUp:
            guard let pending else { return pass }
            debugLog("soltar")
            pending.timer.invalidate()
            self.pending = nil
            DispatchQueue.main.async(execute: pending.action)
            return nil

        default:
            return pass
        }
    }

    /// Pulsación larga o arrastre: el Dock recibe el clic retenido y sigue como siempre.
    private func giveBack() {
        guard let pending else { return }
        debugLog("devuelto al Dock")
        pending.timer.invalidate()
        self.pending = nil
        replaysInFlight += 1
        pending.down.post(tap: .cgSessionEventTap)
    }
}

