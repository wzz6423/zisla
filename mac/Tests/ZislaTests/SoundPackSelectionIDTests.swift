import Foundation
import Testing

@testable import KeyboardKit

struct SoundPackSelectionIDTests {
    @Test
    func customPackIDParsesOnlyValidCustomSelectionIDs() {
        let id = UUID(uuidString: "7B4A7E5A-2F61-4FAE-8F68-44B5B1D2C6E0")!
        let selectionID = SoundPackDescriptor(
            origin: .custom(packID: id),
            name: "Test",
            family: "DIY",
            tone: "Test tone"
        ).id

        #expect(SoundPackSelectionID.customPackID(from: selectionID) == id)
        #expect(SoundPackSelectionID.customPackID(from: "custom:\(id.uuidString)") == id)
        #expect(SoundPackSelectionID.customPackID(from: "bundled-pack:\(id.uuidString)") == nil)
        #expect(SoundPackSelectionID.customPackID(from: "") == nil)
        #expect(SoundPackSelectionID.customPackID(from: "custom:not-a-uuid") == nil)
        #expect(SoundPackSelectionID.customPackID(from: "custom:") == nil)
        #expect(SoundPackSelectionID.customPackID(from: "custom:\(id.uuidString):extra") == nil)
        #expect(SoundPackSelectionID.customPackID(from: "custom:音色") == nil)
    }
}
