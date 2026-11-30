//
//  JSSource.swift
//  元气壁纸 iOS
//
//  NUXT 载荷（window.__NUXT__ 里的 IIFE）不是合法 JSON，是一段带裸标识符的
//  JS 字面量。这里把 Python 版 yuanqi_core.py 里那套解析原样搬到 Swift：
//
//      extract_group -> group(_:from:)
//      split_top_level -> splitTopLevel(_:_:)
//      parse_object -> object(_:_:)
//      iife_args -> iifeArgs(_:)
//
//  全部按 [Character] + Range<Int> 操作，避免反复切片产生 O(n²) 拷贝。
//

import Foundation

/// 一个 JS 字面量的极简值。
enum JSLiteral: Hashable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case null
    /// IIFE 形参，需要在 refs 表里再解析一层
    case ref(String)

    var asString: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var asInt: Int? {
        switch self {
        case .number(let d): return Int(d)
        case .string(let s): return Int(s)
        case .boolean(let b): return b ? 1 : 0
        default: return nil
        }
    }

    var asDouble: Double? {
        if case .number(let d) = self { return d }
        return nil
    }
}

enum JSLiteralParser {

    // MARK: - 字符分类

    @inline(__always)
    static func isIdentStart(_ ch: Character) -> Bool {
        ch == "_" || ch == "$" || ch.isLetter
    }

    @inline(__always)
    static func isIdentBody(_ ch: Character) -> Bool {
        isIdentStart(ch) || ch.isNumber
    }

    // MARK: - 配平取组

