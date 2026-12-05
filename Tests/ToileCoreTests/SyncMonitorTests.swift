import XCTest
import CloudKit
import CoreData
@testable import ToileCore

/// The point of these is the wording: when sync is off, the app has to say
/// something the person can act on, not "an error occurred".
final class SyncMonitorTests: XCTestCase {

    func testAnAvailableAccountIsNotAProblem() {
        XCTAssertNil(SyncMonitor.message(for: .available))
    }

    func testEveryUnavailableAccountSaysWhy() {
        for status in [CKAccountStatus.noAccount, .restricted, .couldNotDetermine, .temporarilyUnavailable] {
            let message = SyncMonitor.message(for: status)
            XCTAssertNotNil(message, "\(status) must say something")
            XCTAssertFalse(message?.isEmpty ?? true)
        }
    }

    func testNotSignedInTellsYouWhereToGo() {
        let message = SyncMonitor.message(for: .noAccount) ?? ""
        XCTAssertTrue(message.contains("Settings"), message)
        XCTAssertTrue(message.lowercased().contains("sign in"), message)
    }

    func testTheStageSaysWhichDirectionFailed() {
        let error = CKError(.networkFailure)
        let importing = SyncMonitor.message(for: error, during: .import)
        let exporting = SyncMonitor.message(for: error, during: .export)
        XCTAssertTrue(importing.contains("not arriving"), importing)
        XCTAssertTrue(exporting.contains("not reaching"), exporting)
        XCTAssertNotEqual(importing, exporting)
    }

    func testTheCommonFailuresAreNamedPlainly() {
        let cases: [(CKError.Code, String)] = [
            (.notAuthenticated, "not signed into iCloud"),
            (.quotaExceeded, "full"),
            (.networkUnavailable, "no connection"),
            (.permissionFailure, "switched off for Toile")
        ]
        for (code, expected) in cases {
            let message = SyncMonitor.message(for: CKError(code), during: .setup)
            XCTAssertTrue(message.contains(expected), "\(code): \(message)")
        }
    }

    func testLocalOnlyFilesSayWhereToTurnITOn() {
        // Fresh state is not reachable on the shared instance, so this checks the
        // wording a person would be shown.
        SyncMonitor.shared.reportFilesAreLocalOnly()
        let message = SyncMonitor.shared.problem ?? ""
        XCTAssertFalse(message.isEmpty)
        XCTAssertTrue(message.contains("iCloud Drive"), message)
    }

    func testAnUnknownErrorStillSaysTheStageAndTheReason() {
        let odd = NSError(domain: "Test", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "something odd"])
        let message = SyncMonitor.message(for: odd, during: .setup)
        XCTAssertTrue(message.contains("could not start"), message)
        XCTAssertTrue(message.contains("something odd"), message)
    }
}
