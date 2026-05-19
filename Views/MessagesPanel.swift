import SwiftUI

struct MessagesPanel: View {
    @Binding var isPresented: Bool
    @State private var position: CGPoint = .zero
    @State private var hasPosition = false
    @State private var dragOffset: CGSize = .zero

    var body: some View {
        ZStack {
            if isPresented {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { isPresented = false }

                VStack(spacing: 0) {
                    // Drag handle
                    HStack {
                        Capsule()
                            .fill(.secondary.opacity(0.4))
                            .frame(width: 36, height: 5)
                    }
                    .frame(height: 24)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragOffset = value.translation
                            }
                            .onEnded { value in
                                position.x += value.translation.width
                                position.y += value.translation.height
                                dragOffset = .zero
                            }
                    )

                    MessagesSheetView()
                }
                .frame(width: 480, height: 524)
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(.white.opacity(0.15), lineWidth: 0.5)
                )
                .position(
                    x: position.x + dragOffset.width,
                    y: position.y + dragOffset.height
                )
                .onAppear {
                    if !hasPosition {
                        position = CGPoint(x: 600, y: 300)
                        hasPosition = true
                    }
                }
            }
        }
        .animation(.spring(response: 0.3), value: isPresented)
    }
}
