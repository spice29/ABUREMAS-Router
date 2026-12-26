import SwiftUI
import UIKit

// MARK: - بيانات المطوّرين (عدّلها من هنا وتتحدث الصفحة كلها)

struct SocialLink: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let handle: String
    let url: String
    let glyph: String      // حرف أو رمز يطلع داخل الزر
    let symbol: String?    // أيقونة SF بدال الحرف (اختياري)
    let color: Color
}

struct DeveloperProfile: Identifiable {
    let id = UUID()
    let name: String
    let initials: String
    let role: String
    let bio: String
    let colors: [Color]
    let socials: [SocialLink]

    static let all: [DeveloperProfile] = [
        DeveloperProfile(
            name: "أبو ريماس",
            initials: "أر",
            role: "مؤسس التطبيق — فكرة وتصميم وبرمجة",
            bio: "مهندس شبكات ومبرمج ومصمم، متخصص في شبكات الجيل الرابع والخامس والراوترات، ومهتم بالذكاء الاصطناعي وتطوير تطبيقات الآيفون والآيباد. يبني أدواته وتطبيقاته بنفسه.",
            colors: [Color(red: 0.16, green: 0.72, blue: 0.95), Color(red: 0.36, green: 0.30, blue: 0.95)],
            socials: [
                SocialLink(name: "X", handle: "@mofarih", url: "https://x.com/mofarih", glyph: "𝕏", symbol: nil, color: .black),
            ]),
        DeveloperProfile(
            name: "عادل",
            initials: "ع",
            role: "مطوّر — تطوير واختبار",
            bio: "شريك في تطوير التطبيق واختباره على الراوترات والشبكات المختلفة.",
            colors: [Color(red: 0.98, green: 0.62, blue: 0.20), Color(red: 0.93, green: 0.30, blue: 0.35)],
            socials: [
                SocialLink(name: "X", handle: "@adel__199", url: "https://x.com/adel__199", glyph: "𝕏", symbol: nil, color: .black),
            ]),
    ]
}

// MARK: - سجل التحديثات

struct ChangelogEntry: Identifiable {
    let id = UUID()
    let version: String
    let items: [String]

