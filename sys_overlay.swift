import AppKit
import Foundation

// Draggable title bar view with gradient background and hand cursor on hover.
class TitleBarView: NSView {
    weak var windowToMove: NSWindow?
    var mouseStart: NSPoint = .zero
    var windowStart: NSPoint = .zero
    var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = trackingArea { removeTrackingArea(ta) }
        let ta = NSTrackingArea(rect: bounds,
                                options: [.mouseEnteredAndExited, .activeAlways, .cursorUpdate, .inVisibleRect],
                                owner: self, userInfo: nil)
        addTrackingArea(ta)
        trackingArea = ta
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.openHand.set()
    }
    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }
    override func cursorUpdate(with event: NSEvent) {
        NSCursor.openHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.set()
        mouseStart = NSEvent.mouseLocation
        windowStart = windowToMove?.frame.origin ?? .zero
    }
    override func mouseDragged(with event: NSEvent) {
        guard let w = windowToMove else { return }
        let mouseNow = NSEvent.mouseLocation
        let dx = mouseNow.x - mouseStart.x
        let dy = mouseNow.y - mouseStart.y
        w.setFrameOrigin(NSPoint(x: windowStart.x + dx, y: windowStart.y + dy))
    }
    override func mouseUp(with event: NSEvent) {
        NSCursor.openHand.set()
    }

    override func draw(_ dirtyRect: NSRect) {
        // Gradient background (dark blue -> purple).
        let gradient = NSGradient(colors: [
            NSColor(red: 0.12, green: 0.18, blue: 0.45, alpha: 0.95),
            NSColor(red: 0.35, green: 0.12, blue: 0.55, alpha: 0.95)
        ])
        gradient?.draw(in: bounds, angle: 0)
        // Bottom separator line.
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 0, y: 0.5))
        line.line(to: NSPoint(x: bounds.width, y: 0.5))
        NSColor(white: 1.0, alpha: 0.15).setStroke()
        line.lineWidth = 1
        line.stroke()
    }
}

class OverlayController: NSObject {
    let panel: NSPanel
    let effectView: NSVisualEffectView
    let titleBar: TitleBarView
    let starButton: NSButton
    let cpuLabel: NSTextField
    let gpuLabel: NSTextField
    let ramLabel: NSTextField
    let tempLabel: NSTextField
    let powerLabel: NSTextField
    var latest: [String: Any] = [:]
    let lock = NSLock()

    override init() {
        let width: CGFloat = 136
        let height: CGFloat = 56
        let titleH: CGFloat = 16
        let screenW = NSScreen.main?.frame.width ?? 1728
        let screenH = NSScreen.main?.frame.height ?? 1117
        let rightX = screenW - width - 30
        let topY = screenH - height - 30

        panel = NSPanel(contentRect: NSRect(x: rightX, y: topY, width: width, height: height),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.orderFrontRegardless()

        effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 16
        effectView.layer?.masksToBounds = true
        // Subtle colored border glow.
        effectView.layer?.borderWidth = 1
        effectView.layer?.borderColor = NSColor(red: 0.6, green: 0.4, blue: 1.0, alpha: 0.35).cgColor
        panel.contentView = effectView

        // Gradient overlay for liquid-glass feel.
        let gradient = CAGradientLayer()
        gradient.frame = effectView.bounds
        gradient.colors = [
            NSColor(red: 0.35, green: 0.2, blue: 0.7, alpha: 0.25).cgColor,
            NSColor(red: 0.1, green: 0.25, blue: 0.6, alpha: 0.15).cgColor,
            NSColor(red: 0.05, green: 0.1, blue: 0.25, alpha: 0.35).cgColor
        ]
        gradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        effectView.layer?.insertSublayer(gradient, at: 0)

        // Rectangular title bar (sharp corners) with gradient.
        titleBar = TitleBarView(frame: NSRect(x: 0, y: height - titleH, width: width, height: titleH))
        titleBar.windowToMove = panel
        titleBar.wantsLayer = true
        titleBar.layer?.cornerRadius = 0
        titleBar.layer?.masksToBounds = true
        effectView.addSubview(titleBar)

        let titleLabel = NSTextField(labelWithString: "SYS")
        titleLabel.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
        titleLabel.textColor = NSColor(white: 0.95, alpha: 1.0)
        titleLabel.frame = NSRect(x: 8, y: 2, width: 40, height: 12)
        titleBar.addSubview(titleLabel)

        powerLabel = NSTextField(labelWithString: "-- W")
        powerLabel.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
        powerLabel.textColor = NSColor(white: 0.95, alpha: 1.0)
        powerLabel.alignment = .center
        powerLabel.frame = NSRect(x: 44, y: 2, width: 48, height: 12)
        titleBar.addSubview(powerLabel)

        starButton = NSButton(frame: NSRect(x: width - 20, y: 0, width: 18, height: 16))
        starButton.title = "★"
        starButton.bezelStyle = .inline
        starButton.isBordered = false
        starButton.font = NSFont.systemFont(ofSize: 11)
        starButton.contentTintColor = NSColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 1.0)
        titleBar.addSubview(starButton)

        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .bold)
        let contentTop = height - titleH - 2

