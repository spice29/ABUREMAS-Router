import SwiftUI
import StoreKit

// MARK: - الاشتراكات (StoreKit 2)
//
// المنتجات تنعرّف في App Store Connect بنفس هذي المعرّفات:
//   شهري  (اشتراك متجدد)  com.spice29.aburemasrouter.pro.monthly   $4.99
//   سنوي  (اشتراك متجدد)  com.spice29.aburemasrouter.pro.yearly    $14.99
//   مدى الحياة (شراء مرة)  com.spice29.aburemasrouter.pro.lifetime  $19.99
// الأسعار تنقرأ من أبل مباشرة، فلو غيّرتها في App Store Connect تتغير بالتطبيق بدون تحديث.

@MainActor
final class Subscriptions: ObservableObject {
    static let shared = Subscriptions()

    static let monthlyID = "com.spice29.aburemasrouter.pro.monthly"
    static let yearlyID = "com.spice29.aburemasrouter.pro.yearly"
    static let lifetimeID = "com.spice29.aburemasrouter.pro.lifetime"
    static let allIDs = [monthlyID, yearlyID, lifetimeID]

    /// نسخة المطوّر (اللي توقّعها بنفسك من GitHub) مفتوحة دائماً.
    /// نسخة App Store / TestFlight تنبني بدون OWNER_BUILD فتحتاج اشتراك.
    #if OWNER_BUILD
    static let ownerBuild = true
    #else
    static let ownerBuild = false
    #endif

    @Published private(set) var products: [Product] = []
    @Published private(set) var purchasedPro = false
    @Published private(set) var activeProductID: String? = nil
    @Published private(set) var expiration: Date? = nil
    @Published private(set) var loadError: String? = nil
    @Published var busy = false
    /// الباقة المختارة (محفوظة هنا عشان ما تضيع لو انعادت رسمة الشاشة)
    @Published var selectedPlan = Subscriptions.yearlyID {
        didSet {
            guard oldValue != selectedPlan else { return }
            let name = [Self.monthlyID: "شهري", Self.yearlyID: "سنوي", Self.lifetimeID: "مدى الحياة"]
            pickLog.append((name[oldValue] ?? "?") + " ← " + (name[selectedPlan] ?? "?") + " · " + Date().formatted(date: .omitted, time: .standard))
            if pickLog.count > 6 { pickLog.removeFirst() }
        }
    }
    /// فتح شاشة الاشتراك من أي مكان (تنعرض من أعلى التطبيق)
    @Published var presentPaywall = false
    /// تشخيص (نسخة المطوّر بس): آخر باقة انضغطت، وأي تغيير في الاختيار
    @Published var lastPick = ""
    @Published var pickLog: [String] = []

    /// للمطوّر: يجرّب التطبيق وكأنه غير مشترك
    @AppStorage("simulateLocked") var simulateLocked = false

    var isPro: Bool { (Self.ownerBuild && !simulateLocked) || purchasedPro }

    private var updates: Task<Void, Never>? = nil

    private init() {
        purchasedPro = UserDefaults.standard.bool(forKey: "proCached")
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load(); await refresh() }
    }

    func load() async {
        do {
            let p = try await Product.products(for: Self.allIDs)
            products = p.sorted { Self.allIDs.firstIndex(of: $0.id)! < Self.allIDs.firstIndex(of: $1.id)! }
            loadError = p.isEmpty ? "المتجر ما رجّع الباقات. تأكد إنها مضافة في App Store Connect." : nil
        } catch {
            loadError = "ما قدرت أوصل لمتجر أبل: " + error.localizedDescription
        }
    }

    /// يتأكد من الاشتراكات الفعّالة (أبل توقّعها، فما ينفع أحد يزوّرها)
    func refresh() async {
        var pro = false, active: String? = nil, exp: Date? = nil
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, Self.allIDs.contains(t.productID), t.revocationDate == nil else { continue }
            if let e = t.expirationDate, e < Date() { continue }
            pro = true
            // مدى الحياة أولوية على الشهري والسنوي
            if active != Self.lifetimeID { active = t.productID; exp = t.expirationDate }
        }
        purchasedPro = pro
        activeProductID = active
        expiration = exp
        UserDefaults.standard.set(pro, forKey: "proCached")
    }

    /// يرجع رسالة خطأ، أو nil إذا نجح أو المستخدم ألغى
    func buy(_ product: Product) async -> String? {
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let v):
                guard case .verified(let t) = v else { return "أبل ما أكدت عملية الشراء. جرّب مرة ثانية." }
                await t.finish()
                await refresh()
                return nil
            case .pending:
                return "الشراء بانتظار موافقة (مثلاً موافقة ولي الأمر). بيتفعّل أول ما تنقبل."
            case .userCancelled:
                return nil
            @unknown default:
                return nil
            }
        } catch {
            return "ما تم الشراء: " + error.localizedDescription
        }
    }

    func restore() async -> String {
        busy = true
        defer { busy = false }
        do { try await AppStore.sync() } catch { return "ما قدرت أتواصل مع أبل: " + error.localizedDescription }
        await refresh()
        return purchasedPro ? "تم استرجاع اشتراكك ✅" : "ما لقيت اشتراك على حساب Apple هذا."
    }

    var planName: String {
        switch activeProductID {
        case Self.lifetimeID: return "مدى الحياة"
        case Self.yearlyID: return "سنوي"
        case Self.monthlyID: return "شهري"
        default: return Self.ownerBuild && !simulateLocked ? "نسخة المطوّر" : "غير مشترك"
        }
    }
}

