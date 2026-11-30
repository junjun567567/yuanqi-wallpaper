//
//  ParserTests.swift
//  纯逻辑测试 —— 不依赖 UIKit，Windows / Linux / macOS 的 Swift 工具链都能跑：
//
//      cd ios && swift test
//
//  这是没有 Mac 时最有用的一层验证：NUXT 载荷解析、XOR 解密、直链推导
//  全是纯算法，一旦这些绿了，剩下的就只是 UI 拼装。
//

import XCTest
@testable import YuanqiCore

final class ParserTests: XCTestCase {

    // 模拟站点真实结构：IIFE + 形参复用 + 扁平 imgList
    private let listHTML = """
    <html><head><title>动态壁纸_元气壁纸</title></head><body>
    <script>window.__NUXT__=(function(a,b,c,d){return {layout:"default",page:2,maxPage:5,total:90,\
    imgList:[{wid:784144,wname:"极光雪山",format:"mp4",resolution:"3840*2160",duration:14,\
    size:28.4,md5:"a1b2c3d4e5f60718293a4b5c6d7e8f90",md5_2k:"11223344556677889900112233445566",\
    video:"https://img-baofun.zhhainiao.com/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4",\
    preview_gif:"https://x/preview/a1b2.webp",author_name:"张三",encrypt_type:a},\
    {wid:784145,wname:"霓虹街道",format:"scene",md5:"ffeeddccbbaa99887766554433221100",\
    resolution:"2560*1440",duration:20,size:44.1,encrypt_type:1}]}}(1,"x",!0,!1));</script>
    </body></html>
    """

    private let detailHTML = """
    <html><head><title>极光雪山_电脑动态壁纸_元气壁纸</title></head><body>
    <script>window.__NUXT__=(function(a,b){return {videoData:{wid:784144,wname:"极光雪山",\
    format:"mp4",resolution:"3840*2160",duration:14,size:28.4,\
    md5:"a1b2c3d4e5f60718293a4b5c6d7e8f90",md5_1920:"99887766554433221100aabbccddeeff",\
    video:"https://img-baofun.zhhainiao.com/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4",\
    encrypt_type:a,author_name:"张三"}}}(1,2));</script>
    </body></html>
    """

    // MARK: - 列表

    func testParseListCounts() throws {
        let page = try YuanqiParser.parseList(html: listHTML)
        XCTAssertEqual(page.items.count, 2)
        XCTAssertEqual(page.page, 2)
        XCTAssertEqual(page.totalPages, 5)
        XCTAssertEqual(page.total, 90)
    }

    func testParseListFields() throws {
        let page = try YuanqiParser.parseList(html: listHTML)
        let first = try XCTUnwrap(page.items.first)
        XCTAssertEqual(first.wid, 784144)
        XCTAssertEqual(first.name, "极光雪山")
        XCTAssertEqual(first.format, "mp4")
        XCTAssertEqual(first.resolution, "3840*2160")
        XCTAssertEqual(first.duration, 14)
        XCTAssertEqual(first.fileSize ?? 0, 28.4, accuracy: 0.001)
        XCTAssertEqual(first.md5, "a1b2c3d4e5f60718293a4b5c6d7e8f90")
        XCTAssertEqual(first.md5_2k, "11223344556677889900112233445566")
        XCTAssertEqual(first.authorName, "张三")
        XCTAssertFalse(first.isScene)
    }

    func testSceneFlag() throws {
        let page = try YuanqiParser.parseList(html: listHTML)
        let scene = try XCTUnwrap(page.items.last)
        XCTAssertTrue(scene.isScene)
        XCTAssertNil(scene.md5_1920)
    }

    func testSummary() throws {
        let page = try YuanqiParser.parseList(html: listHTML)
        let first = try XCTUnwrap(page.items.first)
        XCTAssertEqual(first.summary, "3840×2160 · 14s · 28MB")
    }

    // MARK: - 详情

    func testParseDetail() throws {
        let w = try YuanqiParser.parseDetail(html: detailHTML)
        XCTAssertEqual(w.wid, 784144)
        XCTAssertEqual(w.md5_1920, "99887766554433221100aabbccddeeff")
        XCTAssertEqual(w.encryptType, 1)   // 由形参 a=1 解出
    }

    func testDetailTitleFallback() throws {
        XCTAssertEqual(YuanqiParser.firstTitle(detailHTML), "极光雪山")
    }

    // MARK: - 无载荷

    func testMissingPayload() {
        XCTAssertThrowsError(try YuanqiParser.parseList(html: "<html>nothing</html>"))
    }

    // MARK: - 直链推导

    func testQualityHashFallbackChain() {
        XCTAssertEqual(Quality.uhd4k.fallbackChain, [.uhd4k, .qhd2k, .fhd1080])
        XCTAssertEqual(Quality.fhd1080.fallbackChain, [.fhd1080, .qhd2k, .uhd4k])
    }

