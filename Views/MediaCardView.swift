import SwiftUI

struct MediaCardView: View {
    let item: MediaItem
    @Environment(FavoritesViewModel.self) private var favoritesVM

    var body: some View {
        VStack(alignment: .leading) {
            // Cover image
            AsyncImage(url: URL(string: item.cover)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(2/3, contentMode: .fill)
                case .failure:
                    Rectangle()
                        .fill(.quaternary)
                        .overlay(Image(systemName: "film"))
                case .empty:
                    Rectangle()
                        .fill(.quaternary)
                        .overlay(ProgressView())
                @unknown default:
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(width: 140, height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .bottom) {
                if let progress = favoritesVM.getProgress(mediaId: item.id), progress.currentTime > 0, progress.totalTime > 0 {
                    let pct = progress.currentTime / progress.totalTime
                    Rectangle()
                        .fill(.orange)
                        .frame(height: 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.orange).frame(width: 140 * CGFloat(pct), height: 3)
                        }
                        .opacity(0.8)
                }
            }

            // Title
            Text(item.name)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(2)
                .frame(width: 140, alignment: .leading)

            // Badge row
            HStack(spacing: 4) {
                if let year = item.year {
                    Text(year)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let type = item.type {
                    Text(type)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let remarks = item.remarks {
                    Text(remarks)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
        }
    }
}
