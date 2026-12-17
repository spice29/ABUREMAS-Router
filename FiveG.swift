import SwiftUI
import UIKit

// MARK: - تشغيل 5G بضغطة
//
// الـ5G في H112-370 من نوع NSA: يحتاج باند 4G "مرساة" يركب عليه.
// التطبيق يتعلّم الباندات اللي يطلع معها 5G عندك، ويجربها بالترتيب.

extension RouterStore {
    static let defaultAnchors = [20, 3, 1, 28, 38]

    /// كم مرة شفنا 5G شغال مع كل باند
    var anchorCounts: [String: Int] {
        (UserDefaults.standard.dictionary(forKey: "nrAnchors") as? [String: Int]) ?? [:]
    }

    /// يسجّل الباند الحالي إذا 5G شغال معه
    func learnAnchor(_ s: Snapshot) {
        guard s.hasNR, let b = s.s("band"), Int(b) != nil else { return }
        var d = anchorCounts
        d[b, default: 0] += 1
        UserDefaults.standard.set(d, forKey: "nrAnchors")
    }

    /// الباندات المرشّحة بالترتيب: اللي اخترته أنت، ثم اللي تعلّمها التطبيق، ثم الافتراضية
    var anchorCandidates: [Int] {
        let preferred = UserDefaults.standard.integer(forKey: "nrAnchor")
        let learned = anchorCounts.sorted { $0.value > $1.value }.compactMap { Int($0.key) }
        var out: [Int] = []
        for b in ([preferred] + learned + Self.defaultAnchors) where b > 0 && !out.contains(b) && BandsView.supported.contains(b) {
            out.append(b)
        }
        return out
    }

    /// يقفل على باند المرساة ويطفي Force 4G، وينتظر لين يطلع 5G.
    /// إذا ما طلع بعد 3 باندات يرجّع الإعداد اللي كان قبل.
    @discardableResult
    func enable5G(quiet: Bool = false) async -> Bool {
        guard !busy else { return false }
        if snap.hasNR && !quiet { message = "✅ 5G شغال أصلاً على B\(snap.s("band") ?? "-")"; return true }
        busy = true
        defer { busy = false }
        let before = try? await withSession { try await client.getRetrying("/api/net/net-mode") }
        var tried: [Int] = []
        for b in anchorCandidates.prefix(3) {
            tried.append(b)
            message = "⏳ أشغّل 5G على B\(b)... (\(tried.count)/3)"
            do { try await withSession { try await client.setBands(lteMaskHex: Fmt.mask([b]), force4G: false) } }
            catch { message = errText(error); continue }
            tick = 0
            for _ in 0..<10 {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await refresh()
                if snap.hasNR {
                    message = "✅ 5G شغال على B\(b)"
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    return true
                }
            }
        }
        if let m = before?["NetworkMode"], let nb = before?["NetworkBand"], let lb = before?["LTEBand"] {
            try? await withSession { try await client.setNetMode(mode: m, netBand: nb, lteBand: lb) }
        }
        tick = 0
        await refresh()
        message = "❌ ما طلع 5G على " + tried.map { "B\($0)" }.joined(separator: " و ") + ". رجّعت إعدادك السابق. جرّب تقرّب الراوتر من الشباك أو سوّ ريستارت."
        return false
    }
}

