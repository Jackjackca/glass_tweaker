//
//  ExtraAppsMore.swift
//  更多应用支持：哔哩哔哩（国内版 / 国际版）。
//  B 站 dd_core_data 补丁逻辑参考 GlassForSlabs（GPL-3.0-or-later）。
//

import Foundation
import CoreFoundation
import SQLite3
#if canImport(Darwin)
import Darwin
#endif

// MARK: - 通用辅助

extension ExtraAppsStore {
    private static let extraBackupRoot = "ExtraBackups"

    static func extraBackupDir(_ name: String) -> String {
        let docs = NSHomeDirectory() + "/Documents"
        let dir = docs + "/" + extraBackupRoot + "/" + name
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return dir
    }

    static func extraMachineModel() -> String? {
        var size = 0
        guard sysctlbyname("hw.machine", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.machine", &value, &size, nil, 0) == 0 else { return nil }
        return value.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }

    static func extraIsFrozen(_ path: String) -> Bool {
        var st = stat()
        guard lstat(path, &st) == 0 else { return false }
        return (st.st_flags & UInt32(UF_IMMUTABLE)) != 0 || (st.st_mode & 0o222) == 0
    }

    @discardableResult
    static func extraSetFrozen(_ path: String, _ frozen: Bool) -> Bool {
        var st = stat()
        guard lstat(path, &st) == 0 else { return false }
        if frozen {
            _ = chmod(path, st.st_mode & ~0o222)
            var rc = chflags(path, UInt32(UF_IMMUTABLE))
            if rc != 0 {
                let fd = open(path, O_RDONLY | O_CLOEXEC)
                if fd >= 0 {
                    rc = fchflags(fd, UInt32(UF_IMMUTABLE))
                    close(fd)
                }
            }
            guard lstat(path, &st) == 0 else { return false }
            return (st.st_flags & UInt32(UF_IMMUTABLE)) != 0
        } else {
            var rc = chflags(path, 0)
            if rc != 0 {
                let fd = open(path, O_RDONLY | O_CLOEXEC)
                if fd >= 0 {
                    rc = fchflags(fd, UInt32(UF_IMMUTABLE))
                    close(fd)
                }
            }
            _ = chmod(path, (st.st_mode & 0o777) | 0o200)
            guard lstat(path, &st) == 0 else { return false }
            return (st.st_flags & UInt32(UF_IMMUTABLE)) == 0 && (st.st_mode & 0o222) != 0
        }
    }

    static func extraWritePreservingMode(_ data: Data, _ path: String) -> Bool {
        var st = stat()
        let had = lstat(path, &st) == 0
        if had && extraIsFrozen(path) {
            _ = extraSetFrozen(path, false)
            _ = lstat(path, &st)
        }
        var mode: mode_t = had ? (st.st_mode & 0o777) : 0o644
        if (mode & 0o222) == 0 { mode |= 0o200 }
        return writeDataAtomic(data, path, permissions: Int(mode))
    }
}

// MARK: - 哔哩哔哩（国内版 / 国际版）

extension ExtraAppsStore {
    static let biliEnabledKey = "dd.adaptive_layout.enabled"
    static let biliModelsKey = "adaptive_layout.ios_models"
    static let biliDefaultModel = "iPhone19,4"
    static let biliPinVersion = 999999
    static let biliPlistRel = "Library/Preferences/dd_core_data.plist"
    static let biliBackupName = "dd_core_data.glassbackup.plist"

    private static func biliPlistPath(_ container: String) -> String {
        return container + "/" + biliPlistRel
    }

    private static func biliBackupPath(_ container: String) -> String {
        return container + "/Library/Preferences/" + biliBackupName
    }

    private static func biliReadProd(_ data: Data) -> (plist: NSMutableDictionary, json: NSMutableDictionary, list: NSMutableArray, prodVersion: String?, jsonVersion: Any?)? {
        var format = PropertyListSerialization.PropertyListFormat.binary
        guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: &format),
              let root = obj as? NSMutableDictionary,
              let prodString = root["prod_data"] as? String,
              let jsonData = prodString.data(using: .utf8),
              let jsonObj = try? JSONSerialization.jsonObject(with: jsonData, options: [.mutableContainers]),
              let json = jsonObj as? NSMutableDictionary,
              let listObj = json["list"] as? NSMutableArray else { return nil }
        return (root, json, listObj, root["prod_version"] as? String, json["v"])
    }

