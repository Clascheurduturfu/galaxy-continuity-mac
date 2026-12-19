import XCTest
import Security
@testable import ContinuityCore

final class EnrollmentTests: XCTestCase {
    func testCertificateRequiresOwnIdentityAndCurrentAccountKey() throws {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let object: [String: Any] = ["userFingerprint": String(repeating: "01", count: 32), "revision": 9,
            "thisDevice": ["btAddress": "01:02:03:04:05:06"],
            "userAesKeys": [["aes256Key": Data(repeating: 7, count: 32).base64EncodedString(), "expireTime": now+60000]],
            "devices": [["btAddress": "01:02:03:04:05:06", "deviceName": "Synthetic Mac"], ["btAddress": "11:12:13:14:15:16", "deviceName": "Synthetic phone", "deviceType": "phone"]]]
        let value = try JSONDecoder().decode(ContinuityCertificateBundle.self, from: JSONSerialization.data(withJSONObject: object))
        let profile = try value.profile(expectedAddress: "01:02:03:04:05:06", now: now)
        XCTAssertFalse(profile.borrowedIdentity); XCTAssertEqual(profile.peers.count, 1)
        XCTAssertEqual(profile.accountFingerprint, Data(repeating: 1, count: 32))
        XCTAssertThrowsError(try value.profile(expectedAddress: "21:22:23:24:25:26", now: now))
        XCTAssertThrowsError(try value.profile(expectedAddress: "01:02:03:04:05:06", now: now+120000))
    }
    func testGeneratedCSRHasValidRSAProofOfPossession() throws {
        let result = try ContinuityCSR.make(deviceID: "synthetic-registration")
        // Independent DER reader retains complete signed elements. Verify with
        // Security.framework, rather than just comparing our encoder's output.
        func element(_ bytes: Data, at cursor: inout Int) throws -> (UInt8, Data, Data) {
            let start = cursor
            guard cursor+2 <= bytes.count else { throw ContinuityError.message("Truncated fixture.") }
            let tag = bytes[cursor]; cursor += 1; var size = Int(bytes[cursor]); cursor += 1
            if size & 128 != 0 {
                let count = size & 127; size = 0
                guard count > 0, count <= 4, cursor+count <= bytes.count else { throw ContinuityError.message("Invalid fixture length.") }
                for _ in 0..<count { size = size*256+Int(bytes[cursor]); cursor += 1 }
            }
            guard cursor+size <= bytes.count else { throw ContinuityError.message("Invalid fixture boundary.") }
            let body = bytes.subdata(in: cursor..<cursor+size); cursor += size
            return (tag, body, bytes.subdata(in: start..<cursor))
        }
        var offset = 0; let outer = try element(result.request, at: &offset)
        XCTAssertEqual(outer.0, 0x30); XCTAssertEqual(offset, result.request.count)
        offset = 0; let info = try element(outer.1, at: &offset); _ = try element(outer.1, at: &offset)
        let signature = try element(outer.1, at: &offset)
        XCTAssertEqual(signature.0, 3); XCTAssertEqual(signature.1.first, 0)
        var error: Unmanaged<CFError>?
        let key = try XCTUnwrap(SecKeyCreateWithData(result.privateKey as CFData, [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPrivate] as CFDictionary, &error))
        let publicKey = try XCTUnwrap(SecKeyCopyPublicKey(key))
        XCTAssertTrue(SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256, info.2 as CFData, Data(signature.1.dropFirst()) as CFData, &error))
        var corrupted = info.2; corrupted[corrupted.startIndex+5] ^= 1
        XCTAssertFalse(SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256, corrupted as CFData, Data(signature.1.dropFirst()) as CFData, &error))
        XCTAssertThrowsError(try ContinuityCSR.make(deviceID: ""))
    }
    func testMalformedBrowserCallbacksFailClosed() {
        XCTAssertThrowsError(try ContinuityAuthCrypto.callback("123", key: "synthetic"))
        XCTAssertThrowsError(try ContinuityAuthCrypto.callback("zz", key: "synthetic"))
        XCTAssertThrowsError(try ContinuityAuthCrypto.callback(String(repeating: "00", count: 20000), key: "synthetic"))
    }
    func testProfileExpiryValidationAndMessages() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let peer = ContinuityProfile.Peer(address: "11:12:13:14:15:16", name: "Synthetic phone", deviceType: "phone")
        let nativeExpired = ContinuityProfile(
            accountKey: Data(repeating: 7, count: 32),
            localBluetoothAddress: "01:02:03:04:05:06",
            peers: [peer],
            expiresAt: nowMs - 1000,
            borrowedIdentity: false
        )
        XCTAssertTrue(nativeExpired.isExpired(at: now))
        XCTAssertNoThrow(try nativeExpired.validateStructure())
        XCTAssertThrowsError(try nativeExpired.validate(at: now)) { error in
            XCTAssertEqual(error.localizedDescription, ContinuityProfile.expiryErrorMessageNative)
            XCTAssertFalse(error.localizedDescription.contains("Export a fresh profile from Galaxy Connect"))
        }

        let importedExpired = ContinuityProfile(
            accountKey: Data(repeating: 7, count: 32),
            localBluetoothAddress: "01:02:03:04:05:06",
            peers: [peer],
            expiresAt: nowMs - 1000,
            borrowedIdentity: true
        )
        XCTAssertThrowsError(try importedExpired.validate(at: now)) { error in
            XCTAssertEqual(error.localizedDescription, ContinuityProfile.expiryErrorMessageImported)
        }

        let malformed = ContinuityProfile(
            accountKey: Data(repeating: 7, count: 16),
            localBluetoothAddress: "01:02:03:04:05:06",
            peers: [peer],
            expiresAt: nowMs + 60_000,
            borrowedIdentity: false
        )
        XCTAssertThrowsError(try malformed.validateStructure()) { error in
            XCTAssertEqual(error.localizedDescription, ContinuityProfile.invalidErrorMessage)
        }

        let encodedExpired = try JSONEncoder().encode(nativeExpired)
        if case .expired(let decoded) = try ProfileStore.decodeState(encodedExpired, at: now) {
            XCTAssertEqual(decoded.expiresAt, nativeExpired.expiresAt)
        } else {
            XCTFail("Expected .expired state for expired profile data")
        }
        if case .missing = try ProfileStore.decodeState(nil, at: now) {
        } else {
            XCTFail("Expected .missing state for nil data")
        }
    }
    func testProfileRefreshPolicySchedulesAndAvoidsSpinLoop() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let peer = ContinuityProfile.Peer(address: "11:12:13:14:15:16", name: "Synthetic phone", deviceType: "phone")
        func makeProfile(deltaSeconds: TimeInterval, borrowed: Bool = false) -> ContinuityProfile {
            ContinuityProfile(
                accountKey: Data(repeating: 3, count: 32),
                localBluetoothAddress: "01:02:03:04:05:06",
                peers: [peer],
                expiresAt: nowMs + Int64(deltaSeconds * 1000),
                borrowedIdentity: borrowed
            )
        }

        // Disabled when signed out or blocked on master token expiry.
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: makeProfile(deltaSeconds: -10), hasNativeSignIn: false, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .none
        )
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: makeProfile(deltaSeconds: -10), hasNativeSignIn: true, authBlocked: true, lastProactiveAttemptExpiresAt: nil, now: now),
            .none
        )
        // Missing profile with native sign-in recovers immediately.
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: nil, hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .refreshNow
        )
        // Imported Windows profiles are never overwritten automatically.
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: makeProfile(deltaSeconds: -10, borrowed: true), hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .none
        )
        // Expired native profile refreshes immediately.
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: makeProfile(deltaSeconds: 0), hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .refreshNow
        )
        // Valid profile far from expiry schedules proactive refresh at lead time.
        let far = makeProfile(deltaSeconds: 7200)
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: far, hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .schedule(after: 7200 - ContinuityProfileRefreshPolicy.proactiveLeadTime, proactive: true)
        )
        // Within lead time and not yet proactively attempted -> refreshes now.
        let soon = makeProfile(deltaSeconds: 120)
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: soon, hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: nil, now: now),
            .refreshNow
        )
        // Already attempted proactive refresh for this exact key -> waits until post-expiry margin (no spin loop).
        XCTAssertEqual(
            ContinuityProfileRefreshPolicy.nextAction(for: soon, hasNativeSignIn: true, authBlocked: false, lastProactiveAttemptExpiresAt: soon.expiresAt, now: now),
            .schedule(after: 120 + ContinuityProfileRefreshPolicy.postExpiryMargin, proactive: false)
        )
        // Bounded retry backoff schedule.
        XCTAssertEqual(ContinuityProfileRefreshPolicy.retryDelay(forAttempt: 0), 5)
        XCTAssertEqual(ContinuityProfileRefreshPolicy.retryDelay(forAttempt: 3), 60)
        XCTAssertEqual(ContinuityProfileRefreshPolicy.retryDelay(forAttempt: 99), 300)
        XCTAssertTrue(ContinuityAuthFailure.masterTokenExpired.localizedDescription.contains("Sign In Again"))
    }
}
