import SwiftUI

enum Grade {
    case excellent, veryGood, good, middle, bad, none

    var label: String {
        switch self {
        case .excellent: return "Excellent"
        case .veryGood: return "V.Good"
        case .good: return "Good"
        case .middle: return "Middle"
        case .bad: return "Bad"
        case .none: return "-"
        }
    }

    var color: Color {
        switch self {
        case .excellent: return Color(red: 0.20, green: 0.49, blue: 0.13)
        case .veryGood: return Color(red: 0.36, green: 0.75, blue: 0.27)
        case .good: return Color(red: 0.89, green: 0.60, blue: 0.23)
        case .middle: return Color(red: 0.85, green: 0.69, blue: 0.23)
        case .bad: return Color(red: 0.64, green: 0.14, blue: 0.10)
        case .none: return Color.gray.opacity(0.35)
        }
    }
}

enum Fmt {
    /// يطلع الرقم من نص مثل "-83dBm"
    static func num(_ s: String?) -> Double? {
        guard let s else { return nil }
        let cleaned = s.filter { "0123456789.-".contains($0) }
        return Double(cleaned)
    }

    static let ranges: [String: (Double, Double)] = [
        "rssi": (-110, -60), "rsrp": (-130, -50), "rsrq": (-20, -2), "sinr": (-5, 22)
    ]

    static func percent(_ kind: String, _ value: String?) -> Int? {
        guard let v = num(value), let r = ranges[kind] else { return nil }
        return Int(max(0, min(100, ((v - r.0) / (r.1 - r.0) * 100).rounded())))
    }

    static func grade(_ p: Int?) -> Grade {
        guard let p else { return .none }
        if p >= 85 { return .excellent }
        if p >= 70 { return .veryGood }
        if p >= 57 { return .good }
        if p >= 40 { return .middle }
        return .bad
    }

    static func bands(_ hex: String?) -> [Int] {
        guard let hex, let v = UInt64(hex, radix: 16) else { return [] }
        return (0..<64).filter { v & (UInt64(1) << UInt64($0)) != 0 }.map { $0 + 1 }
    }

    static func isAuto(_ hex: String?) -> Bool {
        guard let hex else { return false }
        if hex.uppercased() == "7FFFFFFFFFFFFFFF" { return true }
        return bands(hex).count >= 10
    }

    static func mask(_ list: [Int]) -> String {
        let v = list.reduce(UInt64(0)) { $0 | (UInt64(1) << UInt64($1 - 1)) }
        return String(v, radix: 16).uppercased()
    }

    static func duration(_ secs: String?) -> String? {
        guard let s = num(secs) else { return nil }
        let t = Int(s)
        return String(format: "%02d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
    }

    static func mbps(_ bytesPerSec: String?) -> String {
        guard let b = num(bytesPerSec) else { return "-" }
        return String(format: "%.2f", b * 8 / 1_000_000)
    }

    /// سرعة بوحدة مناسبة: Mbps، أو Kbps إذا أقل من 1 ميقا (عشان ما تطلع 0.00)
    static func rate(_ bytesPerSec: String?) -> (String, String) {
        guard let b = num(bytesPerSec) else { return ("-", "") }
        let mb = b * 8 / 1_000_000
        if mb >= 100 { return (String(format: "%.0f", mb), "Mbps") }
        if mb >= 1 { return (String(format: "%.1f", mb), "Mbps") }
        return (String(format: "%.0f", b * 8 / 1000), "Kbps")
    }

    static func size(_ bytes: String?) -> String {
        guard let b = num(bytes) else { return "-" }
        return b >= 1e9 ? String(format: "%.2f GB", b / 1e9) : String(format: "%.1f MB", b / 1e6)
    }

    /// "mcsDownCarrier1Code0:3 mcsDownCarrier1Code1:0" → [(label, value)]
    static func carrierValues(_ sig: [String: String], match: String, nr: Bool = false) -> [(String, Int)] {
        var out: [(String, Int, Bool)] = []
        for (k, v) in sig where k.lowercased().contains(match) && k.lowercased().hasPrefix("nr") == nr {
            for tok in v.split(separator: " ") {
                let parts = tok.split(separator: ":")
                guard let last = parts.last, let n = Int(last) else { continue }
                let name = parts.count > 1 ? String(parts[0]) : k
                let up = (k + name).lowercased().contains("up") || k.lowercased().contains("ulmcs") || k.lowercased().hasPrefix("ul")
                let code = name.range(of: "Code").map { String(name[$0.upperBound...].prefix(1)) } ?? ""
                out.append(((up ? "" : code) + (up ? "⇑" : "⇓") + ":\(n)", n, up))
            }
        }
        return out.sorted { a, b in a.2 == b.2 ? a.0 < b.0 : !a.2 }.map { ($0.0, $0.1) }
    }

    /// CQI الصحيح من 0 إلى 15 (الراوتر يرجع 32639 إذا ما فيه قيمة)
    static func cqi(_ s: String?) -> Int? {
        guard let v = num(s), v >= 0, v <= 15 else { return nil }
        return Int(v)
    }

    /// "796000kHz" أو "7960" → "796MHz"
    static func mhz(_ s: String?) -> String {
        guard let v = num(s) else { return "-" }
        let m = v >= 100_000 ? v / 1000 : v
        return m.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(m))MHz" : String(format: "%.1fMHz", m)
    }

