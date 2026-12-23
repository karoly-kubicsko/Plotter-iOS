import UIKit

/// iOS 26 lets a swipe from anywhere in the content go back to the previous screen. On the
/// graphs that swipe is a drag (pan the 2D graph, rotate the 3D one), and a drag to the right
/// would leave the graph for the function list on an iPhone. While a graph is on screen this
/// switches that gesture off; the swipe from the screen's left edge and the back button still
/// go back.
@MainActor
final class BackSwipeSuppressor {
    private var suppressed: UIGestureRecognizer?
    /// The graphs on screen that hold a gesture off: two for a moment, when one graph fades into the
    /// other. The gesture comes back once the last of them has left.
    private static let holders = NSCountedSet()

    /// Call when the view enters a window, and again after layout (the navigation controller
    /// may not be in place yet the first time).
    func suppress(from view: UIView) {
        guard suppressed == nil, view.window != nil,
              let gesture = Self.navigationController(of: view)?.interactiveContentPopGestureRecognizer
        else { return }
        gesture.isEnabled = false
        Self.holders.add(gesture)
        suppressed = gesture
    }

    /// Call when the view leaves the window.
    func restore() {
        guard let gesture = suppressed else { return }
        suppressed = nil
        Self.holders.remove(gesture)
        if !Self.holders.contains(gesture) { gesture.isEnabled = true }
    }

    private static func navigationController(of view: UIView) -> UINavigationController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let controller = current as? UIViewController, let navigation = controller.navigationController {
                return navigation
            }
            responder = current.next
        }
        return nil
    }
}
