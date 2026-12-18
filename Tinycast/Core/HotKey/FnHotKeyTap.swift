import AppKit
import Carbon.HIToolbox

private func fnHotKeyEventTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<FnHotKeyTap>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { tap.reenable() }
        return Unmanaged.passUnretained(event)
    }

    let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
    let flags = event.flags

    let shouldHandle = MainActor.assumeIsolated {
        tap.shouldTrigger(keyCode: keyCode, flags: flags)
    }

    if shouldHandle {
        MainActor.assumeIsolated {
            AppCore.shared.toggleFiles()
        }
        return nil
    }

    return Unmanaged.passUnretained(event)
}

/// Global event tap to detect fn + Space when bound to Search Files.
@MainActor
final class FnHotKeyTap {
    private var tapPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var sessionTokens: [NotificationToken] = []

    func start() {
        installTapIfNeeded()
        let center = NSWorkspace.shared.notificationCenter
        sessionTokens = [
            NotificationToken(
                center.addObserver(
                    forName: NSWorkspace.sessionDidResignActiveNotification, object: nil,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.sessionDidResign() }
                }, center: center),
            NotificationToken(
                center.addObserver(
                    forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.sessionDidBecomeActive() }
                }, center: center)
        ]
    }

    func shouldTrigger(keyCode: Int, flags: CGEventFlags) -> Bool {
        guard !AppCore.shared.hotKeys.isRecording else { return false }
        guard AppCore.shared.hotKeys.isFilesShortcutFnSpace else { return false }
        guard keyCode == kVK_Space else { return false }
        let hasFn = flags.contains(.maskSecondaryFn)
        let otherModifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        return hasFn && flags.intersection(otherModifiers).isEmpty
    }

    fileprivate func reenable() {
        if let tapPort { CGEvent.tapEnable(tap: tapPort, enable: true) }
    }

    func installTapIfNeeded() {
        guard tapPort == nil, Permissions.isAccessibilityTrusted() else { return }
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: fnHotKeyEventTapCallback,
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            return
        }
        tapPort = port
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func sessionDidResign() {
        if let tapPort { CGEvent.tapEnable(tap: tapPort, enable: false) }
    }

    private func sessionDidBecomeActive() {
        if let tapPort {
            CGEvent.tapEnable(tap: tapPort, enable: true)
        } else {
            installTapIfNeeded()
        }
    }
}
