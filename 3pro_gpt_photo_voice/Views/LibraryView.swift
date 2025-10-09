import SwiftUI
//ライブラリ画面
struct LibraryView: View {
    @State private var selectedItem: SavedLibraryItem?
    @State private var savedItems: [SavedLibraryItem] = []

    var body: some View {
        VStack(spacing: 0) {
            // ヘッダー
            HStack {
                Text("Library")
                    .font(.title2)
                    .foregroundColor(.gray)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            
            // メインコンテンツ
            ScrollView {
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 16) {
                    ForEach(savedItems) { s in
                        SavedLibraryItemCard(item: s) {
                            selectedItem = s
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .onAppear {
                savedItems = LibraryStore.shared.load()
            }
        }
        .background(Color(red: 0.98, green: 0.98, blue: 0.98))
        .sheet(item: $selectedItem) { item in
            LibraryDetailView(item: item)
        }
    }
}

struct LibraryItem: Identifiable {
    let id = UUID()
    let date: String
    let title: String
    let panels: [String]
}

struct LibraryItemCard: View {
    let item: LibraryItem
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                // 日付
                Text(item.date)
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // 漫画パネル（プレースホルダー）
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 120)
                    .overlay(
                        VStack {
                            Text(item.title)
                                .font(.caption)
                                .foregroundColor(.black)
                                .multilineTextAlignment(.center)
                        }
                    )
            }
            .padding(8)
            .background(Color.white)
            .cornerRadius(12)
            .shadow(radius: 2)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct SavedLibraryItemCard: View {
    let item: SavedLibraryItem
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                // 日付
                Text(item.dateString)
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // サムネイル
                if let image = UIImage(data: item.thumbnailJPEGData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 120)
                        .clipped()
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 120)
                }
                
            }
            .padding(8)
            .background(Color.white)
            .cornerRadius(12)
            .shadow(radius: 2)
        }
        .buttonStyle(PlainButtonStyle())
    }
}
