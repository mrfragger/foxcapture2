import AppKit
import AudioToolbox
import CoreAudio
import ApplicationServices

/// Hides the macOS volume pop-up while a recording is running.
///
/// macOS draws that overlay itself and it ends up in screen recordings, so
/// instead of fighting it the volume keys are swallowed here and the volume is
/// changed directly through Core Audio. That needs an event tap, which macOS
/// only allows with the Accessibility permission.
///
/// Only active between `start()` and `stop()`; outside a recording the keys
/// behave exactly as usual.
final class VolumeKeyInterceptor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryTimer: Timer?

    var isRunning: Bool { eventTap != nil || retryTimer != nil }

    /// Starts intercepting. Returns false when the Accessibility permission is
    /// missing: the system prompt is shown, and interception begins by itself
    /// as soon as it is granted.
    @discardableResult
    func start() -> Bool {
        if eventTap != nil { return true }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options), installTap() { return true }

        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if AXIsProcessTrusted(), self.installTap() {
                timer.invalidate()
                self.retryTimer = nil
            }
        }
        return false
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    // MARK: - Event tap

    private func installTap() -> Bool {
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED: media / volume keys
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let interceptor = Unmanaged<VolumeKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
                return interceptor.handle(type: type, event: event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else { return false }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS switches a tap off if it is slow or after some user input.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        guard type.rawValue == 14,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == 8 else { // NX_SUBTYPE_AUX_CONTROL_BUTTONS
            return Unmanaged.passUnretained(event)
        }

        let keyCode = Int((nsEvent.data1 & 0xFFFF0000) >> 16)
        let keyState = (nsEvent.data1 & 0x0000FF00) >> 8 // 0xA = down, 0xB = up
        // 0 = Sound Up, 1 = Sound Down, 7 = Mute
        guard keyCode == 0 || keyCode == 1 || keyCode == 7 else {
            return Unmanaged.passUnretained(event)
        }

        // Keep system shortcuts working (Option+Volume opens Sound settings, ...).
        let mods = nsEvent.modifierFlags.intersection([.command, .control, .option, .shift])
        let optionShift: NSEvent.ModifierFlags = [.option, .shift]
        if mods != [] && mods != .shift && mods != optionShift {
            return Unmanaged.passUnretained(event)
        }

        if keyState == 0xA {
            // If this output has no software volume, let macOS handle the key.
            if !change(keyCode: keyCode, fine: mods == optionShift) {
                return Unmanaged.passUnretained(event)
            }
        }
        return nil // swallow key-down and key-up
    }

    // MARK: - Core Audio

    private func defaultOutputDevice() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return (status == noErr && device != kAudioObjectUnknown) ? device : nil
    }

    private func isSettable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
    }

    /// The device's main volume when it has one, otherwise its left/right channels.
    private func volumeAddresses(for device: AudioDeviceID) -> [AudioObjectPropertyAddress] {
        let main = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
        if isSettable(device, main) { return [main] }
        return [1, 2]
            .map {
                AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: AudioObjectPropertyElement($0))
            }
            .filter { isSettable(device, $0) }
    }

    private func volume(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Float {
        var address = address
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return value
    }

    private func setVolume(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress, _ value: Float) {
        var address = address
        var value = Float32(value)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    private var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func isMuted(_ device: AudioDeviceID) -> Bool {
        var address = muteAddress
        guard AudioObjectHasProperty(device, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted)
        return muted != 0
    }

    @discardableResult
    private func setMuted(_ device: AudioDeviceID, _ muted: Bool) -> Bool {
        var address = muteAddress
        guard isSettable(device, address) else { return false }
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    /// Returns false when the output device can't be controlled in software.
    private func change(keyCode: Int, fine: Bool) -> Bool {
        guard let device = defaultOutputDevice() else { return false }
        if keyCode == 7 { return setMuted(device, !isMuted(device)) }

        let addresses = volumeAddresses(for: device)
        guard !addresses.isEmpty else { return false }

        let steps: Float = fine ? 64 : 16
        let current = addresses.map { volume(device, $0) }.max() ?? 0
        let index = (current * steps).rounded() // snap to the step grid like macOS
        let target = min(max((keyCode == 0 ? index + 1 : index - 1) / steps, 0), 1)
        addresses.forEach { setVolume(device, $0, target) }

        if keyCode == 0 && isMuted(device) { setMuted(device, false) } // volume up unmutes
        return true
    }
}
