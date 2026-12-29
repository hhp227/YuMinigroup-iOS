//
//  LocalFile.swift
//  YuMinigroup
//
//  Android dto/LocalFile 대응 — 채팅으로 보내려고 고른 파일
//

import Foundation

struct LocalFile {
    let url: URL

    let name: String

    let size: Int64

    let mimeType: String
}
