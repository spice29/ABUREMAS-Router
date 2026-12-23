import SwiftUI
import Charts

@main
struct ABUREMASRouterApp: App {
    @StateObject private var store = RouterStore.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
                .onChange(of: phase) { p in
                    if p == .active { store.start() } else { store.stop() }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: RouterStore
    @ObservedObject private var subs = Subscriptions.shared
    @AppStorage("onboarded") private var onboarded = false
    @AppStorage("termsAccepted") private var termsAccepted = false
    var body: some View {
        if subs.isPro || store.isDemo || !onboarded || !termsAccepted {
            mainTabs
                .safeAreaInset(edge: .top, spacing: 0) {
                    if store.isDemo { DemoBanner() }
                }
        } else {
            // بدون اشتراك: ما تتفعل أي ميزة لين يشترك
            PaywallView(canClose: false)
                .onAppear { store.stop() }
        }
    }

    private var mainTabs: some View {
        TabView(selection: $store.tab) {
            NavigationStack { DashboardView() }
                .tabItem { Label("الإشارة", systemImage: "antenna.radiowaves.left.and.right") }.tag(0)
            NavigationStack { BandsView() }
                .tabItem { Label("الباندات", systemImage: "dot.radiowaves.left.and.right") }.tag(1)
            NavigationStack { OptimizeView() }
                .tabItem { Label("التحسين", systemImage: "wand.and.stars") }.tag(2)
            NavigationStack { ToolsView() }
                .tabItem { Label("الأدوات", systemImage: "square.grid.2x2.fill") }.tag(3)
            NavigationStack { SettingsView() }
                .tabItem { Label("الإعدادات", systemImage: "gearshape") }.tag(4)
        }
        .tint(Color(red: 0.36, green: 0.75, blue: 0.27))
        .onAppear { store.start() }
        // شاشة الاشتراك تنعرض من أعلى التطبيق، بعيد عن الصفحات اللي تتحدث كل ثانيتين
        .background(
            Color.clear.fullScreenCover(isPresented: $subs.presentPaywall) {
                PaywallView(canClose: true)
                    .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
            }
        )
        .fullScreenCover(isPresented: Binding(get: { !onboarded || !termsAccepted }, set: { _ in })) {
            Group {
                if !onboarded { OnboardingView() } else { TermsAcceptView() }
            }
            .environmentObject(store)
            .preferredColorScheme(.dark)
            .environment(\.locale, Locale(identifier: "ar@numbers=latn"))
        }
    }
}

// MARK: - مكونات

struct Pill: View {
    let text: String
    var color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(.black)
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(color))
    }
}

struct Tile<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(.black)
                .lineLimit(1).minimumScaleFactor(0.55)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(Color(red: 0.29, green: 0.50, blue: 0.78))
            content
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(6)
                .background(Color(white: 0.30))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.black.opacity(0.6), lineWidth: 1))
    }
}

struct MetricTile: View {
    let title: String
    let kind: String
    let value: String?
    var body: some View {
        let p = Fmt.percent(kind, value)
        let g = Fmt.grade(p)
        Tile(title: title) {
            HStack(spacing: 6) {
                Pill(text: value ?? "-", color: g.color)
                Pill(text: p.map { "\($0)% \(g.label)" } ?? "-", color: g.color)
            }
        }
    }
}

struct SignalBars: View {
    let level: Int
    let colors: [Color]
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(i < level ? colors[i] : Color.white.opacity(0.15))
                    .frame(width: 10, height: CGFloat(14 + i * 7))
            }
        }
    }

    static func level(_ rsrp: String?) -> Int {
        guard let v = Fmt.num(rsrp) else { return 0 }
        return v >= -85 ? 5 : v >= -95 ? 4 : v >= -105 ? 3 : v >= -115 ? 2 : 1
    }
}

// MARK: - لوحة الإشارة

struct DashboardView: View {
    @EnvironmentObject var store: RouterStore
    private let cols2 = [GridItem(.adaptive(minimum: 160), spacing: 8)]
    private let cols3 = [GridItem(.adaptive(minimum: 110), spacing: 8)]

