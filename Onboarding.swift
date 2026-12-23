import SwiftUI
import UIKit

// MARK: - تشخيص مشاكل الاتصال برسالة واضحة وحل

enum ConnectionIssue: Equatable {
    case notOnWiFi
    case localNetworkDenied
    case unreachable(String)
    case needsPassword
    case loginFailed(String)
    case unsupported
    case other(String)

    static func from(_ error: Error, onWiFi: Bool, host: String) -> ConnectionIssue {
        if let r = error as? RouterError {
            switch r {
            case .loginFailed(let m):
                return m.contains("كلمة مرور الراوتر") ? .needsPassword : .loginFailed(m)
            case .api(let code):
                if code.hasPrefix("108") { return .loginFailed(r.errorDescription ?? code) }
                if code == "100002" { return .unsupported }
                return .other(r.errorDescription ?? code)
            case .http(let c):
                return c == 404 ? .unsupported : .other(r.errorDescription ?? "\(c)")
            case .badResponse:
                return .unsupported
            }
        }
        if let u = error as? URLError {
            switch u.code {
            case .notConnectedToInternet:
                return onWiFi ? .localNetworkDenied : .notOnWiFi
            case .timedOut, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .dnsLookupFailed:
                return onWiFi ? .unreachable(host) : .notOnWiFi
            default: break
            }
        }
        return onWiFi ? .other(error.localizedDescription) : .notOnWiFi
    }

    var icon: String {
        switch self {
        case .notOnWiFi: return "wifi.slash"
        case .localNetworkDenied: return "hand.raised.fill"
        case .unreachable: return "antenna.radiowaves.left.and.right.slash"
        case .needsPassword: return "key.fill"
        case .loginFailed: return "lock.trianglebadge.exclamationmark"
        case .unsupported: return "questionmark.app.dashed"
        case .other: return "exclamationmark.triangle.fill"
        }
    }

    var title: String {
        switch self {
        case .notOnWiFi: return "جوالك مو متصل بالواي فاي"
        case .localNetworkDenied: return "التطبيق ما عنده إذن الشبكة المحلية"
        case .unreachable: return "ما قدرت أوصل للراوتر"
        case .needsPassword: return "اكتب كلمة مرور الراوتر"
        case .loginFailed: return "تسجيل الدخول ما ضبط"
        case .unsupported: return "الراوتر ما رد بالبيانات المتوقعة"
        case .other: return "صار خطأ في الاتصال"
        }
    }

    var detail: String {
        switch self {
        case .notOnWiFi: return "اتصل بشبكة الواي فاي حقت الراوتر، وبعدها ارجع للتطبيق."
        case .localNetworkDenied: return "افتح الإعدادات ← الخصوصية والأمان ← الشبكة المحلية، وفعّل Cellix."
        case .unreachable(let h): return "تأكد إنك متصل بواي فاي الراوتر، وإن عنوانه صحيح (\(h)). العنوان الافتراضي لراوترات Huawei هو 192.168.8.1."
        case .needsPassword: return "كلمة المرور نفسها اللي تدخل فيها صفحة الراوتر. تنحفظ في Keychain على جهازك بس."
        case .loginFailed(let m): return m
        case .unsupported: return "ممكن يكون الموديل غير مدعوم للحين، أو العنوان لجهاز ثاني. افتح البيانات الخام وأرسلها للمطوّر."
        case .other(let m): return m
        }
    }

    enum Action { case settingsTab, systemSettings, none }
    var action: Action {
        switch self {
        case .localNetworkDenied: return .systemSettings
        case .unreachable, .needsPassword, .loginFailed: return .settingsTab
        default: return .none
        }
    }
}

