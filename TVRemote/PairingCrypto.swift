import Foundation
import Security
import CryptoKit

enum ClientIdentity {
    enum LoadError: Error { case missingFile, importFailed(OSStatus) }

    /// The phone's client certificate, bundled as client.p12. The TV remembers this
    /// certificate after pairing, so you only pair once.
    static func load() throws -> SecIdentity {
        guard let url = Bundle.main.url(forResource: "client", withExtension: "p12"),
              let data = try? Data(contentsOf: url) else { throw LoadError.missingFile }
        var items: CFArray?
        let options = [kSecImportExportPassphrase as String: "tvremote"] as CFDictionary
        let status = SecPKCS12Import(data as CFData, options, &items)
        guard status == errSecSuccess,
              let array = items as? [[String: Any]],
              let entry = array.first,
              let identity = entry[kSecImportItemIdentity as String] else {
            throw LoadError.importFailed(status)
        }
        return identity as! SecIdentity
    }

    static func publicKey(of identity: SecIdentity) -> Data? {
        var cert: SecCertificate?
        SecIdentityCopyCertificate(identity, &cert)
        guard let cert, let key = SecCertificateCopyKey(cert) else { return nil }
        return SecKeyCopyExternalRepresentation(key, nil) as Data?
    }
}

enum PairingCrypto {
    /// Splits a PKCS#1 RSAPublicKey (SEQUENCE { INTEGER n, INTEGER e }) into minimal big-endian bytes.
    static func rsaParts(_ der: Data) -> (modulus: Data, exponent: Data)? {
        let b = [UInt8](der)
        var i = 0

        func readLength() -> Int? {
            guard i < b.count else { return nil }
            var len = Int(b[i]); i += 1
            if len & 0x80 != 0 {
                let n = len & 0x7F
                len = 0
                for _ in 0..<n {
                    guard i < b.count else { return nil }
                    len = (len << 8) | Int(b[i]); i += 1
                }
            }
            return len
        }

        func readInteger() -> Data? {
            guard i < b.count, b[i] == 0x02 else { return nil }
            i += 1
            guard let len = readLength(), i + len <= b.count else { return nil }
            var bytes = Array(b[i..<(i + len)])
            i += len
            while bytes.count > 1 && bytes[0] == 0 { bytes.removeFirst() }
            return Data(bytes)
        }

        guard b.first == 0x30 else { return nil }
        i = 1
        guard readLength() != nil,
              let n = readInteger(),
              let e = readInteger() else { return nil }
        return (n, e)
    }

    /// Computes the pairing secret from the 6-character code shown on the TV.
    /// Returns nil if the code doesn't match (the first byte of the hash must equal the first two hex digits).
    static func secret(code: String, clientKey: Data, serverKey: Data) -> Data? {
        let code = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard code.count == 6,
              let codeBytes = Data(hexString: code),
              let client = rsaParts(clientKey),
              let server = rsaParts(serverKey) else { return nil }

        var sha = SHA256()
        sha.update(data: client.modulus)
        sha.update(data: client.exponent)
        sha.update(data: server.modulus)
        sha.update(data: server.exponent)
        sha.update(data: codeBytes.suffix(2))
        let digest = Data(sha.finalize())

        guard digest.first == codeBytes.first else { return nil }
        return digest
    }
}

extension Data {
    init?(hexString: String) {
        let chars = Array(hexString)
        guard chars.count % 2 == 0 else { return nil }
        var bytes = [UInt8]()
        var i = 0
        while i < chars.count {
            guard let byte = UInt8(String(chars[i...i + 1]), radix: 16) else { return nil }
            bytes.append(byte)
            i += 2
        }
        self.init(bytes)
    }
}
