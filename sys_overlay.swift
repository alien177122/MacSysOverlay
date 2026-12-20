import AppKit
import Foundation

class OverlayController: NSObject {
    let panel: NSPanel
    let cpuLabel: NSTextField
    let gpuLabel: NSTextField
    let ramLabel: NSTextField
    let tempLabel: NSTextField
    var latest: [String: Any] = [:]
    let lock = NSLock()

    override init() {
        panel = NSPanel(contentRect: NSRect(x: 1348, y: 30, width: 260, height: 62),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = NSColor(white: 0.08, alpha: 0.88)
        panel.hasShadow = true
        panel.orderFrontRegardless()

        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)

        cpuLabel = NSTextField(labelWithString: "CPU ---%")
        cpuLabel.font = font
        cpuLabel.frame = NSRect(x: 8, y: 32, width: 120, height: 20)
        panel.contentView?.addSubview(cpuLabel)

        gpuLabel = NSTextField(labelWithString: "GPU ---%")
        gpuLabel.font = font
        gpuLabel.frame = NSRect(x: 138, y: 32, width: 114, height: 20)
        panel.contentView?.addSubview(gpuLabel)

        ramLabel = NSTextField(labelWithString: "RAM ---%")
        ramLabel.font = font
        ramLabel.frame = NSRect(x: 8, y: 8, width: 120, height: 20)
        panel.contentView?.addSubview(ramLabel)

        tempLabel = NSTextField(labelWithString: "T ---°C")
        tempLabel.font = font
        tempLabel.frame = NSRect(x: 138, y: 8, width: 114, height: 20)
        panel.contentView?.addSubview(tempLabel)

        super.init()

        startReader()
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.updateUI()
        }
    }

    func startReader() {
        DispatchQueue.global(qos: .background).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/opt/homebrew/opt/mactop/bin/mactop")
            task.arguments = ["--headless", "--format", "json", "--interval", "1500", "--count", "0"]
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = Pipe()
            do {
                try task.run()
            } catch {
                return
            }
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
        if v >= 85 { return NSColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 1.0) }
        if v >= 70 { return NSColor(red: 1.0, green: 0.53, blue: 0.0, alpha: 1.0) }
        if v >= 50 { return NSColor(red: 1.0, green: 0.8, blue: 0.0, alpha: 1.0) }
        return NSColor(red: 0.3, green: 0.85, blue: 0.4, alpha: 1.0)
    }

    func colorForTemp(_ v: Double) -> NSColor {
        if v >= 80 { return NSColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 1.0) }
        if v >= 70 { return NSColor(red: 1.0, green: 0.53, blue: 0.0, alpha: 1.0) }
        if v >= 55 { return NSColor(red: 1.0, green: 0.8, blue: 0.0, alpha: 1.0) }
        return NSColor(red: 0.3, green: 0.85, blue: 0.4, alpha: 1.0)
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
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = OverlayController()
app.run()
