import Foundation
#if canImport(UIKit)
import UIKit
#endif

// セリフ設定のデータモデル
struct DialogueSetting: Identifiable, Codable {
    var id = UUID()
    var dialogueText: String
    var selectedGender: String
    var selectedAge: String
    
    init(dialogueText: String = "", selectedGender: String = "男性", selectedAge: String = "大人") {
        self.dialogueText = dialogueText
        self.selectedGender = selectedGender
        self.selectedAge = selectedAge
    }
}

// コマ（セリフ領域）のデータモデル
struct ComicPanel: Identifiable, Codable {
    var id = UUID()
    var dialogueIndex: Int // 対応するセリフのインデックス
    var boundingBox: CGRect // 画像内での位置とサイズ（0-1の正規化座標）
    var confidence: Double // 認識の信頼度
    var detectedText: String? // 検出されたテキスト
    
    init(dialogueIndex: Int, boundingBox: CGRect, confidence: Double = 1.0, detectedText: String? = nil) {
        self.dialogueIndex = dialogueIndex
        self.boundingBox = boundingBox
        self.confidence = confidence
        self.detectedText = detectedText
    }
    
    // Codable対応のためのカスタムエンコード/デコード
    enum CodingKeys: String, CodingKey {
        case id, dialogueIndex, confidence, detectedText
        case boundingBoxX, boundingBoxY, boundingBoxWidth, boundingBoxHeight
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        dialogueIndex = try container.decode(Int.self, forKey: .dialogueIndex)
        confidence = try container.decode(Double.self, forKey: .confidence)
        detectedText = try container.decodeIfPresent(String.self, forKey: .detectedText)
        
        let x = try container.decode(Double.self, forKey: .boundingBoxX)
        let y = try container.decode(Double.self, forKey: .boundingBoxY)
        let width = try container.decode(Double.self, forKey: .boundingBoxWidth)
        let height = try container.decode(Double.self, forKey: .boundingBoxHeight)
        boundingBox = CGRect(x: x, y: y, width: width, height: height)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(dialogueIndex, forKey: .dialogueIndex)
        try container.encode(confidence, forKey: .confidence)
        try container.encodeIfPresent(detectedText, forKey: .detectedText)
        try container.encode(boundingBox.origin.x, forKey: .boundingBoxX)
        try container.encode(boundingBox.origin.y, forKey: .boundingBoxY)
        try container.encode(boundingBox.size.width, forKey: .boundingBoxWidth)
        try container.encode(boundingBox.size.height, forKey: .boundingBoxHeight)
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
    // 音声ファイルデータを保存
    var audioData: Data?
    // コマ検出結果を保存
    var comicPanels: [ComicPanel] = []
    
    init(
        id: UUID,
        dateString: String,
        title: String,
        thumbnailJPEGData: Data,
        imagesJPEGData: [Data],
        dialogueSettings: [DialogueSetting],
        selectedAgeGroup: String? = nil,
        audioData: Data? = nil,
        comicPanels: [ComicPanel] = []
    ) {
        self.id = id
        self.dateString = dateString
        self.title = title
        self.thumbnailJPEGData = thumbnailJPEGData
        self.imagesJPEGData = imagesJPEGData
        self.dialogueSettings = dialogueSettings
        self.selectedAgeGroup = selectedAgeGroup
        self.audioData = audioData
        self.comicPanels = comicPanels
    }
    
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
        selectedAgeGroup: String? = nil,
        audioData: Data? = nil,
        comicPanels: [ComicPanel] = []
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
            selectedAgeGroup: selectedAgeGroup,
            audioData: audioData,
            comicPanels: comicPanels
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
                selectedAgeGroup: newAgeGroup,
                audioData: item.audioData,
                comicPanels: item.comicPanels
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


