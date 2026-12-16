import SwiftUI
import UIKit

/// صفحة "عن التطبيق": الإصدار، المطوّرين، الشروط والخصوصية وإخلاء المسؤولية، والدعم
struct AboutView: View {
    @EnvironmentObject var store: RouterStore
    @State private var copied = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-" }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-" }

    var body: some View {
        List {
            // الهيدر: الأيقونة والاسم والإصدار
            Section {
                VStack(spacing: 10) {
                    Image("AppLogo")
                        .resizable().scaledToFit()
                        .frame(width: 110, height: 110)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .shadow(color: .cyan.opacity(0.35), radius: 16)
                    Text(verbatim: "ABUREMAS Router").font(.title2.bold())
                    Text("راقب إشارة راوترك، واقفل الباندات، وخلّ التحسين الذكي يختار لك الأفضل.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Text(verbatim: "v\(version) (\(build))")
                        .font(.caption.monospaced())
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            Section("👨‍💻 المطوّرين") {
                DeveloperRow(role: "المطوّر — فكرة وتصميم وبرمجة", name: "أبو ريماس", handle: "mofarih")
                DeveloperRow(role: "المطوّر — تطوير واختبار", name: "عادل", handle: "adel__199")
            }

            Section("📜 القانونية") {
                NavigationLink { LegalDocView(title: "إخلاء المسؤولية", text: Legal.disclaimer) } label: {
                    Label("إخلاء المسؤولية", systemImage: "exclamationmark.shield")
                }
                NavigationLink { LegalDocView(title: "شروط الاستخدام", text: Legal.terms) } label: {
                    Label("شروط الاستخدام", systemImage: "doc.text")
                }
                NavigationLink { LegalDocView(title: "سياسة الخصوصية", text: Legal.privacy) } label: {
                    Label("سياسة الخصوصية", systemImage: "hand.raised")
                }
            }

            Section {
                Button {
                    UIPasteboard.general.string = supportInfo()
                    copied = true
                } label: {
                    Label(copied ? "انسخت ✅ — أرسلها للمطوّر" : "نسخ معلومات الدعم", systemImage: "doc.on.clipboard")
                }
                ShareLink(item: URL(string: "https://github.com/spice29/ABUREMAS-Router")!,
                          message: Text("جرّب ABUREMAS Router لإدارة راوتر 4G/5G")) {
                    Label("شارك التطبيق", systemImage: "square.and.arrow.up")
                }
                Link(destination: URL(string: "https://github.com/spice29/ABUREMAS-Router")!) {
                    Label("صفحة المشروع على GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button { UserDefaults.standard.set(false, forKey: "onboarded") } label: {
                    Label("اعرض شاشة الترحيب مرة ثانية", systemImage: "sparkles")
                }
            } header: {
                Text("🛟 الدعم")
            } footer: {
                Text("معلومات الدعم فيها إصدار التطبيق والنظام وموديل الراوتر ونسخة الـfirmware بس، وما فيها كلمة المرور ولا IMEI ولا رقم الشريحة.")
            }

            Section("🙏 شكر وتقدير") {
                Text("فكرة لوحة الإشارة مستوحاة من سكربتات مجتمع الراوترات، مثل HW Manager (Miononno) وتعديل @REMiX_KSA.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section {
                VStack(spacing: 4) {
                    Text("صُنع بـ ❤️ في السعودية 🇸🇦").font(.footnote)
                    Text(verbatim: "© 2026 ABUREMAS").font(.caption2).foregroundStyle(.secondary)
                    Text("تطبيق مستقل، وما له علاقة رسمية بـ Huawei أو أي شركة اتصالات.")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("عن التطبيق")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func supportInfo() -> String {
        let i = store.snap.info
        return [
            "ABUREMAS Router v\(version) (\(build))",
            "iOS \(UIDevice.current.systemVersion) — \(UIDevice.current.model)",
            "Router: \(i["DeviceName"] ?? "-") | FW: \(i["SoftwareVersion"] ?? "-") | WebUI: \(i["WebUIVersion"] ?? "-")",
            "Operator: \(store.snap.plmn["Numeric"] ?? "-") | Band: B\(store.snap.s("band") ?? "-") | 5G: \(store.snap.hasNR ? "yes" : "no")",
            "Login: \(store.loginMethod)",
            "Connected: \(store.connected ? "yes" : "no")" + (store.issue.map { " | Issue: \($0.title)" } ?? "")
        ].joined(separator: "\n")
    }
}

/// عرض نص قانوني بتنسيق Markdown
struct LegalDocView: View {
    let title: String
    let text: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(LegalDocView.render(text)).font(.body).lineSpacing(5)
                Text("آخر تحديث: \(Legal.updated)").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    static func render(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// موافقة على الشروط (تطلع مرة وحدة)
struct TermsAcceptView: View {
    @AppStorage("termsAccepted") private var accepted = false
    @State private var agree = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("قبل لا تبدأ", systemImage: "exclamationmark.shield.fill").font(.title2.bold()).foregroundStyle(.orange)
                        Text(LegalDocView.render(Legal.disclaimer)).lineSpacing(4)
                        HStack(spacing: 16) {
                            NavigationLink("شروط الاستخدام") { LegalDocView(title: "شروط الاستخدام", text: Legal.terms) }
                            NavigationLink("سياسة الخصوصية") { LegalDocView(title: "سياسة الخصوصية", text: Legal.privacy) }
                        }
                        .font(.callout.bold())
                    }
                    .padding(18)
                }
                VStack(spacing: 12) {
                    Toggle("قريت وأوافق على إخلاء المسؤولية وشروط الاستخدام وسياسة الخصوصية", isOn: $agree)
                        .font(.callout)
                    Button { accepted = true } label: {
                        Text("موافق، ابدأ").bold().frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!agree)
                }
                .padding(18)
                .background(.ultraThinMaterial)
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
    }
}
