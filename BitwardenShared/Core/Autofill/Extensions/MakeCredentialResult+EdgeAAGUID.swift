import BitwardenSdk
import Foundation

// MARK: - MakeCredentialResult

/// Edge IT: sites name a new passkey by the authenticator's provider ID (AAGUID), and the SDK has the
/// upstream one compiled in.
///
extension BitwardenSdk.MakeCredentialResult {
    // MARK: Private Type Properties

    /// The provider ID compiled into the SDK, d548826e-79b4-db40-a3d8-11116f7e8349.
    private static let sdkAAGUID: [UInt8] = [
        0xD5, 0x48, 0x82, 0x6E, 0x79, 0xB4, 0xDB, 0x40, 0xA3, 0xD8, 0x11, 0x11, 0x6F, 0x7E, 0x83, 0x49,
    ]

    /// Edge IT Vault's own provider ID, 07ede726-39a8-4708-8f6a-35631c3c697d. Never change it: every
    /// Edge IT Vault app uses this value.
    private static let edgeAAGUID: [UInt8] = [
        0x07, 0xED, 0xE7, 0x26, 0x39, 0xA8, 0x47, 0x08, 0x8F, 0x6A, 0x35, 0x63, 0x1C, 0x3C, 0x69, 0x7D,
    ]

    /// Where the AAGUID starts in the authenticator data: after the RP ID hash (32 bytes), the flags (1)
    /// and the signature counter (4).
    private static let aaguidOffset = 37

    /// How an attestation object without a signature starts: a CBOR map of 3 with "fmt": "none" and an
    /// empty "attStmt", followed by the "authData" key.
    private static let unsignedAttestationPrefix: [UInt8] = [0xA3, 0x63] + Array("fmt".utf8)
        + [0x64] + Array("none".utf8)
        + [0x67] + Array("attStmt".utf8)
        + [0xA0, 0x68] + Array("authData".utf8)

    // MARK: Properties

    /// The attestation object with the SDK's AAGUID replaced by Edge IT Vault's. The SDK doesn't sign
    /// it ("none" attestation), so the swap is safe. If anything isn't laid out as expected, it's
    /// returned unchanged so the passkey still works.
    var edgeAttestationObject: Data {
        var object = [UInt8](attestationObject)
        let authData = [UInt8](authenticatorData)
        let authDataStart = object.count - authData.count
        let aaguidRange = Self.aaguidOffset ..< Self.aaguidOffset + Self.sdkAAGUID.count

        guard authData.count >= aaguidRange.upperBound,
              Array(authData[aaguidRange]) == Self.sdkAAGUID,
              authDataStart > Self.unsignedAttestationPrefix.count,
              object.starts(with: Self.unsignedAttestationPrefix),
              Array(object[authDataStart...]) == authData
        else {
            return attestationObject
        }

        object.replaceSubrange(
            authDataStart + aaguidRange.lowerBound ..< authDataStart + aaguidRange.upperBound,
            with: Self.edgeAAGUID,
        )
        return Data(object)
    }
}