    static let all: [ChangelogEntry] = [
        ChangelogEntry(version: "2.8.1", items: ["تحسينات وإصلاحات"]),
        ChangelogEntry(version: "2.8", items: ["فحص توافق الراوتر مجاناً قبل الاشتراك", "الواي فاي: الرقم السري وباركود للضيوف", "التقرير الأسبوعي للفايف جي", "أدوات المطوّر مخفية في نسخة المتجر"]),
        ChangelogEntry(version: "2.7.3", items: ["اختيار الباقة صار بلمسة مباشرة على البطاقة مع منطقة لمس محصورة", "سطر تشخيص في نسخة المطوّر يسجل كل اختيار"]),
        ChangelogEntry(version: "2.7.2", items: ["إصلاح رجوع اختيار الباقة لحاله في شاشة الاشتراك", "شاشة الاشتراك صارت تنفتح من أعلى التطبيق"]),
        ChangelogEntry(version: "2.7.1", items: ["إصلاح خروج التطبيق لما تختار باقة في شاشة الاشتراك من الإعدادات"]),
        ChangelogEntry(version: "2.7", items: ["اشتراك Cellix Pro: شهري وسنوي ومدى الحياة", "شاشة اشتراك مع استرجاع المشتريات وإدارة الاشتراك", "المزايا وسيري والويدجت ما تتفعل إلا بعد الاشتراك"]),
        ChangelogEntry(version: "2.6", items: ["تنبيه سقوط الفايف جي ما يطلع إلا إذا ضل طايح المدة اللي تختارها (افتراضياً دقيقتين)", "تنبيه «رجع الفايف جي» بس إذا جاك تنبيه السقوط، ومعه كم دقيقة كان طايح"]),
        ChangelogEntry(version: "2.5", items: ["أوامر سيري والاختصارات: شغّل الفايف جي، اقفله، كم الإشارة، أقصى تجميع", "ويدجت للشاشة الرئيسية وشاشة القفل", "زر «فايف جي + أقصى تجميع»"]),
        ChangelogEntry(version: "2.4", items: ["مفتاح مستقل للفايف جي (تشغيل / إيقاف) في لوحة الإشارة والباندات", "لو فتحته وما طلع الفايف جي، يقفل تلقائياً على باند التشغيل"]),
        ChangelogEntry(version: "2.3", items: ["بطاقة «السرعة الحالية» واضحة في لوحة الإشارة (تحميل ورفع، وKbps للسرعات الصغيرة)", "قسم 5G في الباندات صار أوضح: شرح وش يسوي الزر، و«باند تشغيل 5G» بدل «المرساة»، و⭐ للباندات اللي يطلع معها 5G"]),
        ChangelogEntry(version: "2.2", items: ["اختبار السرعة انبرمج من جديد: سيرفر Apple (مثل أداة iOS) و Cloudflare، 6 اتصالات تحميل، وتجاهل أول ثانيتين", "البنق صار بزمن اتصال TCP الحقيقي مع Jitter", "إذا فشل سيرفر يجرب الثاني تلقائياً"]),
        ChangelogEntry(version: "2.1", items: ["زر «شغّل 5G» بضغطة وحدة في لوحة الإشارة والباندات", "التطبيق يتعلّم باند المرساة اللي يطلع معه 5G عندك", "خيار «رجّع 5G تلقائياً» إذا طاح، بدون ريستارت", "واجهة الإشارة كاملة بالعربي"]),
        ChangelogEntry(version: "2.0", items: ["تبويب الأدوات الجديد", "سجل الإشارة لساعات مع رسوم وملخص سقوط 5G وتصدير CSV", "وضع توجيه الراوتر بصوت واهتزاز", "اختبار سرعة (تحميل ورفع وبنق)", "الأجهزة المتصلة مع تسميتها", "رسائل الشريحة SMS", "استهلاك الشهر وحد الباقة", "معلومات البرج والأبراج اللي اتصلت فيها", "تنبيهات 5G والإشارة والانقطاع والاستهلاك، وريستارت تلقائي اختياري"]),
        ChangelogEntry(version: "1.8", items: ["اسم التطبيق صار Cellix", "مربعات القراءات المهمة بدائرة ملونة وجدول كل المستويات وحدودها"]),
        ChangelogEntry(version: "1.7", items: ["مربعات الإشارة المهمة بألوان واضحة وحدود كل قيمة", "تصليح قياس البنق (العالمي والألعاب)", "تحسين شكل صفحة عن التطبيق"]),
        ChangelogEntry(version: "1.6.1", items: ["تجديد الجلسة تلقائياً إذا الراوتر رفض التوكن (خطأ 125003) بعد أوامر كثيرة"]),
        ChangelogEntry(version: "1.6", items: ["صفحة عن التطبيق الجديدة بالكامل", "ملفات المطوّرين وحساباتهم", "أدوات المطوّرين المخفية (مستكشف الـAPI وسجل الطلبات)", "سجل التحديثات"]),
        ChangelogEntry(version: "1.5", items: ["إخلاء المسؤولية وشروط الاستخدام وسياسة الخصوصية", "موافقة على الشروط أول مرة", "تسجيل الدخول يجرب الطريقتين ويتذكر الناجحة", "زر إظهار كلمة المرور"]),
        ChangelogEntry(version: "1.4", items: ["أيقونة التطبيق", "شاشة الترحيب", "تشخيص مشاكل الاتصال مع الحل"]),
        ChangelogEntry(version: "1.3", items: ["التحسين الذكي مع نسخة احتياطية ورجوع تلقائي", "النسخ الاحتياطية والاسترجاع", "تحمّل تأخر الراوتر وقت تبديل الباند"]),
        ChangelogEntry(version: "1.2", items: ["تفاصيل الـ5G كاملة (MCS، QAM، التردد، ARFCN، العرض، TX Power)", "تصليح CQI و RSSI و eNB"]),
        ChangelogEntry(version: "1.1", items: ["قفل الباندات والباند الرئيسي", "الإعدادات المحفوظة", "قياس البنق", "رسم بياني للإشارة", "إعادة تشغيل الراوتر"]),
        ChangelogEntry(version: "1.0", items: ["أول إصدار: لوحة الإشارة الكاملة وتسجيل الدخول"]),
    ]
}