extension RouterStore {
    /// مفتاح الفايف جي: يغيّر «وضع الشبكة» فقط (تلقائي = 5G+4G، أو 4G فقط) ويخلي الباندات مثل ما هي
    func set5G(_ on: Bool) async {
        guard !busy else { return }
        busy = true
        do {
            message = on ? "⏳ أفتح الفايف جي..." : "⏳ أقفل الفايف جي..."
            let cur = try await withSession { try await client.getRetrying("/api/net/net-mode") }
            let nb = cur["NetworkBand"] ?? "3FFFFFFF"
            let lb = cur["LTEBand"] ?? "7FFFFFFFFFFFFFFF"
            try await withSession { try await client.setNetMode(mode: on ? "00" : "03", netBand: nb, lteBand: lb) }
            tick = 0
            await refresh()
            if !on { message = "✅ الفايف جي مقفول، الراوتر على فور جي بس"; busy = false; return }
            // ننتظر لين يطلع الفايف جي (حتى 30 ثانية)
            for _ in 0..<10 {
                if snap.hasNR { break }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await refresh()
            }
            busy = false
            if snap.hasNR {
                message = "✅ الفايف جي شغال على B\(snap.s("band") ?? "-")"
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                // مفتوح بس ما طلع: غالباً الباند المقفول ما يشغّل 5G، نقفل على باند التشغيل
                message = "⏳ الفايف جي مفتوح بس ما طلع على B\(snap.s("band") ?? "-")، بجرب باند التشغيل..."
                await enable5G(quiet: true)
            }
        } catch {
            busy = false
            message = errText(error)
        }
    }
}

extension RouterStore {
    /// فايف جي + أقصى تجميع: باند التشغيل رئيسي، ومعه كل الباندات اللي تستخدمها الشركات عندنا
    func maxCA() async {
        let anchor = anchorCandidates.first ?? 20
        let extras = [1, 3, 7, 8, 28, 38, 40, 41].filter { $0 != anchor }
        await applyBands([anchor] + extras, main: anchor, force4G: false)
        guard message?.hasPrefix("✅") == true else { return }
        for _ in 0..<8 {
            if snap.hasNR { break }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await refresh()
        }
        let ca = snap.status["CurrentNetworkTypeEx"] == "1011" || snap.s("scc_pci") != nil
        message = "✅ تم: B\(anchor) رئيسي ومعه باقي الباندات. "
            + (snap.hasNR ? "الفايف جي شغال" : "الفايف جي ما طلع الحين")
            + (ca ? "، والتجميع شغال 👌" : "، والبرج ما يعطيك تجميع حالياً")
    }
}

/// مفتاح الفايف جي المستقل (تشغيل / إيقاف)
struct FiveGSwitch: View {
    @EnvironmentObject var store: RouterStore
    var body: some View {
        let mode = store.snap.netMode["NetworkMode"]
        let enabled = mode != "03"
        let active = store.snap.hasNR
        let color: Color = !enabled ? .gray : active ? Color(red: 0, green: 0.85, blue: 0.45) : .orange
        HStack(spacing: 12) {
            Image(systemName: enabled ? "5.circle.fill" : "5.circle")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text("الفايف جي").font(.system(size: 18, weight: .heavy, design: .rounded))
                Text(statusText(enabled: enabled, active: active))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(color)
            }
            Spacer()
            if store.busy { ProgressView() }
            Toggle("", isOn: Binding(get: { enabled }, set: { v in Task { await store.set5G(v) } }))
                .labelsHidden()
                .tint(.green)
                .disabled(store.busy || mode == nil)
        }
        .padding(.vertical, 6)
    }

    private func statusText(enabled: Bool, active: Bool) -> String {
        if !enabled { return "مقفول — الراوتر على فور جي بس" }
        if active { return "شغال الحين على B" + (store.snap.s("band") ?? "-") + " + n78" }
        if store.busy { return "لحظة..." }
        return "مفتوح بس ما طلع — اضغط «شغّل 5G» تحت"
    }
}

