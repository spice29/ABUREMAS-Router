import SwiftUI
import Charts
import CoreImage.CIFilterBuiltins
import AudioToolbox
import UIKit

// MARK: - طلبات عامة

extension RouterStore {
    /// GET مع إعادة الجلسة تلقائياً
    func fetch(_ path: String) async throws -> String {
        try await withSession { try await client.getChecked(path) }
    }
    /// POST يرجع النص كامل مع إعادة الجلسة تلقائياً
    func postText(_ path: String, _ inner: String) async throws -> String {
        try await withSession { try await client.postRaw(path, inner) }
    }
}

func errText(_ e: Error) -> String { "❌ " + ((e as? LocalizedError)?.errorDescription ?? e.localizedDescription) }

// MARK: - صفحة الأدوات

struct ToolsView: View {
    @EnvironmentObject var store: RouterStore
    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 12) {
                NavigationLink { LoggerView(logger: store.logger) } label: {
                    ToolCard(icon: "waveform.path.ecg", title: "سجل الإشارة", sub: "الإشارة و5G لساعات", color: .cyan)
                }
                NavigationLink { AlignmentView() } label: {
                    ToolCard(icon: "scope", title: "توجيه الراوتر", sub: "دوّر أحسن مكان", color: .green)
                }
                NavigationLink { SpeedTestView() } label: {
                    ToolCard(icon: "gauge.with.dots.needle.67percent", title: "اختبار السرعة", sub: "تحميل · رفع · بنق", color: .orange)
                }
                NavigationLink { PingView() } label: {
                    ToolCard(icon: "speedometer", title: "البنق", sub: "سيرفرات وألعاب", color: .yellow)
                }
                NavigationLink { DevicesView() } label: {
                    ToolCard(icon: "laptopcomputer.and.iphone", title: "الأجهزة المتصلة", sub: "مين على الشبكة", color: .blue)
                }
                NavigationLink { SMSView() } label: {
                    ToolCard(icon: "message.fill", title: "الرسائل", sub: "رسائل الشريحة", color: .mint)
                }
                NavigationLink { UsageView() } label: {
                    ToolCard(icon: "chart.pie.fill", title: "الاستهلاك", sub: "استهلاك الشهر والحد", color: .pink)
                }
                NavigationLink { TowerView() } label: {
                    ToolCard(icon: "antenna.radiowaves.left.and.right.circle.fill", title: "معلومات البرج", sub: "eNB · Cell · الأبراج", color: .purple)
                }
                NavigationLink { WiFiView() } label: {
                    ToolCard(icon: "wifi", title: "الواي فاي", sub: "الرقم السري وباركود للضيوف", color: .teal)
                }
                NavigationLink { WeeklyReportView() } label: {
                    ToolCard(icon: "calendar.badge.clock", title: "التقرير الأسبوعي", sub: "الفايف جي خلال الأسبوع", color: .indigo)
                }
                NavigationLink { AlertsView(alerts: store.alerts) } label: {
                    ToolCard(icon: "bell.badge.fill", title: "التنبيهات", sub: "5G · ضعف · انقطاع", color: .red)
                }
            }
            .padding()
        }
        .navigationTitle("الأدوات")
    }
}

struct ToolCard: View {
    let icon: String, title: String, sub: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(Circle().fill(color.opacity(0.18)))
            Text(title).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(.primary)
            Text(sub).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20).fill(LinearGradient(colors: [color.opacity(0.18), Color.white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(color.opacity(0.5), lineWidth: 1.5))
    }
}

// MARK: - توجيه الراوتر