    func testHashFromURL() {
        let url = "https://cdn/pcwallpaper_ugc/live/a1b2c3d4e5f60718293a4b5c6d7e8f90.mp4"
        XCTAssertEqual(Wallpaper.hashFromURL(url), "a1b2c3d4e5f60718293a4b5c6d7e8f90")
        XCTAssertNil(Wallpaper.hashFromURL("https://cdn/short.mp4"))
        XCTAssertNil(Wallpaper.hashFromURL(nil))
    }

    func testHashFallsBackToURL() throws {
        var w = Wallpaper(wid: 1, name: "t", format: "mp4", encryptType: 0)
        w.md5_2k = "0123456789abcdef0123456789abcdef"
        XCTAssertEqual(w.hash(for: .qhd2k), "0123456789abcdef0123456789abcdef")
        // 4K 没 hash，但 video 字段带完整地址
        w.video = "https://cdn/pcwallpaper_ugc/live/ffffffffffffffffffffffffffffffff.mp4"
        XCTAssertEqual(w.hash(for: .uhd4k), "ffffffffffffffffffffffffffffffff")
    }
}

final class CryptoTests: XCTestCase {

    /// 造一个 box 链完整的假 MP4
    private func makeMP4(payload: String = "isomisoftypdata") -> Data {
        var d = Data()
        let body = Data(payload.utf8)
        var size = UInt32(8 + body.count).bigEndian
        withUnsafeBytes(of: &size) { d.append(contentsOf: $0) }
        d.append(Data("ftyp".utf8))
        d.append(body)
        return d
    }

    func testMP4Valid() {
        XCTAssertTrue(MediaCrypto.mp4Valid(makeMP4()))
        XCTAssertFalse(MediaCrypto.mp4Valid(Data(repeating: 0, count: 32)))
        XCTAssertFalse(MediaCrypto.looksLikeMP4(Data("notamp4".utf8)))
    }

    func testDecryptRoundTrip() {
        let plain = makeMP4(payload: String(repeating: "x", count: 4096))
        let cipher = MediaCrypto.decrypt(plain)   // XOR 对称
        XCTAssertNotEqual(cipher, plain)
        XCTAssertEqual(MediaCrypto.decrypt(cipher), plain)
    }

    func testNormalizedDetectsCipher() {
        let plain = makeMP4()
        let cipher = MediaCrypto.decrypt(plain)

        let a = MediaCrypto.normalized(plain)
        XCTAssertEqual(a?.decrypted, false)
        XCTAssertEqual(a?.data, plain)

        let b = MediaCrypto.normalized(cipher)
        XCTAssertEqual(b?.decrypted, true)
        XCTAssertEqual(b?.data, plain)
    }

    func testNormalizedRejectsGarbage() {
        XCTAssertNil(MediaCrypto.normalized(Data(repeating: 0x5A, count: 64)))
    }

    func testKeyBytes() {
        XCTAssertEqual(MediaCrypto.key.count, 16)
        XCTAssertEqual(MediaCrypto.key.first, 0x64)
        XCTAssertEqual(MediaCrypto.key.last, 0x68)
    }

    func testSceneArchive() {
        var zip = Data([0x50, 0x4B, 0x03, 0x04])
        zip.append(Data(repeating: 0, count: 20))
        XCTAssertTrue(MediaCrypto.isSceneArchive(zip))
        XCTAssertFalse(MediaCrypto.isSceneArchive(makeMP4()))
    }
}

final class JSSourceTests: XCTestCase {

    func testSplitTopLevelIgnoresCommasInStrings() {
        let c = Array("a,\"b,c\",{d:1,e:2},[3,4]")
        let parts = JSLiteralParser.splitTopLevel(c, 0..<c.count)
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(String(c[parts[1]]), "\"b,c\"")
    }

    func testGroupBalancesNestedBraces() {
        let c = Array("{a:{b:[1,2]}}tail")
        let g = JSLiteralParser.group(c, from: 0)
        XCTAssertNotNil(g)
        XCTAssertEqual(String(c[g!]), "{a:{b:[1,2]}}")
    }

    func testUnescape() {
        XCTAssertEqual(JSLiteralParser.unescape("a\\u002Fb"), "a/b")
        XCTAssertEqual(JSLiteralParser.unescape("a\\/b"), "a/b")
        XCTAssertEqual(JSLiteralParser.unescape("a\\\"b"), "a\"b")
    }

    func testIifeArgs() {
        let c = Array("(function(a,b,c){return {x:a,y:b,z:c}}(1,\"hi\",!1))")
        let refs = JSLiteralParser.iifeArgs(c)
        XCTAssertEqual(refs["a"]?.asInt, 1)
        XCTAssertEqual(refs["b"]?.asString, "hi")
        XCTAssertEqual(refs["c"]?.asInt, 0)
    }

    func testObjectSkipsNested() {
        let c = Array("{wid:7,nested:{a:1,b:{c:2}},name:\"n\",flag:!0}")
        let o = JSLiteralParser.object(c, 0..<c.count)
        XCTAssertEqual(o["wid"]?.asInt, 7)
        XCTAssertEqual(o["name"]?.asString, "n")
        XCTAssertEqual(o["flag"]?.asInt, 1)
        XCTAssertNil(o["nested"])
    }
}
