import SwiftUI

struct SourceManagerView: View {
    @Environment(SourceManager.self) private var sourceManager
    @State private var settingsViewModel = SourceSettingsViewModel()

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
                let remoteCount = sourceManager.providerOrigins.values.filter { $0 == "remote" }.count
                        let localCount = sourceManager.providers.count - remoteCount
                        Text("\(sourceManager.providers.count) 个源（GitHub远程 \(remoteCount) + 本地 \(localCount)）")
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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            Rectangle().fill(.quaternary).frame(height: 1)

            // Provider list
            List {
                ForEach(Array(sourceManager.providers.enumerated()), id: \.element.sourceKey) { _, provider in
                    HStack {
                        Circle().fill(provider.isHealthy ? Color.green : Color.red).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(provider.sourceName).font(.body)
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
                            vm.removeProvider(key: provider.sourceKey, from: sourceManager)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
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
    }
}
