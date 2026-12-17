import UIKit

// Why: the models observing this live as long as the app, so the observer is never removed;
// callers capture themselves weakly. UIKit posts this notification on the main thread (at
// local midnight among others), so the action runs on the main actor.
@MainActor
func onSignificantTimeChange(in center: NotificationCenter, _ action: @escaping @MainActor () -> Void) {
    _ = center.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: nil) { _ in
        MainActor.assumeIsolated(action)
    }
}
