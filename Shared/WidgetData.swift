import Foundation

/// البيانات اللي يشاركها التطبيق مع الويدجت (عن طريق App Group)
struct WidgetData: Codable {
    var date: Date
    var rsrp: Double?
    var sinr: Double?
    var nrrsrp: Double?
    var nrsinr: Double?
    var band: String?
    var nr: Bool
    var down: Double?    // Mbps
    var up: Double?      // Mbps
    var connected: Bool
    var op: String?
    var pro: Bool? = true

    static let group = "group.com.spice29.aburemasrouter"
    static let key = "widgetData"

    static func load() -> WidgetData? {
        guard let d = UserDefaults(suiteName: group)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: d)
    }

    func save() {
        guard let ud = UserDefaults(suiteName: Self.group), let d = try? JSONEncoder().encode(self) else { return }
        ud.set(d, forKey: Self.key)
    }

    /// مستوى 0 (ممتاز) إلى 4 (ضعيف)، و-1 بدون قراءة
    static func level(_ v: Double?, _ limits: [Double]) -> Int {
        guard let v else { return -1 }
        for (i, l) in limits.enumerated() where v >= l { return i }
        return 4
    }
    static let rsrpLimits: [Double] = [-80, -90, -100, -110]
    static let sinrLimits: [Double] = [20, 13, 5, 0]
    static let labels = ["ممتاز", "جيد جداً", "جيد", "متوسط", "ضعيف"]
}
