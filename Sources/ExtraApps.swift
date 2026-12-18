//
//  ExtraApps.swift
//  第三方应用的液态玻璃本地配置开关：淘宝、微博、小红书、哔哩哔哩、大众点评。
//  部分格式处理参考 GPL-3.0 的 QQGlassHelper / WBDuoGlass / XHSDuoGlass / GlassHelper-Rebuilt。
//

import Foundation
import CoreFoundation
#if canImport(Darwin)
import Darwin
#endif

enum ExtraAppID: String, CaseIterable {
    case taobao
    case weibo
    case xhs
    case bili
    case dp

    var displayName: String {
        switch self {
        case .taobao: return L("淘宝")
        case .weibo: return L("微博")
        case .xhs: return L("小红书")
        case .bili: return L("哔哩哔哩")
        case .dp: return L("大众点评")
        }
    }

    var symbolName: String {
        switch self {
        case .taobao: return "bag.fill"
        case .weibo: return "eye.fill"
        case .xhs: return "book.fill"
        case .bili: return "play.rectangle.fill"
        case .dp: return "fork.knife"
        }
    }
}

struct ExtraAppInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let symbol: String
    var available: Bool
    var enabled: Bool
    var status: String
    var detail: String = ""
    var notice: String? = nil
    var errorMessage: String? = nil
}

enum ExtraAppError: LocalizedError {
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .failed(let message): return message
        }
    }
}

enum ExtraAppsStore {
    // MARK: - 通用文件辅助

    static func container(_ cacheKey: String, _ groups: [[String]]) -> String? {
        return WCAppContainerFind(cacheKey, groups, nil)
    }

    static func readData(_ path: String) -> Data? {
        return try? Data(contentsOf: URL(fileURLWithPath: path))
    }

    static func writeDataAtomic(_ data: Data, _ path: String, permissions: Int? = nil) -> Bool {
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            if let permissions {
                try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
            }
            return true
        } catch {
            return false
        }
    }

    static func fileExists(_ path: String) -> Bool {
        return FileManager.default.fileExists(atPath: path)
    }

    static func readPlist(_ path: String) -> (NSMutableDictionary, PropertyListSerialization.PropertyListFormat)? {
        guard let data = readData(path) else { return nil }
        var format = PropertyListSerialization.PropertyListFormat.binary
        guard let object = try? PropertyListSerialization.propertyList(
            from: data,
            options: [.mutableContainersAndLeaves],
            format: &format
        ) else { return nil }
        guard let dict = object as? NSMutableDictionary else { return nil }
        return (dict, format)
    }

    static func writePlist(_ dict: NSDictionary,
                           format: PropertyListSerialization.PropertyListFormat,
                           path: String) -> Bool {
        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: dict,
            format: format,
            options: 0
        ) else { return false }
        return writeDataAtomic(data, path)
    }

    // MARK: - 探测/切换入口

    static func probeAll() -> [ExtraAppInfo] {
        return ExtraAppID.allCases.map { probeSingle($0.rawValue) }
    }

    static func probeSingle(_ rawID: String) -> ExtraAppInfo {
        guard let app = ExtraAppID(rawValue: rawID) else {
            return ExtraAppInfo(id: rawID, name: rawID, symbol: "questionmark", available: false,
                                enabled: false, status: L("未知应用"))
        }
        let result = probe(app)
        return ExtraAppInfo(
            id: app.rawValue,
            name: app.displayName,
            symbol: app.symbolName,
            available: result.available,
            enabled: result.enabled,
            status: result.status,
            detail: result.detail
        )
    }

    static func placeholderAll(status: String) -> [ExtraAppInfo] {
        return ExtraAppID.allCases.map { app in
            ExtraAppInfo(id: app.rawValue, name: app.displayName, symbol: app.symbolName,
                         available: false, enabled: false, status: status)
        }
    }

    struct ProbeResult {
        var available: Bool
        var enabled: Bool
        var status: String
        var detail: String = ""
    }

    private static func probe(_ app: ExtraAppID) -> ProbeResult {
        switch app {
        case .weibo: return weiboProbe()
        case .taobao: return taobaoProbe()
        case .xhs: return xhsProbe()
        case .bili: return biliProbe()
        case .dp: return dpProbe()
        }
    }

    static func setEnabled(_ rawID: String, _ enabled: Bool) -> (ok: Bool, detail: String) {
        guard let app = ExtraAppID(rawValue: rawID) else {
            return (false, L("未知应用"))
        }
        do {
            switch app {
            case .weibo:
                try weiboApply(enabled)
                return (true, enabled ? L("微博已开启。请彻底退出微博，再重新打开。") : L("微博已关闭。请彻底退出微博，再重新打开。"))
            case .taobao:
                try taobaoApply(enabled)
                return (true, enabled ? L("淘宝已开启。请彻底退出淘宝，再重新打开。") : L("淘宝已关闭。请彻底退出淘宝，再重新打开。"))
            case .xhs:
                guard xhsCanApply() else {
                    return (false, L("官方小红书液态玻璃要求 iOS 27.1 及以上；未检测到可用的绕过插件。"))
                }
                try xhsApply(enabled)
                return (true, enabled ? L("小红书已开启。请彻底退出小红书，再重新打开。") : L("小红书已关闭。请彻底退出小红书，再重新打开。"))
            case .bili:
                try biliApply(enabled)
                return (true, enabled ? L("哔哩哔哩已开启。请彻底退出哔哩哔哩，再重新打开。") : L("哔哩哔哩已关闭。请彻底退出哔哩哔哩，再重新打开。"))
            case .dp:
                try dpApply(enabled)
                return (true, enabled ? L("大众点评已开启。请彻底退出大众点评，再重新打开。") : L("大众点评已关闭。请彻底退出大众点评，再重新打开。"))
            }
        } catch {
            return (false, error.localizedDescription)
        }
    }
}

