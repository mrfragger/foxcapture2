import AppKit
import SwiftUI

/// Big "5… 4… 3…" shown while the capture warms up. Never made key, so the
/// app that was just focused keeps the keyboard.
final class CountdownPanelController {
    private var window: NSWindow?

    func show(on screen: NSScreen, nearSelection rect: CGRect?, controller: CaptureController) {
        hide()
        let hosting = FirstMouseHostingView(rootView: CountdownView(controller: controller))
        let size = hosting.fittingSize
        // Selection rect is in the screen's local coordinates.
        let center = rect.map {
            CGPoint(x: screen.frame.minX + $0.midX, y: screen.frame.minY + $0.midY)
        } ?? CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)

        let window = NSWindow(
            contentRect: NSRect(
                x: center.x - size.width / 2,
                y: center.y - size.height / 2,
                width: size.width,
                height: size.height
            ),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = hosting
        window.orderFrontRegardless()
        self.window = window
    }

    func hide() {
        window?.orderOut(nil)
        window = nil
    }
}

struct CountdownView: View {
    @ObservedObject var controller: CaptureController

    var body: some View {
        VStack(spacing: 6) {
            Text(controller.countdown.map { $0 > 0 ? "\($0)" : "…" } ?? "…")
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .monospacedDigit()
            Button("Cancel") { controller.cancelStart() }
        }
        .frame(width: 130, height: 130)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}