// MARK: - فحص توافق الراوتر (مجاني، قبل الدفع)

enum CompatState: Equatable {
    case checking, supported(String), likely(String), unsupported(String), unreachable(String)
}

extension RouterStore {
    /// الموديلات اللي انجرّب عليها التطبيق فعلياً
    static let testedModels = ["H112-370"]

    func checkCompatibility() async -> CompatState {
        client.host = host
        do {
            let info = try await withSession { try await client.get("/api/device/information") }
            let model = info["DeviceName"] ?? "غير معروف"
            if Self.testedModels.contains(model) { return .supported(model) }
            if let sig = try? await client.get("/api/device/signal"), sig["rsrp"] != nil || sig["band"] != nil { return .likely(model) }
            return .unsupported(model)
        } catch {
            return .unreachable(errText(error))
        }
    }
}

/// تعديل بيانات دخول الراوتر من شاشة الاشتراك (لأن الإعدادات مقفولة قبل الاشتراك)
struct RouterLoginSheet: View {
    @ObservedObject var store = RouterStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var pass = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("عنوان الراوتر", text: $store.host).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("اسم المستخدم", text: $store.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                PasswordField(title: "كلمة المرور", text: $pass)
            }
            .navigationTitle("بيانات الراوتر")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        if !pass.isEmpty { store.password = pass }
                        if store.host.trimmingCharacters(in: .whitespaces).lowercased() == DemoRouter.reviewHost {
                            Subscriptions.shared.presentPaywall = false
                            store.setDemo(true)
                        }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
        }
        .onAppear { pass = store.password }
    }
}

// MARK: - شاشة الاشتراك

enum LegalSheet: String, Identifiable { case terms, privacy; var id: String { rawValue } }

struct PaywallView: View {
    @ObservedObject var subs = Subscriptions.shared
    var canClose = false
    @Environment(\.dismiss) private var dismiss
    @State private var message: String? = nil
    @State private var legal: LegalSheet? = nil
    @State private var compat: CompatState = .checking
    @State private var editLogin = false

    private let accent = Color(red: 0.36, green: 0.75, blue: 0.27)

