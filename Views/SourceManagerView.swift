import SwiftUI

struct SourceManagerView: View {
    @Environment(SourceManager.self) private var sourceManager
    @State private var settingsViewModel = SourceSettingsViewModel()
    @State private var showPassportSheet = false
    @State private var passportInput = ""
    @State private var passportError: String?
    @State private var isVerifying = false

    private var browserProviders: [any ResourceProvider] {
        sourceManager.providers
            .filter { isBrowserProvider($0) }
            .sorted(by: sortProviders)
    }

    private var standardProviders: [any ResourceProvider] {
        sourceManager.providers
            .filter { !isBrowserProvider($0) }
            .sorted(by: sortProviders)
    }

    private func isBrowserProvider(_ provider: any ResourceProvider) -> Bool {
        PlayerViewModel.browserPlaybackSourceKeys.contains(provider.sourceKey)
    }

    private func sortProviders(_ lhs: any ResourceProvider, _ rhs: any ResourceProvider) -> Bool {
        lhs.sourceName.localizedStandardCompare(rhs.sourceName) == .orderedAscending
    }

    var body: some View {
        @Bindable var vm = settingsViewModel

        VStack(spacing: 0) {
            // Top bar: add source + refresh
            HStack(spacing: 8) {
                TextField("输入源配置URL", text: $vm.sourceURLInput)
                    .textFieldStyle(.roundedBorder)

                Button {
                    Task { await vm.addSource(to: sourceManager) }
                } label: {
                    Label("添加", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).tint(.orange)
                .disabled(vm.sourceURLInput.trimmingCharacters(in: .whitespaces).isEmpty)

                Divider().frame(height: 20)

                Button {
                    Task { await sourceManager.reloadAllSources() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(sourceManager.isLoading)

                Button {
                    if sourceManager.isRemoteUnlocked {
                        Task { await sourceManager.reloadAllSources() }
                    } else {
                        passportInput = ""
                        passportError = nil
                        showPassportSheet = true
                    }
                } label: {
                    Label(
                        sourceManager.isRemoteUnlocked ? "已同步" : "远程同步",
                        systemImage: sourceManager.isRemoteUnlocked ? "lock.open.fill" : "lock.fill"
                    )
                }
                .buttonStyle(.bordered)
                .tint(sourceManager.isRemoteUnlocked ? .green : .orange)
                .disabled(sourceManager.isLoading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            // Status
            HStack(spacing: 12) {
                if !sourceManager.loadStatus.isEmpty {
                    Text(sourceManager.loadStatus)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let error = sourceManager.errorMessage {
                    Text(error).foregroundStyle(.red).font(.caption).lineLimit(1)
                }
                Spacer()
                let remoteCount = sourceManager.providers.filter {
                    sourceManager.providerOrigins[$0.sourceKey] == "remote"
                }.count
                let localCount = sourceManager.providers.count - remoteCount
                Text("\(sourceManager.providers.count) 个源（网页型 \(browserProviders.count) + 标准 \(standardProviders.count)，GitHub远程 \(remoteCount) + 本地 \(localCount)，已隐藏 \(sourceManager.unavailableProviders.count)）")
                    .font(.caption).foregroundStyle(.secondary)

                Button {
                    Task { await vm.checkHealth(of: sourceManager) }
                } label: {
                    Label("健康检测", systemImage: "heart.text.square")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .disabled(vm.isChecking)

                if vm.isChecking { ProgressView().scaleEffect(0.6) }
                if sourceManager.isValidatingProviders {
                    ProgressView().scaleEffect(0.6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            Rectangle().fill(.quaternary).frame(height: 1)

            // Provider list
            List {
                if !browserProviders.isEmpty {
                    Section {
                        ForEach(Array(browserProviders.enumerated()), id: \.element.sourceKey) { _, provider in
                            providerRow(provider, removeAction: {
                                vm.removeProvider(key: provider.sourceKey, from: sourceManager)
                            })
                        }
                    } header: {
                        Text("网页型源")
                    } footer: {
                        Text("这类源使用站内网页播放，不走直链视频播放器。")
                    }
                }

                if !standardProviders.isEmpty {
                    Section {
                        ForEach(Array(standardProviders.enumerated()), id: \.element.sourceKey) { _, provider in
                            providerRow(provider, removeAction: {
                                vm.removeProvider(key: provider.sourceKey, from: sourceManager)
                            })
                        }
                    } header: {
                        Text("标准源")
                    }
                }

                if !sourceManager.unavailableProviders.isEmpty {
                    Section {
                        ForEach(sourceManager.unavailableProviders) { provider in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Image(systemName: "eye.slash")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                    Text(provider.name)
                                        .font(.body)
                                    Text("已隐藏")
                                        .font(.system(size: 9))
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(Color.red.opacity(0.15))
                                        .foregroundStyle(.red)
                                        .clipShape(Capsule())
                                }
                                Text(provider.reason)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Text(provider.baseURL)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("已隐藏失效源")
                    } footer: {
                        Text("这些源最近一次验证没有通过，默认不参与搜索、首页和播放。")
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .overlay {
                if sourceManager.isLoading {
                    ProgressView("加载数据源...")
                }
                if !sourceManager.isLoading && sourceManager.providers.isEmpty {
                    ContentUnavailableView(
                        "暂无数据源",
                        systemImage: "antenna.radiowaves.left.and.right",
                        description: Text("输入 TVBox 配置 URL 添加数据源")
                    )
                }
            }
        }
        .sheet(isPresented: $showPassportSheet) {
            VStack(spacing: 16) {
                Text("请输入远程源密码")
                    .font(.headline)

                SecureField("密码", text: $passportInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 250)

                if let error = passportError {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }

                HStack(spacing: 12) {
                    Button("取消") {
                        showPassportSheet = false
                    }
                    .buttonStyle(.bordered)

                    Button {
                        Task {
                            isVerifying = true
                            passportError = nil
                            let ok = await sourceManager.verifyPassport(passportInput)
                            isVerifying = false
                            if ok {
                                showPassportSheet = false
                                // Trigger reload in background
                                Task { await sourceManager.reloadAllSources() }
                            } else {
                                passportError = "密码错误，请重试"
                            }
                        }
                    } label: {
                        Label("验证", systemImage: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(passportInput.isEmpty || isVerifying)
                }

                if isVerifying {
                    ProgressView("验证中...")
                }
            }
            .padding(24)
            .frame(width: 320)
        }
    }

    @ViewBuilder
    private func providerRow(_ provider: any ResourceProvider, removeAction: @escaping () -> Void) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: isBrowserProvider(provider) ? "globe" : "square.stack.3d.up")
                    .font(.caption)
                    .foregroundStyle(isBrowserProvider(provider) ? .orange : .secondary)
                Circle()
                    .fill(provider.isHealthy ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(provider.sourceName).font(.body)
                    if isBrowserProvider(provider) {
                        Text("网页型")
                            .font(.system(size: 9))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                    let origin = sourceManager.providerOrigins[provider.sourceKey] ?? "local"
                    if origin == "remote" {
                        Text("GitHub远程")
                            .font(.system(size: 9))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.green.opacity(0.2))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    } else if origin == "manual" {
                        Text("手动")
                            .font(.system(size: 9))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
                Text(provider.sourceKey).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 4) {
                Text(provider.sourceType == .direct ? "JSON" : "JAR")
                    .font(.caption).foregroundStyle(.secondary)
                Text(provider.baseURL.prefix(30))
                    .font(.caption2).foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                removeAction()
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}
