import AppKit
import Combine
import SwiftUI

/// Recording controls that replace the Start/Cancel panel for area
/// recordings: red dot, timer, Pause/Continue, Stop. Shown BEFORE the
/// capture takes its window-exclusion snapshot, so like the dim mask it
/// never appears in the video. Not made key, so focus stays with the app
/// being recorded; draggable if it is in the way.
final class ControlBarController {
    private var window: NSWindow?
    private var moveObserver: AnyCancellable?
    private var dragged = false
    /// Where the user last dragged the bar: its bottom-center, relative to
    /// the screen's origin. Kept across launches.
    private static let positionKey = "controlBarPosition"

    func show(on screen: NSScreen, nearSelection rect: CGRect, controller: CaptureController) {
        hide()
        let hosting = FirstMouseHostingView(rootView: RecordingControlBar(controller: controller))
        let size = hosting.fittingSize

        let global = CGRect(
            x: screen.frame.minX + rect.minX,
            y: screen.frame.minY + rect.minY,
            width: rect.width,
            height: rect.height
        )
        var x = global.midX - size.width / 2
        var y = global.minY - size.height - 12
        if y < screen.visibleFrame.minY {
            y = min(global.maxY + 12, screen.visibleFrame.maxY - size.height)
        }
        if let saved = UserDefaults.standard.string(forKey: Self.positionKey) {
            let anchor = NSPointFromString(saved)
            x = screen.frame.minX + anchor.x - size.width / 2
            y = screen.frame.minY + anchor.y
        }
        // Keeps it reachable if the screen is smaller than last time.
        x = max(screen.visibleFrame.minX + 8, min(x, screen.visibleFrame.maxX - size.width - 8))
        y = max(screen.visibleFrame.minY, min(y, screen.visibleFrame.maxY - size.height))

        let window = NSWindow(
            contentRect: NSRect(x: x, y: y, width: size.width, height: size.height),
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

        // Only a drag moves the bar away from where it was placed.
        let placed = window.frame.origin
        dragged = false
        moveObserver = NotificationCenter.default
            .publisher(for: NSWindow.didMoveNotification, object: window)
            .sink { [weak self, weak window] _ in
                guard let self, let frame = window?.frame else { return }
                self.dragged = self.dragged || frame.origin != placed
                guard self.dragged else { return }
                let anchor = NSPoint(x: frame.midX - screen.frame.minX, y: frame.minY - screen.frame.minY)
                UserDefaults.standard.set(NSStringFromPoint(anchor), forKey: Self.positionKey)
            }
    }

    func hide() {
        moveObserver = nil
        window?.orderOut(nil)
        window = nil
    }
}

/// Lets the bar's buttons react to the first click even though the window
/// never becomes key.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @MainActor @preconcurrency required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

struct RecordingControlBar: View {
    @ObservedObject var controller: CaptureController

    private var isPaused: Bool { controller.state == .paused }
    private var isActive: Bool {
        controller.state == .recording || controller.state == .paused
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(isPaused ? Color.orange : Color.red)
                .frame(width: 8, height: 8)
            // The window is sized once, at 0:00, so room for the longest time
            // is reserved by an invisible placeholder.
            ZStack(alignment: .leading) {
                Text("0:00:00").hidden()
                Text(AppDelegate.format(controller.elapsed))
            }
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .fixedSize()

            Button(action: { isPaused ? controller.resume() : controller.pause() }) {
                // Icon only, and no tooltip: one could show up in the video.
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 16, height: 16)
            }
            .accessibilityLabel(isPaused ? "Continue" : "Pause")
            .disabled(!isActive)

            Button(action: { controller.stop() }) {
                Image(systemName: "stop.fill")
                    .frame(width: 16, height: 16)
            }
            .accessibilityLabel("Stop")
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(!isActive)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}
