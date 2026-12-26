import Foundation
import SwiftUI
import Security
import Network
import WidgetKit

/// تخزين كلمة المرور في Keychain (مو في UserDefaults)
enum Keychain {
    static let service = "com.spice29.aburemasrouter"

    static func save(_ value: String, account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let d = item as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// كل قراءات الراوتر في مكان واحد
struct Snapshot {
    var signal: [String: String] = [:]
    var status: [String: String] = [:]
    var netMode: [String: String] = [:]
    var info: [String: String] = [:]
    var plmn: [String: String] = [:]
    var traffic: [String: String] = [:]
    var antenna: String = "-"
    var updated: Date? = nil

    func s(_ k: String) -> String? { let v = signal[k]; return (v?.isEmpty ?? true) ? nil : v }
    var hasNR: Bool { Fmt.num(s("nrrsrp")) != nil }
}

/// نسخة احتياطية من إعدادات الراديو في الراوتر
struct RouterBackup: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var name: String
    var networkMode: String
    var networkBand: String
    var lteBand: String

    var summary: String {
        let b = Fmt.isAuto(lteBand) ? "Auto" : Fmt.bands(lteBand).map { "B\($0)" }.joined(separator: "+")
        return b + (networkMode == "03" ? " · Force 4G" : "")
    }
}

@MainActor
final class RouterStore: ObservableObject {
    /// نسخة وحدة يستخدمها التطبيق وأوامر سيري
    static let shared = RouterStore()

    @AppStorage("host") var host: String = "192.168.8.1"
    @AppStorage("username") var username: String = "admin"
    @AppStorage("interval") var interval: Double = 2

    @Published var snap = Snapshot()
    @Published var connected = false
    @Published var message: String? = nil
    @Published var busy = false
    @Published var history: [(Date, Double?, Double?)] = []  // RSRP و SINR
    @Published var backups: [RouterBackup] = []
    @Published var issue: ConnectionIssue? = nil
    @Published var tab: Int = 0
    @Published var onWiFi = true
    @Published var requestLog: [RequestLog] = []
    private let pathMonitor = NWPathMonitor()

    var client: HuaweiClient
    private var loop: Task<Void, Never>? = nil
    var tick = 0
    let logger: SignalLogger
    let alerts: AlertCenter

    var password: String {
        get { Keychain.load(account: username) ?? "" }
        set { Keychain.save(newValue, account: username); objectWillChange.send() }
    }

    init() {
        logger = SignalLogger()
        alerts = AlertCenter()
        client = HuaweiClient(host: UserDefaults.standard.string(forKey: "host") ?? "192.168.8.1")
        if let d = UserDefaults.standard.data(forKey: "backups"), let b = try? JSONDecoder().decode([RouterBackup].self, from: d) { backups = b }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            Task { @MainActor in self?.onWiFi = wifi }
        }
        pathMonitor.start(queue: DispatchQueue(label: "path"))
        client.onLog = { [weak self] entry in
            Task { @MainActor in
                guard let self else { return }
                self.requestLog.insert(entry, at: 0)
                if self.requestLog.count > 120 { self.requestLog.removeLast(self.requestLog.count - 120) }
            }
        }
    }

    // MARK: - أدوات المطوّرين