struct AlignmentView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("alignMetric") private var metric = "rsrp"
    @AppStorage("alignSound") private var sound = true
    @State private var best: Double? = nil
    @State private var oldInterval: Double = 2
    @State private var beeper: Task<Void, Never>? = nil

    private var spec: MetricSpec {
        switch metric {
        case "sinr", "nrsinr": return .sinr
        default: return .rsrp
        }
    }
    private var value: Double? { Fmt.num(store.snap.s(metric)) }

    var body: some View {
        let lvl = spec.level(value)
        let color = lvl < 0 ? Color.gray : MetricSpec.colors[lvl]
        VStack(spacing: 18) {
            Picker("القراءة", selection: $metric) {
                Text("RSRP").tag("rsrp"); Text("SINR").tag("sinr"); Text("5G RSRP").tag("nrrsrp"); Text("5G SINR").tag("nrsinr")
            }
            .pickerStyle(.segmented)

            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 22)
                Circle().trim(from: 0, to: spec.fraction(value))
                    .stroke(color, style: StrokeStyle(lineWidth: 22, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(0.8), radius: 14)
                    .animation(.easeOut(duration: 0.5), value: value)
                VStack(spacing: 4) {
                    Text(verbatim: value.map { String(format: spec.key == "sinr" ? "%.1f" : "%.0f", $0) } ?? "--")
                        .font(.system(size: 86, weight: .black, design: .rounded))
                        .foregroundStyle(color)
                        .minimumScaleFactor(0.4).lineLimit(1)
                    Text(verbatim: spec.unit).font(.title3.bold()).foregroundStyle(.secondary)
                    Text(lvl < 0 ? "ما فيه قراءة" : MetricSpec.labels[lvl])
                        .font(.title2.weight(.heavy))
                        .padding(.horizontal, 16).padding(.vertical, 5)
                        .background(Capsule().fill(color)).foregroundStyle(.black)
                }
                .padding(30)
            }
            .frame(maxWidth: 360)
            .environment(\.layoutDirection, .leftToRight)

            HStack(spacing: 12) {
                SummaryBox(title: "أفضل قراءة", value: best.map { String(format: "%.0f", $0) } ?? "-", color: MetricSpec.color(spec, best))
                SummaryBox(title: "الباند", value: store.snap.s("band").map { "B\($0)" } ?? "-", color: .cyan)
                SummaryBox(title: "5G", value: store.snap.hasNR ? "شغال" : "لا", color: store.snap.hasNR ? .purple : .red)
            }

            HStack {
                Toggle(isOn: $sound) { Label("صوت واهتزاز", systemImage: "speaker.wave.2.fill") }
                Button("صفّر الأفضل") { best = nil }.buttonStyle(.bordered)
            }

            Text("حرّك الراوتر شوي شوي وانتظر 3 ثواني بكل مكان. كل ما تسرع النقرات معناها الإشارة أحسن.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .padding()
        .navigationTitle("توجيه الراوتر")
        .onAppear {
            oldInterval = store.interval
            store.interval = 1
            UIApplication.shared.isIdleTimerDisabled = true
            startBeeper()
        }
        .onDisappear {
            store.interval = oldInterval
            UIApplication.shared.isIdleTimerDisabled = false
            beeper?.cancel()
        }
        .onChange(of: value) { v in
            guard let v else { return }
            if best == nil || v > best! {
                if best != nil && sound { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                best = v
            }
        }
        .onChange(of: metric) { _ in best = nil }
    }

    /// نقرات أسرع كل ما كانت الإشارة أحسن (مثل جهاز Geiger)
    private func startBeeper() {
        beeper?.cancel()
        beeper = Task { @MainActor in
            let impact = UIImpactFeedbackGenerator(style: .rigid)
            while !Task.isCancelled {
                let l = spec.level(value)
                let gap: Double = [0.15, 0.3, 0.55, 0.85, 1.3][max(0, min(4, l < 0 ? 4 : l))]
                if sound && l >= 0 {
                    AudioServicesPlaySystemSound(1104)
                    impact.impactOccurred(intensity: CGFloat(1.0 - Double(l) * 0.18))
                }
                try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
            }
        }
    }
}

// MARK: - الأجهزة المتصلة

struct ConnectedDevice: Identifiable {
    var id: String { mac.isEmpty ? ip : mac }
    let name: String, ip: String, mac: String
    let wifi: Bool?
    let active: Bool
    let seconds: String?
}

struct DevicesView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("deviceNames") private var namesJSON = "{}"
    @State private var devices: [ConnectedDevice] = []
    @State private var loading = false
    @State private var error: String? = nil
    @State private var renaming: ConnectedDevice? = nil
    @State private var newName = ""

    private var names: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(namesJSON.utf8))) ?? [:]
    }

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.red) } }
            Section {
                ForEach(devices.sorted { ($0.active ? 0 : 1, $0.ip) < ($1.active ? 0 : 1, $1.ip) }) { d in
                    HStack(spacing: 12) {
                        Image(systemName: d.wifi == false ? "cable.connector" : "wifi")
                            .foregroundStyle(d.active ? .green : .gray)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(names[d.mac] ?? (d.name.isEmpty ? "جهاز بدون اسم" : d.name)).font(.headline)
                            Text(verbatim: d.ip + (d.mac.isEmpty ? "" : "  ·  " + d.mac))
                                .font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let t = Fmt.duration(d.seconds) { Text(t).font(.caption).foregroundStyle(.secondary) }
                    }
                    .contextMenu {
                        Button { newName = names[d.mac] ?? d.name; renaming = d } label: { Label("سمّه", systemImage: "pencil") }
                        Button { UIPasteboard.general.string = d.mac } label: { Label("انسخ MAC", systemImage: "doc.on.doc") }
                        Button { UIPasteboard.general.string = d.ip } label: { Label("انسخ IP", systemImage: "doc.on.doc") }
                    }
                }
            } header: {
                Text("\(devices.filter(\.active).count) متصل الحين · \(devices.count) بالمجموع")
            } footer: {
                Text("اضغط مطوّل على أي جهاز عشان تسمّيه أو تنسخ عنوانه. الأسماء تنحفظ في جهازك بس.")
            }
        }
        .overlay { if loading && devices.isEmpty { ProgressView() } }
        .navigationTitle("الأجهزة المتصلة")
        .refreshable { await load() }
        .task { await load() }
        .alert("اسم الجهاز", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("مثلاً: آيباد ريماس", text: $newName)
            Button("حفظ") {
                if let d = renaming {
                    var n = names; n[d.mac] = newName.isEmpty ? nil : newName
                    if let data = try? JSONEncoder().encode(n) { namesJSON = String(decoding: data, as: UTF8.self) }
                }
                renaming = nil
            }
            Button("إلغاء", role: .cancel) { renaming = nil }
        }
    }

    private func load() async {
        loading = true; defer { loading = false }
        var list: [[String: String]] = []
        var lastErr: Error? = nil
        for path in ["/api/wlan/host-list", "/api/lan/HostInfo"] {
            do {
                let t = try await store.fetch(path)
                list = MiniXML.blocks(t, tag: "Host")
                if !list.isEmpty { break }
            } catch { lastErr = error }
        }
        devices = list.map { h in
            let name = [h["ActualName"], h["HostName"]].compactMap { $0 }.first { !$0.isEmpty } ?? ""
            let type = (h["InterfaceType"] ?? "").lowercased()
            let wifi: Bool? = type.isEmpty ? (h["AssociatedSsid"] != nil ? true : nil) : !type.contains("ethernet")
            return ConnectedDevice(name: name,
                                   ip: h["IpAddress"] ?? h["IPAddress"] ?? "-",
                                   mac: (h["MacAddress"] ?? h["MACAddress"] ?? "").uppercased(),
                                   wifi: wifi,
                                   active: h["Active"].map { $0 == "1" || $0.lowercased() == "true" } ?? true,
                                   seconds: h["AssociatedTime"])
        }
        error = devices.isEmpty ? (lastErr.map(errText) ?? "ما لقيت أجهزة. لو فيه أجهزة متصلة، أرسل لي ناتج /api/lan/HostInfo من أدوات المطوّر.") : nil
    }
}

