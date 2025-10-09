import Foundation
import UIKit
import PhotosUI

// 画像解析設定のデータモデル
struct ImageAnalysisSettings {
    var selectedAgeGroup: String = "子供"
    var selectedGender: String = "男性"
    var speed: Double = 0.0
    var pitch: Double = 0.0
    var dialogueText: String = ""
    
    let ageGroups = ["子供", "高齢"]
    let genders = ["男性", "女性"]
}

// 音声設定のデータモデル
struct VoiceSettings {
    var isPlaying: Bool = false
    var progress: Double = 0.0
    var currentTime: TimeInterval = 0.0
    var duration: TimeInterval = 0.0
}

// DialogueSettingはLibraryStore.swiftで定義されているため、ここでは削除

// 画像選択の状態管理
class ImageSelectionState: ObservableObject {
    @Published var selectedImages: [UIImage] = []
    @Published var currentImageIndex: Int = 0
    
    func resetSelection() {
        selectedImages.removeAll()
        currentImageIndex = 0
    }
}