    /// GET خام لأي مسار في الراوتر (مستكشف الـAPI)
    func rawGet(_ path: String) async -> String {
        client.host = host
        do {
            let p = path.hasPrefix("/") ? path : "/" + path
            if (try? await client.get(p)) == nil { try? await ensureLogin() }
            return try await client.getRaw(p)
        } catch {
            return "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// يمسح كل بيانات التطبيق (كلمة المرور، النسخ الاحتياطية، الإعدادات) ويرجعه مثل أول تثبيت
    func resetAll() {
        stop()
        Keychain.save("", account: username)
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        backups = []; requestLog = []; history = []; snap = Snapshot(); connected = false; issue = nil; message = nil
    }

    private func saveBackups() {
        if let d = try? JSONEncoder().encode(backups) { UserDefaults.standard.set(d, forKey: "backups") }
    }

    // MARK: - النسخ الاحتياطية

    /// تقرا إعدادات الراوتر الحالية وتحفظها
    @discardableResult
    func makeBackup(name: String) async throws -> RouterBackup {
        let n = try await withSession { try await client.getRetrying("/api/net/net-mode") }
        guard let mode = n["NetworkMode"], let nb = n["NetworkBand"], let lb = n["LTEBand"] else { throw RouterError.badResponse }
        let b = RouterBackup(name: name, networkMode: mode, networkBand: nb, lteBand: lb)
        backups.insert(b, at: 0)
        if backups.count > 20 { backups.removeLast(backups.count - 20) }
        saveBackups()
        return b
    }

    func restore(_ b: RouterBackup) async throws {
        try await withSession { try await client.setNetMode(mode: b.networkMode, netBand: b.networkBand, lteBand: b.lteBand) }
        tick = 0
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await refresh()
    }

    func deleteBackups(at offsets: IndexSet) {
        backups.remove(atOffsets: offsets)
        saveBackups()
    }

    // MARK: - أدوات للتحسين الذكي

    func readSignal() async throws -> [String: String] {
        do { return try await client.getRetrying("/api/device/signal", tries: 2) }
        catch let e as RouterError where e.needsLogin { await client.resetSession(); try await ensureLogin(); return try await client.get("/api/device/signal") }
    }

    func lockRaw(_ list: [Int]?) async throws {
        try await withSession { try await client.setBands(lteMaskHex: list.map { Fmt.mask($0) } ?? "7FFFFFFFFFFFFFFF", force4G: false) }
    }

    func start() {
        loop?.cancel()
        client.host = host
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let secs = self?.interval ?? 2
                try? await Task.sleep(nanoseconds: UInt64(max(1, secs) * 1_000_000_000))
            }
        }
    }

    func stop() { loop?.cancel(); loop = nil }

    /// ينفذ العملية، وإذا الراوتر رفض الجلسة أو التوكن (125002/125003/100003)
    /// يبدأ جلسة جديدة ويسجل دخول ويعيدها مرة وحدة
    func withSession<T>(_ op: () async throws -> T) async throws -> T {
        try await ensureLogin()
        do { return try await op() }
        catch let e as RouterError where e.needsLogin {
            await client.resetSession()
            try await ensureLogin()
            return try await op()
        }
    }

    func ensureLogin() async throws {
        if await client.isLoggedIn() { return }
        guard !password.isEmpty else { throw RouterError.loginFailed("اكتب كلمة مرور الراوتر في الإعدادات") }
        try await client.login(username: username, password: password)
    }

    func refresh() async {
        do {
            var sig: [String: String]
            do { sig = try await client.get("/api/device/signal") }
            catch let e as RouterError where e.needsLogin {
                await client.resetSession()
                try await ensureLogin()
                sig = try await client.get("/api/device/signal")
            }
            var n = snap
            n.signal = sig
            if let t = try? await client.get("/api/monitoring/traffic-statistics") { n.traffic = t }
            if tick % 5 == 0, let st = try? await client.get("/api/monitoring/status") { n.status = st }
            if tick % 15 == 0 {
                if let v = try? await client.get("/api/net/net-mode") { n.netMode = v }
                if let v = try? await client.get("/api/device/information") { n.info = v }
                if let v = try? await client.get("/api/net/current-plmn") { n.plmn = v }
                if let a = try? await client.get("/api/device/antenna_type") {
                    n.antenna = (a["antenna1type"] == "1" || a["antenna2type"] == "1") ? "خارجي" : (a["antenna1type"] == nil ? "-" : "داخلي")
                }
            }
            if tick % 60 == 30, alerts.onUsage, let m = try? await client.get("/api/monitoring/month_statistics") { alerts.checkUsage(m) }
            n.updated = Date()
            snap = n
            if !isDemo {
                WidgetBridge.update(n, connected: true)
                logger.record(n)
                learnAnchor(n)
                alerts.check(n, store: self)
            }
            history.append((Date(), Fmt.num(n.s("rsrp")), Fmt.num(n.s("sinr"))))
            if history.count > 180 { history.removeFirst(history.count - 180) }
            connected = true
            issue = nil
            if message?.hasPrefix("⚠️") == true { message = nil }
            tick += 1
        } catch {
            if connected && !isDemo { alerts.disconnected() }
            connected = false
            issue = ConnectionIssue.from(error, onWiFi: onWiFi, host: host)
        }
    }

