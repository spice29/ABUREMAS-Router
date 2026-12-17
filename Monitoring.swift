import SwiftUI
import Charts
import UserNotifications
import UIKit

// MARK: - مسجّل الإشارة

/// قراءة وحدة محفوظة في السجل
struct LogEntry: Codable, Identifiable, Hashable {
    var id: Date { date }
    let date: Date
    let rsrp: Double?
    let sinr: Double?
    let rsrq: Double?
    let nrrsrp: Double?
    let nrsinr: Double?
    let band: String?
    let pci: String?
    let cell: String?
    let enb: String?
    let nr: Bool
    let down: Double?   // Mbps
    let up: Double?     // Mbps
}

/// يسجّل الإشارة كل فترة ويحفظها في ملف داخل التطبيق (آخر 7 أيام)
@MainActor
final class SignalLogger: ObservableObject {
    @AppStorage("logEnabled") var enabled = true
    @AppStorage("logEvery") var every: Double = 30   // ثواني
    @Published private(set) var entries: [LogEntry] = []
    private var lastSave = Date.distantPast
    private let keepDays: Double = 7

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("signal-log.json")
    }

    init() {
        if let d = try? Data(contentsOf: fileURL), let e = try? JSONDecoder().decode([LogEntry].self, from: d) { entries = e }
    }

    func record(_ s: Snapshot) {
        guard enabled else { return }
        let now = Date()
        if let last = entries.last, now.timeIntervalSince(last.date) < every { return }
        func mbps(_ k: String) -> Double? { Fmt.num(s.traffic[k]).map { $0 * 8 / 1_000_000 } }
        entries.append(LogEntry(
            date: now,
            rsrp: Fmt.num(s.s("rsrp")), sinr: Fmt.num(s.s("sinr")), rsrq: Fmt.num(s.s("rsrq")),
            nrrsrp: Fmt.num(s.s("nrrsrp")), nrsinr: Fmt.num(s.s("nrsinr")),
            band: s.s("band"), pci: s.s("pci"), cell: s.s("cell_id"), enb: s.s("enodeb_id"),
            nr: s.hasNR, down: mbps("CurrentDownloadRate"), up: mbps("CurrentUploadRate")))
        let cutoff = now.addingTimeInterval(-keepDays * 86400)
        if let f = entries.first, f.date < cutoff { entries.removeAll { $0.date < cutoff } }
        if now.timeIntervalSince(lastSave) > 120 { save() }
    }

    func save() {
        lastSave = Date()
        if let d = try? JSONEncoder().encode(entries) { try? d.write(to: fileURL, options: .atomic) }
    }

    func clear() { entries = []; save() }

    func range(_ hours: Double) -> [LogEntry] {
        let from = Date().addingTimeInterval(-hours * 3600)
        return entries.filter { $0.date >= from }
    }

    /// ملف CSV للمشاركة
    func exportCSV() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Cellix-signal-log.csv")
        let f = ISO8601DateFormatter()
        func v(_ d: Double?) -> String { d.map { String(format: "%.1f", $0) } ?? "" }
        var out = "time,rsrp,sinr,rsrq,nr_rsrp,nr_sinr,5g,band,pci,cell_id,enb,down_mbps,up_mbps\n"
        for e in entries {
            out += [f.string(from: e.date), v(e.rsrp), v(e.sinr), v(e.rsrq), v(e.nrrsrp), v(e.nrsinr), e.nr ? "1" : "0",
                    e.band ?? "", e.pci ?? "", e.cell ?? "", e.enb ?? "", v(e.down), v(e.up)].joined(separator: ",") + "\n"
        }
        try? out.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

/// ملخص فترة من السجل
struct LogSummary {
    let count: Int
    let avgRSRP: Double?
    let avgSINR: Double?
    let nrShare: Double       // نسبة وقت 5G
    let nrDrops: Int          // كم مرة طاح 5G
    let maxDown: Double?
    let bandChanges: Int

    init(_ e: [LogEntry]) {
        count = e.count
        func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
        avgRSRP = avg(e.compactMap(\.rsrp))
        avgSINR = avg(e.compactMap(\.sinr))
        nrShare = e.isEmpty ? 0 : Double(e.filter(\.nr).count) / Double(e.count)
        var drops = 0, changes = 0
        for i in e.indices.dropFirst() {
            if e[i - 1].nr && !e[i].nr { drops += 1 }
            if e[i - 1].band != e[i].band { changes += 1 }
        }
        nrDrops = drops
        bandChanges = changes
        maxDown = e.compactMap(\.down).max()
    }
}

