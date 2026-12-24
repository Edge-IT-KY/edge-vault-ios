import BitwardenSdk
import XCTest

@testable import BitwardenShared

class MakeCredentialResultEdgeAAGUIDTests: BitwardenTestCase {
    // MARK: Properties

    let edgeAAGUID = "07ede72639a847088f6a35631c3c697d"
    let sdkAAGUID = "d548826e79b4db40a3d811116f7e8349"

    // MARK: Tests

    /// `edgeAttestationObject` replaces the SDK's AAGUID with Edge IT Vault's and changes nothing else.
    func test_edgeAttestationObject_replacesSdkAAGUID() {
        let authData = makeAuthData(aaguid: sdkAAGUID)
        let subject = result(authData: authData, attestationObject: unsignedPrefix + authData)

        XCTAssertEqual(subject.edgeAttestationObject, unsignedPrefix + makeAuthData(aaguid: edgeAAGUID))
    }

    /// `edgeAttestationObject` leaves another AAGUID alone.
    func test_edgeAttestationObject_otherAAGUID() {
        let authData = makeAuthData(aaguid: String(repeating: "00", count: 16))
        let subject = result(authData: authData, attestationObject: unsignedPrefix + authData)

        XCTAssertEqual(subject.edgeAttestationObject, unsignedPrefix + authData)
    }

    /// `edgeAttestationObject` leaves an attestation that might be signed alone.
    func test_edgeAttestationObject_unexpectedLayout() {
        let authData = makeAuthData(aaguid: sdkAAGUID)
        let attestationObject = Data(repeating: 0x33, count: unsignedPrefix.count) + authData
        let subject = result(authData: authData, attestationObject: attestationObject)

        XCTAssertEqual(subject.edgeAttestationObject, attestationObject)
    }

    /// `edgeAttestationObject` handles data that is too short to hold an AAGUID.
    func test_edgeAttestationObject_tooShort() {
        let subject = result(authData: Data(count: 37), attestationObject: Data(count: 64))

        XCTAssertEqual(subject.edgeAttestationObject, Data(count: 64))
    }

    // MARK: Private

    /// The start of a "none" attestation object, up to and including the "authData" key and length.
    private var unsignedPrefix: Data {
        hex("a363666d74646e6f6e656761747453746d74a068617574684461746158" + "94")
    }

    /// Authenticator data: RP ID hash, flags, counter, AAGUID and 95 bytes of credential data.
    private func makeAuthData(aaguid: String) -> Data {
        hex(String(repeating: "11", count: 32) + "5d00000000" + aaguid + String(repeating: "22", count: 95))
    }

    private func hex(_ string: String) -> Data {
        let characters = Array(string)
        return Data(stride(from: 0, to: characters.count, by: 2).map { index in
            UInt8(String(characters[index ... index + 1]), radix: 16)!
        })
    }

    private func result(authData: Data, attestationObject: Data) -> MakeCredentialResult {
        .fixture(authenticatorData: authData, attestationObject: attestationObject)
    }
}