// MARK: - صفحة عن التطبيق

struct AboutView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("devMode") private var devMode = false
    @State private var copied = false
    @State private var taps = 0
    @State private var toast: String? = nil
    @State private var showChangelog = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-" }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-" }
    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                hero
                sectionTitle("👨‍💻 فريق التطوير")
                ForEach(DeveloperProfile.all) { DeveloperCard(dev: $0) }

                sectionTitle("✨ وش يسوي التطبيق")
                LazyVGrid(columns: cols, spacing: 10) {
                    FeatureTile(icon: "antenna.radiowaves.left.and.right", color: .green, title: "لوحة الإشارة", text: "4G و 5G بالتفصيل وبتحديث مباشر")
                    FeatureTile(icon: "dot.radiowaves.left.and.right", color: .orange, title: "قفل الباندات", text: "مع الباند الرئيسي و Force 4G")
                    FeatureTile(icon: "wand.and.stars", color: .purple, title: "التحسين الذكي", text: "يجرب ويختار أفضل إعداد لك")
                    FeatureTile(icon: "externaldrive.badge.checkmark", color: .cyan, title: "نسخ احتياطية", text: "ترجع لأي إعداد بضغطة")
                    FeatureTile(icon: "speedometer", color: .yellow, title: "سرعة وبنق", text: "اختبار سرعة وبنق لسيرفرات الألعاب")
                    FeatureTile(icon: "waveform.path.ecg", color: .pink, title: "سجل وتنبيهات", text: "تتبع 5G لساعات وتنبيهك لما يطيح")
                    FeatureTile(icon: "lock.shield", color: .mint, title: "خصوصية كاملة", text: "بياناتك تبقى في جهازك")
                }

                sectionTitle("🆕 آخر التحديثات")
                changelogCard

                sectionTitle("📜 القانونية")
                card {
                    navRow("إخلاء المسؤولية", "exclamationmark.shield", .orange) { LegalDocView(title: "إخلاء المسؤولية", text: Legal.disclaimer) }
                    Divider().opacity(0.3)
                    navRow("شروط الاستخدام", "doc.text", .blue) { LegalDocView(title: "شروط الاستخدام", text: Legal.terms) }
                    Divider().opacity(0.3)
                    navRow("سياسة الخصوصية", "hand.raised", .green) { LegalDocView(title: "سياسة الخصوصية", text: Legal.privacy) }
                }

                sectionTitle("🛟 الدعم والمشاركة")
                card {
                    actionRow(copied ? "انسخت ✅ — أرسلها للمطوّر" : "نسخ معلومات الدعم", "doc.on.clipboard", .teal) {
                        UIPasteboard.general.string = supportInfo(); copied = true
                    }
                    Divider().opacity(0.3)
                    linkRow("بلّغ عن مشكلة أو اقترح ميزة", "bubble.left.and.exclamationmark.bubble.right", .pink, "https://x.com/mofarih")
                    Divider().opacity(0.3)
                    ShareLink(item: "جرّب تطبيق Cellix من أبو ريماس لإدارة راوتر 4G/5G: لوحة إشارة، قفل باندات، وتحسين ذكي 📶") {
                        rowLabel("شارك التطبيق مع أحد", "square.and.arrow.up", .blue)
                    }
                    Divider().opacity(0.3)
                    actionRow("اعرض شاشة الترحيب مرة ثانية", "sparkles", .yellow) {
                        UserDefaults.standard.set(false, forKey: "onboarded")
                    }
                }

                if devMode && Subscriptions.ownerBuild {
                    sectionTitle("🛠️ أدوات المطوّرين")
                    card {
                        navRow("فتح أدوات المطوّرين", "hammer.fill", .red) { DeveloperToolsView() }
                        Divider().opacity(0.3)
                        actionRow("إخفاء أدوات المطوّرين", "eye.slash", .gray) { devMode = false; taps = 0 }
                    }
                }

                footer
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(
            LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.10), Color.black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .overlay(alignment: .top) {
            if let t = toast {
                Text(t).font(.callout.bold()).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.green.opacity(0.9))).foregroundStyle(.black)
                    .padding(.top, 8).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .navigationTitle("عن التطبيق")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showChangelog) { ChangelogSheet() }
    }

    // MARK: أجزاء الصفحة

    private var hero: some View {
        VStack(spacing: 12) {
            Image("AppLogo")
                .resizable().scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))
                .shadow(color: Color(red: 0.30, green: 0.85, blue: 1.0).opacity(0.40), radius: 22, x: -8, y: 6)
                .shadow(color: Color(red: 1.0, green: 0.70, blue: 0.30).opacity(0.30), radius: 22, x: 8, y: 6)
                .padding(.top, 8)
            VStack(spacing: 2) {
                Text("أبو ريماس")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(verbatim: "Cellix")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0.30, green: 0.85, blue: 1.0), Color(red: 1.0, green: 0.70, blue: 0.30)], startPoint: .leading, endPoint: .trailing))
            }
            Text("راقب إشارة راوترك، واقفل الباندات، وخلّ التحسين الذكي يختار لك الأفضل.")
                .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            HStack(spacing: 8) {
                badge(verbatim: "v\(version)", color: .green)
                badge(verbatim: "Build \(build)", color: .gray)
                badge(verbatim: "iOS 16+", color: .blue)
            }
            .onTapGesture { secretTap() }
            Text(devMode ? "🛠️ وضع المطوّر مفعّل" : " ").font(.caption2).foregroundStyle(.red)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(colors: [Color(red: 0.05, green: 0.16, blue: 0.24), Color(red: 0.06, green: 0.07, blue: 0.13), Color(red: 0.20, green: 0.11, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: [Color.cyan.opacity(0.35), Color.orange.opacity(0.35)], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
    }

    private var changelogCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let latest = ChangelogEntry.all.first {
                Text(verbatim: "v\(latest.version)").font(.headline).foregroundStyle(.green)
                ForEach(latest.items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
                        Text(item).font(.callout)
                    }
                }
            }
            Button { showChangelog = true } label: {
                Text("كل التحديثات").font(.callout.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.05)))
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text("صُنع بـ ❤️ في السعودية 🇸🇦").font(.system(size: 14, weight: .bold, design: .rounded))
            Text(verbatim: "Cellix © 2026 ABUREMAS — All rights reserved").font(.caption2).foregroundStyle(.secondary)
            Text("تطبيق مستقل، وما له علاقة رسمية بـ Huawei أو أي شركة اتصالات.")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    // MARK: مساعدات التصميم

    private func sectionTitle(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 19, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6).padding(.horizontal, 4)
    }

    private func badge(verbatim t: String, color: Color) -> some View {
        Text(verbatim: t).font(.caption.monospaced().bold())
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func rowLabel(_ title: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 8).fill(color.gradient))
            Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.left").font(.caption.bold()).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    private func navRow<D: View>(_ title: String, _ icon: String, _ color: Color, @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: { rowLabel(title, icon, color) }.buttonStyle(.plain)
    }

    private func actionRow(_ title: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, icon, color) }.buttonStyle(.plain)
    }

    private func linkRow(_ title: String, _ icon: String, _ color: Color, _ url: String) -> some View {
        Link(destination: URL(string: url)!) { rowLabel(title, icon, color) }.buttonStyle(.plain)
    }

    // ضغط الإصدار 7 مرات يفتح أدوات المطوّرين
    private func secretTap() {
        // أدوات المطوّرين بس في نسخة المطوّر، ما تنفتح في نسخة المتجر
        guard Subscriptions.ownerBuild else { return }
        guard !devMode else { flash("أدوات المطوّرين مفعّلة أصلاً 🛠️"); return }
        taps += 1
        if taps >= 7 {
            devMode = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            flash("🎉 صرت مطوّر! أدوات المطوّرين تحت")
        } else if taps >= 3 {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            flash("باقي \(7 - taps) ضغطات وتصير مطوّر")
        }
    }

    private func flash(_ t: String) {
        withAnimation { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { if toast == t { toast = nil } } }
    }

    private func supportInfo() -> String {
        let i = store.snap.info
        return [
            "Cellix v\(version) (\(build))",
            "iOS \(UIDevice.current.systemVersion) — \(UIDevice.current.model)",
            "Router: \(i["DeviceName"] ?? "-") | FW: \(i["SoftwareVersion"] ?? "-") | WebUI: \(i["WebUIVersion"] ?? "-")",
            "Operator: \(store.snap.plmn["Numeric"] ?? "-") | Band: B\(store.snap.s("band") ?? "-") | 5G: \(store.snap.hasNR ? "yes" : "no")",
            "Login: \(store.loginMethod)",
            "Connected: \(store.connected ? "yes" : "no")" + (store.issue.map { " | Issue: \($0.title)" } ?? "")
        ].joined(separator: "\n")
    }
}