struct LoggerView: View {
    @EnvironmentObject var store: RouterStore
    @ObservedObject var logger: SignalLogger
    @State private var hours: Double = 6
    @State private var keepAwake = false
    @State private var confirmClear = false
    @State private var csv: URL? = nil

    var body: some View {
        let data = logger.range(hours)
        let sum = LogSummary(data)
        List {
            Section {
                Picker("الفترة", selection: $hours) {
                    Text("ساعة").tag(1.0); Text("6 ساعات").tag(6.0); Text("24 ساعة").tag(24.0); Text("أسبوع").tag(168.0)
                }
                .pickerStyle(.segmented)
            }

            Section("الملخص") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    SummaryBox(title: "متوسط RSRP", value: sum.avgRSRP.map { String(format: "%.0f", $0) } ?? "-", color: MetricSpec.color(.rsrp, sum.avgRSRP))
                    SummaryBox(title: "متوسط SINR", value: sum.avgSINR.map { String(format: "%.1f", $0) } ?? "-", color: MetricSpec.color(.sinr, sum.avgSINR))
                    SummaryBox(title: "وقت 5G", value: "\(Int(sum.nrShare * 100))%", color: sum.nrShare > 0.8 ? MetricSpec.colors[0] : sum.nrShare > 0.4 ? MetricSpec.colors[2] : MetricSpec.colors[4])
                    SummaryBox(title: "سقوط 5G", value: "\(sum.nrDrops)", color: sum.nrDrops == 0 ? MetricSpec.colors[0] : sum.nrDrops < 4 ? MetricSpec.colors[2] : MetricSpec.colors[4])
                    SummaryBox(title: "تغيير الباند", value: "\(sum.bandChanges)", color: .cyan)
                    SummaryBox(title: "أعلى تحميل", value: sum.maxDown.map { String(format: "%.0f Mbps", $0) } ?? "-", color: .green)
                }
                .padding(.vertical, 4)
            }

            if data.count > 1 {
                Section("RSRP و SINR") {
                    Chart {
                        ForEach(data) { e in
                            if let v = e.rsrp { LineMark(x: .value("t", e.date), y: .value("RSRP", v), series: .value("k", "RSRP")).foregroundStyle(.cyan) }
                            if let v = e.sinr { LineMark(x: .value("t", e.date), y: .value("SINR", v), series: .value("k", "SINR")).foregroundStyle(.orange) }
                        }
                    }
                    .frame(height: 200)
                    .environment(\.layoutDirection, .leftToRight)
                    HStack(spacing: 14) {
                        Label("RSRP", systemImage: "circle.fill").foregroundStyle(.cyan)
                        Label("SINR", systemImage: "circle.fill").foregroundStyle(.orange)
                    }
                    .font(.caption.bold())
                }
                Section("حالة 5G والسرعة") {
                    Chart {
                        ForEach(data) { e in
                            BarMark(x: .value("t", e.date), y: .value("5G", e.nr ? 1 : 0.25))
                                .foregroundStyle(e.nr ? Color.purple : Color.red.opacity(0.8))
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 50)
                    .environment(\.layoutDirection, .leftToRight)
                    Chart {
                        ForEach(data) { e in
                            if let d = e.down { AreaMark(x: .value("t", e.date), y: .value("Mbps", d)).foregroundStyle(.green.opacity(0.5)) }
                        }
                    }
                    .frame(height: 120)
                    .environment(\.layoutDirection, .leftToRight)
                    Text("البنفسجي = 5G شغال · الأحمر = 4G بس. السرعة هنا هي استهلاكك الفعلي وقتها، مو أقصى سرعة.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Section { Text("ما فيه قراءات كافية في هالفترة. خل التطبيق مفتوح شوي ويبدأ يسجل.").foregroundStyle(.secondary) }
            }

            Section {
                Toggle("التسجيل شغال", isOn: $logger.enabled)
                Picker("سجّل كل", selection: $logger.every) {
                    Text("10 ثواني").tag(10.0); Text("30 ثانية").tag(30.0); Text("دقيقة").tag(60.0); Text("5 دقائق").tag(300.0)
                }
                Toggle("خل الشاشة شغالة وقت التسجيل", isOn: $keepAwake)
                    .onChange(of: keepAwake) { UIApplication.shared.isIdleTimerDisabled = $0 }
            } header: { Text("الإعدادات") } footer: {
                Text("iOS يوقف التطبيقات بالخلفية، فالتسجيل يشتغل والتطبيق مفتوح. للتسجيل طول الليل: شغّل خيار الشاشة وحط الجهاز على الشاحن. يحفظ آخر 7 أيام (\(logger.entries.count) قراءة).")
            }

            Section {
                if let csv {
                    ShareLink(item: csv) { Label("شارك ملف CSV", systemImage: "square.and.arrow.up") }
                } else {
                    Button { csv = logger.exportCSV() } label: { Label("جهّز ملف CSV للتصدير", systemImage: "doc.badge.arrow.up") }
                }
                Button(role: .destructive) { confirmClear = true } label: { Label("مسح السجل", systemImage: "trash") }
            }
        }
        .navigationTitle("سجل الإشارة")
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; logger.save() }
        .confirmationDialog("تمسح كل السجل؟ ما يرجع.", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("امسح", role: .destructive) { logger.clear() }
        }
    }
}

