import SwiftUI

/// Left (or trailing, in RTL) screen-edge pan that drives the history drawer.
///
/// Sized to the edge strip only — a full-screen representable that returns nil
/// from hitTest still eats SwiftUI taps underneath. Keep the view narrow so
/// chat chrome stays tappable, and always settle on cancel/fail so progress
/// cannot stick mid-open with an invisible dismiss overlay.
#if os(iOS)
import UIKit

struct LeadingEdgePanGesture: UIViewRepresentable {
    var onChanged: (CGFloat) -> Void
    var onEnded: (CGFloat, CGFloat) -> Void
    var isRightToLeft: Bool = false

    func makeUIView(context: Context) -> UIView {
        let view = EdgePanHostView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        view.onDismantle = { [weak coordinator = context.coordinator] in
            coordinator?.finishIfNeeded()
        }
        let recognizer = UIScreenEdgePanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handle(_:))
        )
        recognizer.edges = isRightToLeft ? .right : .left
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        view.addGestureRecognizer(recognizer)
        context.coordinator.hostView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
        context.coordinator.isRightToLeft = isRightToLeft
        if let host = uiView as? EdgePanHostView {
            host.onDismantle = { [weak coordinator = context.coordinator] in
                coordinator?.finishIfNeeded()
            }
        }
        if let recognizer = uiView.gestureRecognizers?
            .compactMap({ $0 as? UIScreenEdgePanGestureRecognizer }).first {
            recognizer.edges = isRightToLeft ? .right : .left
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.finishIfNeeded()
        if let host = uiView as? EdgePanHostView {
            host.onDismantle = nil
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onChanged: onChanged, onEnded: onEnded, isRightToLeft: isRightToLeft)
    }
}

private final class EdgePanHostView: UIView {
    var onDismantle: (() -> Void)?
    deinit { onDismantle?() }
}

private extension UIGestureRecognizer {
    var translation: CGPoint {
        (self as? UIScreenEdgePanGestureRecognizer).map { $0.translation(in: $0.view) } ?? .zero
    }
    var velocity: CGPoint {
        (self as? UIScreenEdgePanGestureRecognizer).map { $0.velocity(in: $0.view) } ?? .zero
    }
}

#else
import AppKit

struct LeadingEdgePanGesture: NSViewRepresentable {
    var onChanged: (CGFloat) -> Void
    var onEnded: (CGFloat, CGFloat) -> Void
    var isRightToLeft: Bool = false

    func makeNSView(context: Context) -> NSView {
        let view = EdgePanHostView()
        view.onDismantle = { [weak coordinator = context.coordinator] in
            coordinator?.finishIfNeeded()
        }
        let recognizer = NSPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handle(_:))
        )
        view.addGestureRecognizer(recognizer)
        context.coordinator.hostView = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
        context.coordinator.isRightToLeft = isRightToLeft
        if let host = nsView as? EdgePanHostView {
            host.onDismantle = { [weak coordinator = context.coordinator] in
                coordinator?.finishIfNeeded()
            }
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.finishIfNeeded()
        if let host = nsView as? EdgePanHostView {
            host.onDismantle = nil
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onChanged: onChanged, onEnded: onEnded, isRightToLeft: isRightToLeft)
    }
}

private final class EdgePanHostView: NSView {
    var onDismantle: (() -> Void)?
    deinit { onDismantle?() }
}

private extension NSPanGestureRecognizer {
    var translation: CGPoint { translation(in: view) }
    var velocity: CGPoint { velocity(in: view) }
}
#endif

extension LeadingEdgePanGesture {
    final class Coordinator: NSObject {
        var onChanged: (CGFloat) -> Void
        var onEnded: (CGFloat, CGFloat) -> Void
        var isRightToLeft: Bool
        weak var hostView: AnyObject?
        private var isTracking = false
        private var lastTranslation: CGFloat = 0
        private var lastVelocity: CGFloat = 0

        init(onChanged: @escaping (CGFloat) -> Void,
             onEnded: @escaping (CGFloat, CGFloat) -> Void,
             isRightToLeft: Bool) {
            self.onChanged = onChanged
            self.onEnded = onEnded
            self.isRightToLeft = isRightToLeft
        }

        @objc func handle(_ gesture: AnyObject) {
            let t = translation(of: gesture)
            let v = velocity(of: gesture)
            // Normalize so positive = opening toward the center (LTR: +x, RTL: -x becomes +).
            let tx = isRightToLeft ? -t.x : t.x
            let vx = isRightToLeft ? -v.x : v.x
            switch state(of: gesture) {
            case .began, .changed:
                isTracking = true
                lastTranslation = tx
                lastVelocity = vx
                onChanged(tx)
            case .ended, .cancelled, .failed:
                isTracking = false
                lastTranslation = tx
                lastVelocity = vx
                onEnded(tx, vx)
            default:
                break
            }
        }

        /// If SwiftUI tears the representable down mid-gesture, the gesture
        /// recognizer may never deliver `.cancelled`. Force an end so the drawer
        /// cannot stick open.
        func finishIfNeeded() {
            guard isTracking else { return }
            isTracking = false
            onEnded(lastTranslation, lastVelocity)
        }

        private func state(of gesture: AnyObject) -> PanPhase {
            #if os(iOS)
            PanPhase(rawValue: (gesture as! UIGestureRecognizer).state.rawValue) ?? .possible
            #else
            PanPhase(rawValue: (gesture as! NSPanGestureRecognizer).state.rawValue) ?? .possible
            #endif
        }

        private func translation(of gesture: AnyObject) -> CGPoint {
            #if os(iOS)
            let g = gesture as! UIScreenEdgePanGestureRecognizer
            return g.translation(in: g.view)
            #else
            let g = gesture as! NSPanGestureRecognizer
            return g.translation(in: g.view)
            #endif
        }

        private func velocity(of gesture: AnyObject) -> CGPoint {
            #if os(iOS)
            let g = gesture as! UIScreenEdgePanGestureRecognizer
            return g.velocity(in: g.view)
            #else
            let g = gesture as! NSPanGestureRecognizer
            return g.velocity(in: g.view)
            #endif
        }
    }
}

fileprivate enum PanPhase: Int {
    case possible = 0, began = 1, changed = 2, ended = 3, cancelled = 4, failed = 5
}