// MARK: - الرسائل

struct SMSMessage: Identifiable, Hashable {
    var id: String { index }
    let index: String, phone: String, content: String, date: String
    var unread: Bool
}

struct SMSView: View {
    @EnvironmentObject var store: RouterStore
    @State private var messages: [SMSMessage] = []
    @State private var unread = 0
    @State private var loading = false
    @State private var error: String? = nil
    @State private var toDelete: SMSMessage? = nil

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.red) } }
            Section {
                ForEach(messages) { m in
                    NavigationLink {
                        SMSDetail(m: m)
                            .onAppear { if m.unread { Task { await markRead(m) } } }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(m.unread ? Color.blue : Color.clear).frame(width: 9, height: 9).padding(.top, 6)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(verbatim: m.phone).font(.headline)
                                    Spacer()
                                    Text(verbatim: m.date).font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(m.content).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { toDelete = m } label: { Label("حذف", systemImage: "trash") }
                    }
                }
            } header: { Text("\(messages.count) رسالة · \(unread) غير مقروءة") }
        }
        .overlay { if loading && messages.isEmpty { ProgressView() } }
        .navigationTitle("الرسائل")
        .refreshable { await load() }
        .task { await load() }
        .confirmationDialog("تحذف الرسالة من الراوتر؟ ما ترجع.", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("احذف", role: .destructive) { if let m = toDelete { Task { await delete(m) } } }
        }
    }

    private func load() async {
        loading = true; defer { loading = false }
        do {
            if let c = try? await store.fetch("/api/sms/sms-count") { unread = Int(MiniXML.tags(c)["LocalUnread"] ?? "") ?? 0 }
            let t = try await store.postText("/api/sms/sms-list",
                "<PageIndex>1</PageIndex><ReadCount>50</ReadCount><BoxType>1</BoxType><SortType>0</SortType><Ascending>0</Ascending><UnreadPreferred>0</UnreadPreferred>")
            messages = MiniXML.blocks(t, tag: "Message").map {
                SMSMessage(index: $0["Index"] ?? UUID().uuidString, phone: $0["Phone"] ?? "-", content: $0["Content"] ?? "",
                           date: $0["Date"] ?? "", unread: $0["Smstat"] == "0")
            }
            .sorted { $0.date > $1.date }
            error = nil
        } catch { self.error = errText(error) }
    }

    private func markRead(_ m: SMSMessage) async {
        _ = try? await store.postText("/api/sms/set-read", "<Index>\(m.index)</Index>")
        if let i = messages.firstIndex(of: m) { messages[i].unread = false; unread = max(0, unread - 1) }
    }

    private func delete(_ m: SMSMessage) async {
        do { _ = try await store.postText("/api/sms/delete-sms", "<Index>\(m.index)</Index>"); messages.removeAll { $0.id == m.id } }
        catch { self.error = errText(error) }
    }
}

