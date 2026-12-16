import SwiftUI

/// نتيجة اختبار سرعة محفوظة
struct SpeedResult: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let down: Double
    let up: Double
    let ping: Double?
    let band: String?
    let rsrp: Double?
    let sinr: Double?
    let nr: Bool
}

/// اختبار سرعة عن طريق سيرفرات Cloudflare (4 اتصالات متوازية)
final class SpeedTester: NSObject, ObservableObject, URLSessionDataDelegate {
    @Published var running = false
    @Published var phase = ""
    @Published var live: Double = 0
    @Published var down: Double? = nil
    @Published var up: Double? = nil
    @Published var ping: Double? = nil
    @Published var error: String? = nil

    private let lock = NSLock()
    private var bytes: Int64 = 0
    private var stopFlag = false
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 15
        c.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()

    private let base = "https://speed.cloudflare.com"

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); bytes += Int64(data.count); lock.unlock()
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.lock(); bytes += bytesSent; lock.unlock()
    }

    private func readBytes() -> Int64 { lock.lock(); defer { lock.unlock() }; return bytes }
    private func resetBytes() { lock.lock(); bytes = 0; lock.unlock() }

    @MainActor
    func run() async {
        running = true; error = nil; down = nil; up = nil; ping = nil; live = 0; stopFlag = false
        defer { running = false; phase = ""; live = 0 }

        phase = "البنق..."
        ping = await measurePing()
        if stopFlag { return }
        guard ping != nil else { error = "ما قدرت أوصل لسيرفر الاختبار. تأكد إن النت شغال."; return }

        phase = "التحميل..."
        down = await measure(seconds: 10) { [base] in
            (0..<4).map { _ -> URLSessionTask in self.session.dataTask(with: URL(string: base + "/__down?bytes=200000000")!) }
        }
        if stopFlag { return }

        phase = "الرفع..."
        let blob = Data(count: 25_000_000)
        up = await measure(seconds: 8) { [base] in
            (0..<4).map { _ -> URLSessionTask in
                var r = URLRequest(url: URL(string: base + "/__up")!)
                r.httpMethod = "POST"
                r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                return self.session.uploadTask(with: r, from: blob)
            }
        }
    }

    func stop() { stopFlag = true }

    private func measurePing() async -> Double? {
        var best: Double? = nil
        for _ in 0..<5 {
            var r = URLRequest(url: URL(string: base + "/__down?bytes=0")!)
            r.timeoutInterval = 4
            let t = Date()
            if (try? await URLSession.shared.data(for: r)) != nil {
                let ms = Date().timeIntervalSince(t) * 1000
                best = min(best ?? ms, ms)
            }
        }
        return best
    }

    /// يشغّل المهام ويقيس السرعة بعد أول ثانية (عشان ما يحسب وقت فتح الاتصال)
    @MainActor
    private func measure(seconds: Double, make: @escaping () -> [URLSessionTask]) async -> Double? {
        resetBytes()
        var tasks = make()
        tasks.forEach { $0.resume() }
        let start = Date()
        var warmBytes: Int64 = 0, warmTime: Double = 0
        var lastBytes: Int64 = 0, lastTime = start
        while !stopFlag {
            try? await Task.sleep(nanoseconds: 250_000_000)
            let now = Date(), b = readBytes(), el = now.timeIntervalSince(start)
            let inst = Double(b - lastBytes) * 8 / 1_000_000 / max(0.05, now.timeIntervalSince(lastTime))
            live = live * 0.6 + inst * 0.4
            lastBytes = b; lastTime = now
            if warmTime == 0 && el >= 1 { warmBytes = b; warmTime = el }
            // إذا خلصت المهام بدري (سرعة عالية) نشغّل غيرها
            if tasks.allSatisfy({ $0.state == .completed }) { tasks = make(); tasks.forEach { $0.resume() } }
            if el >= seconds { break }
        }
        tasks.forEach { $0.cancel() }
        let el = Date().timeIntervalSince(start)
        guard warmTime > 0, el > warmTime else { return nil }
        return Double(readBytes() - warmBytes) * 8 / 1_000_000 / (el - warmTime)
    }
}

struct SpeedTestView: View {
    @EnvironmentObject var store: RouterStore
    @StateObject private var tester = SpeedTester()
    @AppStorage("speedResults") private var resultsJSON = "[]"

