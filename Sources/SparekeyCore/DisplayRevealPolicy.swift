import Foundation

public enum DisplayRevealPolicy {
    /// Recover only from a verified layout that is still hiding the account. A layout that has not verified yet
    /// (for example loginwindow still re-raising the lock UI after wake) keeps polling instead of sleeping the display again.
    public static func shouldRecover(elapsed: TimeInterval, state: LoginPolicy.Preparation,
                                     sawOwnLabel: Bool, attempted: Bool, sawVerifiedLayout: Bool) -> Bool {
        elapsed >= 1.5 && sawVerifiedLayout && state == .waitingForAccount && !sawOwnLabel && !attempted
    }

    /// After a wake, loginwindow hides the password field while it re-raises the lock UI and then shows it again by
    /// itself. A Return that lands after that self-reveal is taken as an empty password submission: macOS records a
    /// failed login and ignores the real submission that follows. Only a collapsed layout that has outlasted that
    /// transition is really waiting for a key.
    public static let collapsedSettle: TimeInterval = 1.5
    public static func shouldSendReturn(collapsedFor: TimeInterval, alreadySent: Bool) -> Bool {
        !alreadySent && collapsedFor >= collapsedSettle
    }
}
