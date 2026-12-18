import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 视觉主题（深色极光 + 玻璃面板，与原版浅色分组卡片区分）

private enum GlassTheme {
    static let ink = Color(red: 0.02, green: 0.12, blue: 0.10)
    static let bgTop = Color(red: 0.055, green: 0.075, blue: 0.135)
    static let bgBottom = Color(red: 0.015, green: 0.025, blue: 0.055)
    static let mint = Color(red: 0.31, green: 0.94, blue: 0.82)
    static let violet = Color(red: 0.55, green: 0.45, blue: 1.0)
    static let amber = Color(red: 1.0, green: 0.76, blue: 0.36)
    static let coral = Color(red: 1.0, green: 0.45, blue: 0.45)
    static let panel = Color.white.opacity(0.06)
    static let strokeTop = Color.white.opacity(0.20)
    static let strokeBottom = Color.white.opacity(0.04)
    static let hairline = Color.white.opacity(0.08)
    static let textPrimary = Color.white.opacity(0.95)
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.38)
}

private struct GlassCardModifier: ViewModifier {
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(GlassTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [GlassTheme.strokeTop, GlassTheme.strokeBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

private extension View {
    func glassCard(radius: CGFloat = 26) -> some View {
        modifier(GlassCardModifier(radius: radius))
    }
}

private struct GlassSwitch: View {
    let isOn: Bool
    let disabled: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(isOn ? GlassTheme.mint : Color.white.opacity(0.10))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(isOn ? 0.0 : 0.16), lineWidth: 1)
                    )
                    .frame(width: 52, height: 30)

                Circle()
                    .fill(Color.white)
                    .frame(width: 24, height: 24)
                    .shadow(color: Color.black.opacity(0.28), radius: 3, y: 1)
                    .offset(x: isOn ? 25 : 3)
            }
            .frame(width: 52, height: 30)
            .shadow(color: isOn ? GlassTheme.mint.opacity(0.45) : .clear, radius: 7)
            .opacity(disabled ? 0.45 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(isOn ? L("已开启") : L("未开启")))
        .accessibilityAddTraits(isOn ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var showFolderPicker = false
    @State private var showTechnical = false

    var body: some View {
        NavigationStack {
            ZStack {
                canvas

                ScrollView {
                    VStack(spacing: 18) {
                        if model.phase == .ready || model.switchLoaded || model.qq.loaded {
                            instructionsCard
                        }

                        statusCard
                        qqCard
                        if !model.extraApps.isEmpty {
                            extraAppsCard
                        }

                        if model.phase == .needsCarrier {
                            carrierCard
                        }

                        if let message = model.errorMessage {
                            errorCard(message)
                        }

                        if model.phase == .failed || model.errorMessage != nil {
                            technicalSection
                        }

                        footer
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 30)
                }
                .refreshable {
                    await model.bootstrap(force: true)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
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
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - 背景

    private var canvas: some View {
        ZStack {
            LinearGradient(
                colors: [GlassTheme.bgTop, GlassTheme.bgBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            Circle()
                .fill(GlassTheme.violet.opacity(0.28))
                .frame(width: 340, height: 340)
                .blur(radius: 100)
                .offset(x: 160, y: -300)

            Circle()
                .fill(GlassTheme.mint.opacity(0.18))
                .frame(width: 320, height: 320)
                .blur(radius: 110)
                .offset(x: -170, y: 320)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var glassDivider: some View {
        Rectangle()
            .fill(GlassTheme.hairline)
            .frame(height: 1)
            .padding(.vertical, 14)
    }

    // MARK: - 主开关卡片

    private var statusCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image("AppIconWeChat")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.20), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(L("微信"))
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(GlassTheme.textPrimary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                            .shadow(color: statusColor.opacity(0.7), radius: 4)
                        Text(statusText)
                            .font(.subheadline)
                            .foregroundStyle(GlassTheme.textSecondary)
                    }
                }

                Spacer(minLength: 8)

                if model.phase == .checking || (model.phase == .ready && model.busy) {
                    ProgressView()
                        .tint(GlassTheme.mint)
                        .frame(width: 52)
                } else {
                    GlassSwitch(
                        isOn: model.switchOn,
                        disabled: !model.canToggle,
                        label: L("微信液态玻璃开关")
                    ) {
                        Task { await model.setSwitch(!model.switchOn) }
                    }
                }
            }

            if let notice = model.notice {
                glassDivider
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(GlassTheme.mint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if model.exptDirectories.count > 1 && model.phase == .ready {
                glassDivider
                HStack(spacing: 10) {
                    Label(L("微信账号"), systemImage: "person.2")
                        .font(.subheadline)
                        .foregroundStyle(GlassTheme.textSecondary)
                    Spacer(minLength: 8)
                    Menu {
                        ForEach(model.accounts) { account in
                            Button {
                                Task { await model.selectDirectory(account.directory) }
                            } label: {
                                if account.directory == model.selectedDirectory {
                                    Label(menuTitle(for: account), systemImage: "checkmark")
                                } else {
                                    Text(menuTitle(for: account))
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(accountTitle)
                                .lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(GlassTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .disabled(model.busy)
                }
                if let info = model.accountInfo(for: model.selectedDirectory),
                   !info.detail.isEmpty {
                    Text(info.detail)
                        .font(.caption)
                        .foregroundStyle(GlassTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 2)
                }
            }
        }
        .padding(18)
        .glassCard()
    }

    // MARK: - QQ 开关卡片

    private var qqCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image("AppIconQQ")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.20), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text("QQ")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(GlassTheme.textPrimary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(qqStatusColor)
                            .frame(width: 8, height: 8)
                            .shadow(color: qqStatusColor.opacity(0.7), radius: 4)
                        Text(model.qq.status)
                            .font(.subheadline)
                            .foregroundStyle(GlassTheme.textSecondary)
                    }
                }

                Spacer(minLength: 8)

                if model.busy && !model.qq.loaded {
                    ProgressView()
                        .tint(GlassTheme.mint)
                        .frame(width: 52)
                } else {
                    GlassSwitch(
                        isOn: model.qq.on,
                        disabled: !model.canToggleQQ,
                        label: L("QQ 液态玻璃开关")
                    ) {
                        Task { await model.setQQSwitch(!model.qq.on) }
                    }
                }
            }

            if let notice = model.qq.notice {
                glassDivider
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(GlassTheme.mint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let message = model.qq.errorMessage {
                glassDivider
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(GlassTheme.amber)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if model.qq.available && !model.qq.selectedAccount.isEmpty {
                glassDivider
                HStack(spacing: 10) {
                    Label(L("QQ 账号"), systemImage: "person.2")
                        .font(.subheadline)
                        .foregroundStyle(GlassTheme.textSecondary)
                    Spacer(minLength: 8)
                    if model.qq.accounts.count > 1 {
                        Menu {
                            ForEach(model.qq.accounts) { account in
                                Button {
                                    Task { await model.selectQQAccount(account.uin) }
                                } label: {
                                    if account.uin == model.qq.selectedAccount {
                                        Label(qqMenuTitle(for: account), systemImage: "checkmark")
                                    } else {
                                        Text(qqMenuTitle(for: account))
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(qqAccountTitle)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                            }
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(GlassTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                        }
                        .disabled(model.busy)
                    } else {
                        Text(qqAccountTitle)
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundStyle(GlassTheme.textPrimary)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    }
                }
                if let info = model.qqAccountInfo(for: model.qq.selectedAccount),
                   !info.detail.isEmpty {
                    Text(info.detail)
                        .font(.caption)
                        .foregroundStyle(GlassTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 2)
                }
                Text(L("需使用标准模式与默认主题，仅底部导航栏生效"))
                    .font(.caption)
                    .foregroundStyle(GlassTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
            }
        }
        .padding(18)
        .glassCard()
    }

    // MARK: - 更多应用卡片

    private var extraAppsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("更多应用"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(GlassTheme.textPrimary)
                Spacer()
                Text(L("切换前请先彻底退出对应应用"))
                    .font(.caption2)
                    .foregroundStyle(GlassTheme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                ForEach(model.extraApps) { app in
                    extraAppTile(app)
                }
            }
        }
        .padding(18)
        .glassCard()
    }

    private func extraAppTile(_ app: ExtraAppInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(extraIconAsset(app.id))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
                    .opacity(app.available ? 1 : 0.5)

                Spacer(minLength: 0)

                GlassSwitch(
                    isOn: app.enabled,
                    disabled: !model.canToggleExtra(app),
                    label: L("%@液态玻璃开关", app.name)
                ) {
                    Task { await model.setExtraEnabled(app.id, !app.enabled) }
                }
            }

            Text(app.name)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(GlassTheme.textPrimary)
                .lineLimit(1)

            HStack(spacing: 5) {
                Circle()
                    .fill(extraStatusColor(app))
                    .frame(width: 6, height: 6)
                Text(app.status)
                    .font(.caption2)
                    .foregroundStyle(GlassTheme.textSecondary)
                    .lineLimit(1)
            }

            if let message = app.errorMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(GlassTheme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let notice = app.notice {
                Text(notice)
                    .font(.caption2)
                    .foregroundStyle(GlassTheme.mint)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !app.available && !app.detail.isEmpty {
                Text(app.detail)
                    .font(.caption2)
                    .foregroundStyle(GlassTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func extraIconAsset(_ id: String) -> String {
        switch id {
        case "taobao": return "AppIconTaobao"
        case "weibo": return "AppIconWeibo"
        case "xhs": return "AppIconXHS"
        case "bili": return "AppIconBili"
        case "dp": return "AppIconDP"
        default: return "AppIconBrand"
        }
    }

    private func extraStatusColor(_ app: ExtraAppInfo) -> Color {
        if !app.available { return GlassTheme.textTertiary }
        return app.enabled ? GlassTheme.mint : GlassTheme.textSecondary
    }

    // MARK: - 选择访问文件夹

    private var carrierCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(GlassTheme.mint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(GlassTheme.mint.opacity(0.12)))
                Text(L("选择访问文件夹"))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(GlassTheme.textPrimary)
            }

            Text(L("系统需要一次文件夹授权才能读取微信、QQ 等应用数据。请选择「我的 iPhone」或「iCloud 云盘」里的任意文件夹，建议新建一个空文件夹（例如「液态玻璃」）。该文件夹不会被读取或修改。"))
                .font(.subheadline)
                .foregroundStyle(GlassTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                showFolderPicker = true
            } label: {
                Label(L("选择文件夹"), systemImage: "folder")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(GlassTheme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(GlassTheme.mint))
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .opacity(model.busy ? 0.6 : 1)
        }
        .padding(18)
        .glassCard()
    }

    // MARK: - 错误提示

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(GlassTheme.amber)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(GlassTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.phase != .needsCarrier {
                Button {
                    Task { await model.bootstrap(force: true) }
                } label: {
                    Label(L("重试"), systemImage: "arrow.clockwise")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(GlassTheme.amber)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(GlassTheme.amber.opacity(0.14)))
                        .overlay(Capsule().stroke(GlassTheme.amber.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
                .opacity(model.busy ? 0.6 : 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(GlassTheme.amber.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(GlassTheme.amber.opacity(0.32), lineWidth: 1)
        )
    }

    // MARK: - 使用步骤

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Label {
                    Text(L("使用方法"))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(GlassTheme.textPrimary)
                } icon: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(GlassTheme.mint)
                }
                Spacer(minLength: 8)
                refreshButton
            }

            VStack(alignment: .leading, spacing: 14) {
                stepRow(number: 1, title: L("彻底退出要修改的应用"), detail: L("上滑清除微信、QQ、淘宝、微博或小红书的后台，确保它没有在运行"))
                stepRow(number: 2, title: L("打开对应开关"), detail: L("工具会自动写入或还原对应应用的配置（多账号可分别切换）"))
                stepRow(number: 3, title: L("重新打开应用"), detail: L("微信/QQ/微博查看底栏，其他应用查看对应页面的液态玻璃效果"))
            }

            Rectangle()
                .fill(GlassTheme.hairline)
                .frame(height: 1)

            Text(L("仅修改应用本地实验/灰度配置，不会修改安装包。QQ 需标准模式与默认主题；官方小红书需 iOS 27.1+（注入 XHSLiquid 插件则不限）；部分应用需保持最新版本并在退出后生效。"))
                .font(.caption)
                .foregroundStyle(GlassTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .glassCard()
    }

    private var refreshButton: some View {
        Button {
            Task { await model.bootstrap(force: true) }
        } label: {
            HStack(spacing: 6) {
                if model.busy && model.phase != .ready {
                    ProgressView()
                        .controlSize(.small)
                        .tint(GlassTheme.mint)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                }
                Text(L("重载缓存"))
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(GlassTheme.mint)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(GlassTheme.mint.opacity(0.12)))
            .overlay(Capsule().stroke(GlassTheme.mint.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
        .opacity(model.busy ? 0.6 : 1)
    }

    private func stepRow(number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(GlassTheme.mint)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(GlassTheme.mint.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(GlassTheme.mint.opacity(0.35), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(GlassTheme.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(GlassTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 技术详情（仅出错时显示，默认收起）

    private var technicalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showTechnical.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text(L("技术详情"))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(showTechnical ? 180 : 0))
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(GlassTheme.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showTechnical {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.diagnosticText)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(GlassTheme.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        UIPasteboard.general.string = model.diagnosticText
                    } label: {
                        Label(L("复制技术信息"), systemImage: "doc.on.doc")
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                            .foregroundStyle(GlassTheme.mint)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .glassCard(radius: 18)
    }

    // MARK: - 底部：版权与版本

    private var footer: some View {
        VStack(spacing: 4) {
            Text("Copyright © 2026 zhosix")
                .font(.system(.footnote, design: .rounded).weight(.medium))
                .foregroundStyle(GlassTheme.textSecondary)
            Text(L("版本 %@", appVersion))
                .font(.caption2)
                .foregroundStyle(GlassTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    // MARK: - 样式辅助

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
            return GlassTheme.textTertiary
        case .needsCarrier:
            return GlassTheme.amber
        case .failed:
            return GlassTheme.coral
        case .ready:
            return model.switchOn ? GlassTheme.mint : GlassTheme.textTertiary
        }
    }

    private var qqStatusColor: Color {
        if !model.qq.available {
            return GlassTheme.textTertiary
        }
        return model.qq.on ? GlassTheme.mint : GlassTheme.textTertiary
    }

    private var accountTitle: String {
        if let info = model.accountInfo(for: model.selectedDirectory) {
            return info.label
        }
        return L("选择账号")
    }

    private var qqAccountTitle: String {
        if let info = model.qqAccountInfo(for: model.qq.selectedAccount) {
            return info.label
        }
        return model.qq.selectedAccount
    }

    private func qqMenuTitle(for account: AppModel.QQAccount) -> String {
        if !account.nickname.isEmpty && account.nickname != account.uin {
            return "\(account.nickname)（\(account.uin)）"
        }
        return account.label
    }

    private func menuTitle(for account: AppModel.AccountInfo) -> String {
        if !account.nickname.isEmpty && !account.wechatId.isEmpty && account.nickname != account.wechatId {
            return "\(account.nickname)（\(account.wechatId)）"
        }
        return account.label
    }
}