// MARK: - 微博

private extension ExtraAppsStore {
    static let weiboKeys = [
        "p_current_liquidGlass_tab_enable",
        "p_feed_detail_dyna_bottom_bar_glass_search_enable",
        "p_enable_feed_detail_glass_height",
    ]

    static func weiboContext() -> String? {
        return container("liquidglasshelper.container.weibo", [["Library/Preferences/com.sina.weibo.plist"]])
    }

    static func weiboABFiles(_ prefsDir: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: prefsDir)) ?? []
        return names.filter { $0 == "WBAB2GlobalConfiguration.plist" || $0.hasSuffix("_WBAB2Configuration.plist") }.sorted()
    }

    static func weiboBool(_ value: Any?) -> Bool {
        if let s = value as? String {
            return s.lowercased() == "true" || s == "1"
        }
        if let n = value as? NSNumber { return n.boolValue }
        return false
    }

    static func weiboProbe() -> ProbeResult {
        guard let container = weiboContext() else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        let prefsDir = container + "/Library/Preferences"
        let abFiles = weiboABFiles(prefsDir)
        var available = false
        var enabled = false
        for name in abFiles {
            guard let (root, _) = readPlist(prefsDir + "/" + name),
                  let ab = root["WBAB2ServerABDictionaryConfiguration"] as? NSDictionary else { continue }
            available = true
            if weiboBool(ab["p_current_liquidGlass_tab_enable"]) { enabled = true }
        }
        if !available, let (main, _) = readPlist(prefsDir + "/com.sina.weibo.plist") {
            for key in main.allKeys {
                guard let k = key as? String, k.hasPrefix("com.mobileconfig.alchemy.session-user-"),
                      let session = main[k] as? NSDictionary,
                      let datas = session["datas"] as? NSArray else { continue }
                available = true
                for item in datas {
                    guard let row = item as? NSDictionary, let n = row["name"] as? String,
                          weiboKeys.contains(n) else { continue }
                    if n == "p_current_liquidGlass_tab_enable" && weiboBool(row["values"]) { enabled = true }
                }
            }
        }
        guard available else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        return ProbeResult(available: true, enabled: enabled, status: enabled ? L("已开启") : L("未开启"),
                           detail: abFiles.isEmpty ? L("Alchemy 会话") : L("%@ 份 AB 配置", "\(abFiles.count)"))
    }

    static func weiboApply(_ enabled: Bool) throws {
        guard let container = weiboContext() else {
            throw ExtraAppError.failed(L("未找到微博数据容器"))
        }
        let prefsDir = container + "/Library/Preferences"
        let abFiles = weiboABFiles(prefsDir)
        let mainPath = prefsDir + "/com.sina.weibo.plist"
        var backups: [(String, Data)] = []
        var changed = 0
        let valueString = enabled ? "true" : "false"
        let boolValue = NSNumber(value: enabled)
        do {
            for name in abFiles {
                let path = prefsDir + "/" + name
                guard let original = readData(path), let (root, format) = readPlist(path) else { continue }
                let ab: NSMutableDictionary
                if let existing = root["WBAB2ServerABDictionaryConfiguration"] as? NSMutableDictionary {
                    ab = existing
                } else if root["WBAB2ServerABDictionaryConfiguration"] == nil {
                    ab = NSMutableDictionary()
                    root["WBAB2ServerABDictionaryConfiguration"] = ab
                } else {
                    throw ExtraAppError.failed(L("微博 AB 字典损坏：%@", name))
                }
                for key in weiboKeys { ab[key] = valueString }
                guard writePlist(root, format: format, path: path) else {
                    throw ExtraAppError.failed(L("写入微博 AB 配置失败：%@", name))
                }
                backups.append((path, original))
                changed += 1
            }
            if let original = readData(mainPath), let (main, format) = readPlist(mainPath) {
                var touched = false
                for key in main.allKeys {
                    guard let k = key as? String, k.hasPrefix("com.mobileconfig.alchemy.session-user-"),
                          let session = main[k] as? NSMutableDictionary,
                          let datas = session["datas"] as? NSMutableArray else { continue }
                    for item in datas {
                        guard let row = item as? NSMutableDictionary, let name = row["name"] as? String,
                              weiboKeys.contains(name) else { continue }
                        row["values"] = boolValue
                        touched = true
                    }
                }
                if touched {
                    guard writePlist(main, format: format, path: mainPath) else {
                        throw ExtraAppError.failed(L("写入微博 Alchemy 配置失败"))
                    }
                    backups.append((mainPath, original))
                    changed += 1
                }
            }
            guard changed > 0 else {
                throw ExtraAppError.failed(L("未发现微博 AB 或已有 Alchemy 实验配置"))
            }
        } catch {
            for (path, original) in backups { _ = writeDataAtomic(original, path) }
            throw error
        }
    }
}

