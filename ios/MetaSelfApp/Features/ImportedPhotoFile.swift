import CoreTransferable
import Foundation
import MetaSelfCore
import UniformTypeIdentifiers

final class ImportedPhotoFile: Transferable {
    let url: URL

    private init(url: URL) {
        self.url = url
    }

    deinit {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let source = received.file
            let resources = try source.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey, .isRegularFileKey])
            guard resources.isRegularFile == true, let size = resources.fileSize,
                  (1...WorkCredential.maxAttachmentBytes).contains(size) else {
                throw WorkCredentialError.invalidSize
            }
            let filename: String
            if source.pathExtension.isEmpty, let suffix = resources.contentType?.preferredFilenameExtension {
                filename = source.lastPathComponent + "." + suffix
            } else {
                filename = source.lastPathComponent
            }
            let manager = FileManager.default
            let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let copy = directory.appendingPathComponent(filename)
            do {
                try manager.copyItem(at: source, to: copy)
                try manager.setAttributes([.posixPermissions: 0o600, .protectionKey: FileProtectionType.complete], ofItemAtPath: copy.path)
                return ImportedPhotoFile(url: copy)
            } catch {
                try? manager.removeItem(at: directory)
                throw error
            }
        }
    }
}
