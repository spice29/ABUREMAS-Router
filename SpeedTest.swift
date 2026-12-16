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

/// سيرفر الاختبار
enum SpeedServer: String, CaseIterable, Identifiable {
    case apple, cloudflare
    var id: String { rawValue }
    var name: String { self == .apple ? "Apple" : "Cloudflare" }
    var host: String { self == .apple ? "mensura.cdn-apple.com" : "speed.cloudflare.com" }
    /// ملف كبير للتحميل (Apple: نفس سيرفر أداة networkQuality في iOS/macOS)
    var downURL: URL { URL(string: self == .apple ? "https://mensura.cdn-apple.com/api/v1/gm/large" : "https://speed.cloudflare.com/__down?bytes=25000000")! }
    var upURL: URL { URL(string: self == .apple ? "https://mensura.cdn-apple.com/api/v1/gm/slurp" : "https://speed.cloudflare.com/__up")! }
    var other: SpeedServer { self == .apple ? .cloudflare : .apple }
}

/// اختبار سرعة بعدة اتصالات متوازية، والبنق بزمن فتح اتصال TCP
final class SpeedTester: NSObject, ObservableObject, URLSessionDataDelegate {
    @Published var running = false
    @Published var phase = ""
    @Published var live: Double = 0
    @Published var down: Double? = nil
    @Published var up: Double? = nil
    @Published var ping: Double? = nil
    @Published var jitter: Double? = nil
    @Published var error: String? = nil
    @Published var usedServer: SpeedServer? = nil

    private let lock = NSLock()
    private var bytes: Int64 = 0
    private var badStatus = 0
    private var stopFlag = false
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.timeoutIntervalForRequest = 20
        c.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }()

    // عدّ البايتات لحظياً
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let h = response as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            lock.lock(); badStatus += 1; lock.unlock()
            completionHandler(.cancel); return
        }
        completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); bytes += Int64(data.count); lock.unlock()
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.lock(); bytes += bytesSent; lock.unlock()
    }

    private func readBytes() -> Int64 { lock.lock(); defer { lock.unlock() }; return bytes }
    private func reset() { lock.lock(); bytes = 0; badStatus = 0; lock.unlock() }

    func stop() { stopFlag = true }

    @MainActor
    func run(server: SpeedServer) async {
        running = true; error = nil; down = nil; up = nil; ping = nil; jitter = nil; live = 0; stopFlag = false; usedServer = server
        defer { running = false; phase = ""; live = 0 }

        // البنق: زمن فتح اتصال TCP (مثل الـping الحقيقي)، نتجاهل أول محاولة (DNS)
        phase = "البنق..."
        var srv = server
        var pings = await measurePing(host: srv.host)
        if pings.isEmpty { srv = srv.other; usedServer = srv; pings = await measurePing(host: srv.host) }
        guard !pings.isEmpty else { error = "ما قدرت أوصل لسيرفرات الاختبار. تأكد إن النت شغال."; return }
        let sorted = pings.sorted()
        ping = sorted[sorted.count / 2]
        if pings.count > 1 { jitter = zip(pings.dropFirst(), pings).map { abs($0 - $1) }.reduce(0, +) / Double(pings.count - 1) }
        if stopFlag { return }

        phase = "التحميل..."
        let firstURL = srv.downURL
        var d = await measure(seconds: 12, streams: 6) { [weak self] in self?.session.dataTask(with: firstURL) }
        if d == nil && !stopFlag {
            srv = srv.other; usedServer = srv
            phase = "التحميل (سيرفر ثاني)..."
            let secondURL = srv.downURL
            d = await measure(seconds: 12, streams: 6) { [weak self] in self?.session.dataTask(with: secondURL) }
        }
        down = d
        if stopFlag { return }

        phase = "الرفع..."
        let blob = Data(count: 8_000_000)
        let upURL = srv.upURL
        up = await measure(seconds: 10, streams: 4) { [weak self] in
            var r = URLRequest(url: upURL)
            r.httpMethod = "POST"
            r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            return self?.session.uploadTask(with: r, from: blob)
        }
        if down == nil || up == nil { error = "جزء من الاختبار ما نجح. جرّب مرة ثانية أو غيّر السيرفر." }
    }

    private func measurePing(host: String) async -> [Double] {
        var out: [Double] = []
        for i in 0..<7 {
            if let ms = await TCPPing.measure(host: host, port: 443, timeout: 3), i > 0 { out.append(ms) }
        }
        return out
    }

    /// يشغّل عدة اتصالات، وكل اتصال يخلص يبدأ بداله واحد جديد.
    /// السرعة تنحسب بعد أول ثانيتين (فترة فتح الاتصالات وتسارع TCP).
    @MainActor
    private func measure(seconds: Double, streams: Int, make: @escaping () -> URLSessionTask?) async -> Double? {
        reset()
        var tasks: [URLSessionTask] = (0..<streams).compactMap { _ in make() }
        tasks.forEach { $0.resume() }
        let start = Date()
        let warm: Double = 2
        var warmBytes: Int64 = -1
        var lastBytes: Int64 = 0, lastTime = start
        while !stopFlag {
            try? await Task.sleep(nanoseconds: 200_000_000)
            let now = Date(), b = readBytes(), el = now.timeIntervalSince(start)
            let inst = Double(b - lastBytes) * 8 / 1_000_000 / max(0.05, now.timeIntervalSince(lastTime))
            live = live == 0 ? inst : live * 0.7 + inst * 0.3
            lastBytes = b; lastTime = now
            if warmBytes < 0 && el >= warm { warmBytes = b }
            for i in tasks.indices where tasks[i].state == .completed {
                if let t = make() { t.resume(); tasks[i] = t }
            }
            if el >= seconds { break }
        }
        tasks.forEach { $0.cancel() }
        let el = Date().timeIntervalSince(start), total = readBytes()
        guard warmBytes >= 0, el > warm, total > 1_000_000 else { return nil }
        return Double(total - warmBytes) * 8 / 1_000_000 / (el - warm)
    }
}

struct SpeedTestView: View {
    @EnvironmentObject var store: RouterStore
    @StateObject private var tester = SpeedTester()
    @AppStorage("speedResults") private var resultsJSON = "[]"
    @AppStorage("speedServer") private var server = SpeedServer.apple.rawValue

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
                    HStack {
                        if let j = tester.jitter { Text(verbatim: String(format: "Jitter %.0f ms", j)) }
                        Spacer()
                        if let u = tester.usedServer { Text(verbatim: "Server: " + u.name) }
                    }
                    .font(.caption.bold()).foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)

                    Picker("السيرفر", selection: $server) {
                        ForEach(SpeedServer.allCases) { Text(verbatim: $0.name).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(tester.running)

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
                Text("سيرفر Apple هو نفس اللي يستخدمه iOS لقياس جودة الشبكة، وغالباً أقرب لك. إذا فشل سيرفر يجرب الثاني تلقائياً. يستهلك تقريباً 200 إلى 700 MB حسب سرعتك. للقياس الأدق خل الجهاز قريب من الراوتر.")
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
        await tester.run(server: SpeedServer(rawValue: server) ?? .apple)
        guard let d = tester.down, let u = tester.up else { return }
        let s = store.snap
        var list = results
        list.append(SpeedResult(down: d, up: u, ping: tester.ping, band: s.s("band"), rsrp: Fmt.num(s.s("rsrp")), sinr: Fmt.num(s.s("sinr")), nr: s.hasNR))
        if list.count > 50 { list.removeFirst(list.count - 50) }
        if let data = try? JSONEncoder().encode(list) { resultsJSON = String(decoding: data, as: UTF8.self) }
    }
}
