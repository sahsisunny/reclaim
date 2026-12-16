import Foundation

/// Constants shared between `MacOSPrivilegedHelperClient` and the `ReclaimHelper` LaunchDaemon.
public enum SiftHelperConstants {
    public static let machServiceName = "com.sunnysahsi.reclaim.helper"
    public static let launchDaemonPlistName = "com.sunnysahsi.reclaim.helper.plist"
    public static let appBundleIdentifier = "com.sunnysahsi.reclaim"
}

/// XPC interface exposed by the privileged `ReclaimHelper` LaunchDaemon.
@objc(SiftHelperXPCProtocol)
public protocol SiftHelperXPCProtocol {
    func getVersion(reply: @escaping @Sendable (String?) -> Void)
    func deleteProtectedItem(atPath path: String, reply: @escaping @Sendable (Bool, String?) -> Void)
    func deleteLocalSnapshot(named name: String, mountPath: String, reply: @escaping @Sendable (Bool, String?) -> Void)
}