    static func qamDL(_ m: Int?) -> String { guard let m else { return "-" }; return m <= 9 ? "QPSK" : m <= 16 ? "16QAM" : m <= 27 ? "64QAM" : "256QAM" }
    static func qamUL(_ m: Int?) -> String { guard let m else { return "-" }; return m <= 10 ? "QPSK" : m <= 20 ? "16QAM" : "64QAM" }

    static let operators = ["42001": "STC", "42003": "Mobily", "42004": "Zain", "42005": "Virgin", "42006": "Lebara"]
    static let operatorsAr = ["42001": "STC", "42003": "موبايلي", "42004": "زين", "42005": "فيرجن", "42006": "ليبارا"]
    static let countries = ["420": "السعودية", "424": "الإمارات", "415": "لبنان", "416": "الأردن",
                            "419": "الكويت", "422": "عُمان", "426": "البحرين", "427": "قطر"]
    static func netModeName(_ m: String?) -> String {
        switch m { case "00": return "تلقائي"; case "03": return "4G فقط"; case "08": return "5G فقط"; case "0803", "0308": return "5G + 4G"; case nil: return "-"; default: return m! }
    }
}

// MARK: - مقاييس الإشارة المهمة وحدودها (عدّل الأرقام من هنا)

struct MetricSpec {
    let key: String          // اسم الحقل في الراوتر
    let title: String        // العنوان
    let unit: String
    var arabic: String {
        switch key { case "rsrp": return "قوة الإشارة"; case "sinr": return "نقاء الإشارة"; case "rsrq": return "جودة الإشارة"; case "rssi": return "الاستقبال الكلي"; default: return title }
    }
    /// الحدود من الأعلى للأقل: [ممتاز، جيد جداً، جيد، متوسط] — أقل من آخر رقم = ضعيف
    let limits: [Double]

    static let rsrp = MetricSpec(key: "rsrp", title: "RSRP", unit: "dBm", limits: [-80, -90, -100, -110])
    static let sinr = MetricSpec(key: "sinr", title: "SINR", unit: "dB", limits: [20, 13, 5, 0])
    static let rsrq = MetricSpec(key: "rsrq", title: "RSRQ", unit: "dB", limits: [-10, -12, -15, -20])
    static let rssi = MetricSpec(key: "rssi", title: "RSSI", unit: "dBm", limits: [-65, -75, -85, -95])

    func level(_ v: Double?) -> Int {   // 0 ممتاز ... 4 ضعيف، -1 ما فيه قيمة
        guard let v else { return -1 }
        for (i, l) in limits.enumerated() where v >= l { return i }
        return 4
    }

    static let labels = ["ممتاز", "جيد جداً", "جيد", "متوسط", "ضعيف"]
    static let colors: [Color] = [
        Color(red: 0.00, green: 0.90, blue: 0.46),   // أخضر فاقع
        Color(red: 0.46, green: 1.00, blue: 0.01),   // ليموني
        Color(red: 1.00, green: 0.84, blue: 0.00),   // أصفر
        Color(red: 1.00, green: 0.57, blue: 0.00),   // برتقالي
        Color(red: 1.00, green: 0.09, blue: 0.27),   // أحمر
    ]

    /// نص مدى كل مستوى، مثل "≥ -80" أو "-90 إلى -80" أو "< -110"
    func range(_ i: Int) -> String {
        func n(_ d: Double) -> String { d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d) }
        switch i {
        case 0: return "≥ \(n(limits[0]))"
        case 4: return "< \(n(limits[3]))"
        default: return "\(n(limits[i])) → \(n(limits[i - 1]))"
        }
    }

    /// نسبة امتلاء الدائرة (0...1) بشكل متدرّج داخل المستويات
    func fraction(_ v: Double?) -> Double {
        guard let v else { return 0 }
        let span = limits[0] - limits[3]
        let lo = limits[3] - span * 0.35, hi = limits[0] + span * 0.15
        return max(0.03, min(1, (v - lo) / (hi - lo)))
    }
}
