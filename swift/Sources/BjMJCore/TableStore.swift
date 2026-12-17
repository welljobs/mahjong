import Foundation

/// 查表仓库：table_N / eye_table_N（万筒条共用），feng 系列（字牌）。
/// 每行一个十进制花色计数 key。N = 分配的癞子张数 0...8。
public final class TableStore {
    public static let shared = TableStore()

    private let normal: [Set<Int>]
    private let eye: [Set<Int>]
    private let feng: [Set<Int>]
    private let fengEye: [Set<Int>]

    private init() {
        var n: [Set<Int>] = []
        var e: [Set<Int>] = []
        var f: [Set<Int>] = []
        var fe: [Set<Int>] = []
        for gui in 0...8 {
            n.append(Self.loadSet("table_\(gui)"))
            e.append(Self.loadSet("eye_table_\(gui)"))
            f.append(Self.loadSet("feng_table_\(gui)"))
            fe.append(Self.loadSet("feng_eye_table_\(gui)"))
        }
        normal = n
        eye = e
        feng = f
        fengEye = fe
    }

    /// key 形如 110020000（9 位十进制），可用 Int 精确表示。
    private static func loadSet(_ name: String) -> Set<Int> {
        guard let url = Bundle.module.url(forResource: name, withExtension: "tbl", subdirectory: "tbl"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        return Set(text.split(separator: "\n").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) })
    }

    /// 兼容旧调用；实际数据在 init 中已加载完成。
    public func load() {}

    public func contains(key: Int, gui: Int, eye: Bool, isFeng: Bool) -> Bool {
        guard (0...8).contains(gui) else { return false }
        if isFeng {
            return eye ? fengEye[gui].contains(key) : feng[gui].contains(key)
        }
        return eye ? self.eye[gui].contains(key) : normal[gui].contains(key)
    }
}