// MARK: - 淘宝

private extension ExtraAppsStore {
    static let tbOn: [String: String] = [
        "DeprecatedSystemTabV2": "false",
        "enableFoldableCustomTabBar": "false",
        "enableIPadCustomTabBar": "false",
        "enableLiquidGlassOverlayTouchPriority": "true",
        "enablePreserveSystemTabbarContainer": "true",
        "enableSystemTabBarStackedLayout": "true",
    ]
    static let tbOff: [String: String] = [
        "DeprecatedSystemTabV2": "true",
        "enableFoldableCustomTabBar": "false",
        "enableIPadCustomTabBar": "true",
        "enableLiquidGlassOverlayTouchPriority": "true",
        "enablePreserveSystemTabbarContainer": "true",
        "enableSystemTabBarStackedLayout": "true",
    ]

    static func taobaoContext() -> (container: String, orangeDir: String)? {
        let groups = [["Library/Preferences/com.taobao.taobao4iphone.plist", "Documents/orange_storage"]]
        guard let container = container("liquidglasshelper.container.taobao", groups) else { return nil }
        return (container, container + "/Documents/orange_storage")
    }

    struct TBPair {
        let configName: String
        let launchName: String
    }

    static func taobaoPairs(_ orangeDir: String) -> [TBPair] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: orangeDir)) ?? []
        let regex = try? NSRegularExpression(pattern: "^orange_config_([0-9]+)_([0-9]+)_TBUIKitConfig\\.json$")
        var pairs: [TBPair] = []
        for name in names.sorted() {
            let ns = name as NSString
            guard let match = regex?.firstMatch(in: name, range: NSRange(location: 0, length: ns.length)) else { continue }
            let n1 = ns.substring(with: match.range(at: 1))
            let n2 = ns.substring(with: match.range(at: 2))
            let launch = "orange_launch_configs_\(n1)_\(n2).json"
            if names.contains(launch) {
                pairs.append(TBPair(configName: name, launchName: launch))
            }
        }
        return pairs
    }

    static func tbRewrite(_ object: NSMutableDictionary, enabled: Bool) throws {
        guard object["name"] as? String == "TBUIKitConfig",
              let content = object["content"] as? NSMutableDictionary else {
            throw ExtraAppError.failed(L("淘宝 TBUIKitConfig 结构不兼容"))
        }
        let values = enabled ? tbOn : tbOff
        for (key, value) in values {
            if let previous = content[key], !(previous is String) {
                throw ExtraAppError.failed(L("淘宝字段类型不是字符串：%@", key))
            }
            content[key] = value
        }
    }

    static func tbVisit(_ object: Any, enabled: Bool, found: inout Int, depth: Int) throws {
        guard depth < 64 else { throw ExtraAppError.failed(L("淘宝 Orange 配置嵌套过深")) }
        if let dict = object as? NSMutableDictionary {
            if dict["name"] as? String == "TBUIKitConfig" {
                found += 1
                if found > 1 { return }
                try tbRewrite(dict, enabled: enabled)
                return
            }
            for key in dict.allKeys {
                if let value = dict[key] { try tbVisit(value, enabled: enabled, found: &found, depth: depth + 1) }
            }
        } else if let array = object as? NSMutableArray {
            for value in array { try tbVisit(value, enabled: enabled, found: &found, depth: depth + 1) }
        }
    }

    static func taobaoProbe() -> ProbeResult {
        guard let ctx = taobaoContext() else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        let pairs = taobaoPairs(ctx.orangeDir)
        guard !pairs.isEmpty else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        var enabled = false
        var valid = 0
        for pair in pairs {
            guard let data = readData(ctx.orangeDir + "/" + pair.configName),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
                  obj["name"] as? String == "TBUIKitConfig",
                  let content = obj["content"] as? NSDictionary else { continue }
            valid += 1
            if let value = content["DeprecatedSystemTabV2"] as? String, value == "false" {
                enabled = true
            }
        }
        guard valid > 0 else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        return ProbeResult(available: true, enabled: enabled, status: enabled ? L("已开启") : L("未开启"),
                           detail: L("橙色配置 %@ 份", "\(valid)"))
    }

    static func taobaoApply(_ enabled: Bool) throws {
        guard let ctx = taobaoContext() else {
            throw ExtraAppError.failed(L("未找到淘宝数据容器"))
        }
        let pairs = taobaoPairs(ctx.orangeDir)
        guard !pairs.isEmpty else {
            throw ExtraAppError.failed(L("未发现淘宝 Orange TBUIKitConfig 配置"))
        }
        var backups: [(String, Data)] = []
        var writtenLaunch: Set<String> = []
        do {
            for pair in pairs {
                let configPath = ctx.orangeDir + "/" + pair.configName
                let launchPath = ctx.orangeDir + "/" + pair.launchName
                guard let configOriginal = readData(configPath),
                      let configObj = try JSONSerialization.jsonObject(with: configOriginal, options: [.mutableContainers]) as? NSMutableDictionary,
                      let launchOriginal = readData(launchPath),
                      let launchObj = try JSONSerialization.jsonObject(with: launchOriginal, options: [.mutableContainers]) as? NSMutableDictionary else {
                    throw ExtraAppError.failed(L("读取淘宝 Orange 缓存失败"))
                }
                try tbRewrite(configObj, enabled: enabled)
                let configData = try JSONSerialization.data(withJSONObject: configObj, options: [.sortedKeys])
                guard (try? JSONSerialization.jsonObject(with: configData)) != nil else {
                    throw ExtraAppError.failed(L("淘宝配置 JSON 校验失败"))
                }

                var found = 0
                try tbVisit(launchObj, enabled: enabled, found: &found, depth: 0)
                guard found == 1 else {
                    throw ExtraAppError.failed(L("淘宝启动缓存 TBUIKitConfig 数量异常（%@）", "\(found)"))
                }
                let launchData = try JSONSerialization.data(withJSONObject: launchObj, options: [.sortedKeys])
                guard (try? JSONSerialization.jsonObject(with: launchData)) != nil else {
                    throw ExtraAppError.failed(L("淘宝启动缓存 JSON 校验失败"))
                }

                guard writeDataAtomic(configData, configPath) else {
                    throw ExtraAppError.failed(L("写入淘宝配置失败：%@", pair.configName))
                }
                backups.append((configPath, configOriginal))
                if !writtenLaunch.contains(launchPath) {
                    guard writeDataAtomic(launchData, launchPath) else {
                        throw ExtraAppError.failed(L("写入淘宝启动缓存失败：%@", pair.launchName))
                    }
                    backups.append((launchPath, launchOriginal))
                    writtenLaunch.insert(launchPath)
                }
            }
        } catch {
            for (path, original) in backups { _ = writeDataAtomic(original, path) }
            throw error
        }
    }
}
