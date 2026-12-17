import SwiftUI

/// 米纸用于牌谱，深色漆面与暖铜用于对局。
enum MahjongPalette {
    static let paper = Color(red: 0.965, green: 0.950, blue: 0.908)
    static let paperShade = Color(red: 0.927, green: 0.909, blue: 0.856)
    static let rule = Color(red: 0.785, green: 0.775, blue: 0.724)
    static let ink = Color(red: 0.105, green: 0.165, blue: 0.203)
    static let quietInk = Color(red: 0.335, green: 0.365, blue: 0.367)
    static let seal = Color(red: 0.665, green: 0.222, blue: 0.147)
    static let background = Color(red: 0.032, green: 0.084, blue: 0.091)
    static let surface = Color(red: 0.071, green: 0.161, blue: 0.162)
    static let felt = Color(red: 0.104, green: 0.209, blue: 0.280)
    static let feltLight = Color(red: 0.172, green: 0.310, blue: 0.378)
    static let gold = Color(red: 0.912, green: 0.763, blue: 0.499)
    static let goldSoft = Color(red: 0.660, green: 0.546, blue: 0.367)
    static let ivory = Color(red: 0.976, green: 0.947, blue: 0.864)
    static let secondaryText = Color(red: 0.731, green: 0.780, blue: 0.777)
    static let jade = Color(red: 0.538, green: 0.747, blue: 0.659)
    static let coral = Color(red: 0.913, green: 0.552, blue: 0.400)
    static let champagne = Color(red: 0.985, green: 0.880, blue: 0.667)

    static func title(_ size: CGFloat) -> Font { .custom("STSongti-SC-Bold", size: size) }
}