    private let features: [(String, String, String)] = [
        ("antenna.radiowaves.left.and.right", "لوحة الإشارة كاملة", "كل القراءات بألوان ومستويات واضحة"),
        ("5.circle.fill", "تحكم كامل في الفايف جي", "تشغيل وإيقاف وأقصى تجميع بضغطة"),
        ("dot.radiowaves.left.and.right", "قفل الباندات والتحسين الذكي", "يدوّر لك أفضل باند تلقائياً"),
        ("waveform.path.ecg", "سجل الإشارة والتنبيهات", "يعلمك لما يطيح الفايف جي"),
        ("gauge.with.dots.needle.67percent", "اختبار السرعة والبنق", "قياس دقيق مع سيرفرات أبل"),
        ("mic.fill", "سيري والويدجت", "تحكم بالراوتر بدون ما تفتح التطبيق"),
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.04, green: 0.05, blue: 0.1), Color(red: 0.1, green: 0.08, blue: 0.2)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    header
                    if !subs.isPro { compatCard }
                    featureList
                    plans
                    if let message {
                        Text(message).font(.callout.bold()).multilineTextAlignment(.center)
                            .foregroundStyle(message.contains("✅") ? accent : .orange)
                    }
                    buyButton
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            if canClose {
                Button { subs.presentPaywall = false; dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .accessibilityLabel("إغلاق")
                .padding(12)
            }
        }
        .foregroundStyle(.white)
        .task { if subs.products.isEmpty { await subs.load() } }
        .task { if !subs.isPro { compat = await RouterStore.shared.checkCompatibility() } }
        .sheet(isPresented: $editLogin, onDismiss: { Task { compat = .checking; compat = await RouterStore.shared.checkCompatibility() } }) {
            RouterLoginSheet()
        }
        .onChange(of: subs.purchasedPro) { if $0 && canClose { subs.presentPaywall = false; dismiss() } }
        .sheet(item: $legal) { doc in
            NavigationStack {
                LegalDocView(title: doc == .terms ? "شروط الاستخدام" : "سياسة الخصوصية", text: doc == .terms ? Legal.terms : Legal.privacy)
            }
            .preferredColorScheme(.dark)
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image("AppLogo").resizable().scaledToFit().frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                Text(verbatim: "Cellix").font(.system(size: 34, weight: .black, design: .rounded))
                Text(verbatim: "PRO").font(.system(size: 15, weight: .black))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing)))
            }
            .environment(\.layoutDirection, .leftToRight)
            Text("تحكم كامل في راوترك، وفايف جي أسرع وأثبت")
                .font(.headline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
        }
    }

    // MARK: فحص التوافق

    private var compatCard: some View {
        let (icon, color, title, detail): (String, Color, String, String) = {
            switch compat {
            case .checking: return ("hourglass", .gray, "أتأكد إن راوترك مدعوم...", "لحظة")
            case .supported(let m): return ("checkmark.seal.fill", accent, "راوترك \(m) مدعوم ✓", "انجرّب التطبيق عليه بالكامل")
            case .likely(let m): return ("exclamationmark.triangle.fill", .yellow, "راوترك \(m) غالباً يشتغل", "يقرأ الإشارة بس ما انجرّب عليه بالكامل. ننصحك تشترك شهري أول وتجرّب.")
            case .unsupported(let m): return ("xmark.octagon.fill", .red, "راوترك \(m) مو مدعوم حالياً", "لا تشترك الحين. نضيف موديلات جديدة في التحديثات.")
            case .unreachable(let e): return ("wifi.exclamationmark", .orange, "ما قدرت أتأكد من راوترك", "اتصل بشبكة الراوتر وتأكد من كلمة المرور قبل ما تشترك. " + e)
            }
        }()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.title2).foregroundStyle(color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.bold())
                    Text(detail).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
                if compat == .checking { ProgressView().tint(.white) }
            }
            HStack(spacing: 10) {
                if case .unreachable = compat {
                    Button("بيانات الراوتر") { editLogin = true }
                    Button("أعد الفحص") { Task { compat = .checking; compat = await RouterStore.shared.checkCompatibility() } }
                }
                Spacer(minLength: 0)
            }
            .font(.caption.bold())
            .tint(.orange)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.5), lineWidth: 1))
    }

    private var featureList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(features, id: \.1) { f in
                HStack(spacing: 12) {
                    Image(systemName: f.0).font(.system(size: 18, weight: .bold)).foregroundStyle(accent)
                        .frame(width: 36, height: 36).background(Circle().fill(accent.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.1).font(.subheadline.bold())
                        Text(f.2).font(.caption).foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
    }

    // MARK: الباقات

    private func product(_ id: String) -> Product? { subs.products.first { $0.id == id } }

    private var plans: some View {
        VStack(spacing: 10) {
            planCard(id: Subscriptions.yearlyID, title: "سنوي", fallback: "$14.99", period: "بالسنة", badge: savingsBadge)
            planCard(id: Subscriptions.monthlyID, title: "شهري", fallback: "$4.99", period: "بالشهر", badge: nil)
            planCard(id: Subscriptions.lifetimeID, title: "مدى الحياة", fallback: "$19.99", period: "دفعة وحدة، لك للأبد", badge: "بدون تجديد")
            if let e = subs.loadError {
                Text(e).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
            }
            if Subscriptions.ownerBuild {
                VStack(alignment: .leading, spacing: 2) {
                    Text("تشخيص (يظهر لك بس)").font(.caption2.bold())
                    Text(subs.lastPick.isEmpty ? "ما ضغطت شي للحين" : subs.lastPick).font(.caption2)
                    ForEach(Array(subs.pickLog.enumerated()), id: \.offset) { Text($0.element).font(.caption2) }
                }
                .foregroundStyle(.cyan)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.cyan.opacity(0.08)))
            }
        }
    }

    /// كم توفر بالسنوي مقارنة بالشهري ×12
    private var savingsBadge: String? {
        guard let m = product(Subscriptions.monthlyID)?.price, let y = product(Subscriptions.yearlyID)?.price, m > 0 else { return "الأوفر" }
        let save = (1 - (y as NSDecimalNumber).doubleValue / ((m as NSDecimalNumber).doubleValue * 12)) * 100
        return save >= 5 ? "وفّر \(Int(save))%" : "الأوفر"
    }

    private func planCard(id: String, title: String, fallback: String, period: String, badge: String?) -> some View {
        let p = product(id)
        let on = subs.selectedPlan == id
        let trial = p?.subscription?.introductoryOffer.flatMap { $0.paymentMode == .freeTrial ? $0 : nil }
        return HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24)).foregroundStyle(on ? accent : .white.opacity(0.4))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title).font(.headline)
                        if let badge {
                            Text(badge).font(.system(size: 11, weight: .heavy))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(id == Subscriptions.yearlyID ? accent : Color.orange))
                                .foregroundStyle(.black)
                        }
                    }
                    Text(trial.map { trialText($0) + " ثم " + period } ?? period)
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Text(verbatim: p?.displayPrice ?? fallback).font(.system(size: 20, weight: .heavy, design: .rounded))
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 16).fill(on ? accent.opacity(0.16) : Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? accent : Color.white.opacity(0.12), lineWidth: on ? 2 : 1))
            // منطقة اللمس محصورة في البطاقة نفسها
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .onTapGesture { pick(id, from: title) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { pick(id, from: title) }
    }

    private func pick(_ id: String, from title: String) {
        guard !subs.busy else { return }
        subs.selectedPlan = id
        subs.lastPick = "ضغطت: \(title) · " + Date().formatted(date: .omitted, time: .standard)
    }

    private func trialText(_ o: Product.SubscriptionOffer) -> String {
        let n = o.period.value
        switch o.period.unit {
        case .day: return "\(n) أيام مجاناً"
        case .week: return n == 1 ? "أسبوع مجاناً" : "\(n) أسابيع مجاناً"
        case .month: return n == 1 ? "شهر مجاناً" : "\(n) شهور مجاناً"
        default: return "فترة مجانية"
        }
    }

    private var buyButton: some View {
        let p = product(subs.selectedPlan)
        return VStack(spacing: 10) {
            Button {
                guard let p else { return }
                Task { message = await subs.buy(p) }
            } label: {
                HStack {
                    if subs.busy { ProgressView().tint(.black) }
                    Text(subs.selectedPlan == Subscriptions.lifetimeID ? "اشترِ مدى الحياة" : "اشترك الحين")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                }
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 16).fill(p == nil ? Color.gray : accent))
                .foregroundStyle(.black)
            }
            .disabled(p == nil || subs.busy)

            Button {
                Task { message = await subs.restore() }
            } label: {
                Text("استرجاع المشتريات").font(.subheadline.bold()).frame(minHeight: 44)
            }
            .disabled(subs.busy)
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Text("الاشتراك الشهري والسنوي يتجدد تلقائياً بنفس السعر إلا إذا ألغيته قبل نهاية الفترة بـ24 ساعة على الأقل. المبلغ ينخصم من حساب Apple حقك عند التأكيد، وتقدر تدير اشتراكك أو تلغيه من إعدادات حساب Apple. باقة مدى الحياة دفعة وحدة بدون تجديد.")
                .font(.caption2).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
            HStack(spacing: 18) {
                Button("شروط الاستخدام") { legal = .terms }
                Button("سياسة الخصوصية") { legal = .privacy }
                Link("اتفاقية Apple", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }
            .font(.caption.bold())
            .tint(.white.opacity(0.8))
            if Subscriptions.ownerBuild && subs.simulateLocked {
                Button("نسخة المطوّر: ارجع للتطبيق") { subs.simulateLocked = false }
                    .font(.caption.bold()).tint(.orange).padding(.top, 6)
            }
        }
    }
}

