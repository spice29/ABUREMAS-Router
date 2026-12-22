import SwiftUI
import UIKit

/// أدوات المطوّرين (تنفتح بالضغط على رقم الإصدار 7 مرات في صفحة عن التطبيق)
struct DeveloperToolsView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("loginMethod") private var loginMethod = "scram"
    @State private var confirmReset = false
    @ObservedObject private var subs = Subscriptions.shared
    @State private var showPaywall = false

    var body: some View {
        List {
            Section {
                LabeledContent("الحالة", value: store.connected ? "متصل ✅" : "غير متصل ❌")
                LabeledContent("طريقة الدخول الحالية", value: store.loginMethod)
                LabeledContent("الطلبات المسجلة", value: "\(store.requestLog.count)")
                LabeledContent("آخر تحديث", value: store.snap.updated.map { Self.time.string(from: $0) } ?? "-")
            } header: { Text("📊 الحالة") }

            Section {
                Toggle("جرّب التطبيق كأنك غير مشترك", isOn: $subs.simulateLocked)
                Button { showPaywall = true } label: { Label("معاينة شاشة الاشتراك", systemImage: "crown") }
                LabeledContent("نوع النسخة", value: Subscriptions.ownerBuild ? "نسخة المطوّر" : "نسخة المتجر")
            } header: { Text("💳 الاشتراك") } footer: {
                Text("نسخة المطوّر مفتوحة دائماً. خيار «كأنك غير مشترك» يقفل التطبيق ويطلع لك شاشة الاشتراك عشان تجربها.")
            }

            Section {
                NavigationLink { APIExplorerView() } label: { Label("مستكشف الـAPI", systemImage: "terminal") }
                NavigationLink { RequestLogView() } label: { Label("سجل الطلبات", systemImage: "list.bullet.rectangle") }
                NavigationLink { RawDataView() } label: { Label("البيانات الخام", systemImage: "doc.text.magnifyingglass") }
            } header: { Text("🔍 أدوات") }

            Section {
                Picker("أول طريقة نجربها", selection: $loginMethod) {
                    Text(verbatim: "SCRAM").tag("scram")
                    Text(verbatim: "Legacy (password_type)").tag("legacy")
                }
            } header: {
                Text("🔐 تسجيل الدخول")
            } footer: {
                Text("التطبيق يجرب الطريقتين، بس هذي اللي يبدأ فيها. يتغير تلقائياً حسب الطريقة اللي تنجح.")
            }

            Section {
                Button { UIPasteboard.general.string = Self.dump(store) } label: { Label("نسخ تقرير تشخيص كامل", systemImage: "doc.on.clipboard") }
                Button { store.requestLog.removeAll() } label: { Label("مسح سجل الطلبات", systemImage: "trash") }
                Button(role: .destructive) { confirmReset = true } label: { Label("مسح كل بيانات التطبيق", systemImage: "exclamationmark.arrow.circlepath") }
            } header: {
                Text("🧹 صيانة")
            } footer: {
                Text("مسح كل البيانات يحذف كلمة المرور والنسخ الاحتياطية والإعدادات، ويرجع التطبيق مثل أول تثبيت. ما يغيّر أي شي في الراوتر نفسه.")
            }
        }
        .navigationTitle("أدوات المطوّرين")
        .fullScreenCover(isPresented: $showPaywall) { PaywallView(canClose: true) }
        .confirmationDialog("متأكد تبي تمسح كل بيانات التطبيق؟", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("مسح كل شي", role: .destructive) { store.resetAll() }
        }
    }

    static let time: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; f.locale = Locale(identifier: "en"); return f }()

    @MainActor static func dump(_ store: RouterStore) -> String {
        func block(_ name: String, _ d: [String: String]) -> String {
            "== \(name) ==\n" + d.keys.sorted().filter { !["Imei", "Imsi", "Iccid", "SerialNumber", "Msisdn"].contains($0) }.map { "\($0) = \(d[$0] ?? "")" }.joined(separator: "\n")
        }
        let log = store.requestLog.prefix(30).map { "\(time.string(from: $0.date)) \($0.method) \($0.path) → \($0.status) (\($0.ms)ms)" }.joined(separator: "\n")
        return [
            "Cellix diagnostics — login: \(store.loginMethod) — connected: \(store.connected)",
            block("signal", store.snap.signal), block("status", store.snap.status), block("net-mode", store.snap.netMode),
            block("device", store.snap.info), "== requests ==\n" + log,
        ].joined(separator: "\n\n")
    }
}

/// تكتب أي مسار في الراوتر وتشوف الرد الخام
struct APIExplorerView: View {
    @EnvironmentObject var store: RouterStore
    @State private var path = "/api/device/signal"
    @State private var output = ""
    @State private var loading = false

    private let presets = ["/api/device/signal", "/api/monitoring/status", "/api/net/net-mode", "/api/net/current-plmn",
                           "/api/device/information", "/api/monitoring/traffic-statistics", "/api/device/antenna_type",
                           "/api/user/state-login", "/api/net/net-mode-list", "/api/net/signal-para", "/api/monitoring/check-notifications",
                           "/api/wlan/host-list", "/api/lan/HostInfo", "/api/sms/sms-count", "/api/monitoring/month_statistics", "/api/monitoring/start_date"]

    var body: some View {
        List {
            Section {
                TextField("/api/...", text: $path)
                    .font(.body.monospaced())
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                Button {
                    loading = true
                    Task { output = await store.rawGet(path); loading = false }
                } label: {
                    HStack { Label("إرسال GET", systemImage: "paperplane.fill"); Spacer(); if loading { ProgressView() } }
                }
                .disabled(loading || path.isEmpty)
            } footer: {
                Text("قراءة بس (GET). ما يغيّر أي إعداد في الراوتر.")
            }

            Section("مسارات جاهزة") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(presets, id: \.self) { p in
                            Button { path = p } label: {
                                Text(verbatim: p.replacingOccurrences(of: "/api/", with: "")).font(.caption.monospaced())
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }

            if !output.isEmpty {
                Section {
                    Text(verbatim: output)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .leftToRight)
                } header: {
                    HStack {
                        Text("الرد")
                        Spacer()
                        Button { UIPasteboard.general.string = output } label: { Image(systemName: "doc.on.doc") }
                    }
                }
            }
        }
        .navigationTitle("مستكشف الـAPI")
    }
}

/// آخر الطلبات اللي أرسلها التطبيق للراوتر
struct RequestLogView: View {
    @EnvironmentObject var store: RouterStore
    var body: some View {
        List {
            if store.requestLog.isEmpty { Text("ما فيه طلبات للحين").foregroundStyle(.secondary) }
            ForEach(store.requestLog) { r in
                NavigationLink {
                    ScrollView {
                        Text(verbatim: r.body).font(.caption.monospaced()).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding()
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .navigationTitle(r.path)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(verbatim: r.method).font(.caption2.bold())
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(r.method == "POST" ? Color.orange.opacity(0.3) : Color.blue.opacity(0.3)))
                            Text(verbatim: r.path).font(.caption.monospaced()).lineLimit(1)
                        }
                        Text(verbatim: "\(DeveloperToolsView.time.string(from: r.date)) · \(r.status) · \(r.ms)ms")
                            .font(.caption2.monospaced())
                            .foregroundStyle(r.status.hasPrefix("200") && !r.status.contains("err") ? Color.green : Color.red)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
        }
        .navigationTitle("سجل الطلبات")
    }
}
