import Foundation
import CloudKit
import CoreData
import os

/// Watches whether iCloud is actually carrying the library between devices, and
/// says plainly when it is not.
///
/// This exists because of a gap that hid a real fault for a long time. A store is
/// handed to CloudKit with `cloudKitDatabase: .automatic`, and building that store
/// throws only when the *schema* is wrong. Everything that actually goes wrong in
/// use — no Apple Account on the device, iCloud switched off for Toile, storage
/// full, no network — does not throw at all. The store opens, mirroring fails
/// quietly in the background, and the app happily reports no problem while nothing
/// syncs. So the container succeeding says almost nothing, and the two things worth
/// watching are the account and the mirroring events.
public final class SyncMonitor: @unchecked Sendable {

    public static let shared = SyncMonitor()

    private let log = Logger(subsystem: "com.tatul.toile", category: "sync")
    private let lock = NSLock()
    private var observer: NSObjectProtocol?
    private var stored: String?

    /// Why the library is not syncing, in words meant for the person using the app.
    /// Nil means nothing is known to be wrong — which is not the same as proof that
    /// a change has reached another device.
    public var problem: String? {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    /// Called whenever `problem` changes, on the main queue, so a view can redraw.
    public var onChange: (@Sendable (String?) -> Void)?

    private init() {}

    private func set(_ message: String?) {
        lock.lock()
        let changed = stored != message
        stored = message
        lock.unlock()
        guard changed else { return }
        if let message { log.error("iCloud: \(message, privacy: .public)") }
        else { log.notice("iCloud: syncing") }
        let handler = onChange
        DispatchQueue.main.async { handler?(message) }
    }

    /// Starts watching. Safe to call once at launch.
    ///
    /// - Parameter containerIdentifier: the iCloud container the store uses, so the
    ///   account check asks about the same one rather than a default.
    public func start(containerIdentifier: String) {
        observer = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil, queue: .main) { [weak self] note in
                self?.handle(note)
            }
        checkAccount(containerIdentifier: containerIdentifier)
    }

    /// Asks iCloud whether this device has an account that can sync at all. This is
    /// the one that catches the ordinary causes: a device never signed in, or signed
    /// into a different Apple Account than the other devices.
    public func checkAccount(containerIdentifier: String) {
        CKContainer(identifier: containerIdentifier).accountStatus { [weak self] status, error in
            guard let self else { return }
            if let error {
                self.set("iCloud could not be reached: \(error.localizedDescription)")
                return
            }
            self.set(SyncMonitor.message(for: status))
        }
    }

    private func handle(_ note: Notification) {
        let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
        guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event else { return }
        // Only finished events say anything; one still running is not yet news.
        guard event.endDate != nil else { return }
        if let error = event.error {
            set(SyncMonitor.message(for: error, during: event.type))
        } else if event.succeeded {
            // A clean setup or import means the account and schema are both fine.
            set(nil)
        }
    }

    /// Says that imported files are being kept on this device only.
    ///
    /// `LibraryStore` keeps working when iCloud Drive is unavailable by writing to
    /// a local folder instead. That is the right call — losing the app is worse
    /// than losing sync — but in silence it looks exactly like a sync bug, so it is
    /// said out loud. It does not overwrite a CloudKit message already standing,
    /// since that one names the same underlying cause and is more specific.
    public func reportFilesAreLocalOnly() {
        lock.lock()
        let alreadyKnown = stored != nil
        lock.unlock()
        guard !alreadyKnown else { return }
        set("Files imported on this device are staying here: iCloud Drive is not available. Sign in and turn iCloud Drive on for Toile.")
    }

    // MARK: - the words

    /// What an account status means for someone trying to use the app.
    public static func message(for status: CKAccountStatus) -> String? {
        switch status {
        case .available:
            return nil
        case .noAccount:
            return "This device is not signed into an Apple Account. Open Settings, sign in, and turn iCloud Drive on."
        case .restricted:
            return "iCloud is restricted on this device, so the library cannot sync."
        case .couldNotDetermine:
            return "iCloud did not answer. Check the network, then reopen Toile."
        case .temporarilyUnavailable:
            return "iCloud is temporarily unavailable. It should resume on its own."
        @unknown default:
            return "iCloud is unavailable on this device."
        }
    }

    /// What a mirroring failure means, in the same plain terms. The event type
    /// matters: a failed import is "nothing is arriving", a failed export is
    /// "nothing is leaving", and those are different problems to the person.
    public static func message(for error: Error,
                               during type: NSPersistentCloudKitContainer.EventType) -> String {
        let stage: String
        switch type {
        case .setup:  stage = "iCloud could not start"
        case .import: stage = "Changes from your other devices are not arriving"
        case .export: stage = "Changes made here are not reaching your other devices"
        @unknown default: stage = "iCloud sync failed"
        }

        guard let ck = error as? CKError else { return "\(stage): \(error.localizedDescription)" }
        switch ck.code {
        case .notAuthenticated:
            return "\(stage): this device is not signed into iCloud."
        case .quotaExceeded:
            return "\(stage): the iCloud storage for this account is full."
        case .networkUnavailable, .networkFailure:
            return "\(stage): no connection to iCloud."
        case .managedAccountRestricted:
            return "\(stage): this Apple Account does not allow iCloud."
        case .permissionFailure:
            return "\(stage): iCloud is switched off for Toile in Settings."
        default:
            return "\(stage): \(ck.localizedDescription)"
        }
    }
}