    /// text[start] 必须是 { [ (，返回包含起止的区间，字符串内部不计数。
    static func group(_ c: [Character], from start: Int) -> Range<Int>? {
        guard start >= 0, start < c.count else { return nil }
        let first = c[start]
        guard first == "{" || first == "[" || first == "(" else { return nil }

        var depth = 0
        var i = start
        var inString = false
        var escaped = false
        var quote: Character = "\""

        while i < c.count {
            let ch = c[i]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == quote {
                    inString = false
                }
            } else if ch == "\"" || ch == "'" {
                inString = true
                quote = ch
            } else if ch == "{" || ch == "[" || ch == "(" {
                depth += 1
            } else if ch == "}" || ch == "]" || ch == ")" {
                depth -= 1
                if depth == 0 { return start..<(i + 1) }
            }
            i += 1
        }
        return nil
    }

    // MARK: - 去空白

    static func trim(_ c: [Character], _ r: Range<Int>) -> Range<Int> {
        var lo = max(r.lowerBound, 0)
        var hi = min(r.upperBound, c.count)
        while lo < hi, c[lo].isWhitespace { lo += 1 }
        while hi > lo, c[hi - 1].isWhitespace { hi -= 1 }
        return lo..<hi
    }

    static func text(_ c: [Character], _ r: Range<Int>) -> String {
        String(c[r])
    }

    // MARK: - 顶层逗号切分

    /// 按顶层逗号切，忽略字符串与括号内的逗号，返回已去空白、已丢弃空段的下标数组。
    static func splitTopLevel(_ c: [Character], _ r: Range<Int>) -> [Range<Int>] {
        var out: [Range<Int>] = []
        var depth = 0
        var inString = false
        var escaped = false
        var quote: Character = "\""
        var segStart = r.lowerBound

        var i = r.lowerBound
        while i < r.upperBound {
            let ch = c[i]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == quote {
                    inString = false
                }
            } else if ch == "\"" || ch == "'" {
                inString = true
                quote = ch
            } else if ch == "(" || ch == "[" || ch == "{" {
                depth += 1
            } else if ch == ")" || ch == "]" || ch == "}" {
                depth -= 1
            } else if ch == "," && depth == 0 {
                let piece = trim(c, segStart..<i)
                if !piece.isEmpty { out.append(piece) }
                segStart = i + 1
            }
            i += 1
        }
        let tail = trim(c, segStart..<r.upperBound)
        if !tail.isEmpty { out.append(tail) }
        return out
    }

    // MARK: - 反转义

    static func unescape(_ s: String) -> String {
        var out = s
        out = out.replacingOccurrences(of: "\\u002F", with: "/")
        out = out.replacingOccurrences(of: "\\u002f", with: "/")
        out = out.replacingOccurrences(of: "\\/", with: "/")
        out = out.replacingOccurrences(of: "\\\"", with: "\"")
        out = out.replacingOccurrences(of: "\\n", with: " ")
        out = out.replacingOccurrences(of: "\\t", with: " ")
        out = out.replacingOccurrences(of: "\\\\", with: "\\")
        return out
    }

    // MARK: - 对象顶层字段

    /// 只取顶层字段；字符串存值、数字存值、裸标识符存 ref、嵌套结构整体跳过。
    /// 同一个 key 出现多次时取第一个（对齐 Python 的 setdefault 语义）。
    static func object(_ c: [Character], _ r: Range<Int>) -> [String: JSLiteral] {
        var out: [String: JSLiteral] = [:]
        var i = r.lowerBound

        while i < r.upperBound {
            guard isIdentStart(c[i]) else {
                i += 1
                continue
            }

            var j = i + 1
            while j < r.upperBound, isIdentBody(c[j]) { j += 1 }

            var k = j
            while k < r.upperBound, c[k].isWhitespace { k += 1 }
            guard k < r.upperBound, c[k] == ":" else {
                i = j
                continue
            }

            let key = String(c[i..<j])

            var v = k + 1
            while v < r.upperBound, c[v].isWhitespace { v += 1 }
            guard v < r.upperBound else { break }

            let ch = c[v]

            if ch == "\"" {
                // 字符串
                var e = v + 1
                var esc = false
                while e < r.upperBound {
                    if esc {
                        esc = false
                    } else if c[e] == "\\" {
                        esc = true
                    } else if c[e] == "\"" {
                        break
                    }
                    e += 1
                }
                let innerEnd = min(e, r.upperBound)
                if out[key] == nil {
                    out[key] = .string(unescape(String(c[(v + 1)..<innerEnd])))
                }
                i = min(e + 1, r.upperBound)

            } else if ch == "{" || ch == "[" {
                // 嵌套结构：整体跳过，不解析
                if let g = group(c, from: v) {
                    i = min(g.upperBound, r.upperBound)
                } else {
                    i = v + 1
                }

            } else if ch == "!" {
                // !0 / !1
                let flag: Character = (v + 1 < r.upperBound) ? c[v + 1] : "0"
                if out[key] == nil { out[key] = .boolean(flag == "0") }
                i = min(v + 2, r.upperBound)

            } else if ch == "-" || ch.isNumber {
                var e = v
                if c[e] == "-" { e += 1 }
                while e < r.upperBound, c[e].isNumber || c[e] == "." || c[e] == "e" || c[e] == "E" {
                    e += 1
                }
                let tok = String(c[v..<e])
                if out[key] == nil, let d = Double(tok) { out[key] = .number(d) }
                i = max(e, v + 1)

            } else if isIdentStart(ch) {
                var e = v + 1
                while e < r.upperBound, isIdentBody(c[e]) { e += 1 }
                let tok = String(c[v..<e])
                if out[key] == nil {
                    switch tok {
                    case "true": out[key] = .boolean(true)
                    case "false": out[key] = .boolean(false)
                    case "null": out[key] = .null
                    default: out[key] = .ref(tok)
                    }
                }
                i = e

            } else {
                i = v + 1
            }
        }
        return out
    }

    // MARK: - IIFE 形参 → 实参

    /// 解析 `(function(a,b){...}(v1,v2))` 的映射关系。
    static func iifeArgs(_ c: [Character]) -> [String: JSLiteral] {
        let params = iifeParams(c)
        guard !params.isEmpty else { return [:] }
        guard let close = lastIndex(c, of: "}(") else { return [:] }

        // 从 }( 后面开始，读到顶层闭合的 ) 为止；这样 `))` 和 `)` 两种收尾都能吃对
        var depth = 0
        var i = close + 2
        var inString = false
        var escaped = false
        var quote: Character = "\""
        var end = c.count

        while i < c.count {
            let ch = c[i]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = false }
            } else if ch == "\"" || ch == "'" {
                inString = true
                quote = ch
            } else if ch == "(" || ch == "[" || ch == "{" {
                depth += 1
            } else if ch == ")" || ch == "]" || ch == "}" {
                if depth == 0 {
                    end = i
                    break
                }
                depth -= 1
            }
            i += 1
        }
        guard close + 2 < end else { return [:] }

        let parts = splitTopLevel(c, (close + 2)..<end)
        var out: [String: JSLiteral] = [:]

        for (name, part) in zip(params, parts) {
            let s = String(c[part])
            if s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") {
                out[name] = .string(unescape(String(s.dropFirst().dropLast())))
            } else if let d = Double(s) {
                out[name] = .number(d)
            } else if s == "!0" || s == "true" {
                out[name] = .boolean(true)
            } else if s == "!1" || s == "false" {
                out[name] = .boolean(false)
            } else if s == "null" {
                out[name] = .null
            }
        }
        return out
    }

    /// 取 `function (a, b, c)` 的形参列表。
    private static func iifeParams(_ c: [Character]) -> [String] {
        let needle = Array("function")
        var i = 0
        while i + needle.count <= c.count {
            if matches(c, at: i, pattern: needle) {
                var j = i + needle.count
                while j < c.count, c[j].isWhitespace { j += 1 }
                guard j < c.count, c[j] == "(" else {
                    i += 1
                    continue
                }
                var k = j + 1
                var cur = ""
                var out: [String] = []
                while k < c.count, c[k] != ")" {
                    if c[k] == "," {
                        let name = cur.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !name.isEmpty { out.append(name) }
                        cur = ""
                    } else {
                        cur.append(c[k])
                    }
                    k += 1
                }
                let last = cur.trimmingCharacters(in: .whitespacesAndNewlines)
                if !last.isEmpty { out.append(last) }
                return out
            }
            i += 1
        }
        return []
    }

    // MARK: - 字符串检索

    static func matches(_ c: [Character], at i: Int, pattern: [Character]) -> Bool {
        guard i + pattern.count <= c.count else { return false }
        for k in 0..<pattern.count where c[i + k] != pattern[k] { return false }
        return true
    }

    static func firstIndex(_ c: [Character], of needle: String, in r: Range<Int>) -> Int? {
        let pat = Array(needle)
        guard !pat.isEmpty, r.upperBound - r.lowerBound >= pat.count else { return nil }
        var i = r.lowerBound
        while i + pat.count <= r.upperBound {
            if matches(c, at: i, pattern: pat) { return i }
            i += 1
        }
        return nil
    }

    static func lastIndex(_ c: [Character], of needle: String) -> Int? {
        let pat = Array(needle)
        guard !pat.isEmpty, c.count >= pat.count else { return nil }
        var i = c.count - pat.count
        while i >= 0 {
            if matches(c, at: i, pattern: pat) { return i }
            i -= 1
        }
        return nil
    }
}