struct SummaryBox: View {
    let title: String
    let value: String
    let color: Color
    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
            Text(verbatim: value).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.7), lineWidth: 1.5))
    }
}

extension MetricSpec {
    static func color(_ spec: MetricSpec, _ v: Double?) -> Color {
        let l = spec.level(v); return l < 0 ? .gray : colors[l]
    }
}

// MARK: - التنبيهات

@MainActor
final class AlertCenter: ObservableObject {
    @AppStorage("alert5G") var on5G = false
    @AppStorage("alert5GDelay") var dropDelay: Double = 120   // ثواني
    @AppStorage("alertWeak") var onWeak = false
    @AppStorage("alertWeakLimit") var weakLimit: Double = -105
    @AppStorage("alertDisconnect") var onDisconnect = false
    @AppStorage("alertUsage") var onUsage = false
    @AppStorage("autoRestore5G") var autoRestore = false
    @AppStorage("autoRestoreMinutes") var restoreMinutes: Double = 3
    @AppStorage("autoReboot5G") var autoReboot = false
    @AppStorage("autoRebootMinutes") var autoRebootMinutes: Double = 10

    private var lastNR: Bool? = nil
    private var nrLostAt: Date? = nil
    private var dropNotified = false
    private var lastFired: [String: Date] = [:]
    private var lastAutoReboot = Date.distantPast
    private var lastRestore = Date.distantPast
    private var weakSince: Date? = nil

    init() {
        UNUserNotificationCenter.current().delegate = NotifDelegate.shared
    }

    func checkUsage(_ month: [String: String]) {
        let limit = UserDefaults.standard.double(forKey: "usageLimitGB")
        guard onUsage, limit > 0 else { return }
        let gb = ((Fmt.num(month["CurrentMonthDownload"]) ?? 0) + (Fmt.num(month["CurrentMonthUpload"]) ?? 0)) / 1_073_741_824
        if gb >= limit * 0.9 {
            fire("usage", "الاستهلاك قرّب من الحد 📊", String(format: "استهلكت %.1f GB من %.0f GB", gb, limit), cooldown: 86400)
        }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func fire(_ key: String, _ title: String, _ body: String, cooldown: Double = 300) {
        if let t = lastFired[key], Date().timeIntervalSince(t) < cooldown { return }
        lastFired[key] = Date()
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key + "\(Date().timeIntervalSince1970)", content: c, trigger: nil))
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    func check(_ s: Snapshot, store: RouterStore) {
        let nr = s.hasNR
        if let was = lastNR {
            if was && !nr {
                nrLostAt = Date()
                dropNotified = false
            } else if !was && nr {
                // تنبيه الرجوع بس إذا كان جاك تنبيه إنه طاح
                if on5G && dropNotified, let lost = nrLostAt {
                    let mins = max(1, Int(Date().timeIntervalSince(lost) / 60))
                    fire("5gback", "رجع 5G ✅", "الفايف جي رجع بعد ما كان طايح \(mins) دقيقة", cooldown: 0)
                }
                nrLostAt = nil
                dropNotified = false
            }
        }
        lastNR = nr

        // تنبيه السقوط بس إذا ضل طايح المدة اللي اخترتها (عشان السقوط اللحظي ما يزعجك)
        if on5G, !nr, !dropNotified, let lost = nrLostAt, Date().timeIntervalSince(lost) >= dropDelay {
            dropNotified = true
            let mins = max(1, Int(Date().timeIntervalSince(lost) / 60))
            fire("5g", "طاح 5G ⚠️", "الراوتر على 4G بس من \(mins) دقيقة" + (s.s("band").map { " (B\($0))" } ?? ""), cooldown: 0)
        }

        // يرجّع 5G تلقائياً بالقفل على باند المرساة (مرة كل نص ساعة كحد أقصى)
        if autoRestore, !store.busy, let lost = nrLostAt, Date().timeIntervalSince(lost) > restoreMinutes * 60,
           Date().timeIntervalSince(lastRestore) > 1800 {
            lastRestore = Date()
            fire("restore5g", "أحاول أرجّع 5G 🔁", "5G طايح من \(Int(restoreMinutes)) دقائق، بقفل على باند تشغيل 5G", cooldown: 0)
            Task { _ = await store.enable5G(quiet: true) }
        }

        // ريستارت تلقائي إذا 5G طايح مدة طويلة (مرة وحدة بالساعة كحد أقصى)
        if autoReboot, let lost = nrLostAt, Date().timeIntervalSince(lost) > autoRebootMinutes * 60,
           Date().timeIntervalSince(lastAutoReboot) > 3600 {
            lastAutoReboot = Date(); nrLostAt = nil
            fire("autoreboot", "ريستارت تلقائي 🔄", "5G طايح من \(Int(autoRebootMinutes)) دقيقة، أعدت تشغيل الراوتر", cooldown: 0)
            Task { _ = await store.reboot() }
        }

        if onWeak, let r = Fmt.num(s.s("rsrp")) {
            if r < weakLimit {
                if weakSince == nil { weakSince = Date() }
                if let w = weakSince, Date().timeIntervalSince(w) > 60 {
                    fire("weak", "الإشارة ضعيفة 📉", "RSRP صار \(Int(r)) dBm من أكثر من دقيقة", cooldown: 900)
                }
            } else { weakSince = nil }
        }
    }