        cpuLabel = NSTextField(labelWithString: "CPU ---")
        cpuLabel.font = font
        cpuLabel.frame = NSRect(x: 6, y: contentTop - 18, width: 56, height: 16)
        effectView.addSubview(cpuLabel)

        gpuLabel = NSTextField(labelWithString: "GPU ---")
        gpuLabel.font = font
        gpuLabel.frame = NSRect(x: 64, y: contentTop - 18, width: 66, height: 16)
        gpuLabel.alignment = .right
        effectView.addSubview(gpuLabel)

        ramLabel = NSTextField(labelWithString: "RAM ---")
        ramLabel.font = font
        ramLabel.frame = NSRect(x: 6, y: 4, width: 56, height: 16)
        effectView.addSubview(ramLabel)

        tempLabel = NSTextField(labelWithString: "T ---")
        tempLabel.font = font
        tempLabel.frame = NSRect(x: 64, y: 4, width: 66, height: 16)
        tempLabel.alignment = .right
        effectView.addSubview(tempLabel)

        super.init()

        starButton.target = self
        starButton.action = #selector(showSettings(_:))

        startReader()
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.updateUI()
        }
    }

    @objc func showSettings(_ sender: Any?) {
        let menu = NSMenu()
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        let reset = NSMenuItem(title: "Reset position", action: #selector(resetPos), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)
        if let btn = sender as? NSButton {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: btn.bounds.height + 2), in: btn)
        }
    }

    @objc func quitApp() { NSApp.terminate(nil) }
    @objc func resetPos() {
        let screenW = NSScreen.main?.frame.width ?? 1728
        let screenH = NSScreen.main?.frame.height ?? 1117
        panel.setFrameOrigin(NSPoint(x: screenW - 136 - 30, y: screenH - 56 - 30))
    }

    func startReader() {
        DispatchQueue.global(qos: .background).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/opt/homebrew/opt/mactop/bin/mactop")
            task.arguments = ["--headless", "--format", "json", "--interval", "1500", "--count", "0"]
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = Pipe()
            do { try task.run() } catch { return }
            let handle = pipe.fileHandleForReading
            var buffer = ""
            while true {
                let data = handle.availableData
                if data.isEmpty { break }
                if let s = String(data: data, encoding: .utf8) {
                    buffer += s
                    while let idx = buffer.firstIndex(of: "\n") {
                        let line = String(buffer[..<idx])
                        buffer = String(buffer[buffer.index(after: idx)...])
                        if line.isEmpty { continue }
                        if let d = line.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                            self.lock.lock()
                            self.latest = obj
                            self.lock.unlock()
                        }
                    }
                }
            }
        }
    }

    func colorForPercent(_ v: Double) -> NSColor {
        if v >= 85 { return NSColor(red: 1.0, green: 0.3, blue: 0.3, alpha: 1.0) }
        if v >= 70 { return NSColor(red: 1.0, green: 0.6, blue: 0.0, alpha: 1.0) }
        if v >= 50 { return NSColor(red: 1.0, green: 0.85, blue: 0.0, alpha: 1.0) }
        return NSColor(red: 0.35, green: 0.9, blue: 0.45, alpha: 1.0)
    }

    func colorForTemp(_ v: Double) -> NSColor {
        if v >= 80 { return NSColor(red: 1.0, green: 0.3, blue: 0.3, alpha: 1.0) }
        if v >= 70 { return NSColor(red: 1.0, green: 0.6, blue: 0.0, alpha: 1.0) }
        if v >= 55 { return NSColor(red: 1.0, green: 0.85, blue: 0.0, alpha: 1.0) }
        return NSColor(red: 0.35, green: 0.9, blue: 0.45, alpha: 1.0)
    }

    func updateUI() {
        lock.lock()
        let d = latest
        lock.unlock()
        let soc = d["soc_metrics"] as? [String: Any] ?? [:]
        let mem = d["memory"] as? [String: Any] ?? [:]
        let cpu = soc["p_cluster_active"] as? Double ?? 0
        let gpu = soc["gpu_active"] as? Double ?? 0
        let total = (mem["total"] as? Double) ?? 1
        let used = (mem["used"] as? Double) ?? 0
        let ram = total > 0 ? used / total * 100 : 0
        let temps = [soc["cpu_temp"] as? Double ?? 0, soc["gpu_temp"] as? Double ?? 0, soc["soc_temp"] as? Double ?? 0]
        let t = temps.max() ?? 0

        cpuLabel.stringValue = String(format: "CPU %3.0f%%", cpu)
        cpuLabel.textColor = colorForPercent(cpu)

        gpuLabel.stringValue = String(format: "GPU %3.0f%%", gpu)
        gpuLabel.textColor = colorForPercent(gpu)

        ramLabel.stringValue = String(format: "RAM %3.0f%%", ram)
        ramLabel.textColor = colorForPercent(ram)

        tempLabel.stringValue = String(format: "T %4.1f°C", t)
        tempLabel.textColor = colorForTemp(t)

        let power = soc["total_power"] as? Double ?? 0
        powerLabel.stringValue = String(format: "%.1f W", power)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = OverlayController()
app.run()