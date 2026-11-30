//
//  MediaCrypto.swift
//  元气壁纸 iOS
//
//  站点把 live/*.mp4 做了整文件 16 字节循环 XOR（对齐 Python 版 decrypt）。
//  Swift 没有 bytes.translate，这里用 16 张 256 字节查找表分路处理，
//  30MB 文件在 A 系列芯片上约 30~60ms。
//

import Foundation

enum MediaCrypto {

    /// 全站一致：64 6a 6b 38 26 24 64 66 60 32 32 33 6a 73 6a 68
    static let key: [UInt8] = [
        0x64, 0x6a, 0x6b, 0x38, 0x26, 0x24, 0x64, 0x66,
        0x60, 0x32, 0x32, 0x33, 0x6a, 0x73, 0x6a, 0x68,
    ]

    /// 16 张 XOR 表，等价于 Python 的 translate
    private static let tables: [[UInt8]] = (0..<16).map { lane in
        (0..<256).map { UInt8($0) ^ key[lane] }
    }

    static func decrypt(_ data: Data) -> Data {
        let n = data.count
        guard n > 0 else { return data }
        var out = [UInt8](repeating: 0, count: n)

        data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
            guard let base = src.bindMemory(to: UInt8.self).baseAddress else { return }
            out.withUnsafeMutableBufferPointer { dst in
                for lane in 0..<16 {
                    let table = tables[lane]
                    var i = lane
                    while i < n {
                        dst[i] = table[Int(base[i])]
                        i += 16
                    }
                }
            }
        }
        return Data(out)
    }

    // MARK: - MP4 校验

    /// 安全取字节：不依赖 Data 的 index 起点（切片会带偏移）
    private static func bytes(_ data: Data, _ range: Range<Int>) -> [UInt8] {
        guard range.lowerBound >= 0, range.upperBound <= data.count else { return [] }
        return [UInt8](data.subdata(in: range))
    }

    static func looksLikeMP4(_ data: Data) -> Bool {
        guard data.count >= 8 else { return false }
        return bytes(data, 4..<8) == Array("ftyp".utf8)
    }

    /// box 链必须完整闭合才算解对了。
    static func mp4Valid(_ data: Data) -> Bool {
        guard looksLikeMP4(data) else { return false }
        let n = data.count
        var off = 0
        while off + 8 <= n {
            let head = bytes(data, off..<(off + 4))
            guard head.count == 4 else { return false }
            let size = Int(head[0]) << 24 | Int(head[1]) << 16
                     | Int(head[2]) << 8 | Int(head[3])
            if size < 8 { return false }
            off += size
        }
        return off == n
    }

    /// 明文还是密文，一次判完。nil 表示两种都不是。
    static func normalized(_ data: Data) -> (data: Data, decrypted: Bool)? {
        if mp4Valid(data) { return (data, false) }
        let plain = decrypt(data)
        if mp4Valid(plain) { return (plain, true) }
        if looksLikeMP4(plain) { return (plain, true) }
        return nil
    }

    // MARK: - 场景包

    /// .zwb 其实是 ZIP，交给系统解包。
    static func isSceneArchive(_ data: Data) -> Bool {
        let head = bytes(data, 0..<4)
        return head.count == 4 && head[0] == 0x50 && head[1] == 0x4B
    }
}
