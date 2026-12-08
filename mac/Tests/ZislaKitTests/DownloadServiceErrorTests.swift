import Testing

@testable import ZislaKit

struct DownloadServiceErrorTests {
    @Test
    func processDiagnosticIsAvailableOnlyForProcessFailures() {
        #expect(DownloadServiceError.processFailed(exitCode: 1, diagnostic: "network error").processDiagnostic == "network error")
        #expect(DownloadServiceError.processFailed(exitCode: 1, diagnostic: "").processDiagnostic == "")
        #expect(DownloadServiceError.launchFailed("launch error").processDiagnostic == nil)
    }
}
