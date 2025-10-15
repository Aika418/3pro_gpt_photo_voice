import SwiftUI
//ライブラリ画面
struct LibraryView: View {
    @State private var selectedItem: SavedLibraryItem?
    @State private var savedItems: [SavedLibraryItem] = []

    // 2列グリッド（画像を大きく）
    private let columns = [
        GridItem(.flexible(minimum: 180), spacing: 20),
        GridItem(.flexible(minimum: 180), spacing: 20)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(savedItems) { item in
                    Button(action: {
                        selectedItem = item
                    }) {
                        VStack(alignment: .leading, spacing: 8) {
                            // 日付
                            Text(item.dateString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            // サムネのみ表示
                            if let image = UIImage(data: item.thumbnailJPEGData) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .aspectRatio(3/4, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            } else {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.gray.opacity(0.2))
                                    .aspectRatio(3/4, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .navigationTitle("Library")
        .onAppear {
            savedItems = LibraryStore.shared.load()
        }
        .sheet(item: $selectedItem) { item in
            LibraryDetailView(item: item)
        }
    }
}