    var loginMethod: String { client.lastLoginMethod }

    func testLogin() async -> String {
        client.host = host
        // وضع المراجعة (مخفي): يكتبه موظف أبل في خانة عنوان الراوتر، وما يظهر لأحد غيره
        if host.trimmingCharacters(in: .whitespaces).lowercased() == DemoRouter.reviewHost {
            setDemo(true); return "✅ تم تسجيل الدخول"
        }
        if isDemo { setDemo(false) }
        guard !password.isEmpty else { return "❌ اكتب كلمة مرور الراوتر أول" }
        do { try await client.login(username: username, password: password); start(); return "✅ تم تسجيل الدخول" }
        catch { return "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription) }
    }

    /// قفل الباندات: list = nil تعني AUTO. إذا فيه باند رئيسي، يقفل عليه أول وبعدين يضيف الباقي
    func applyBands(_ list: [Int]?, main: Int?, force4G: Bool) async {
        busy = true; defer { busy = false }
        do {
            if let list, let main, list.count > 1 {
                message = "⏳ القفل على B\(main) أول..."
                try await withSession { try await client.setBands(lteMaskHex: Fmt.mask([main]), force4G: force4G) }
                try await Task.sleep(nanoseconds: 2_500_000_000)
            }
            let mask = list.map { Fmt.mask($0) } ?? "7FFFFFFFFFFFFFFF"
            try await withSession { try await client.setBands(lteMaskHex: mask, force4G: force4G) }
            message = "✅ تم: " + (list.map { $0.map { "B\($0)" }.joined(separator: "+") } ?? "Auto") + (force4G ? " · Force 4G" : "")
            tick = 0
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await refresh()
        } catch {
            message = "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    func reboot() async -> String {
        do { try await withSession { try await client.reboot() }; return "🔄 الراوتر يعيد التشغيل... انتظر دقيقتين" }
        catch { return "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription) }
    }
}


/// يحدّث بيانات الويدجت (كل 30 ثانية)، ويطلب من iOS يعيد رسم الويدجت كل 5 دقائق أو لما تتغير حالة 5G
@MainActor
enum WidgetBridge {
    private static var lastSave = Date.distantPast
    private static var lastReload = Date.distantPast
    private static var lastNR: Bool? = nil

    static func update(_ s: Snapshot, connected: Bool) {
        let now = Date()
        let nrChanged = lastNR != nil && lastNR != s.hasNR
        guard nrChanged || now.timeIntervalSince(lastSave) > 30 else { return }
        lastSave = now
        lastNR = s.hasNR
        func mbps(_ k: String) -> Double? { Fmt.num(s.traffic[k]).map { $0 * 8 / 1_000_000 } }
        let pn = s.plmn["Numeric"] ?? s.s("plmn") ?? ""
        WidgetData(date: now, rsrp: Fmt.num(s.s("rsrp")), sinr: Fmt.num(s.s("sinr")),
                   nrrsrp: Fmt.num(s.s("nrrsrp")), nrsinr: Fmt.num(s.s("nrsinr")),
                   band: s.s("band"), nr: s.hasNR, down: mbps("CurrentDownloadRate"), up: mbps("CurrentUploadRate"),
                   connected: connected, op: Fmt.operatorsAr[pn] ?? s.plmn["ShortName"], pro: Subscriptions.shared.isPro).save()
        if nrChanged || now.timeIntervalSince(lastReload) > 300 {
            lastReload = now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
