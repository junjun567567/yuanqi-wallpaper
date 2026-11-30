//
//  NuxtPage.swift
//  元气壁纸 iOS
//
//  页面载荷访问器：包一层 [Character] + refs 表，提供按 key 取数组 / 取对象的接口。
//

import Foundation

struct NuxtPage {

    let chars: [Character]
    let refs: [String: JSLiteral]

    init?(html: String) {
        guard let marker = html.range(of: "window.__NUXT__=") else { return nil }
        let payload = String(html[marker.upperBound...])
        let c = Array(payload)
        guard c.count > 16 else { return nil }
        self.chars = c
        self.refs = JSLiteralParser.iifeArgs(c)
    }

    // MARK: - 定位

    func index(of needle: String, from start: Int = 0) -> Int? {
        JSLiteralParser.firstIndex(chars, of: needle, in: start..<chars.count)
    }

    /// `key:[...]` 形式的数组，返回各元素的区间。
    func array(_ key: String) -> [Range<Int>]? {
        guard let at = index(of: key + ":[") else { return nil }
        let lb = at + key.count + 1
        guard lb < chars.count, let g = JSLiteralParser.group(chars, from: lb) else { return nil }
        guard g.upperBound - g.lowerBound > 1 else { return [] }
        return JSLiteralParser.splitTopLevel(chars, (g.lowerBound + 1)..<(g.upperBound - 1))
    }

    /// `key:{...}` 形式的对象，返回已解引用的一层字典。
    func object(_ key: String) -> [String: JSLiteral]? {
        guard let at = index(of: key + ":") else { return nil }
        var i = at + key.count + 1
        while i < chars.count, chars[i].isWhitespace { i += 1 }
        guard i < chars.count, let g = JSLiteralParser.group(chars, from: i) else { return nil }
        return resolve(JSLiteralParser.object(chars, g))
    }

    /// 原始（未去括号）的 `key:{...}` 区间，用于在子结构里继续找东西。
    func objectRange(_ key: String, inside r: Range<Int>) -> Range<Int>? {
        guard let at = JSLiteralParser.firstIndex(chars, of: key + ":", in: r) else { return nil }
        var i = at + key.count + 1
        while i < r.upperBound, chars[i].isWhitespace { i += 1 }
        guard i < r.upperBound else { return nil }
        return JSLiteralParser.group(chars, from: i)
    }

    /// 把 `.ref(name)` 换成实参表里的真实值。
    func resolve(_ dict: [String: JSLiteral]) -> [String: JSLiteral] {
        var out = dict
        for (k, v) in dict {
            if case .ref(let name) = v, let real = refs[name] {
                out[k] = real
            }
        }
        return out
    }

    func resolve(_ value: JSLiteral) -> JSLiteral {
        if case .ref(let name) = value, let real = refs[name] { return real }
        return value
    }

    /// 取数组里那些以 `{` 开头的元素，逐个解析成顶层字典。
    func objects(in ranges: [Range<Int>]) -> [[String: JSLiteral]] {
        var out: [[String: JSLiteral]] = []
        for r in ranges {
            let rr = JSLiteralParser.trim(chars, r)
            guard rr.lowerBound < rr.upperBound, chars[rr.lowerBound] == "{" else { continue }
            out.append(resolve(JSLiteralParser.object(chars, rr)))
        }
        return out
    }
}