// MARK: - قسم الاشتراك في الإعدادات

struct SubscriptionSection: View {
    @ObservedObject var subs = Subscriptions.shared
    @State private var msg: String? = nil

    var body: some View {
        Section {
            HStack {
                Label("Cellix Pro", systemImage: "crown.fill").foregroundStyle(.orange)
                Spacer()
                Text(subs.planName).foregroundStyle(.secondary)
            }
            if let e = subs.expiration {
                LabeledContent("يتجدد في", value: e.formatted(date: .abbreviated, time: .omitted))
            }
            if subs.activeProductID == Subscriptions.monthlyID || subs.activeProductID == Subscriptions.yearlyID {
                Button { Task { await manage() } } label: { Label("إدارة الاشتراك أو إلغاؤه", systemImage: "creditcard") }
            }
            if subs.activeProductID == nil {
                Button { subs.presentPaywall = true } label: { Label("الباقات والأسعار", systemImage: "sparkles") }
            }
            Button { Task { msg = await subs.restore() } } label: { Label("استرجاع المشتريات", systemImage: "arrow.clockwise") }
            if let msg { Text(msg).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("الاشتراك") }
    }

    private func manage() async {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        try? await AppStore.showManageSubscriptions(in: scene)
        await subs.refresh()
    }
}
