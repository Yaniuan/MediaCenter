import SwiftUI

struct MediaCardView: View {
    let item: MediaItem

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
