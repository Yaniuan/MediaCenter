import SwiftUI

struct SourceManagerView: View {
    @Environment(SourceManager.self) private var sourceManager
    @State private var settingsViewModel = SourceSettingsViewModel()

    var body: some View {
        @Bindable var vm = settingsViewModel

        VStack(alignment: .leading, spacing: 16) {
            HStack {
                TextField("输入源配置URL", text: $vm.sourceURLInput)
                    .textFieldStyle(.roundedBorder)

                Button {
                    Task { await vm.addSource(to: sourceManager) }
                } label: {
                    Label("添加", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(vm.sourceURLInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal)

            if let error = sourceManager.errorMessage {
                Text(error).foregroundStyle(.red).font(.callout).padding(.horizontal)
            }

            Divider()

            List {
                ForEach(Array(sourceManager.providers.enumerated()), id: \.element.sourceKey) { _, provider in
                    HStack {
                        Circle().fill(provider.isHealthy ? Color.green : Color.red).frame(width: 8, height: 8)
                        VStack(alignment: .leading) {
                            Text(provider.sourceName).font(.body)
                            Text(provider.sourceKey).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(provider.sourceType == .direct ? "JSON" : "JAR")
                            .font(.caption).foregroundStyle(.secondary)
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

            HStack {
                Button {
                    Task { await vm.checkHealth(of: sourceManager) }
                } label: {
                    Label("健康检测", systemImage: "heart.text.square")
                }
                .buttonStyle(.bordered)
                .disabled(vm.isChecking)

                if vm.isChecking { ProgressView().scaleEffect(0.7) }
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("源管理")
    }
}