    var body: some View {
        let sn = store.snap
        let sig = sn.signal
        ScrollView {
            VStack(spacing: 10) {
                if let issue = store.issue, !store.connected {
                    IssueCard(issue: issue)
                }
                if let m = store.message, !m.hasPrefix("⚠️") {
                    Text(m).font(.callout.bold()).frame(maxWidth: .infinity).padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(m.hasPrefix("✅") ? Color.green.opacity(0.35) : m.hasPrefix("⏳") ? Color.blue.opacity(0.35) : Color.red.opacity(0.35)))
                }
                header(sn)
                LiveSpeedCard(sn: sn)
                if store.connected {
                    FiveGSwitch()
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
                    if !sn.hasNR && sn.netMode["NetworkMode"] != "03" { Enable5GButton() }
                }
                KeyMetricsSection(sn: sn)
                statusStrip(sn)
                HistoryChart(points: store.history)

                LazyVGrid(columns: cols3, spacing: 8) {
                    Tile(title: "رقم الخلية PCI") { Text(sn.s("pci") ?? "-").bold() }
                    Tile(title: "معرّف الخلية") { Text(sn.s("cell_id") ?? "-").bold().minimumScaleFactor(0.6) }
                    Tile(title: "البرج / القطاع") { Text(enb(sn)).bold() }
                    Tile(title: "نوع الشبكة") { Pill(text: mode(sn), color: sn.hasNR ? Color.purple : Grade.excellent.color) }
                    Tile(title: "رمز المنطقة TAC") { Text(sn.s("tac") ?? sn.s("lac") ?? "-").bold() }
                    Tile(title: "الهوائي") { Pill(text: sn.antenna, color: sn.antenna == "خارجي" ? Grade.excellent.color : Color(red: 0.25, green: 0.3, blue: 0.9)) }
                }

                LazyVGrid(columns: cols2, spacing: 8) {
                    MetricTile(title: "الاستقبال الكلي RSSI", kind: "rssi", value: sn.s("rssi"))
                    MetricTile(title: "قوة الإشارة 4G", kind: "rsrp", value: sn.s("rsrp"))
                    MetricTile(title: "جودة الإشارة 4G", kind: "rsrq", value: sn.s("rsrq"))
                    MetricTile(title: "نقاء الإشارة 4G", kind: "sinr", value: sn.s("sinr"))
                }

                Tile(title: "قوة إرسال الراوتر 4G") {
                    Pill(text: sn.s("txpower").map { $0.replacingOccurrences(of: "dBm", with: "").replacingOccurrences(of: " ", with: ", ").replacingOccurrences(of: ":", with: ": ") } ?? "-", color: Grade.excellent.color)
                }

                let mcs = Fmt.carrierValues(sig, match: "mcs")
                let tbs = Fmt.carrierValues(sig, match: "tbs")
                LazyVGrid(columns: cols2, spacing: 8) {
                    Tile(title: "مستوى الترميز 4G (MCS)") { carrierRow(mcs, max: 28) }
                    if !tbs.isEmpty { Tile(title: "حجم البيانات 4G (TBS)") { carrierRow(tbs, max: 26) } }
                    Tile(title: "وضع الإرسال") { Pill(text: sn.s("transmode") ?? "-", color: Grade.excellent.color) }
                    if let scc = sn.s("scc_pci") { Tile(title: "خلية التجميع الإضافية") { Pill(text: scc, color: Grade.veryGood.color) } }
                    Tile(title: "التضمين QAM (تحميل / رفع)") {
                        let dl = mcs.filter { $0.0.contains("⇓") }.map(\.1).max()
                        let ul = mcs.filter { $0.0.contains("⇑") }.map(\.1).max()
                        HStack(spacing: 6) { qamPill(Fmt.qamDL(dl)); qamPill(Fmt.qamUL(ul)) }
                    }
                    Tile(title: "جودة القناة CQI") {
                        HStack(spacing: 6) {
                            ForEach(["cqi0", "cqi1"], id: \.self) { k in
                                let v = Fmt.cqi(sn.s(k))
                                Pill(text: v.map { String($0) } ?? " ", color: v == nil ? .black : (v! >= 10 ? Grade.veryGood.color : v! >= 7 ? Grade.middle.color : Grade.bad.color))
                            }
                        }
                    }
                }

                LazyVGrid(columns: cols2, spacing: 8) {
                    Tile(title: "التردد") { Pill(text: freq(sn), color: Color(red: 0.47, green: 0.96, blue: 0.49)) }
                    Tile(title: "تردد 4G (قناة الراوتر)") { Pill(text: "DL: \(sn.s("ltedlfreq") ?? "-") UL: \(sn.s("lteulfreq") ?? "-")", color: Color(red: 0.47, green: 0.96, blue: 0.49)) }
                    Tile(title: "عرض النطاق 4G (تحميل / رفع)") { Pill(text: bw(sn), color: Grade.excellent.color) }
                    Tile(title: "رقم القناة 4G") { Pill(text: (sn.s("earfcn") ?? "-").replacingOccurrences(of: ":", with: ": "), color: Grade.excellent.color) }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("الجيل الخامس 5G (n78)").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    if sn.hasNR {
                        let nmcs = Fmt.carrierValues(sig, match: "mcs", nr: true)
                        LazyVGrid(columns: cols2, spacing: 8) {
                            MetricTile(title: "قوة الإشارة 5G", kind: "rsrp", value: sn.s("nrrsrp"))
                            MetricTile(title: "جودة الإشارة 5G", kind: "rsrq", value: sn.s("nrrsrq"))
                            MetricTile(title: "نقاء الإشارة 5G", kind: "sinr", value: sn.s("nrsinr"))
                            Tile(title: "مستوى الترميز 5G (MCS)") { carrierRow(nmcs, max: 27) }
                            Tile(title: "التضمين 5G (تحميل / رفع)") {
                                let dl = nmcs.filter { $0.0.contains("⇓") }.map(\.1).max()
                                let ul = nmcs.filter { $0.0.contains("⇑") }.map(\.1).max()
                                HStack(spacing: 6) { qamPill(Fmt.qamDL(dl)); qamPill(Fmt.qamUL(ul)) }
                            }
                            Tile(title: "تردد 5G") { Pill(text: "DL: \(Fmt.mhz(sn.s("nrdlfreq"))) UL: \(Fmt.mhz(sn.s("nrulfreq")))", color: Color(red: 0.47, green: 0.96, blue: 0.49)) }
                            Tile(title: "رقم القناة 5G") { Pill(text: (sn.s("nrearfcn") ?? "-").replacingOccurrences(of: ":", with: ": "), color: Grade.excellent.color) }
                            Tile(title: "عرض النطاق 5G (تحميل / رفع)") { Pill(text: "\(sn.s("nrdlbandwidth") ?? "-")/\(sn.s("nrulbandwidth") ?? "-")", color: Grade.excellent.color) }
                        }
                        Tile(title: "قوة إرسال الراوتر 5G") {
                            Pill(text: sn.s("nrtxpower").map { $0.replacingOccurrences(of: "dBm", with: "").replacingOccurrences(of: " ", with: ", ").replacingOccurrences(of: ":", with: ": ") } ?? "-", color: Color.purple)
                        }
                    } else {
                        VStack(spacing: 10) {
                            Text("الـ5G غير متصل حالياً").foregroundStyle(.secondary)
                            Enable5GButton()
                        }
                        .frame(maxWidth: .infinity).padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                    }
                }

                NavigationLink { RawDataView() } label: {
                    Label("البيانات الخام من الراوتر", systemImage: "doc.text.magnifyingglass").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
            }
            .padding(10)
        }
        .refreshable { await store.refresh() }
        .navigationTitle("Cellix")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Circle().fill(store.connected ? Color.green : Color.red).frame(width: 10, height: 10)
            }
        }
    }

    // الهيدر: المشغّل والدولة ونوع الشبكة والسرعة
    @ViewBuilder func header(_ sn: Snapshot) -> some View {
        let pn = sn.plmn["Numeric"] ?? sn.s("plmn") ?? ""
        let op = Fmt.operatorsAr[pn] ?? sn.plmn["ShortName"] ?? sn.plmn["FullName"] ?? "-"
        let typ = sn.status["CurrentNetworkTypeEx"]
        let lt = sn.hasNR ? "5G مع 4G" : typ == "1011" ? "4G+ تجميع" : "4G"
        VStack(spacing: 8) {
            HStack(alignment: .bottom) {
                VStack(spacing: 4) {
                    SignalBars(level: SignalBars.level(sn.s("rsrp")), colors: [.red, .orange, .yellow, Color(red: 0.55, green: 0.76, blue: 0.29), .green])
                    Text(verbatim: "\(lt) · B\(sn.s("band") ?? "-")").font(.caption.bold()).foregroundStyle(.red)
                }
                Spacer()
                VStack(spacing: 4) {
                    Text(op).font(.title3.bold()).foregroundStyle(.yellow)
                    Text(pn).font(.caption).foregroundStyle(.cyan)
                    Text(Fmt.countries[String(pn.prefix(3))] ?? "").font(.subheadline.bold()).foregroundStyle(.yellow)
                }
                Spacer()
                VStack(spacing: 4) {
                    SignalBars(level: sn.hasNR ? SignalBars.level(sn.s("nrrsrp")) : 0, colors: Array(repeating: Color(red: 0.81, green: 0.91, blue: 1), count: 5))
                    Text("5G").font(.caption.bold()).foregroundStyle(.red)
                }
            }
            Text("وضع الشبكة: \(Fmt.netModeName(sn.netMode["NetworkMode"]))  ·  الباندات: \(Fmt.isAuto(sn.netMode["LTEBand"]) ? "تلقائي" : Fmt.bands(sn.netMode["LTEBand"]).map { "B\($0)" }.joined(separator: "+"))")
                .font(.caption.bold()).foregroundStyle(.red.opacity(0.9))
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(12)
        .background(LinearGradient(colors: [Color(red: 0.04, green: 0.04, blue: 0.09), Color(red: 0.17, green: 0.17, blue: 0.29), Color(red: 0.04, green: 0.04, blue: 0.09)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder func statusStrip(_ sn: Snapshot) -> some View {
        let st = sn.status
        let conn = st["ConnectionStatus"] == "901" ? "متصل" : st["ConnectionStatus"] == "902" ? "غير متصل" : st["ConnectionStatus"]
        let dns = st["PrimaryDns"].map { $0 + (st["SecondaryDns"].map { " / " + $0 } ?? "") }
        let parts = [sn.info["DeviceName"], sn.info["SoftwareVersion"].map { "إصدار " + $0 }, conn, Fmt.duration(sn.traffic["CurrentConnectTime"]).map { "مدة الاتصال " + $0 }, st["WanIPAddress"].map { "IP " + $0 }, dns.map { "DNS " + $0 }].compactMap { $0 }
        let lb = sn.netMode["LTEBand"]
        VStack(spacing: 0) {
            Text(parts.map { "( \($0) )" }.joined(separator: " "))
                .font(.caption.bold()).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(8)
                .background(conn == "غير متصل" ? Grade.bad.color : Color(red: 0.23, green: 0.51, blue: 0.15))
            Text(verbatim: "الباندات: " + (lb == nil ? "-" : Fmt.isAuto(lb) ? "تلقائي" : Fmt.bands(lb).map { "B\($0)" }.joined(separator: " + ")) + (sn.netMode["NetworkMode"] == "03" ? " · 4G فقط" : ""))
                .font(.headline).frame(maxWidth: .infinity).padding(8)
                .background(Color(red: 0.49, green: 0.14, blue: 0.09))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder func carrierRow(_ items: [(String, Int)], max: Int) -> some View {
        if items.isEmpty { Text("-").foregroundStyle(.secondary) }
        else {
            HStack(spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                    let p = Double(it.1) / Double(max)
                    let c: Color = p >= 0.66 ? Grade.veryGood.color : p >= 0.33 ? Grade.good.color : Color(red: 0.54, green: 0.1, blue: 0.07)
                    Text(it.0).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LinearGradient(colors: [c, .black], startPoint: .leading, endPoint: .trailing)))
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    func qamPill(_ q: String) -> some View {
        Pill(text: q, color: q == "QPSK" ? Color.orange : q == "16QAM" ? Grade.middle.color : q == "-" ? Grade.none.color : Grade.veryGood.color)
    }

    func enb(_ sn: Snapshot) -> String {
        let cid = sn.s("cell_id").flatMap { Int($0) }
        let enbId = sn.s("enodeb_id").flatMap { Int($0) } ?? cid.map { $0 / 256 }
        guard let e = enbId else { return "-" }
        return "\(e)/" + (cid.map { String($0 % 256) } ?? "-")
    }

    func mode(_ sn: Snapshot) -> String {
        if sn.hasNR { return "5G" }
        switch sn.s("mode") { case "7": return "4G"; case "2": return "3G"; case "0": return "2G"; default: return sn.s("mode") ?? "-" }
    }

    func freq(_ sn: Snapshot) -> String {
        if sn.s("dlfrequency") != nil { return "DL: \(Fmt.mhz(sn.s("dlfrequency"))) UL: \(Fmt.mhz(sn.s("ulfrequency")))" }
        if let d = Fmt.num(sn.s("ltedlfreq")) { return "DL: \(d / 10)MHz UL: \((Fmt.num(sn.s("lteulfreq")) ?? 0) / 10)MHz" }
        return "-"
    }

    func bw(_ sn: Snapshot) -> String {
        guard let dl = sn.s("dlbandwidth") else { return "-" }
        let p = Fmt.num(dl).map { " (\(Int(min(100, $0 / 20 * 100)))%)" } ?? ""
        return "\(dl)/\(sn.s("ulbandwidth") ?? "-")\(p)"
    }
}

// MARK: - البيانات الخام (عشان نعرف أسماء الحقول في الفيرموير حقك)

struct RawDataView: View {
    @EnvironmentObject var store: RouterStore
    var body: some View {
        List {
            Section("Signal") { rows(store.snap.signal) }
            Section("Status") { rows(store.snap.status) }
            Section("Net mode") { rows(store.snap.netMode) }
            Section("Device") { rows(store.snap.info.filter { !["Imei", "Imsi", "Iccid", "SerialNumber", "Msisdn"].contains($0.key) }) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .navigationTitle("البيانات الخام")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                ShareLink(item: store.snap.signal.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)" }.joined(separator: "\n")) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
    }

    @ViewBuilder func rows(_ d: [String: String]) -> some View {
        ForEach(d.keys.sorted(), id: \.self) { k in
            HStack { Text(k).font(.caption.monospaced()); Spacer(); Text(d[k] ?? "").font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled) }
        }
    }
}

// MARK: - الإعدادات

struct SettingsView: View {
    @EnvironmentObject var store: RouterStore
    @State private var pass = ""
    @State private var result: String? = nil
    @State private var testing = false
    @State private var confirmReboot = false
    @State private var rebootMsg: String? = nil

    var body: some View {
        Form {
            SubscriptionSection()
            Section("الراوتر") {
                TextField("عنوان الراوتر", text: $store.host).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("اسم المستخدم", text: $store.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                PasswordField(title: "كلمة المرور", text: $pass)
            }
            Section {
                Button {
                    store.password = pass
                    testing = true
                    Task { result = await store.testLogin(); testing = false }
                } label: {
                    HStack { Text("حفظ وتسجيل الدخول"); Spacer(); if testing { ProgressView() } }
                }
                .disabled(pass.isEmpty || testing)
                if pass.isEmpty {
                    Label("اكتب كلمة مرور الراوتر أول", systemImage: "key").font(.callout).foregroundStyle(.orange)
                }
                if let r = result { Text(r).font(.callout) }
            } footer: {
                Text("كلمة المرور تنحفظ في Keychain على جهازك بس، وما تطلع برا شبكتك.")
            }
            Section("التحديث") {
                Picker("كل", selection: $store.interval) {
                    Text("1 ثانية").tag(1.0); Text("2 ثانية").tag(2.0); Text("3 ثواني").tag(3.0); Text("5 ثواني").tag(5.0)
                }
            }
            Section {
                Button(role: .destructive) { confirmReboot = true } label: { Label("إعادة تشغيل الراوتر", systemImage: "arrow.clockwise.circle") }
                if let r = rebootMsg { Text(r).font(.callout) }
            }
            Section {
                NavigationLink { AboutView() } label: {
                    HStack(spacing: 12) {
                        Image("AppLogo").resizable().scaledToFit().frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("عن التطبيق").font(.body.bold())
                            Text(verbatim: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-") · المطوّرين · الشروط والخصوصية")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("الإعدادات")
        .onAppear { pass = store.password }
        .confirmationDialog("متأكد تبي تعيد تشغيل الراوتر؟ النت بينقطع تقريباً دقيقتين.", isPresented: $confirmReboot, titleVisibility: .visible) {
            Button("إعادة التشغيل", role: .destructive) { Task { rebootMsg = await store.reboot() } }
        }
    }
}

// MARK: - رسم بياني للإشارة

struct HistoryChart: View {
    let points: [(Date, Double?, Double?)]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("القوة RSRP", systemImage: "circle.fill").foregroundStyle(.cyan)
                Label("النقاء SINR", systemImage: "circle.fill").foregroundStyle(.green)
                Spacer()
                Text("آخر \(max(1, points.count * 2 / 60)) دقيقة تقريباً").foregroundStyle(.secondary)
            }
            .font(.caption2.bold())
            Chart {
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    if let r = p.1 {
                        LineMark(x: .value("t", p.0), y: .value("RSRP", (r + 130) / 80 * 100), series: .value("s", "RSRP"))
                            .foregroundStyle(.cyan)
                    }
                    if let s = p.2 {
                        LineMark(x: .value("t", p.0), y: .value("SINR", (s + 5) / 27 * 100), series: .value("s", "SINR"))
                            .foregroundStyle(.green)
                    }
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis(.hidden)
            .chartXAxis(.hidden)
            .frame(height: 90)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - المطوّرين مع رابط X

struct DeveloperRow: View {
    let role: String
    let name: String
    let handle: String

    var body: some View {
        Link(destination: URL(string: "https://x.com/\(handle)")!) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.bold()).foregroundStyle(.primary)
                    Text(role).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(verbatim: "@\(handle)").font(.caption).foregroundStyle(.secondary)
                XLogo()
            }
        }
    }
}

/// شعار X مرسوم (ما فيه أيقونة له في SF Symbols)
struct XLogo: View {
    var body: some View {
        Text(verbatim: "𝕏")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(Circle().fill(Color.black))
            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - المربعات المهمة (أكبر وبألوان فاقعة)

struct KeyMetricsSection: View {
    let sn: Snapshot
    private let cols = [GridItem(.adaptive(minimum: 320), spacing: 10)]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("أهم القراءات").font(.system(size: 17, weight: .bold, design: .rounded))
            LazyVGrid(columns: cols, spacing: 10) {
                KeyMetricCard(spec: .rsrp, tag: "4G", raw: sn.s("rsrp"))
                KeyMetricCard(spec: .sinr, tag: "4G", raw: sn.s("sinr"))
                KeyMetricCard(spec: .rsrq, tag: "4G", raw: sn.s("rsrq"))
                KeyMetricCard(spec: .rssi, tag: "4G", raw: sn.s("rssi"))
                if sn.hasNR {
                    KeyMetricCard(spec: .rsrp, tag: "5G", raw: sn.s("nrrsrp"))
                    KeyMetricCard(spec: .sinr, tag: "5G", raw: sn.s("nrsinr"))
                    KeyMetricCard(spec: .rsrq, tag: "5G", raw: sn.s("nrrsrq"))
                }
            }
        }
    }
}

struct KeyMetricCard: View {
    let spec: MetricSpec
    let tag: String
    let raw: String?

    var body: some View {
        let v = Fmt.num(raw)
        let lvl = spec.level(v)
        let color = lvl < 0 ? Color.gray : MetricSpec.colors[lvl]
        HStack(alignment: .center, spacing: 14) {
            // الدائرة: الرقم في النص، والحلقة تمتلي حسب المستوى
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: spec.fraction(v))
                    .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(0.7), radius: 6)
                    .animation(.easeOut(duration: 0.6), value: v)
                VStack(spacing: 0) {
                    Text(verbatim: v.map { $0.truncatingRemainder(dividingBy: 1) == 0 ? String(Int($0)) : String(format: "%.1f", $0) } ?? "--")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                        .minimumScaleFactor(0.5).lineLimit(1)
                    Text(verbatim: spec.unit).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(12)
            }
            .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(spec.arabic).font(.system(size: 16, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(verbatim: spec.title).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    }
                    Text(verbatim: tag).font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(tag == "5G" ? Color.purple : Color.blue))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Text(lvl < 0 ? "-" : MetricSpec.labels[lvl])
                        .font(.system(size: 13, weight: .heavy))
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Capsule().fill(color))
                        .foregroundStyle(.black)
                }
                // جدول المستويات: كل مستوى بلونه ومداه، والحالي مميّز
                VStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        let on = i == lvl
                        HStack(spacing: 6) {
                            Circle().fill(MetricSpec.colors[i]).frame(width: 9, height: 9)
                            Text(MetricSpec.labels[i])
                                .font(.system(size: 12, weight: on ? .heavy : .medium))
                                .foregroundStyle(on ? MetricSpec.colors[i] : Color.secondary)
                            Spacer(minLength: 4)
                            Text(verbatim: spec.range(i))
                                .font(.system(size: 12, weight: on ? .heavy : .regular, design: .monospaced))
                                .foregroundStyle(on ? MetricSpec.colors[i] : Color.secondary)
                        }
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? MetricSpec.colors[i].opacity(0.18) : Color.clear))
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [color.opacity(0.20), Color.white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(color.opacity(0.9), lineWidth: 2))
    }
}


// MARK: - السرعة الحالية (الاستهلاك اللحظي)

struct LiveSpeedCard: View {
    let sn: Snapshot
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("السرعة الحالية", systemImage: "speedometer").font(.system(size: 16, weight: .heavy, design: .rounded))
                Spacer()
                NavigationLink { SpeedTestView() } label: {
                    Label("قِس أقصى سرعة", systemImage: "gauge.with.dots.needle.67percent")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered).tint(.orange)
            }
            HStack(spacing: 10) {
                box(title: "تحميل", icon: "arrow.down", raw: sn.traffic["CurrentDownloadRate"], color: Color(red: 0, green: 0.9, blue: 0.46))
                box(title: "رفع", icon: "arrow.up", raw: sn.traffic["CurrentUploadRate"], color: .cyan)
            }
            Text("هذي السرعة اللي تُستخدم الحين على الراوتر (تتحدث كل ثانيتين)، مو أقصى سرعة للخط.")
                .font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
    }

    private func box(title: String, icon: String, raw: String?, color: Color) -> some View {
        let r = Fmt.rate(raw)
        return VStack(spacing: 2) {
            Label(title, systemImage: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: r.0).font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(color)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(verbatim: r.1).font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.6), lineWidth: 1.5))
    }
}
