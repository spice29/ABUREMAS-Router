import SwiftUI
import UIKit

/// نتيجة تجربة إعداد واحد (باند لحاله، أو تركيبة، أو الوضع الحالي)
struct TrialResult: Identifiable {
    let id = UUID()
    let name: String
    let bands: [Int]?       // nil = الإعداد الحالي / AUTO
    let main: Int?
    var rsrp: Double?
    var sinr: Double?
    var rsrq: Double?
    var nrSinr: Double?
    var nrRate: Double = 0  // نسبة العينات اللي فيها 5G
    var samples: Int = 0

    /// التقييم: الـSINR أهم شي، بعده الجودة والقوة، ووجود الـ5G يعطي نقاط إضافية
    var score: Double {
        guard samples > 0, let s = sinr else { return -999 }
        var v = s * 2 + (rsrq ?? -20) + (rsrp ?? -140) / 10
        if nrRate > 0.5 { v += 15 + (nrSinr ?? 0) * 0.5 }
        return v
    }
}

@MainActor
final class OptimizerModel: ObservableObject {
    @Published var running = false
    @Published var step = ""
    @Published var progress: Double = 0
    @Published var results: [TrialResult] = []
    @Published var winner: TrialResult? = nil
    @Published var baseline: TrialResult? = nil
    @Published var backup: RouterBackup? = nil
    @Published var finalNote: String? = nil
    private var cancelled = false

    func cancel() { cancelled = true; step = "⏹️ جاري الإيقاف..." }

    private func sample(_ store: RouterStore, into r: inout TrialResult, seconds: Double, expectBand: Int?) async {
        var rsrp: [Double] = [], sinr: [Double] = [], rsrq: [Double] = [], nrs: [Double] = []
        var nrCount = 0, n = 0
        let end = Date().addingTimeInterval(seconds)
        while Date() < end && !cancelled {
            if let s = try? await store.readSignal() {
                let band = Int(s["band"] ?? "")
                if expectBand == nil || band == expectBand, let p = Fmt.num(s["rsrp"]) {
                    n += 1
                    rsrp.append(p)
                    if let v = Fmt.num(s["sinr"]) { sinr.append(v) }
                    if let v = Fmt.num(s["rsrq"]) { rsrq.append(v) }
                    if let v = Fmt.num(s["nrsinr"]), Fmt.num(s["nrrsrp"]) != nil { nrs.append(v); nrCount += 1 }
                }
            }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        func avg(_ a: [Double]) -> Double? { a.isEmpty ? nil : (a.reduce(0, +) / Double(a.count) * 10).rounded() / 10 }
        r.rsrp = avg(rsrp); r.sinr = avg(sinr); r.rsrq = avg(rsrq); r.nrSinr = avg(nrs)
        r.samples = n
        r.nrRate = n == 0 ? 0 : Double(nrCount) / Double(n)
    }

    /// يجرب كل باند، وبعدها أفضل تركيبة، ويطبّق الأفضل. ويرجع النسخة الاحتياطية إذا انقطع النت
    func run(store: RouterStore, bands: [Int], settle: Double, measure: Double) async {
        running = true; cancelled = false
        results = []; winner = nil; baseline = nil; finalNote = nil; progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false; running = false }

        let totalSteps = Double(bands.count + 3)
        var done = 0.0
        func advance(_ s: String) { step = s; done += 1; progress = min(1, done / totalSteps) }

        do {
            step = "💾 أسوي نسخة احتياطية من إعداداتك..."
            let f = DateFormatter(); f.dateFormat = "d/M HH:mm"; f.locale = Locale(identifier: "en")
            backup = try await store.makeBackup(name: "قبل التحسين \(f.string(from: Date()))")

            advance("📏 أقيس الوضع الحالي...")
            var base = TrialResult(name: "الحالي (\(backup?.summary ?? "-"))", bands: nil, main: nil)
            await sample(store, into: &base, seconds: measure, expectBand: nil)
            baseline = base
            results.append(base)

            for b in bands {
                if cancelled { break }
                advance("🔬 أجرب B\(b)...")
                var r = TrialResult(name: "B\(b)", bands: [b], main: b)
                do { try await store.lockRaw([b]) }
                catch { results.append(r); continue }   // الباند ما انطبق — نسجله بدون إشارة ونكمل
                try? await Task.sleep(nanoseconds: UInt64(settle * 1_000_000_000))
                await sample(store, into: &r, seconds: measure, expectBand: b)
                results.append(r)
            }

            // تركيبة: أفضل باند رئيسي + ثاني أفضل
            let singles = results.filter { $0.bands?.count == 1 && $0.samples > 0 }.sorted { $0.score > $1.score }
            if !cancelled, singles.count >= 2, let m = singles[0].bands?.first, let s2 = singles[1].bands?.first {
                advance("🔗 أجرب التركيبة B\(m)+B\(s2) (B\(m) رئيسي)...")
                var r = TrialResult(name: "B\(m)+B\(s2)", bands: [m, s2], main: m)
                do {
                    try await store.lockRaw([m])
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    try await store.lockRaw([m, s2])
                    try? await Task.sleep(nanoseconds: UInt64(settle * 1_000_000_000))
                    await sample(store, into: &r, seconds: measure, expectBand: nil)
                } catch {}
                results.append(r)
            }

            guard let backup else { return }
            let best = results.filter { $0.samples > 0 }.max { $0.score < $1.score }

            if cancelled || best == nil || best?.bands == nil {
                advance(cancelled ? "⏹️ توقف — أرجع إعداداتك..." : "✅ إعدادك الحالي هو الأفضل — أرجعه...")
                try await store.restore(backup)
                winner = best
                finalNote = cancelled ? "رجّعت إعداداتك السابقة." : "إعدادك الحالي أفضل من كل التجارب، فرجّعته مثل ما كان."
                progress = 1
                return
            }

            let w = best!
            advance("⚙️ أطبّق الأفضل: \(w.name)...")
            if let m = w.main, let list = w.bands, list.count > 1 {
                try await store.lockRaw([m]); try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
            try await store.lockRaw(w.bands)

            // حماية: إذا ما رجعت الإشارة خلال 45 ثانية، نرجع النسخة الاحتياطية
            step = "🛡️ أتأكد إن الاتصال ثابت..."
            var ok = false
            let deadline = Date().addingTimeInterval(45)
            while Date() < deadline {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if let s = try? await store.readSignal(), Fmt.num(s["rsrp"]) != nil { ok = true; break }
            }
            if !ok {
                try await store.restore(backup)
                finalNote = "⚠️ الاتصال ما ثبت على \(w.name)، فرجّعت إعداداتك السابقة تلقائياً."
            } else {
                winner = w
                finalNote = "✅ طبّقت \(w.name). إذا ما عجبك، اضغط \"استرجاع\" ويرجع كل شي مثل ما كان."
            }
            progress = 1
            step = ""
        } catch {
            if let backup { try? await store.restore(backup) }
            finalNote = "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription) + " — رجّعت إعداداتك السابقة."
            step = ""
        }
    }
}

struct OptimizeView: View {
    @EnvironmentObject var store: RouterStore
    @StateObject private var model = OptimizerModel()
    @AppStorage("optBands") private var optBandsRaw: String = "1,3,8,20,28,38,40"
    @State private var settle: Double = 10
    @State private var measure: Double = 20
    @State private var confirmStart = false
    @State private var restoreTarget: RouterBackup? = nil
    @State private var msg: String? = nil

