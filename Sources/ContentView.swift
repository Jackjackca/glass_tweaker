import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var showFolderPicker = false

    var body: some View {
        NavigationStack {
            List {
                statusSection
                toolsSection
                errorSection
                carrierSection
                wechatSection
                qqSection
                extraAppsSection
                aboutSection
            }
            .listStyle(.insetGrouped)
            .refreshable {
                await model.bootstrap(force: true)
            }
            .navigationTitle("Glass Tweaker")
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    Task { await model.selectCarrier(url) }
                }
            }
            .task {
                if model.phase == .checking && !model.busy {
                    await model.bootstrap()
                }
            }
        }
    }

    // MARK: - 环境状态

    private var statusSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: environmentSymbol)
                    .font(.title2)
                    .foregroundStyle(environmentColor)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(environmentTitle)
                        .font(.headline)
                    if !environmentSubtitle.isEmpty {
                        Text(environmentSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text(L("环境状态"))
        }
    }

    // MARK: - 错误提示

    @ViewBuilder
    private var errorSection: some View {
        if let message = model.errorMessage {
            Section {
                Label {
                    Text(message)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }

                if model.phase != .needsCarrier {
                    Button {
                        Task { await model.bootstrap(force: true) }
                    } label: {
                        Label(L("重试"), systemImage: "arrow.clockwise")
                    }
                    .disabled(model.busy)
                }
            }
        }
    }

    // MARK: - 访问授权

    @ViewBuilder
    private var carrierSection: some View {
        if model.phase == .needsCarrier {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label(L("选择访问文件夹"), systemImage: "folder.badge.plus")
                        .font(.headline)

                    Text(L("系统需要一次文件夹授权才能读取微信、QQ 等应用数据。请选择「我的 iPhone」或「iCloud 云盘」里的任意文件夹，建议新建一个空文件夹（例如「液态玻璃」）。该文件夹不会被读取或修改。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        showFolderPicker = true
                    } label: {
                        Label(L("选择文件夹"), systemImage: "folder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.busy)
                }
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - 微信

    private var wechatSection: some View {
        Section {
            if model.phase == .checking || (model.phase == .ready && model.busy) {
                HStack {
                    wechatLabel
                    Spacer()
                    ProgressView()
                }
            } else {
                Toggle(isOn: Binding(
                    get: { model.switchOn },
                    set: { newValue in
                        Task { await model.setSwitch(newValue) }
                    }
                )) {
                    wechatLabel
                }
                .disabled(!model.canToggle)
            }

            if model.exptDirectories.count > 1 && model.phase == .ready {
                Picker(L("微信账号"), selection: Binding(
                    get: { model.selectedDirectory ?? model.accounts.first?.directory ?? "" },
                    set: { newValue in
                        Task { await model.selectDirectory(newValue) }
                    }
                )) {
                    ForEach(model.accounts) { account in
                        Text(menuTitle(for: account))
                            .tag(account.directory)
                    }
                }
                .pickerStyle(.menu)
            }
        } header: {
            Text(L("微信"))
        } footer: {
            wechatFooter
        }
    }

    private var wechatLabel: some View {
        HStack(spacing: 12) {
            Image("AppIconWeChat")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(L("微信"))
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var wechatFooter: some View {
        if let notice = model.notice {
            Text(notice)
                .foregroundStyle(.green)
        }
        if let info = model.accountInfo(for: model.selectedDirectory), !info.detail.isEmpty {
            Text(info.detail)
        }
    }

    // MARK: - QQ

    private var qqSection: some View {
        Section {
            if model.busy && !model.qq.loaded {
                HStack {
                    qqLabel
                    Spacer()
                    ProgressView()
                }
            } else {
                Toggle(isOn: Binding(
                    get: { model.qq.on },
                    set: { newValue in
                        Task { await model.setQQSwitch(newValue) }
                    }
                )) {
                    qqLabel
                }
                .disabled(!model.canToggleQQ)
            }

            if model.qq.available && !model.qq.selectedAccount.isEmpty {
                if model.qq.accounts.count > 1 {
                    Picker(selection: Binding(
                        get: { model.qq.selectedAccount },
                        set: { newValue in
                            Task { await model.selectQQAccount(newValue) }
                        }
                    )) {
                        ForEach(model.qq.accounts) { account in
                            Text(account.uin)
                                .tag(account.uin)
                        }
                    } label: {
                        Text(qqAccountLabel)
                    }
                    .pickerStyle(.menu)
                } else {
                    LabeledContent {
                        Text(model.qq.selectedAccount)
                    } label: {
                        Text(qqAccountLabel)
                    }
                }
            }
        } header: {
            Text("QQ")
        } footer: {
            qqFooter
        }
    }

    private var qqLabel: some View {
        HStack(spacing: 12) {
            Image("AppIconQQ")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text("QQ")
                HStack(spacing: 5) {
                    Circle()
                        .fill(qqStatusColor)
                        .frame(width: 7, height: 7)
                    Text(model.qq.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var qqFooter: some View {
        if let notice = model.qq.notice {
            Text(notice)
                .foregroundStyle(.green)
        }
        if let message = model.qq.errorMessage {
            Text(message)
                .foregroundStyle(.orange)
        }
        if model.qq.available && !model.qq.selectedAccount.isEmpty {
            if let info = model.qqAccountInfo(for: model.qq.selectedAccount), !info.detail.isEmpty {
                Text(info.detail)
            }
            Text(L("需使用标准模式与默认主题，仅底部导航栏生效"))
        }
    }

    // MARK: - 更多应用

    @ViewBuilder
    private var extraAppsSection: some View {
        if !model.extraApps.isEmpty {
            Section {
                ForEach(model.extraApps) { app in
                    extraAppRow(app)
                }
            } header: {
                Text(L("更多应用"))
            } footer: {
                Text(L("切换前请先彻底退出对应应用"))
            }
        }
    }

    private func extraAppRow(_ app: ExtraAppInfo) -> some View {
        Toggle(isOn: Binding(
            get: { app.enabled },
            set: { newValue in
                Task { await model.setExtraEnabled(app.id, newValue) }
            }
        )) {
            HStack(spacing: 12) {
                Image(extraIconAsset(app.id))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .opacity(app.available ? 1 : 0.45)

                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(extraStatusColor(app))
                            .frame(width: 7, height: 7)
                        Text(app.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let message = app.errorMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let notice = app.notice {
                        Text(notice)
                            .font(.caption)
                            .foregroundStyle(.green)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !app.available && !app.detail.isEmpty {
                        Text(app.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .disabled(!model.canToggleExtra(app))
    }

    private func extraIconAsset(_ id: String) -> String {
        switch id {
        case "bili": return "AppIconBili"
        case "xhs": return "AppIconXHS"
        case "weibo": return "AppIconWeibo"
        case "taobao": return "AppIconTaobao"
        default: return "AppIconBrand"
        }
    }

    // MARK: - 工具与帮助

    private var toolsSection: some View {
        Section {
            Button {
                Task { await model.bootstrap(force: true) }
            } label: {
                HStack {
                    Label(L("重载缓存"), systemImage: "arrow.clockwise")
                    Spacer()
                    if model.busy {
                        ProgressView()
                    }
                }
            }
            .disabled(model.busy)

            NavigationLink {
                GuideView()
            } label: {
                Label(L("使用方法"), systemImage: "list.number")
            }

            if model.phase == .failed || model.errorMessage != nil {
                NavigationLink {
                    DiagnosticView(text: model.diagnosticText)
                } label: {
                    Label(L("技术详情"), systemImage: "stethoscope")
                }
            }
        }
    }

    // MARK: - 关于

    private var aboutSection: some View {
        Section {
            LabeledContent {
                Text(appVersion)
            } label: {
                Text(L("版本"))
            }
        } footer: {
            Text(L("永远开心") + "❤️")
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    // MARK: - 状态辅助

    private var environmentTitle: String {
        switch model.phase {
        case .checking:
            return L("正在检测环境…")
        case .ready:
            return L("当前环境可修改")
        case .needsCarrier, .failed:
            return L("当前环境不可修改")
        }
    }

    private var environmentSubtitle: String {
        switch model.phase {
        case .checking, .ready:
            return ""
        case .needsCarrier:
            return L("需要选择访问文件夹")
        case .failed:
            return L("暂时不可用")
        }
    }

    private var environmentSymbol: String {
        switch model.phase {
        case .checking:
            return "hourglass"
        case .ready:
            return "checkmark.seal.fill"
        case .needsCarrier:
            return "folder.badge.plus"
        case .failed:
            return "xmark.octagon.fill"
        }
    }

    private var environmentColor: Color {
        switch model.phase {
        case .checking:
            return .secondary
        case .ready:
            return .green
        case .needsCarrier:
            return .orange
        case .failed:
            return .red
        }
    }

    private var statusText: String {
        switch model.phase {
        case .checking:
            return L("正在检测…")
        case .needsCarrier:
            return L("需要选择访问文件夹")
        case .failed:
            return L("暂时不可用")
        case .ready:
            guard model.switchLoaded else { return L("正在读取…") }
            return model.switchOn ? L("已开启") : L("未开启")
        }
    }

    private var statusColor: Color {
        switch model.phase {
        case .checking:
            return .secondary
        case .needsCarrier:
            return .orange
        case .failed:
            return .red
        case .ready:
            return model.switchOn ? .green : .secondary
        }
    }

    private var qqStatusColor: Color {
        if !model.qq.available {
            return .gray
        }
        return model.qq.on ? .green : .secondary
    }

    private func extraStatusColor(_ app: ExtraAppInfo) -> Color {
        if !app.available { return .gray }
        return app.enabled ? .green : .secondary
    }

    private var qqAccountLabel: String {
        if let info = model.qqAccountInfo(for: model.qq.selectedAccount), !info.nickname.isEmpty {
            return L("QQ 账号（%@）", info.nickname)
        }
        return L("QQ 账号")
    }

    private func menuTitle(for account: AppModel.AccountInfo) -> String {
        if !account.nickname.isEmpty && !account.wechatId.isEmpty && account.nickname != account.wechatId {
            return "\(account.nickname)（\(account.wechatId)）"
        }
        return account.label
    }
}

// MARK: - 使用方法页

private struct GuideView: View {
    var body: some View {
        List {
            Section {
                stepRow(number: 1, title: L("彻底退出要修改的应用"), detail: L("上滑清除微信、QQ、淘宝、微博或小红书的后台，确保它没有在运行"))
                stepRow(number: 2, title: L("打开对应开关"), detail: L("工具会自动写入或还原对应应用的配置（多账号可分别切换）"))
                stepRow(number: 3, title: L("重新打开应用"), detail: L("微信/QQ/微博查看底栏，其他应用查看对应页面的液态玻璃效果"))
            } footer: {
                Text(L("仅修改应用本地实验/灰度配置，不会修改安装包。QQ 需标准模式与默认主题；小红书需 iOS 27.1 及以上；部分应用需保持最新版本并在退出后生效。"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L("使用方法"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepRow(number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "\(number).circle.fill")
                .font(.title3)
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 技术详情页

private struct DiagnosticView: View {
    let text: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button {
                    UIPasteboard.general.string = text
                } label: {
                    Label(L("复制技术信息"), systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding()
        }
        .navigationTitle(L("技术详情"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
