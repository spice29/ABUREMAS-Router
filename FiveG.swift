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
                    Text(on ? "5G شغال" : store.busy ? "جاري تشغيل 5G..." : "شغّل 5G")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                    Text(on ? "على B\(store.snap.s("band") ?? "-") + n78" : "يقفل على باند المرساة ويطفي Force 4G")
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

/// اختيار باند المرساة في تبويب الباندات
struct AnchorSection: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("nrAnchor") private var anchor = 0
    var body: some View {
        Section {
            Enable5GButton()
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                .listRowBackground(Color.clear)
            Picker("باند المرساة", selection: $anchor) {
                Text("تلقائي (يتعلّم)").tag(0)
                ForEach(BandsView.supported, id: \.self) { Text(verbatim: "B\($0)").tag($0) }
            }
        } header: {
            Text("الجيل الخامس 5G")
        } footer: {
            let learned = store.anchorCounts.sorted { $0.value > $1.value }.prefix(4).map { "B\($0.key)" }
            Text("الـ5G في راوترك يحتاج باند 4G يركب عليه. " +
                 (learned.isEmpty ? "لسا التطبيق ما تعلّم، وبيجرب B20 أول." : "الباندات اللي طلع معها 5G عندك: " + learned.joined(separator: "، ")))
        }
    }
}
