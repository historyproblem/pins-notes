import Foundation

enum DesktopLayout {
    static func inspector(_ preferred: CGFloat, available: CGFloat) -> CGFloat {
        max(0, min(available - 320, max(280, preferred.rounded())))
    }

    static func emptyListCenter(height: CGFloat, today: Bool) -> CGFloat {
        today ? height / 2 + 1 : height * 0.4 + 6
    }
}