    private var results: [SpeedResult] {
        (try? JSONDecoder().decode([SpeedResult].self, from: Data(resultsJSON.utf8))) ?? []
    }

    private func speedColor(_ v: Double?) -> Color {
        guard let v else { return .gray }
        return v >= 150 ? MetricSpec.colors[0] : v >= 75 ? MetricSpec.colors[1] : v >= 30 ? MetricSpec.colors[2] : v >= 10 ? MetricSpec.colors[3] : MetricSpec.colors[4]
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 16) {
                    let shown = tester.running ? tester.live : (tester.down ?? 0)
                    ZStack {
                        Circle().trim(from: 0, to: 0.75).stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                            .rotationEffect(.degrees(135))
                        Circle().trim(from: 0, to: 0.75 * min(1, shown / 300))
                            .stroke(speedColor(shown), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                            .rotationEffect(.degrees(135))
                            .shadow(color: speedColor(shown).opacity(0.7), radius: 10)
                            .animation(.easeOut(duration: 0.25), value: shown)
                        VStack(spacing: 2) {
                            Text(verbatim: String(format: "%.0f", shown))
                                .font(.system(size: 60, weight: .black, design: .rounded))
                                .foregroundStyle(speedColor(shown))
                            Text(verbatim: "Mbps").font(.headline).foregroundStyle(.secondary)
                            Text(tester.phase).font(.subheadline.bold()).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 240, height: 240)
                    .environment(\.layoutDirection, .leftToRight)

                    HStack(spacing: 10) {
                        SummaryBox(title: "تحميل", value: tester.down.map { String(format: "%.0f", $0) } ?? "-", color: speedColor(tester.down))
                        SummaryBox(title: "رفع", value: tester.up.map { String(format: "%.0f", $0) } ?? "-", color: speedColor(tester.up.map { $0 * 3 }))
                        SummaryBox(title: "بنق ms", value: tester.ping.map { String(format: "%.0f", $0) } ?? "-", color: (tester.ping ?? 999) < 40 ? MetricSpec.colors[0] : (tester.ping ?? 999) < 80 ? MetricSpec.colors[2] : MetricSpec.colors[4])
                    }

                    if let e = tester.error { Text(e).foregroundStyle(.red).font(.footnote) }

                    Button {
                        if tester.running { tester.stop() } else { Task { await runAndSave() } }
                    } label: {
                        Text(tester.running ? "إيقاف" : "ابدأ الاختبار")
                            .font(.title3.weight(.heavy))
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tester.running ? .red : .orange)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } footer: {
                Text("الاختبار عن طريق سيرفرات Cloudflare، ويستهلك تقريباً 200 إلى 600 MB حسب سرعتك. السرعة ممكن تختلف عن الواي فاي إذا الجهاز بعيد عن الراوتر.")
            }

            if !results.isEmpty {
                Section("النتائج السابقة") {
                    ForEach(results.reversed()) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                Text(verbatim: [r.band.map { "B\($0)" }, r.nr ? "5G" : "4G", r.rsrp.map { "RSRP \(Int($0))" }, r.sinr.map { "SINR \(Int($0))" }]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption.bold())
                            }
                            Spacer()
                            Text(verbatim: String(format: "↓%.0f ↑%.0f", r.down, r.up))
                                .font(.headline.monospacedDigit()).foregroundStyle(speedColor(r.down))
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    Button(role: .destructive) { resultsJSON = "[]" } label: { Label("مسح النتائج", systemImage: "trash") }
                }
            }
        }
        .navigationTitle("اختبار السرعة")
        .onDisappear { tester.stop() }
    }

    private func runAndSave() async {
        await tester.run()
        guard let d = tester.down, let u = tester.up else { return }
        let s = store.snap
        var list = results
        list.append(SpeedResult(down: d, up: u, ping: tester.ping, band: s.s("band"), rsrp: Fmt.num(s.s("rsrp")), sinr: Fmt.num(s.s("sinr")), nr: s.hasNR))
        if list.count > 50 { list.removeFirst(list.count - 50) }
        if let data = try? JSONEncoder().encode(list) { resultsJSON = String(decoding: data, as: UTF8.self) }
    }
}