struct SMSDetail: View {
    let m: SMSMessage
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: m.date).font(.caption).foregroundStyle(.secondary)
                Text(m.content).font(.body).textSelection(.enabled)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.08)))
                Button { UIPasteboard.general.string = m.content } label: { Label("انسخ الرسالة", systemImage: "doc.on.doc") }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(m.phone)
    }
}

// MARK: - الاستهلاك

struct UsageView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("usageLimitGB") private var limitGB: Double = 0
    @State private var month: [String: String] = [:]
    @State private var start: [String: String] = [:]
    @State private var error: String? = nil

    private var used: Double {
        (Fmt.num(month["CurrentMonthDownload"]) ?? 0) + (Fmt.num(month["CurrentMonthUpload"]) ?? 0)
    }

    var body: some View {
        let gb = used / 1_073_741_824
        let frac = limitGB > 0 ? min(1, gb / limitGB) : 0
        let color: Color = frac < 0.6 ? MetricSpec.colors[0] : frac < 0.8 ? MetricSpec.colors[2] : frac < 0.95 ? MetricSpec.colors[3] : MetricSpec.colors[4]
        List {
            if let error { Section { Text(error).foregroundStyle(.red) } }
            Section {
                VStack(spacing: 12) {
                    Text(verbatim: String(format: "%.1f GB", gb))
                        .font(.system(size: 48, weight: .black, design: .rounded))
                        .foregroundStyle(limitGB > 0 ? color : .cyan)
                    Text("استهلاك هالشهر").font(.subheadline).foregroundStyle(.secondary)
                    if limitGB > 0 {
                        ProgressView(value: frac).tint(color).scaleEffect(x: 1, y: 2.5)
                        Text(verbatim: String(format: "%.0f%% من %.0f GB · باقي %.1f GB", frac * 100, limitGB, max(0, limitGB - gb)))
                            .font(.footnote.bold()).foregroundStyle(color)
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            Section("التفاصيل") {
                row("تحميل", Fmt.size(month["CurrentMonthDownload"]))
                row("رفع", Fmt.size(month["CurrentMonthUpload"]))
                row("مدة الاتصال بالشهر", Fmt.duration(month["MonthDuration"]) ?? "-")
                row("آخر تصفير", month["MonthLastClearTime"] ?? "-")
                row("يوم بداية الدورة", start["StartDay"] ?? "-")
                if start["SetMonthData"] == "1" { row("حد الراوتر", start["DataLimit"] ?? "-") }
                row("المجموع من آخر تشغيل", Fmt.size(sumTotal()))
            }
            Section {
                Stepper(value: $limitGB, in: 0 ... 5000, step: limitGB < 100 ? 10 : 50) {
                    Text(limitGB == 0 ? "بدون حد" : "الحد: \(Int(limitGB)) GB")
                }
            } header: { Text("حد الباقة") } footer: {
                Text("الحد ينحفظ في التطبيق بس، وما يغيّر إعدادات الراوتر. فعّل تنبيه الاستهلاك من صفحة التنبيهات ويجيك تنبيه عند 90%.")
            }
        }
        .navigationTitle("الاستهلاك")
        .refreshable { await load() }
        .task { await load() }
    }

    private func sumTotal() -> String? {
        let d = Fmt.num(store.snap.traffic["TotalDownload"]) ?? 0, u = Fmt.num(store.snap.traffic["TotalUpload"]) ?? 0
        return d + u > 0 ? String(format: "%.0f", d + u) : nil
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(verbatim: v).foregroundStyle(.secondary).font(.body.monospacedDigit()) }
    }

    private func load() async {
        do {
            month = MiniXML.tags(try await store.fetch("/api/monitoring/month_statistics"))
            if let s = try? await store.fetch("/api/monitoring/start_date") { start = MiniXML.tags(s) }
            error = nil
            store.alerts.checkUsage(month)
        } catch { self.error = errText(error) }
    }
}

// MARK: - معلومات البرج

struct TowerView: View {
    @EnvironmentObject var store: RouterStore

    var body: some View {
        let s = store.snap
        let towers = towerStats(store.logger.entries)
        List {
            Section("البرج الحالي") {
                row("eNB ID", s.s("enodeb_id").map { String(Int($0) ?? 0) } ?? "-")
                row("Cell ID", s.s("cell_id") ?? "-")
                row("Sector", sector(s.s("cell_id"), s.s("enodeb_id")) ?? "-")
                row("PCI", s.s("pci") ?? "-")
                row("TAC", s.s("tac") ?? "-")
                row("Band", s.s("band").map { "B\($0)" } ?? "-")
                row("EARFCN", s.s("earfcn") ?? "-")
                row("التردد", Fmt.mhz(s.s("dlfrequency") ?? s.s("ltedlfreq")))
                if s.hasNR {
                    row("5G NR-ARFCN", s.s("nrearfcn") ?? "-")
                    row("5G التردد", Fmt.mhz(s.s("nrdlfreq")))
                }
                row("المشغّل", s.plmn["ShortName"] ?? Fmt.operators[s.s("plmn") ?? ""] ?? "-")
                Button {
                    UIPasteboard.general.string = "eNB \(s.s("enodeb_id") ?? "-") · Cell \(s.s("cell_id") ?? "-") · PCI \(s.s("pci") ?? "-") · B\(s.s("band") ?? "-")"
                } label: { Label("انسخ معلومات البرج", systemImage: "doc.on.doc") }
            }
            Section {
                if towers.isEmpty { Text("لسا ما فيه سجل كافي. خل سجل الإشارة شغال.").foregroundStyle(.secondary) }
                ForEach(towers, id: \.key) { t in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(verbatim: "eNB \(t.enb) · PCI \(t.pci)").font(.headline)
                            Spacer()
                            Text(verbatim: "\(Int(t.share * 100))%").font(.headline).foregroundStyle(.cyan)
                        }
                        HStack(spacing: 14) {
                            Text(verbatim: "RSRP \(t.rsrp.map { String(Int($0)) } ?? "-")").foregroundStyle(MetricSpec.color(.rsrp, t.rsrp))
                            Text(verbatim: "SINR \(t.sinr.map { String(format: "%.0f", $0) } ?? "-")").foregroundStyle(MetricSpec.color(.sinr, t.sinr))
                            Text(verbatim: t.bands).foregroundStyle(.secondary)
                        }
                        .font(.caption.bold())
                        ProgressView(value: t.share).tint(.cyan)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            } header: { Text("الأبراج اللي اتصلت فيها (من السجل)") } footer: {
                Text("النسبة = كم من الوقت كنت على هالبرج. يفيدك تعرف أي برج أحسن، وتقفل الباند اللي يوديك له.")
            }
        }
        .navigationTitle("معلومات البرج")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(verbatim: k); Spacer(); Text(verbatim: v).foregroundStyle(.secondary).font(.body.monospacedDigit()).textSelection(.enabled) }
    }

    private func sector(_ cell: String?, _ enb: String?) -> String? {
        guard let c = Int(cell ?? ""), let e = Int(enb ?? ""), c >= e * 256, c - e * 256 < 256 else { return nil }
        return String(c - e * 256)
    }

    struct TowerStat { let key: String; let enb: String; let pci: String; let share: Double; let rsrp: Double?; let sinr: Double?; let bands: String }

    private func towerStats(_ e: [LogEntry]) -> [TowerStat] {
        guard !e.isEmpty else { return [] }
        let groups = Dictionary(grouping: e) { "\($0.enb ?? "-")|\($0.pci ?? "-")" }
        return groups.map { key, xs in
            func avg(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
            let bands = Set(xs.compactMap(\.band)).sorted().map { "B\($0)" }.joined(separator: "+")
            return TowerStat(key: key, enb: String(Int(xs[0].enb ?? "") ?? 0), pci: xs[0].pci ?? "-",
                             share: Double(xs.count) / Double(e.count), rsrp: avg(xs.compactMap(\.rsrp)), sinr: avg(xs.compactMap(\.sinr)), bands: bands)
        }
        .sorted { $0.share > $1.share }
    }
}

// MARK: - الواي فاي + باركود QR (قراءة فقط)


struct WiFiNetwork: Identifiable {
    var id: String { index + ssid }
    let index: String, ssid: String, password: String, auth: String
    let enabled: Bool, hidden: Bool
}

struct WiFiView: View {
    @EnvironmentObject var store: RouterStore
    @State private var nets: [WiFiNetwork] = []
    @State private var loading = false
    @State private var error: String? = nil
    @State private var reveal: Set<String> = []

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.orange) } }
            ForEach(nets) { n in
                Section {
                    HStack {
                        Image(systemName: "wifi").foregroundStyle(n.enabled ? .green : .gray)
                        Text(verbatim: n.ssid).font(.headline)
                        Spacer()
                        Text(n.enabled ? "شغالة" : "مطفية").font(.caption.bold()).foregroundStyle(n.enabled ? .green : .secondary)
                    }
                    HStack {
                        Text("الرقم السري")
                        Spacer()
                        Text(verbatim: reveal.contains(n.id) ? n.password : String(repeating: "•", count: min(12, max(8, n.password.count))))
                            .font(.body.monospaced()).textSelection(.enabled)
                        Button { if reveal.contains(n.id) { reveal.remove(n.id) } else { reveal.insert(n.id) } } label: {
                            Image(systemName: reveal.contains(n.id) ? "eye.slash" : "eye").frame(width: 44, height: 32)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(reveal.contains(n.id) ? "إخفاء الرقم السري" : "إظهار الرقم السري")
                    }
                    if !n.password.isEmpty {
                        VStack(spacing: 10) {
                            if let img = qr(for: n) {
                                Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                                    .frame(maxWidth: 220).padding(12)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(.white))
                                    .accessibilityLabel("باركود الاتصال بشبكة \(n.ssid)")
                            }
                            Text("خل الضيف يفتح الكاميرا ويوجهها على الباركود، ويتصل على طول بدون ما يكتب شي.")
                                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            HStack {
                                Button { UIPasteboard.general.string = n.password } label: { Label("انسخ الرقم السري", systemImage: "doc.on.doc") }
                                if let img = qr(for: n) {
                                    ShareLink(item: Image(uiImage: img), preview: SharePreview(n.ssid, image: Image(uiImage: img))) {
                                        Label("شارك الباركود", systemImage: "square.and.arrow.up")
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                } header: {
                    Text(n.index == "0" ? "الشبكة الرئيسية" : "شبكة \(Int(n.index).map { $0 + 1 } ?? 2)")
                }
            }
        }
        .overlay { if loading && nets.isEmpty { ProgressView() } }
        .navigationTitle("الواي فاي")
        .refreshable { await load() }
        .task { await load() }
    }

    private func qr(for n: WiFiNetwork) -> UIImage? {
        func esc(_ s: String) -> String {
            var o = s
            for c in ["\\", ";", ",", ":", "\""] { o = o.replacingOccurrences(of: c, with: "\\" + c) }
            return o
        }
        let type = n.auth.uppercased().contains("WPA") || n.auth.uppercased().contains("PSK") ? "WPA" : (n.password.isEmpty ? "nopass" : "WPA")
        let payload = "WIFI:T:\(type);S:\(esc(n.ssid));P:\(esc(n.password));H:\(n.hidden ? "true" : "false");;"
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(payload.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func load() async {
        loading = true; defer { loading = false }
        do {
            let t = try await store.fetch("/api/wlan/multi-basic-settings")
            var list = MiniXML.blocks(t, tag: "Ssid").map {
                WiFiNetwork(index: $0["Index"] ?? "0", ssid: $0["WifiSsid"] ?? "-", password: $0["WifiWpapsk"] ?? "",
                            auth: $0["WifiAuthmode"] ?? "", enabled: $0["WifiEnable"] != "0", hidden: $0["WifiHide"] == "1")
            }
            if list.isEmpty {
                // راوترات تستخدم طريقة ثانية
                let b = MiniXML.tags(try await store.fetch("/api/wlan/basic-settings"))
                let sec = (try? await store.fetch("/api/wlan/security-settings")).map(MiniXML.tags) ?? [:]
                list = [WiFiNetwork(index: "0", ssid: b["WifiSsid"] ?? "-", password: sec["WifiWpapsk"] ?? "",
                                    auth: sec["WifiAuthmode"] ?? "WPA2-PSK", enabled: b["WifiEnable"] != "0", hidden: b["WifiHide"] == "1")]
            }
            nets = list
            error = nil
        } catch {
            self.error = errText(error) + "\nلو تكرر، أرسل للمطوّر ناتج /api/wlan/multi-basic-settings من أدوات المطوّر."
        }
    }
}

// MARK: - التقرير الأسبوعي

struct WeeklyReportView: View {
    @EnvironmentObject var store: RouterStore

    struct Day: Identifiable {
        var id: Date { date }
        let date: Date, nrShare: Double, drops: Int, rsrp: Double?, sinr: Double?, count: Int
    }

    struct Report {
        var entries: [LogEntry] = []
        var days: [Day] = []
        var all = LogSummary([])
        var worstHour: (hour: Int, count: Int)? = nil
        var topTest: SpeedResult? = nil
    }

    private func makeReport() -> Report {
        var r = Report()
        let entries = store.logger.range(24 * 7)
        let cal = Calendar.current
        r.entries = entries
        r.all = LogSummary(entries)
        let grouped: [Date: [LogEntry]] = Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }
        var days: [Day] = []
        for (d, xs) in grouped {
            let s = LogSummary(xs)
            days.append(Day(date: d, nrShare: s.nrShare, drops: s.nrDrops, rsrp: s.avgRSRP, sinr: s.avgSINR, count: xs.count))
        }
        r.days = days.sorted { $0.date < $1.date }
        var hourCounts: [Int: Int] = [:]
        if entries.count > 1 {
            for i in 1..<entries.count where entries[i - 1].nr && !entries[i].nr {
                hourCounts[cal.component(.hour, from: entries[i].date), default: 0] += 1
            }
        }
        if let w = hourCounts.max(by: { $0.value < $1.value }) { r.worstHour = (w.key, w.value) }
        let raw = UserDefaults.standard.string(forKey: "speedResults") ?? "[]"
        let tests = (try? JSONDecoder().decode([SpeedResult].self, from: Data(raw.utf8))) ?? []
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        r.topTest = tests.filter { $0.date > weekAgo }.max { $0.down < $1.down }
        return r
    }

    private func shareColor(_ v: Double) -> Color {
        v > 0.8 ? MetricSpec.colors[0] : v > 0.4 ? MetricSpec.colors[2] : MetricSpec.colors[4]
    }

    var body: some View {
        let r = makeReport()
        let entries = r.entries, days = r.days, all = r.all
        List {
            if entries.count < 20 {
                Section {
                    Label("السجل قليل هالأسبوع. خل «سجل الإشارة» شغال فترات أطول عشان يطلع التقرير أدق.", systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("ملخص الأسبوع") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    SummaryBox(title: "وقت الفايف جي", value: "\(Int(all.nrShare * 100))%", color: shareColor(all.nrShare))
                    SummaryBox(title: "مرات السقوط", value: "\(all.nrDrops)", color: all.nrDrops < 5 ? MetricSpec.colors[0] : all.nrDrops < 20 ? MetricSpec.colors[2] : MetricSpec.colors[4])
                    SummaryBox(title: "متوسط القوة", value: all.avgRSRP.map { String(format: "%.0f", $0) } ?? "-", color: MetricSpec.color(.rsrp, all.avgRSRP))
                    SummaryBox(title: "متوسط النقاء", value: all.avgSINR.map { String(format: "%.1f", $0) } ?? "-", color: MetricSpec.color(.sinr, all.avgSINR))
                }
                .padding(.vertical, 4)
            }
            if !days.isEmpty {
                Section("الفايف جي يوم بيوم") {
                    Chart(days) { d in
                        BarMark(x: .value("اليوم", d.date, unit: .day), y: .value("%", d.nrShare * 100))
                            .foregroundStyle(shareColor(d.nrShare))
                    }
                    .chartYScale(domain: 0...100)
                    .frame(height: 180)
                    .environment(\.layoutDirection, .leftToRight)
                    ForEach(days.reversed()) { d in
                        HStack {
                            Text(d.date.formatted(.dateTime.weekday(.wide).day().month()))
                            Spacer()
                            Text(verbatim: "5G \(Int(d.nrShare * 100))%").foregroundStyle(.purple)
                            Text("· سقوط \(d.drops)").foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
            Section("وش لاحظت") {
                if let w = r.worstHour, w.count >= 2 {
                    Label("أكثر وقت يطيح فيه الفايف جي: الساعة \(w.hour):00 (\(w.count) مرات)", systemImage: "clock.badge.exclamationmark")
                }
                if let best = days.max(by: { $0.nrShare < $1.nrShare }), days.count > 1 {
                    Label("أحسن يوم للفايف جي: " + best.date.formatted(.dateTime.weekday(.wide)), systemImage: "star.fill")
                }
                if let top = r.topTest {
                    Label("أعلى سرعة قستها: " + String(format: "%.0f Mbps", top.down) + " الساعة " + top.date.formatted(date: .omitted, time: .shortened), systemImage: "bolt.fill")
                }
                if all.nrDrops >= 20 {
                    Label("الفايف جي يطيح كثير. جرّب «توجيه الراوتر» وحرّكه شوي ناحية الشباك.", systemImage: "lightbulb.fill").foregroundStyle(.yellow)
                }
                if entries.isEmpty {
                    Text("ما فيه بيانات للحين.").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("التقرير الأسبوعي")
    }
}
