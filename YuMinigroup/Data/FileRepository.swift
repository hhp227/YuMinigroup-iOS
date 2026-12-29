//
//  FileRepository.swift
//  YuMinigroup
//
//  Android data/FileRepository 대응
//

import Foundation

final class FileRepository {
    private let fileLocalDataSource = FileLocalDataSource()

    func getFile(_ url: URL) throws -> LocalFile {
        return try fileLocalDataSource.getFile(url)
    }

    func removeFile(_ file: LocalFile) {
        fileLocalDataSource.removeFile(file)
    }
}
