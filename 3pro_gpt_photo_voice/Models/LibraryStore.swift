import Foundation
import UIKit

// セリフ設定のデータモデル
struct DialogueSetting: Identifiable, Codable {
    var id = UUID()
    var dialogueText: String
    var selectedGender: String
    
    init(dialogueText: String = "", selectedGender: String = "男性") {
        self.dialogueText = dialogueText
        self.selectedGender = selectedGender
    }
}

struct SavedLibraryItem: Identifiable, Codable {
    let id: UUID
    let dateString: String
    let title: String
    let thumbnailJPEGData: Data
    // 複数の画像データを保存
    var imagesJPEGData: [Data]
    // 複数のセリフ設定を保存
    var dialogueSettings: [DialogueSetting]
    var selectedAgeGroup: String?
    
    // 後方互換性のための計算プロパティ
    var dialogueText: String? {
        get { dialogueSettings.first?.dialogueText }
        set { 
            if let newValue = newValue {
                if dialogueSettings.isEmpty {
                    dialogueSettings = [DialogueSetting(dialogueText: newValue)]
                } else {
                    dialogueSettings[0].dialogueText = newValue
                }
            }
        }
    }
    
    var selectedGender: String? {
        get { dialogueSettings.first?.selectedGender }
        set { 
            if let newValue = newValue {
                if dialogueSettings.isEmpty {
                    dialogueSettings = [DialogueSetting(selectedGender: newValue)]
                } else {
                    dialogueSettings[0].selectedGender = newValue
                }
            }
        }
    }
    
}

final class LibraryStore {
    static let shared = LibraryStore()
    private init() {}
    
    private let storageKey = "library_items_v1"
    
    func load() -> [SavedLibraryItem] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        do {
            return try JSONDecoder().decode([SavedLibraryItem].self, from: data)
        } catch {
            return []
        }
    }
    
    func save(_ items: [SavedLibraryItem]) {
        do {
            let data = try JSONEncoder().encode(items)
            UserDefaults.standard.set(data, forKey: storageKey)
        } catch {
            // ignore
        }
    }
    
    func append(
        images: [UIImage],
        title: String,
        dialogueSettings: [DialogueSetting] = [],
        selectedAgeGroup: String? = nil
    ) {
        var items = load()
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy/MM/dd"
        let dateString = dateFormatter.string(from: Date())
        
        // 複数の画像をJPEGデータに変換
        let imagesJPEGData = images.compactMap { $0.jpegData(compressionQuality: 0.8) }
        // サムネイルは最初の画像を使用
        let thumbnailJPEGData = imagesJPEGData.first ?? Data()
        
        let newItem = SavedLibraryItem(
            id: UUID(),
            dateString: dateString,
            title: title,
            thumbnailJPEGData: thumbnailJPEGData,
            imagesJPEGData: imagesJPEGData,
            dialogueSettings: dialogueSettings,
            selectedAgeGroup: selectedAgeGroup
        )
        items.insert(newItem, at: 0)
        save(items)
    }
    
    // 後方互換性のための古いappendメソッド（単一画像用）
    func append(
        thumbnail: UIImage,
        title: String,
        dialogueSettings: [DialogueSetting] = [],
        selectedAgeGroup: String? = nil
    ) {
        append(images: [thumbnail], title: title, dialogueSettings: dialogueSettings, selectedAgeGroup: selectedAgeGroup)
    }
    
    // 後方互換性のための古いappendメソッド
    func append(
        thumbnail: UIImage,
        title: String,
        dialogueText: String? = nil,
        selectedAgeGroup: String? = nil,
        selectedGender: String? = nil
    ) {
        var dialogueSettings: [DialogueSetting] = []
        if let dialogueText = dialogueText {
            dialogueSettings = [DialogueSetting(
                dialogueText: dialogueText,
                selectedGender: selectedGender ?? "男性"
            )]
        }
        append(thumbnail: thumbnail, title: title, dialogueSettings: dialogueSettings, selectedAgeGroup: selectedAgeGroup)
    }
    
    func update(item: SavedLibraryItem, newDialogueSettings: [DialogueSetting], newAgeGroup: String) {
        var items = load()
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            // 新しいアイテムを作成（IDは同じ）
            let updatedItem = SavedLibraryItem(
                id: item.id,
                dateString: item.dateString,
                title: item.title,
                thumbnailJPEGData: item.thumbnailJPEGData,
                imagesJPEGData: item.imagesJPEGData,
                dialogueSettings: newDialogueSettings,
                selectedAgeGroup: newAgeGroup
            )
            items[index] = updatedItem
            save(items)
        }
    }
    
    // 後方互換性のための古いupdateメソッド
    func update(item: SavedLibraryItem, newDialogue: String, newAgeGroup: String, newGender: String) {
        let newDialogueSettings = [DialogueSetting(
            dialogueText: newDialogue,
            selectedGender: newGender
        )]
        update(item: item, newDialogueSettings: newDialogueSettings, newAgeGroup: newAgeGroup)
    }
}