    func disconnected() {
        if onDisconnect { fire("disc", "انقطع الاتصال بالراوتر ❌", "ما قدرت أوصل للراوتر", cooldown: 600) }
    }
}

struct AlertsView: View {
    @ObservedObject var alerts: AlertCenter
    var body: some View {
        List {
            Section {
                Toggle("لما يطيح 5G أو يرجع", isOn: $alerts.on5G)
                if alerts.on5G {
                    Picker("نبهني إذا طاح أكثر من", selection: $alerts.dropDelay) {
                        Text("30 ثانية").tag(30.0); Text("دقيقة").tag(60.0); Text("دقيقتين").tag(120.0)
                        Text("5 دقائق").tag(300.0); Text("10 دقائق").tag(600.0)
                    }
                }
                Toggle("لما تضعف الإشارة", isOn: $alerts.onWeak)
                if alerts.onWeak {
                    Stepper(value: $alerts.weakLimit, in: -125 ... -80, step: 1) {
                        Text("RSRP أقل من \(Int(alerts.weakLimit)) dBm").environment(\.layoutDirection, .leftToRight)
                    }
                }
                Toggle("لما ينقطع الاتصال بالراوتر", isOn: $alerts.onDisconnect)
                Toggle("لما يقرب الاستهلاك من الحد", isOn: $alerts.onUsage)
            } header: { Text("التنبيهات") } footer: {
                Text("السقوط اللحظي (ثواني) ما يطلع له تنبيه. التنبيهات تشتغل والتطبيق مفتوح أو قبل لا يوقفه iOS بالخلفية.")
            }
            Section {
                Toggle("رجّع 5G تلقائياً إذا طاح", isOn: $alerts.autoRestore)
                if alerts.autoRestore {
                    Stepper(value: $alerts.restoreMinutes, in: 1 ... 30, step: 1) {
                        Text("بعد \(Int(alerts.restoreMinutes)) دقيقة من السقوط")
                    }
                }
            } footer: {
                Text("يقفل على باند تشغيل 5G (مثل B20) ويطفي «4G فقط»، بدون ريستارت. مرة كل نص ساعة كحد أقصى، وإذا ما زبط يرجّع إعدادك.")
            }
            Section {
                Toggle("ريستارت تلقائي إذا طاح 5G", isOn: $alerts.autoReboot)
                if alerts.autoReboot {
                    Stepper(value: $alerts.autoRebootMinutes, in: 3 ... 60, step: 1) {
                        Text("بعد \(Int(alerts.autoRebootMinutes)) دقيقة من السقوط")
                    }
                }
            } footer: {
                Text("مرة وحدة بالساعة كحد أقصى عشان ما يدخل الراوتر في دوامة ريستارت. يحتاج كلمة المرور محفوظة.")
            }
        }
        .navigationTitle("التنبيهات")
        .onChange(of: alerts.on5G) { if $0 { alerts.requestPermission() } }
        .onChange(of: alerts.onWeak) { if $0 { alerts.requestPermission() } }
        .onChange(of: alerts.onDisconnect) { if $0 { alerts.requestPermission() } }
        .onChange(of: alerts.onUsage) { if $0 { alerts.requestPermission() } }
        .onChange(of: alerts.autoReboot) { if $0 { alerts.requestPermission() } }
        .onChange(of: alerts.autoRestore) { if $0 { alerts.requestPermission() } }
    }
}

/// يخلي التنبيه يطلع حتى والتطبيق مفتوح
final class NotifDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotifDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}
