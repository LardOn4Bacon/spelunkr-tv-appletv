import Foundation

/// Direct archive.org download URLs. The player should request this URL and follow the redirect;
/// data-node hosts change, so the redirected host is not something to store.
public enum ArchiveMedia {
    public static func downloadURL(archiveID: String, file: String) -> URL {
        let urlString = "https://archive.org/download/\(percentEncodePathSegment(archiveID))/\(percentEncodePathSegment(file))"
        guard let url = URL(string: urlString) else {
            preconditionFailure("Could not build an archive.org URL for \(archiveID) / \(file)")
        }
        return url
    }

    /// Percent-encode one path segment. Spaces, `&`, `[`, and `]` are encoded; unreserved characters are not.
    public static func percentEncodePathSegment(_ raw: String) -> String {
        var encoded = ""
        encoded.reserveCapacity(raw.utf8.count)
        for byte in raw.utf8 {
            if isUnreserved(byte) {
                encoded.append(Character(UnicodeScalar(byte)))
            } else {
                encoded.append(String(format: "%%%02X", byte))
            }
        }
        return encoded
    }

    private static func isUnreserved(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x41...0x5A, 0x61...0x7A, 0x30...0x39:
            return true
        case 0x2D, 0x2E, 0x5F, 0x7E: // - . _ ~
            return true
        default:
            return false
        }
    }
}
