import AppIntents
import SwiftUI

// MARK: - سيري والاختصارات
// كل أمر يستخدم نفس محرك التطبيق (RouterStore.shared) ويرجع جملة يقولها سيري.

/// الأوامر تحتاج اشتراك
@MainActor
private var locked: Bool { !Subscriptions.shared.isPro }
private let lockedText = "مزايا Cellix تحتاج اشتراك. افتح التطبيق واختر باقتك."

@MainActor
private func resultText(_ store: RouterStore) -> String {
    let m = store.message ?? "تم"
    return m.replacingOccurrences(of: "✅ ", with: "").replacingOccurrences(of: "❌ ", with: "").replacingOccurrences(of: "⏳ ", with: "")
}

struct Enable5GIntent: AppIntent {
    static var title: LocalizedStringResource = "شغّل الفايف جي"
    static var description = IntentDescription("يفتح الفايف جي في الراوتر، ولو ما طلع يقفل على باند التشغيل.")
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if locked { return .result(dialog: "\(lockedText)") }
        let s = RouterStore.shared
        await s.refresh()
        await s.set5G(true)
        return .result(dialog: "\(resultText(s))")
    }
}

struct Disable5GIntent: AppIntent {
    static var title: LocalizedStringResource = "اقفل الفايف جي"
    static var description = IntentDescription("يخلي الراوتر على فور جي بس.")
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if locked { return .result(dialog: "\(lockedText)") }
        let s = RouterStore.shared
        await s.set5G(false)
        return .result(dialog: "\(resultText(s))")
    }
}

struct SignalIntent: AppIntent {
    static var title: LocalizedStringResource = "كم الإشارة"
    static var description = IntentDescription("يقرا إشارة الراوتر وحالة الفايف جي.")
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        if locked { return .result(value: lockedText, dialog: "\(lockedText)") }
        let s = RouterStore.shared
        await s.refresh()
        guard s.connected else {
            let t = "ما قدرت أوصل للراوتر. تأكد إنك متصل بشبكته."
            return .result(value: t, dialog: "\(t)")
        }
        let sn = s.snap
        func lvl(_ spec: MetricSpec, _ v: Double?) -> String { let l = spec.level(v); return l < 0 ? "" : " (" + MetricSpec.labels[l] + ")" }
        var t = "الإشارة على B" + (sn.s("band") ?? "-")
        if let r = Fmt.num(sn.s("rsrp")) { t += "، القوة \(Int(r))" + lvl(.rsrp, r) }
        if let n = Fmt.num(sn.s("sinr")) { t += "، النقاء \(Int(n))" + lvl(.sinr, n) }
        t += sn.hasNR ? "، والفايف جي شغال" : "، والفايف جي مو شغال"
        if let r = Fmt.num(sn.s("nrrsrp")) { t += " بقوة \(Int(r))" }
        return .result(value: t, dialog: "\(t)")
    }
}

struct MaxCAIntent: AppIntent {
    static var title: LocalizedStringResource = "فايف جي مع أقصى تجميع"
    static var description = IntentDescription("يقفل على باند تشغيل الفايف جي كرئيسي ويضيف معه باقي الباندات.")
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if locked { return .result(dialog: "\(lockedText)") }
        let s = RouterStore.shared
        await s.maxCA()
        return .result(dialog: "\(resultText(s))")
    }
}

struct CellixShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: Enable5GIntent(), phrases: [
            "شغّل الفايف جي في \(.applicationName)",
            "شغل فايف جي \(.applicationName)",
            "Turn on 5G in \(.applicationName)"
        ])
        AppShortcut(intent: Disable5GIntent(), phrases: [
            "اقفل الفايف جي في \(.applicationName)",
            "Turn off 5G in \(.applicationName)"
        ])
        AppShortcut(intent: SignalIntent(), phrases: [
            "كم الإشارة في \(.applicationName)",
            "وش الإشارة \(.applicationName)",
            "Check signal in \(.applicationName)"
        ])
        AppShortcut(intent: MaxCAIntent(), phrases: [
            "أقصى تجميع في \(.applicationName)",
            "Max aggregation in \(.applicationName)"
        ])
    }
}