// MARK: - بطاقة المطوّر

struct DeveloperCard: View {
    let dev: DeveloperProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Text(dev.initials)
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(LinearGradient(colors: dev.colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1.5))
                    .shadow(color: dev.colors.first?.opacity(0.5) ?? .clear, radius: 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dev.name).font(.system(size: 21, weight: .bold, design: .rounded))
                    Text(dev.role).font(.system(size: 13, weight: .semibold)).foregroundStyle(dev.colors.first ?? .secondary)
                }
                Spacer()
            }
            Text(dev.bio).font(.system(size: 15)).foregroundStyle(.secondary).lineSpacing(3)
            HStack(spacing: 10) {
                ForEach(dev.socials) { s in
                    Link(destination: URL(string: s.url)!) {
                        HStack(spacing: 8) {
                            Group {
                                if let sym = s.symbol { Image(systemName: sym).font(.system(size: 13, weight: .bold)) }
                                else { Text(verbatim: s.glyph).font(.system(size: 15, weight: .heavy)) }
                            }
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(s.color))
                            .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 1))
                            Text(verbatim: s.handle).font(.caption.bold()).foregroundStyle(.primary)
                        }
                        .padding(.leading, 4).padding(.trailing, 12).padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                }
                Spacer()
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [dev.colors.first?.opacity(0.14) ?? .clear, Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke((dev.colors.first ?? .white).opacity(0.25), lineWidth: 1))
    }
}

struct FeatureTile: View {
    let icon: String
    let color: Color
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(color)
                .frame(width: 40, height: 40).background(Circle().fill(color.opacity(0.15)))
            Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.25), lineWidth: 1))
    }
}

struct ChangelogSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(ChangelogEntry.all) { e in
                    Section {
                        ForEach(e.items, id: \.self) { Text($0) }
                    } header: {
                        Text(verbatim: "v\(e.version)").font(.headline)
                    }
                }
            }
            .navigationTitle("سجل التحديثات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}

// MARK: - عرض النصوص القانونية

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

// MARK: - موافقة على الشروط (تطلع مرة وحدة)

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