/// زر تشغيل 5G الكبير (في لوحة الإشارة وتبويب الباندات)
struct Enable5GButton: View {
    @EnvironmentObject var store: RouterStore
    var body: some View {
        let on = store.snap.hasNR
        Button {
            Task { await store.enable5G() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "bolt.fill")
                    .font(.system(size: 26, weight: .bold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(on ? "5G شغال ✅" : store.busy ? "جاري تشغيل 5G..." : "شغّل 5G")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                    Text(on ? "متصل على B\(store.snap.s("band") ?? "-") مع 5G (n78)" : "اضغط وأنا أشغّله لك تلقائياً")
                        .font(.system(size: 12, weight: .medium)).opacity(0.85)
                }
                Spacer()
                if store.busy { ProgressView().tint(.white) }
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: on ? [Color(red: 0, green: 0.7, blue: 0.4), Color(red: 0, green: 0.45, blue: 0.3)]
                                                    : [Color(red: 0.62, green: 0.2, blue: 1), Color(red: 0.36, green: 0.1, blue: 0.75)],
                                         startPoint: .leading, endPoint: .trailing))
            )
            .shadow(color: (on ? Color.green : Color.purple).opacity(0.5), radius: 8)
        }
        .buttonStyle(.plain)
        .disabled(store.busy)
    }
}

/// قسم 5G في تبويب الباندات: شرح بسيط + الزر + اختيار الباند
struct AnchorSection: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("nrAnchor") private var anchor = 0
    @State private var showHelp = false

    var body: some View {
        let learned = store.anchorCounts.sorted { $0.value > $1.value }.compactMap { Int($0.key) }
        let next = store.anchorCandidates.first ?? 20
        Section {
            FiveGSwitch()
            Enable5GButton()
            Button {
                Task { await store.maxCA() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up.fill").font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("فايف جي + أقصى تجميع").font(.headline)
                        Text("B\(store.anchorCandidates.first ?? 20) رئيسي ومعه باقي الباندات").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(store.busy)
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                .listRowBackground(Color.clear)

            // وش يسوي الزر بالضبط
            VStack(alignment: .leading, spacing: 6) {
                Label("المفتاح يفتح ويقفل الفايف جي. وزر «شغّل 5G» إذا كان مفتوح وما طلع:", systemImage: "questionmark.circle.fill").font(.subheadline.bold()).foregroundStyle(.purple)
                step("1", "يقفل الراوتر على باند B\(next)")
                step("2", "يطفي وضع «4G فقط» لو كان شغال")
                step("3", "ينتظر لين يطلع 5G، وإذا ما طلع يجرب باند ثاني")
                step("4", "إذا ما زبط ولا واحد، يرجّع إعداداتك مثل ما كانت")
            }
            .padding(.vertical, 4)

            Picker(selection: $anchor) {
                Text("تلقائي (التطبيق يختار)").tag(0)
                ForEach(BandsView.supported, id: \.self) { b in
                    Text(verbatim: learned.contains(b) ? "B\(b) ⭐ يطلع معه 5G" : "B\(b)").tag(b)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("باند تشغيل 5G")
                    Text("الباند اللي يقفل عليه الزر").font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            HStack {
                Text("الجيل الخامس 5G")
                Spacer()
                Button { showHelp = true } label: { Image(systemName: "info.circle") }
            }
        } footer: {
            Text(learned.isEmpty
                 ? "لسا التطبيق ما شاف 5G شغال عندك، فبيجرب B20 أول."
                 : "⭐ = باند شاف التطبيق 5G شغال معه عندك: " + learned.prefix(4).map { "B\($0)" }.joined(separator: "، ") + ". خله على «تلقائي» وهو يختار الأفضل.")
        }
        .alert("ليش 5G يحتاج باند 4G؟", isPresented: $showHelp) {
            Button("فهمت", role: .cancel) {}
        } message: {
            Text("راوترك يشتغل 5G بنظام NSA: يتصل أول بباند 4G (نسميه باند التشغيل)، وفوقه يركب 5G (n78) عشان السرعة. مو كل باند 4G تربطه موبايلي مع 5G في برجك. عندك B20 يشغّل 5G، فلو قفلت على باند ثاني ممكن يختفي 5G.")
        }
    }

    private func step(_ n: String, _ t: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(verbatim: n).font(.caption.bold()).frame(width: 20, height: 20).background(Circle().fill(Color.purple.opacity(0.3)))
            Text(t).font(.subheadline)
        }
    }
}