    private var optBands: [Int] {
        optBandsRaw.split(separator: ",").compactMap { Int($0) }.filter { BandsView.supported.contains($0) }
    }
    private let cols = [GridItem(.adaptive(minimum: 58), spacing: 8)]

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("التحسين الذكي", systemImage: "wand.and.stars").font(.title3.bold())
                    Text("يسوي نسخة احتياطية من إعداداتك، ويجرب كل باند لحاله ويقيس الإشارة، وبعدها يجرب أفضل تركيبة. يطبّق الأفضل، وإذا الاتصال ما ثبت يرجع إعداداتك تلقائياً.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                if model.running {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: model.progress)
                        Text(model.step).font(.callout.bold())
                        Text("خلّ التطبيق مفتوح. النت بينقطع ثواني مع كل تبديل.").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) { model.cancel() } label: { Label("إيقاف ورجّع إعداداتي", systemImage: "stop.circle") }
                } else {
                    Button { confirmStart = true } label: {
                        Label("ابدأ التحسين (تقريباً \(eta) دقيقة)", systemImage: "play.circle.fill").font(.headline)
                    }
                    .disabled(optBands.count < 2)
                }
                if let n = model.finalNote { Text(n).font(.callout.bold()) }
            }

            if !model.running {
                Section {
                    LazyVGrid(columns: cols, spacing: 8) {
                        ForEach(BandsView.supported, id: \.self) { b in
                            let on = optBands.contains(b)
                            Text(verbatim: "B\(b)")
                                .font(.system(size: 14, weight: .bold))
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 9).fill(on ? Color.green.opacity(0.25) : Color.white.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? Color.green : Color.white.opacity(0.15), lineWidth: 1.5))
                                .foregroundStyle(on ? Color.green : Color.primary)
                                .onTapGesture { toggle(b) }
                        }
                    }
                    .padding(.vertical, 4)
                    Stepper(value: $measure, in: 10...60, step: 5) { Text("القياس لكل باند: \(Int(measure)) ث") }
                    Stepper(value: $settle, in: 5...30, step: 5) { Text("الانتظار بعد التبديل: \(Int(settle)) ث") }
                } header: {
                    Text("الباندات اللي بنجربها")
                } footer: {
                    Text("اختر الباندات اللي تبثها شركتك في منطقتك. الافتراضي: B1, B3, B8, B20, B28, B38, B40. كل ما زاد وقت القياس، صارت النتيجة أدق.")
                }
            }

            if !model.results.isEmpty {
                Section("النتائج") {
                    ForEach(model.results.sorted { $0.score > $1.score }) { r in resultRow(r) }
                }
            }

            Section {
                if store.backups.isEmpty {
                    Text("ما فيه نسخ احتياطية للحين").foregroundStyle(.secondary)
                }
                ForEach(store.backups) { b in
                    Button { restoreTarget = b } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.name).bold()
                            Text(b.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { store.deleteBackups(at: $0) }
                Button {
                    Task {
                        do { try await store.makeBackup(name: "يدوي \(Self.stamp())"); msg = "✅ انحفظت النسخة" }
                        catch { msg = "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription) }
                    }
                } label: { Label("احفظ إعداداتي الحالية", systemImage: "externaldrive.badge.plus") }
                if let msg { Text(msg).font(.callout) }
            } header: {
                Text("💾 النسخ الاحتياطية والاسترجاع")
            } footer: {
                Text("اضغط على أي نسخة عشان ترجّع الراوتر لها. اسحب لليسار للحذف.")
            }
        }
        .navigationTitle("التحسين")
        .confirmationDialog("نبدأ التحسين الذكي؟", isPresented: $confirmStart, titleVisibility: .visible) {
            Button("ابدأ") { Task { await model.run(store: store, bands: optBands, settle: settle, measure: measure) } }
        } message: {
            Text("بجرب \(optBands.count) باندات، وياخذ تقريباً \(eta) دقيقة. بسوي نسخة احتياطية قبل، وأقدر أرجعها في أي وقت.")
        }
        .confirmationDialog("ترجّع الراوتر لهالنسخة؟", isPresented: Binding(get: { restoreTarget != nil }, set: { if !$0 { restoreTarget = nil } }), titleVisibility: .visible) {
            Button("استرجاع") {
                if let b = restoreTarget {
                    Task {
                        do { try await store.restore(b); msg = "✅ رجّعت: \(b.summary)" }
                        catch { msg = "❌ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription) }
                    }
                }
            }
        } message: {
            Text(restoreTarget.map { "\($0.name)\n\($0.summary)" } ?? "")
        }
    }

    private var eta: Int { Int(((Double(optBands.count) + 2) * (settle + measure) + 60) / 60) }

    private func toggle(_ b: Int) {
        var s = Set(optBands)
        if s.contains(b) { s.remove(b) } else { s.insert(b) }
        optBandsRaw = s.sorted().map(String.init).joined(separator: ",")
    }

    static func stamp() -> String {
        let f = DateFormatter(); f.dateFormat = "d/M HH:mm"; f.locale = Locale(identifier: "en")
        return f.string(from: Date())
    }

    @ViewBuilder func resultRow(_ r: TrialResult) -> some View {
        let isWinner = model.winner?.name == r.name
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(r.name).bold()
                    if isWinner { Text("الأفضل").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.green)).foregroundStyle(.black) }
                    if r.nrRate > 0.5 { Text("5G").font(.caption2.bold()).foregroundStyle(.purple) }
                }
                if r.samples == 0 {
                    Text("ما فيه إشارة على هالباند").font(.caption).foregroundStyle(.red)
                } else {
                    Text(verbatim: "RSRP \(fmt(r.rsrp))  SINR \(fmt(r.sinr))  RSRQ \(fmt(r.rsrq))" + (r.nrSinr.map { "  5G SINR \(fmt($0))" } ?? ""))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if r.samples > 0 { Text(verbatim: String(Int(r.score))).font(.headline.monospacedDigit()).foregroundStyle(isWinner ? .green : .primary) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func fmt(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "-" }
}