    private static func biliEntry(_ entry: Any) -> NSMutableDictionary? {
        return (entry as? NSDictionary)?.mutableCopy() as? NSMutableDictionary
    }

    private static func biliState(_ data: Data, model: String) -> (parsed: Bool, enabled: Bool, modelOk: Bool) {
        guard let prod = biliReadProd(data) else { return (false, false, false) }
        var enabled = false
        var modelOk = false
        for item in prod.list {
            guard let e = item as? NSDictionary,
                  let name = e["n"] as? String,
                  let value = e["v"] as? String else { continue }
            if name == biliEnabledKey { enabled = value == "true" }
            if name == biliModelsKey,
               let arrData = value.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: arrData) as? [String] {
                modelOk = arr.contains(model)
            }
        }
        return (true, enabled, modelOk)
    }

    static func biliLocate() -> (container: String, bundleID: String)? {
        let targets: [(String, String, String)] = [
            ("tv.danmaku.bilianime", "glasstweaker.container.bili", "Library/Preferences/tv.danmaku.bilianime.plist"),
            ("com.bilibili.inter", "glasstweaker.container.biliintl", "Library/Preferences/com.bilibili.inter.plist"),
        ]
        for (bundleID, cacheKey, prefs) in targets {
            let groups = [["Library/Preferences/dd_core_data.plist", prefs]]
            if let container = WCAppContainerFind(cacheKey, groups, nil) {
                return (container, bundleID)
            }
        }
        return nil
    }

    static func biliProbe() -> ProbeResult {
        guard let container = biliLocate()?.container else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"))
        }
        guard let model = extraMachineModel() else {
            return ProbeResult(available: false, enabled: false, status: L("无法读取机型"))
        }
        guard let data = readData(biliPlistPath(container)) else {
            return ProbeResult(available: false, enabled: false, status: L("未检测到应用"),
                               detail: L("未找到 dd_core_data.plist，请先打开哔哩哔哩一次并完全退出"))
        }
        let state = biliState(data, model: model)
        guard state.parsed else {
            return ProbeResult(available: false, enabled: false, status: L("配置格式不兼容"),
                               detail: L("dd_core_data.plist 缺少 prod_data"))
        }
        let on = state.enabled && state.modelOk
        return ProbeResult(available: true, enabled: on, status: on ? L("已开启") : L("未开启"),
                           detail: L("prod_data %@，机型 %@", state.enabled ? L("已开") : L("未开"), state.modelOk ? L("已加入") : L("未加入")))
    }

    static func biliApply(_ enabled: Bool) throws {
        guard let container = biliLocate()?.container else {
            throw ExtraAppError.failed(L("未找到哔哩哔哩数据容器"))
        }
        guard let model = extraMachineModel() else {
            throw ExtraAppError.failed(L("无法读取设备机型"))
        }
        let plistPath = biliPlistPath(container)
        let backupPath = biliBackupPath(container)
        guard let original = readData(plistPath) else {
            throw ExtraAppError.failed(L("未找到 dd_core_data.plist，请先打开哔哩哔哩一次并完全退出"))
        }
        if !enabled {
            if extraIsFrozen(plistPath) { _ = extraSetFrozen(plistPath, false) }
            if let backup = readData(backupPath), backup.count > 0 {
                guard extraWritePreservingMode(backup, plistPath) else {
                    throw ExtraAppError.failed(L("还原哔哩哔哩原始配置失败"))
                }
                guard readData(plistPath) == backup else {
                    throw ExtraAppError.failed(L("还原后回读不一致"))
                }
                return
            }
            guard let prod = biliReadProd(original) else {
                throw ExtraAppError.failed(L("dd_core_data.plist 结构不兼容"))
            }
            var found = false
            for (idx, item) in prod.list.enumerated() {
                guard let e = biliEntry(item), (e["n"] as? String) == biliEnabledKey else { continue }
                e["v"] = "false"
                prod.list[idx] = e
                found = true
                break
            }
            if !found {
                prod.list.add(["n": biliEnabledKey, "v": "false", "pv": 42469] as NSDictionary)
            }
            guard let outJSON = try? JSONSerialization.data(withJSONObject: prod.json, options: [.sortedKeys]),
                  let outStr = String(data: outJSON, encoding: .utf8) else {
                throw ExtraAppError.failed(L("序列化关闭配置失败"))
            }
            prod.plist["prod_data"] = outStr
            guard let out = try? PropertyListSerialization.data(fromPropertyList: prod.plist, format: .binary, options: 0) else {
                throw ExtraAppError.failed(L("生成关闭配置失败"))
            }
            guard extraWritePreservingMode(out, plistPath) else {
                throw ExtraAppError.failed(L("写入关闭配置失败"))
            }
            let chk = biliState(out, model: model)
            guard chk.parsed, !chk.enabled else {
                _ = extraWritePreservingMode(original, plistPath)
                throw ExtraAppError.failed(L("关闭后回读校验失败，已恢复原配置"))
            }
            return
        }

        // 开启：首次备份原配置
        if !fileExists(backupPath) {
            _ = writeDataAtomic(original, backupPath)
        }
        guard let prod = biliReadProd(original) else {
            throw ExtraAppError.failed(L("dd_core_data.plist 结构不兼容"))
        }
        var hitIndex = -1
        var modelsIndex = -1
        for (idx, item) in prod.list.enumerated() {
            guard let e = item as? NSDictionary, let name = e["n"] as? String else { continue }
            if name == biliEnabledKey { hitIndex = idx }
            if name == biliModelsKey { modelsIndex = idx }
        }
        if hitIndex >= 0, let e = biliEntry(prod.list[hitIndex]) {
            e["v"] = "true"
            prod.list[hitIndex] = e
        } else {
            prod.list.add(["n": biliEnabledKey, "v": "true", "pv": 42469] as NSDictionary)
        }
        if modelsIndex < 0 {
            let initial = "[\"\(biliDefaultModel)\",\"\(model)\"]"
            prod.list.add(["n": biliModelsKey, "v": initial, "pv": 42469] as NSDictionary)
        } else if let e = biliEntry(prod.list[modelsIndex]) {
            let ms = e["v"] as? String ?? "[]"
            var models: [String] = []
            if let d = ms.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: d) as? [String] {
                models = arr
            } else {
                throw ExtraAppError.failed(L("adaptive_layout.ios_models 解析失败"))
            }
            if !models.contains(model) {
                models.append(model)
                guard let md = try? JSONSerialization.data(withJSONObject: models, options: []),
                      let mstr = String(data: md, encoding: .utf8) else {
                    throw ExtraAppError.failed(L("序列化机型白名单失败"))
                }
                e["v"] = mstr
                prod.list[modelsIndex] = e
            }
        }
        prod.json["v"] = NSNumber(value: biliPinVersion)
        prod.json["list"] = prod.list
        guard let outJSON = try? JSONSerialization.data(withJSONObject: prod.json, options: []),
              let outStr = String(data: outJSON, encoding: .utf8) else {
            throw ExtraAppError.failed(L("序列化 prod_data 失败"))
        }
        prod.plist["prod_data"] = outStr
        prod.plist["prod_version"] = "\(biliPinVersion)"
        guard let out = try? PropertyListSerialization.data(fromPropertyList: prod.plist, format: .binary, options: 0) else {
            throw ExtraAppError.failed(L("生成新配置失败"))
        }
        guard extraWritePreservingMode(out, plistPath) else {
            throw ExtraAppError.failed(L("写入配置失败"))
        }
        guard let readback = readData(plistPath) else {
            _ = extraWritePreservingMode(original, plistPath)
            throw ExtraAppError.failed(L("回读配置失败，已恢复原配置"))
        }
        let chk = biliState(readback, model: model)
        let versionOk = (try? biliReadProd(readback)).flatMap { prod in
            return prod.prodVersion == "\(biliPinVersion)"
                && (prod.jsonVersion as? NSNumber)?.intValue == biliPinVersion
        } ?? false
        guard chk.parsed, chk.enabled, chk.modelOk, versionOk else {
            _ = extraWritePreservingMode(original, plistPath)
            throw ExtraAppError.failed(L("回读校验失败，已恢复原配置"))
        }
    }
}
