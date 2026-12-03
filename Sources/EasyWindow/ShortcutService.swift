import Carbon
import Foundation

@MainActor
final class ShortcutService {
    var onAction: ((ShortcutAction) -> Void)?
    var onRegistrationFailure: ((ShortcutAction) -> Void)?
    private var handler: EventHandlerRef?
    private var registrations: [EventHotKeyRef] = []

    func configure(enabled: Bool, modifier: GlobalShortcutModifier) {
        registrations.forEach { UnregisterEventHotKey($0) }
        registrations.removeAll()
        guard enabled else { return }
        if handler == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(
                GetApplicationEventTarget(),
                easyWindowHotKeyHandler,
                1,
                &eventType,
                Unmanaged.passUnretained(self).toOpaque(),
                &handler
            )
        }
        let modifiers = carbonModifiers(for: modifier)
        register(keyCode: 123, id: 1, action: .left, modifiers: modifiers)
        register(keyCode: 124, id: 2, action: .right, modifiers: modifiers)
        register(keyCode: 126, id: 3, action: .up, modifiers: modifiers)
        register(keyCode: 125, id: 4, action: .down, modifiers: modifiers)
        register(keyCode: 17, id: 5, action: .togglePause, modifiers: modifiers)
        register(keyCode: 30, id: 6, action: .cycleStack, modifiers: modifiers)
        register(keyCode: 48, id: 7, action: .tabView, modifiers: modifiers)
        for digit in 0..<9 {
            guard let keyCode = SetupPlanner.keyCode(forDigit: digit),
                  let id = SetupPlanner.hotKeyID(forDigit: digit) else { continue }
            register(keyCode: keyCode, id: id, action: .setup(digit: digit), modifiers: modifiers)
        }
    }

    func dispatch(hotKeyID: UInt32) {
        let action: ShortcutAction?
        switch hotKeyID {
        case 1: action = .left
        case 2: action = .right
        case 3: action = .up
        case 4: action = .down
        case 5: action = .togglePause
        case 6: action = .cycleStack
        case 7: action = .tabView
        default: action = SetupPlanner.shortcutDigit(forHotKeyID: hotKeyID).map { .setup(digit: $0) }
        }
        if let action { onAction?(action) }
    }

    private func register(keyCode: UInt32, id: UInt32, action: ShortcutAction, modifiers: UInt32) {
        var hotKey: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: 0x53484F4A, id: id)
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if status == noErr, let hotKey {
            registrations.append(hotKey)
        } else {
            NSLog("EasyWindow shortcut registration failed (action: %@, status: %d)", String(describing: action), status)
            onRegistrationFailure?(action)
        }
    }

    private func carbonModifiers(for modifier: GlobalShortcutModifier) -> UInt32 {
        switch modifier {
        case .controlOption: UInt32(controlKey | optionKey)
        case .controlShift: UInt32(controlKey | shiftKey)
        case .optionShift: UInt32(optionKey | shiftKey)
        case .controlOptionShift: UInt32(controlKey | optionKey | shiftKey)
        }
    }
}

enum ShortcutAction: Equatable {
    case left, right, up, down, togglePause, cycleStack, tabView, setup(digit: Int)
}

private let easyWindowHotKeyHandler: EventHandlerProcPtr = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var identifier = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &identifier
    )
    guard status == noErr else { return status }
    let service = Unmanaged<ShortcutService>.fromOpaque(userData).takeUnretainedValue()
    Task { @MainActor in service.dispatch(hotKeyID: identifier.id) }
    return noErr
}
