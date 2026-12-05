import AppKit
import Darwin

/// `--measure [seconds]`: the app times its own CPU and memory, prints a summary, writes it
/// to `measure-<time>.txt` in the data folder, and quits.
///
/// It reads its own counters (`getrusage`, `task_info`), so it works where `ps`/`pgrep`
/// can't list processes (sandboxed shells). CPU covers every thread, SpriteKit's included.
/// The first `warmUp` seconds (launch, texture building) are left out.
@MainActor
final class SelfMeasure: NSObject {
    nonisolated static let defaultDuration: TimeInterval = 300

    private let duration: TimeInterval
    private let warmUp: TimeInterval
    private let interval: TimeInterval = 10
    private let label: String
    private let outputDirectory: URL
    private var timer: Timer?
    /// Ambient ticks and frames drawn so far (timer renderer); reported as a difference.
    var frameCounts: (() -> AmbientFrameCounts?)?
    private var startFrames: AmbientFrameCounts?

    private var startCPU = 0.0, startWall = 0.0
    private var lastCPU = 0.0, lastWall = 0.0
    private var peakWindowCPU = 0.0
    private var startFootprint: Double?, endFootprint: Double?, peakFootprint = 0.0

    init(duration: TimeInterval, warmUp: TimeInterval = 15, label: String, outputDirectory: URL) {
        self.duration = max(10, duration)
        self.warmUp = warmUp
        self.label = label
        self.outputDirectory = outputDirectory
        super.init()
    }

    func start() {
        print("Oddly Town: measuring for \(Int(duration)) s after a \(Int(warmUp)) s warm-up (\(label))…")
        let once = Timer(timeInterval: warmUp, target: self, selector: #selector(begin), userInfo: nil, repeats: false)
        RunLoop.main.add(once, forMode: .common)
    }

    @objc private func begin() {
        startCPU = Self.cpuSeconds(); startWall = Self.wallSeconds()
        lastCPU = startCPU; lastWall = startWall
        startFootprint = Self.footprintMB()
        startFrames = frameCounts?()
        peakFootprint = startFootprint ?? 0
        let repeating = Timer(timeInterval: interval, target: self, selector: #selector(sample), userInfo: nil, repeats: true)
        RunLoop.main.add(repeating, forMode: .common)
        timer = repeating
    }

    @objc private func sample() {
        let cpu = Self.cpuSeconds(), wall = Self.wallSeconds()
        if wall > lastWall { peakWindowCPU = max(peakWindowCPU, (cpu - lastCPU) / (wall - lastWall) * 100) }
        lastCPU = cpu; lastWall = wall
        if let footprint = Self.footprintMB() {
            endFootprint = footprint
            peakFootprint = max(peakFootprint, footprint)
        }
        if wall - startWall >= duration { finish() }
    }

    private func finish() {
        timer?.invalidate(); timer = nil
        let elapsed = lastWall - startWall
        let average = elapsed > 0 ? (lastCPU - startCPU) / elapsed * 100 : 0
        func mb(_ value: Double?) -> String { value.map { String(format: "%.1f MB", $0) } ?? "n/a" }
        var lines = [
            "Oddly Town self-measure · \(label)",
            String(format: "duration       %.0f s (after %.0f s warm-up)", elapsed, warmUp),
            String(format: "CPU            avg %.2f%%  peak %.2f%% (%.0f s windows)  cpu time %.2f s",
                   average, peakWindowCPU, interval, lastCPU - startCPU),
            "Footprint      start \(mb(startFootprint))  end \(mb(endFootprint))  peak \(mb(peakFootprint))",
            "Targets        CPU avg ≤ 1%: \(average <= 1 ? "OK" : "MISSED")  ·  footprint ≤ 150 MB: \(peakFootprint <= 150 ? "OK" : "MISSED")",
        ]
        if let start = startFrames, let end = frameCounts?(), elapsed > 0 {
            let ticks = end.ticks - start.ticks, draws = end.draws - start.draws
            let skipped = ticks > 0 ? Double(ticks - draws) / Double(ticks) * 100 : 0
            lines.insert(String(format: "Frames         %d ticks (%.1f/s)  %d drawn (%.1f/s)  %.0f%% skipped",
                                ticks, Double(ticks) / elapsed, draws, Double(draws) / elapsed, skipped), at: 3)
            func perCall(_ seconds: Double, _ count: Int) -> Double { count > 0 ? seconds / Double(count) * 1000 : 0 }
            lines.insert(String(format: "Main thread    update %.2f ms/tick  signature %.2f ms/tick  draw %.2f ms/frame",
                                perCall(end.updateSeconds - start.updateSeconds, ticks),
                                perCall(end.signatureSeconds - start.signatureSeconds, ticks),
                                perCall(end.drawSeconds - start.drawSeconds, draws)), at: 4)
            func steps(_ end: [(name: String, seconds: Double)], _ start: [(name: String, seconds: Double)],
                       per count: Int) -> String {
                end.map { step in
                    let before = start.first { $0.name == step.name }?.seconds ?? 0
                    return String(format: "%@ %.3f", step.name, perCall(step.seconds - before, count))
                }.joined(separator: "  ")
            }
            var at = 5
            if !end.signatureSteps.isEmpty {
                var line = "Sign. steps    " + steps(end.signatureSteps, start.signatureSteps, per: ticks) + " ms/tick"
                if let after = end.colorConversions, let before = start.colorConversions {
                    line += String(format: "  · %.2f colour conversions/tick",
                                   ticks > 0 ? Double(after - before) / Double(ticks) : 0)
                }
                lines.insert(line, at: at)
                at += 1
            }
            if !end.drawSteps.isEmpty {
                lines.insert("Draw steps     " + steps(end.drawSteps, start.drawSteps, per: draws) + " ms/frame", at: at)
            }
        }
        let report = lines.joined(separator: "\n") + "\n"
        print(report, terminator: "")
        let stamp = Int(Date().timeIntervalSince1970)
        let file = outputDirectory.appendingPathComponent("measure-\(stamp).txt")
        do {
            try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
            try report.write(to: file, atomically: true, encoding: .utf8)
            print("Saved to \(file.path)")
        } catch {
            print("Could not save the report: \(error)")
        }
        fflush(stdout)
        NSApp.terminate(nil)
    }

    /// User + system CPU time of the whole process, in seconds.
    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private static func wallSeconds() -> Double { ProcessInfo.processInfo.systemUptime }

    /// Physical footprint, the number Activity Monitor shows as "Memory".
    private static func footprintMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.phys_footprint) / 1_048_576
    }
}
