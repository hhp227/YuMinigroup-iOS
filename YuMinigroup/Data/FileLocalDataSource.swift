//
//  FileLocalDataSource.swift
//  YuMinigroup
//
//  Android data/local/FileLocalDataSource 대응 — 고른 파일의 이름과 크기를 읽는다
//

import Foundation
import UniformTypeIdentifiers

final class FileLocalDataSource {
    private static let maxBytes: Int64 = 2 * 1024 * 1024

    // 보낼 수 없는 파일이면 이유를 담은 에러를 던진다
    func getFile(_ url: URL) throws -> LocalFile {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path), let size = (attributes[.size] as? NSNumber)?.int64Value else {
            throw AppError(message: "파일을 읽을 수 없습니다.")
        }
        if size == 0 {
            throw AppError(message: "빈 파일은 보낼 수 없습니다.")
        } else if size > FileLocalDataSource.maxBytes {
            throw AppError(message: "2MB 이하의 파일만 보낼 수 있습니다.")
        }
        return LocalFile(url: url, name: url.lastPathComponent, size: size, mimeType: UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream")
    }

    // 파일 선택기가 앱 안에 만들어 둔 복사본을 지운다
    func removeFile(_ file: LocalFile) {
        try? FileManager.default.removeItem(at: file.url)
    }
}