struct IssueCard: View {
    @EnvironmentObject var store: RouterStore
    let issue: ConnectionIssue

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: issue.icon).font(.title2).foregroundStyle(.orange)
                Text(issue.title).font(.headline)
            }
            Text(issue.detail).font(.callout).foregroundStyle(.secondary)
            switch issue.action {
            case .settingsTab:
                Button { store.tab = 4 } label: { Label("افتح إعدادات الراوتر", systemImage: "gearshape") }
                    .buttonStyle(.borderedProminent)
            case .systemSettings:
                Button {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                } label: { Label("افتح إعدادات الجوال", systemImage: "gear") }
                    .buttonStyle(.borderedProminent)
            case .none:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orange.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - شاشة الترحيب (أول مرة بس)

struct OnboardingView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("onboarded") private var onboarded = false
    @State private var page = 0
    @State private var pass = ""
    @State private var result: String? = nil
    @State private var testing = false

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                step(icon: "antenna.radiowaves.left.and.right", color: .green,
                     title: "أهلاً في Cellix",
                     text: "راقب إشارة راوترك بالتفصيل، واقفل الباندات، وخلّ التحسين الذكي يختار لك أفضل إعداد. كل شي يصير داخل شبكتك، وما يطلع شي برا.")
                    .tag(0)
                step(icon: "wifi", color: .cyan,
                     title: "اتصل بواي فاي الراوتر",
                     text: "التطبيق يكلم الراوتر مباشرة، فلازم جوالك يكون على نفس شبكته. وإذا سألك iOS عن إذن الشبكة المحلية، وافق عليه.")
                    .tag(1)
                loginPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            HStack {
                Button("تخطي") { onboarded = true }.foregroundStyle(.secondary)
                Spacer()
                if page < 2 {
                    Button { withAnimation { page += 1 } } label: { Text("التالي").bold().padding(.horizontal, 22).padding(.vertical, 10) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { onboarded = true } label: { Text("ابدأ").bold().padding(.horizontal, 22).padding(.vertical, 10) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
        }
        .background(LinearGradient(colors: [Color(red: 0.04, green: 0.06, blue: 0.11), Color(red: 0.09, green: 0.16, blue: 0.27)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    func step(icon: String, color: Color, title: String, text: String) -> some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: icon).font(.system(size: 72, weight: .semibold)).foregroundStyle(color)
            Text(title).font(.title.bold()).multilineTextAlignment(.center)
            Text(text).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 28)
            Spacer(); Spacer()
        }
        .frame(maxWidth: 520)
    }

    var loginPage: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "key.fill").font(.system(size: 60, weight: .semibold)).foregroundStyle(.yellow)
            Text("سجّل دخول الراوتر").font(.title.bold())
            VStack(spacing: 10) {
                TextField("عنوان الراوتر", text: $store.host).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("اسم المستخدم", text: $store.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                PasswordField(title: "كلمة المرور", text: $pass)
            }
            .textFieldStyle(.roundedBorder)
            .padding(.horizontal, 28)
            Button {
                store.password = pass
                testing = true
                Task { result = await store.testLogin(); testing = false; if result?.hasPrefix("✅") == true { onboarded = true } }
            } label: {
                HStack { if testing { ProgressView() }; Text("تسجيل الدخول").bold() }.frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 28)
            .disabled(pass.isEmpty || testing)
            if let r = result { Text(r).font(.callout).padding(.horizontal, 28).multilineTextAlignment(.center) }
            Button {
                store.setDemo(true)
                onboarded = true
            } label: {
                Label("ما عندي راوتر الحين؟ جرّب الوضع التجريبي", systemImage: "play.rectangle")
                    .font(.subheadline.bold()).frame(minHeight: 44)
            }
            .tint(.orange)
            Spacer(); Spacer()
        }
        .frame(maxWidth: 520)
    }
}

/// خانة كلمة مرور مع زر إظهار/إخفاء
struct PasswordField: View {
    let title: String
    @Binding var text: String
    @State private var show = false
    var body: some View {
        HStack(spacing: 8) {
            Group {
                if show { TextField(title, text: $text) } else { SecureField(title, text: $text) }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .environment(\.layoutDirection, .leftToRight)
            Button { show.toggle() } label: {
                Image(systemName: show ? "eye.slash" : "eye").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }
}
