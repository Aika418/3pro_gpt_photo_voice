import SwiftUI
import AVFoundation
import UIKit

// 編集画面（FunctionViewと同じ構成：画像＋セリフ編集＋設定）
struct EditView: View {
    let item: SavedLibraryItem
    @State private var selectedImages: [UIImage] = []
    @State private var currentImageIndex = 0
    @State private var selectedAgeGroup = "子供"
    @State private var dialogueSettings: [DialogueSetting] = []
    
    private let ageGroups = ["子供", "大人", "高齢"]
    private let genders = ["男性", "女性"]
    
    var body: some View {
        VStack(spacing: 0) {
            headerSection
            ScrollView {
                VStack(spacing: 20) {
                    imageDisplaySection
                    dialogueSections
                    saveButtonSection
                }
            }
        }
        .background(Color.white)
        .onAppear {
            loadData()
        }
    }
    
    // ヘッダーセクション
    private var headerSection: some View {
        HStack {
            Text("編集")
                .font(.headline)
                .foregroundColor(.black)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }
    
    // 画像表示セクション
    private var imageDisplaySection: some View {
        Group {
            if !selectedImages.isEmpty {
                VStack(spacing: 16) {
                    imageCardSection
                    imageNavigationSection
                }
                .padding(.horizontal, 20)
            } else {
                emptyImageSection
            }
        }
    }
    
    // 画像カードセクション
    private var imageCardSection: some View {
        ZStack {
            Image(uiImage: selectedImages[currentImageIndex])
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 300)
                .cornerRadius(12)
                .shadow(radius: 5)
            
            imageCounterOverlay
        }
    }
    
    // 画像カウンターオーバーレイ
    private var imageCounterOverlay: some View {
        VStack {
            HStack {
                Spacer()
                ZStack {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 30, height: 30)
                    
                    Text("\(currentImageIndex + 1)/\(selectedImages.count)")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                }
                .padding(8)
            }
            Spacer()
        }
    }
    
    // 画像ナビゲーションセクション
    private var imageNavigationSection: some View {
        HStack(spacing: 20) {
            Button(action: {
                if currentImageIndex > 0 {
                    currentImageIndex -= 1
                }
            }) {
                Image(systemName: "chevron.left")
                    .font(.title2)
                    .foregroundColor(currentImageIndex > 0 ? .blue : .gray)
            }
            .disabled(currentImageIndex <= 0)
            
            Spacer()
            
            Button(action: {
                if currentImageIndex < selectedImages.count - 1 {
                    currentImageIndex += 1
                }
            }) {
                Image(systemName: "chevron.right")
                    .font(.title2)
                    .foregroundColor(currentImageIndex < selectedImages.count - 1 ? .blue : .gray)
            }
            .disabled(currentImageIndex >= selectedImages.count - 1)
        }
        .padding(.horizontal, 20)
    }
    
    // 空の画像セクション
    private var emptyImageSection: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Color.gray.opacity(0.2))
            .frame(height: 200)
            .overlay(
                VStack {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundColor(.gray)
                    Text("画像がありません")
                        .font(.headline)
                        .foregroundColor(.gray)
                }
            )
            .padding(.horizontal, 20)
    }
    
    // セリフセクション
    private var dialogueSections: some View {
        Group {
            if !dialogueSettings.isEmpty && currentImageIndex < dialogueSettings.count {
                dialogueSection(for: currentImageIndex, setting: dialogueSettings[currentImageIndex])
            } else {
                emptyDialogueSection
            }
        }
    }
    
    // 個別セリフセクション
    private func dialogueSection(for index: Int, setting: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("セリフ \(index + 1)")
                .font(.headline)
                .foregroundColor(.black)
            
            ScrollView {
                TextEditor(text: Binding(
                    get: { setting.dialogueText },
                    set: { newValue in
                        dialogueSettings[index].dialogueText = newValue
                    }
                ))
                .font(.body)
                .foregroundColor(.black)
                .frame(minHeight: 100)
                .padding(8)
            }
            .frame(minHeight: 100)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            
            settingsSection(for: index, setting: setting)
        }
        .padding(.horizontal, 20)
    }
    
    // 設定セクション
    private func settingsSection(for index: Int, setting: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("設定 \(index + 1)")
                .font(.headline)
                .foregroundColor(.black)
            
            HStack(spacing: 20) {
                ageSelectionSection
                genderSelectionSection(for: index, setting: setting)
            }
        }
    }
    
    // 空のセリフセクション
    private var emptyDialogueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("セリフ")
                .font(.headline)
                .foregroundColor(.black)
            
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.gray.opacity(0.1))
                .frame(height: 100)
                .overlay(
                    Text("セリフがありません")
                        .font(.body)
                        .foregroundColor(.gray)
                )
        }
        .padding(.horizontal, 20)
    }
    
    // 年齢選択セクション
    private var ageSelectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("年齢")
                .font(.subheadline)
                .foregroundColor(.black)
            
            Menu {
                ForEach(ageGroups, id: \.self) { ageGroup in
                    Button(ageGroup) {
                        selectedAgeGroup = ageGroup
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.fill")
                        .foregroundColor(.blue)
                    Text("▼ \(selectedAgeGroup)")
                        .font(.body)
                        .foregroundColor(.black)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
            }
        }
    }
    
    // 性別選択セクション
    private func genderSelectionSection(for index: Int, setting: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("性別")
                .font(.subheadline)
                .foregroundColor(.black)
            
            Menu {
                ForEach(genders, id: \.self) { gender in
                    Button(gender) {
                        dialogueSettings[index].selectedGender = gender
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.fill")
                        .foregroundColor(.blue)
                    Text("▼ \(setting.selectedGender)")
                        .font(.body)
                        .foregroundColor(.black)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
            }
        }
    }
    
    // 保存ボタンセクション
    private var saveButtonSection: some View {
        HStack {
            Spacer()
            Button(action: {
                saveChanges()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark")
                        .foregroundColor(.white)
                    Text("保存")
                        .foregroundColor(.white)
                        .font(.headline)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.blue)
                .cornerRadius(25)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
    
    private func loadData() {
        // 保存されたセリフと設定情報を初期値に設定
        loadSavedData()
    }
    
    private func loadSavedData() {
        // まず、dialogueSettingsを確実に読み込む
        if !item.dialogueSettings.isEmpty {
            // 新しい形式：dialogueSettingsが存在する
            dialogueSettings = item.dialogueSettings
        } else {
            // 古い形式：個別のプロパティから読み込む
            if let savedDialogue = item.dialogueText {
                let setting = DialogueSetting(
                    dialogueText: savedDialogue,
                    selectedGender: item.selectedGender ?? "男性"
                )
                dialogueSettings = [setting]
            } else {
                // デフォルトのセリフ設定を作成
                dialogueSettings = [DialogueSetting()]
            }
        }
        
        // 画像データを読み込む
        selectedImages = item.imagesJPEGData.compactMap { data in
            UIImage(data: data)
        }
        
        // 年齢グループを設定
        if let ageGroup = item.selectedAgeGroup {
            selectedAgeGroup = ageGroup
        }
    }
    
    private func saveChanges() {
        // 変更を保存
        LibraryStore.shared.update(
            item: item,
            newDialogueSettings: dialogueSettings,
            newAgeGroup: selectedAgeGroup
        )
    }
}