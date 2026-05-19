import SwiftUI

struct MessagesSheetView: View {
    @Environment(MessagesViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("消息中心")
                    .font(.title3).fontWeight(.semibold)

                Spacer()

                // Sync button
                Button {
                    Task { await viewModel.syncFromGitHub() }
                } label: {
                    HStack(spacing: 4) {
                        if viewModel.isSyncing {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text("同步")
                    }
                    .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
                .disabled(viewModel.isSyncing)

                if viewModel.unreadCount > 0 {
                    Button("全部已读") {
                        viewModel.markAllAsRead()
                    }
                    .buttonStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(.blue)
                }

                if !viewModel.messages.isEmpty {
                    Button("清空") {
                        viewModel.deleteAllMessages()
                    }
                    .buttonStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                }

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial)

            Divider()

            // Sync error banner
            if let error = viewModel.syncError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(.orange.opacity(0.1))
            }

            // List
            if viewModel.messages.isEmpty {
                Spacer()
                ContentUnavailableView("暂无消息", systemImage: "bell.slash",
                                       description: Text("消息将在这里显示"))
                Spacer()
            } else {
                List {
                    ForEach(viewModel.messages) { message in
                        MessageRow(
                            message: message,
                            onDelete: { viewModel.deleteMessage(message) }
                        )
                        .contentShape(Rectangle())
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                viewModel.deleteMessage(message)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        .onTapGesture {
                            viewModel.markAsRead(message)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .frame(width: 480, height: 500)
    }
}

// MARK: - Message Row

private struct MessageRow: View {
    let message: Message
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Unread dot
            Circle()
                .fill(.red).opacity(message.isRead ? 0 : 1)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(message.title)
                        .font(.subheadline).fontWeight(message.isRead ? .regular : .semibold)

                    Spacer()

                    Text(message.type.rawValue)
                        .font(.caption2)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Text(message.content)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Text(message.timestamp.formatted(.relative(presentation: .named)))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            // Delete button
            Button {
                onDelete()
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(0.6)
        }
        .padding(.vertical, 4)
    }
}
