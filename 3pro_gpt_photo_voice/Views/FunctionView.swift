import SwiftUI
import PhotosUI
import UIKit 

// 機能画面（画像表示＋セリフ編集＋設定）
struct FunctionView: View {
    @State private var selectedImages: [UIImage] = []
    @State private var currentImageIndex = 0
    @State private var selectedAgeGroup: String = "子供" 
    @State private var dialogueSettings: [DialogueSetting] = [] // 表示・音声用のフラット配列
    @State private var imageDialogues: [[DialogueSetting]] = [] // 画像ごとのセリフ配列
    @State private var showingVoicePlayback = false
    @State private var showingTextFileAlert = false
    @State private var textFileAlertMessage = ""
    @State private var currentAnalyzingImageIndex: Int = 0
    @State private var completedImageIndices: Set<Int> = []
    @State private var imageAnalysisOrder: [Int] = [] // 解析順序を記録
    @State private var responsesReceived: Int = 0 // 受信した解析レスポンス数
    @State private var hasCreatedTextOnce: Bool = false // text.txtを一度だけ生成するフラグ
    
    @Binding var isPresented: Bool
    @Binding var selectedImagesBinding: [UIImage]
    @Binding var pickerItemsBinding: [PhotosPickerItem]
    
    @StateObject private var apiService = APIService()
    
    let ageGroups = ["子供", "大人", "高齢"]
    let genders = ["男性", "女性"]
    
    //親ビューから渡されたデータを初期化
    init(selectedImages: [UIImage] = [], isPresented: Binding<Bool> = .constant(false), selectedImagesBinding: Binding<[UIImage]> = .constant([]), pickerItemsBinding: Binding<[PhotosPickerItem]> = .constant([])) {
        self._selectedImages = State(initialValue: selectedImages)
        self._isPresented = isPresented
        self._selectedImagesBinding = selectedImagesBinding
        self._pickerItemsBinding = pickerItemsBinding
        // セリフ設定を初期化
        self._dialogueSettings = State(initialValue: [])
    }
    
    var body: some View {
        VStack(spacing: 0) {
            imageDisplaySection
            ScrollView {
                VStack(spacing: 20) {
                    dialogueSections
                    loadingStatusSection
                    voiceButtonSection
                }
            }
        }
        .background(Color.white)
        .background(
            NavigationLink(
                destination: VoicePlaybackView(selectedImages: selectedImages, dialogueSettings: dialogueSettings, isPresented: $showingVoicePlayback, parentIsPresented: $isPresented, selectedImagesBinding: $selectedImagesBinding, pickerItemsBinding: $pickerItemsBinding),
                isActive: $showingVoicePlayback
            ) {
                EmptyView()
            }
        )
        .onChange(of: apiService.responseText) { newValue in
            print("デバッグ: responseText変更を検知: '\(newValue)'")
            if !newValue.isEmpty && newValue != "ここにAPIの返答が表示されます" {
                // AIの出力を解析してdialogueSettingsに設定
                parseAIResponse(newValue)
            }
        }
        .onAppear {
            // セリフ設定を保持し、リセットしない
            print("デバッグ: FunctionView onAppear")
            print("デバッグ: 現在のセリフ数: \(dialogueSettings.count)")
            print("デバッグ: 選択された画像数: \(selectedImages.count)")
            
            // 自動AI解析を実行（セリフが空の場合のみ）
            if !selectedImages.isEmpty && dialogueSettings.isEmpty && !apiService.isLoading {
                print("デバッグ: 全画像の自動AI解析を開始します")
                startAutomaticAnalysisForAllImages()
            }
        }
        .alert("テキストファイル作成", isPresented: $showingTextFileAlert) {
            Button("OK") { }
        } message: {
            Text(textFileAlertMessage)
        }
        .onChange(of: currentImageIndex) { _, newIndex in
            // 画像切替時、その画像のセリフが未生成なら解析
            guard !selectedImages.isEmpty, newIndex < selectedImages.count else { return }
            
            // セリフ設定を保持し、リセットしない
            // 画像切り替えとAI解析は独立して動作する
            print("デバッグ: 画像切り替え - インデックス: \(newIndex)")
            print("デバッグ: 現在のセリフ数: \(dialogueSettings.count)")
        }
    }
    
    // 画像表示セクション
    private var imageDisplaySection: some View {
        Group {
            if !selectedImages.isEmpty {
                VStack(spacing: 16) {
                    // 画像表示
                    ZStack {
                        Image(uiImage: selectedImages[currentImageIndex])
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 300)
                            .cornerRadius(12)
                            .shadow(radius: 5)

                        // 画像番号表示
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

                    // 画像ナビゲーション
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
                .padding(.horizontal, 20)
            } else {
                // 画像が選択されていない場合
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 200)
                    .overlay(
                        VStack {
                            Image(systemName: "photo")
                                .font(.largeTitle)
                                .foregroundColor(.gray)
                            Text("画像が選択されていません")
                                .font(.headline)
                                .foregroundColor(.gray)
                        }
                    )
                    .padding(.horizontal, 20)
            }
        }
    }
    
    // セリフ表示セクション
    private var dialogueSections: some View {
        Group {
            if !selectedImages.isEmpty {
                // 現在の画像に対応するセリフを表示
                dialogueSectionForCurrentImage()
            } else {
                // 画像が選択されていない場合の表示
                VStack(alignment: .leading, spacing: 12) {
                    Text("セリフ")
                        .font(.headline)
                        .foregroundColor(.black)

                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.1))
                        .frame(height: 100)
                        .overlay(
                            Text("画像を選択してください")
                                .font(.body)
                                .foregroundColor(.gray)
                        )
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    // 現在の画像に対応するセリフセクション
    private func dialogueSectionForCurrentImage() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("セリフ (全画像)")
                .font(.headline)
                .foregroundColor(.black)

            if !dialogueSettings.isEmpty {
                // 全てのセリフを表示
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(dialogueSettings.enumerated()), id: \.element.id) { index, dialogue in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(dialogue.dialogueText)
                                .font(.body)
                                .foregroundColor(.black)
                                .padding()
                                .background(Color.blue.opacity(0.1))
                                .cornerRadius(8)
                            
                            HStack {
                                Text("性別: \(dialogue.selectedGender)")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Spacer()
                            }
                        }
                    }
                }
            } else {
                // セリフがまだない場合
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.1))
                    .frame(height: 100)
                    .overlay(
                        Text("AI解析を待機中...")
                            .font(.body)
                            .foregroundColor(.gray)
                    )
            }
        }
        .padding(.horizontal, 20)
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
                        if index < dialogueSettings.count {
                            dialogueSettings[index].dialogueText = newValue
                        }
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

            // 設定入力セクション（各セリフごと）
            VStack(alignment: .leading, spacing: 16) {
                Text("設定 \(index + 1)")
                    .font(.headline)
                    .foregroundColor(.black)

                // 年齢・性別選択
                HStack(spacing: 20) {
                    ageSelectionSection
                    genderSelectionSection(for: index, setting: setting)
                }
            }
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
                        if index < dialogueSettings.count {
                            dialogueSettings[index].selectedGender = gender
                        }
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
    
    
    // ローディングステータスセクション
    private var loadingStatusSection: some View {
        Group {
            if apiService.isLoading {
                HStack {
                    ProgressView()
                    Text("AI解析中...")
                        .foregroundColor(.gray)
                }
                .padding(.vertical, 10)
            }
        }
    }
    
    // 音声ボタンセクション
    private var voiceButtonSection: some View {
        HStack {
            Spacer()
            // 音声生成ボタン
            Button(action: {
                generateAudioAndNavigate()
            }) {
                HStack(spacing: 8) {
                    if apiService.isGeneratingAudio {
                        ProgressView()
                            .scaleEffect(0.8)
                            .foregroundColor(.white)
                    } else {
                        Image(systemName: "mic.fill")
                            .foregroundColor(.white)
                    }
                    Text(apiService.isGeneratingAudio ? "音声生成中..." : "音声へ")
                        .foregroundColor(.white)
                        .font(.headline)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(apiService.isGeneratingAudio ? Color.gray : Color.blue)
                .cornerRadius(25)
            }
            .disabled(apiService.isGeneratingAudio || !hasAnyDialogues())
            
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
    
    private func parseAIResponse(_ response: String) {
        print("デバッグ: parseAIResponse() が呼ばれました")
        print("デバッグ: 現在のapiService.currentAnalyzingImageIndex = \(apiService.currentAnalyzingImageIndex)")
        print("デバッグ: AI応答内容:")
        print(response)
        
        // 複数のセリフブロックを抽出（より柔軟なパターン）
        let blockPattern = "【([^】]+)】\\s*セリフ:?\\s*「([^」]+)」"
        let regex = try! NSRegularExpression(pattern: blockPattern, options: [])
        let matches = regex.matches(in: response, options: [], range: NSRange(location: 0, length: response.utf16.count))
        
        print("デバッグ: 正規表現マッチ数: \(matches.count)")
        
        var newSettings: [DialogueSetting] = []
        
        for match in matches {
            if match.numberOfRanges >= 3 {
                let genderRange = match.range(at: 1)
                let dialogueRange = match.range(at: 2)
                
                if let genderString = Range(genderRange, in: response),
                   let dialogueString = Range(dialogueRange, in: response) {
                    
                    let gender = String(response[genderString]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let dialogue = String(response[dialogueString])
                    
                    print("デバッグ: 抽出された性別: '\(gender)'")
                    print("デバッグ: 抽出されたセリフ: '\(dialogue)'")
                    
                    // 性別の正規化
                    let normalizedGender = gender.contains("男性") ? "男性" : (gender.contains("女性") ? "女性" : "男性")
                    
                    let setting = DialogueSetting(
                        dialogueText: dialogue,
                        selectedGender: normalizedGender
                    )
                    newSettings.append(setting)
                    
                    print("デバッグ: セリフ設定を追加: \(dialogue) (\(normalizedGender))")
                }
            }
        }
        
        // セリフ設定を更新（画像ごとに蓄積 → 表示用にフラット化）
        if !newSettings.isEmpty {
            // 対象画像の配列へ追加
            if apiService.currentAnalyzingImageIndex < imageDialogues.count {
                imageDialogues[apiService.currentAnalyzingImageIndex].append(contentsOf: newSettings)
            }
            // 画像順でフラット化
            dialogueSettings = imageDialogues.flatMap { $0 }
            print("デバッグ: 新しいセリフを追加しました（\(newSettings.count)個のセリフ）")
            print("デバッグ: 総セリフ数(フラット): \(dialogueSettings.count)")
            
            // この画像の解析完了を記録
            print("デバッグ: currentAnalyzingImageIndex = \(apiService.currentAnalyzingImageIndex)")
            completedImageIndices.insert(apiService.currentAnalyzingImageIndex)
            print("デバッグ: 完了画像インデックス: \(completedImageIndices.sorted())")
            
            // 受信レスポンス数を更新し、全件受信かつ未生成ならtext.txtを一度だけ生成
            responsesReceived += 1
            print("デバッグ: responsesReceived = \(responsesReceived)/\(selectedImages.count)")
            if responsesReceived >= selectedImages.count && !hasCreatedTextOnce && !selectedImages.isEmpty {
                hasCreatedTextOnce = true
                print("デバッグ: 全レスポンス受信を検知し、txt作成を一度だけ実行します")
                createCombinedTextFile()
            }
        } else {
            print("デバッグ: セリフが解析されませんでした。フォールバック処理を試行します")
            
            // フォールバック: より柔軟なパターンで解析を試行
            let fallbackPattern = "([男女]性).*?「([^」]+)」"
            let fallbackRegex = try! NSRegularExpression(pattern: fallbackPattern, options: [])
            let fallbackMatches = fallbackRegex.matches(in: response, options: [], range: NSRange(location: 0, length: response.utf16.count))
            
            print("デバッグ: フォールバック正規表現マッチ数: \(fallbackMatches.count)")
            
            var fallbackSettings: [DialogueSetting] = []
            
            for match in fallbackMatches {
                if match.numberOfRanges >= 3 {
                    let genderRange = match.range(at: 1)
                    let dialogueRange = match.range(at: 2)
                    
                    if let genderString = Range(genderRange, in: response),
                       let dialogueString = Range(dialogueRange, in: response) {
                        
                        let gender = String(response[genderString]).trimmingCharacters(in: .whitespacesAndNewlines)
                        let dialogue = String(response[dialogueString])
                        
                        print("デバッグ: フォールバック - 性別: '\(gender)', セリフ: '\(dialogue)'")
                        
                        let setting = DialogueSetting(
                            dialogueText: dialogue,
                            selectedGender: gender
                        )
                        fallbackSettings.append(setting)
                    }
                }
            }
            
            if !fallbackSettings.isEmpty {
                print("デバッグ: フォールバック処理でセリフを解析しました")
                
                // 対象画像の配列へ追加
                if apiService.currentAnalyzingImageIndex < imageDialogues.count {
                    imageDialogues[apiService.currentAnalyzingImageIndex].append(contentsOf: fallbackSettings)
                }
                // 画像順でフラット化
                dialogueSettings = imageDialogues.flatMap { $0 }
                print("デバッグ: フォールバック処理で新しいセリフを追加しました（\(fallbackSettings.count)個のセリフ）")
                print("デバッグ: 総セリフ数(フラット): \(dialogueSettings.count)")
                
                // この画像の解析完了を記録
                print("デバッグ: フォールバック - currentAnalyzingImageIndex = \(apiService.currentAnalyzingImageIndex)")
                completedImageIndices.insert(apiService.currentAnalyzingImageIndex)
                print("デバッグ: 完了画像インデックス: \(completedImageIndices.sorted())")
                
                // 受信レスポンス数を更新し、全件受信かつ未生成ならtext.txtを一度だけ生成
                responsesReceived += 1
                print("デバッグ: responsesReceived = \(responsesReceived)/\(selectedImages.count)")
                if responsesReceived >= selectedImages.count && !hasCreatedTextOnce && !selectedImages.isEmpty {
                    hasCreatedTextOnce = true
                    print("デバッグ: 全レスポンス受信を検知し、txt作成を一度だけ実行します")
                    createCombinedTextFile()
                }
            } else {
                print("デバッグ: フォールバック処理でもセリフを解析できませんでした")
            }
        }
        
        // デバッグ用：解析結果をコンソールに出力
        print("AI Response: \(response)")
        print("Parsed Settings Count: \(newSettings.count)")
        for (index, setting) in newSettings.enumerated() {
            print("Setting \(index + 1): \(setting.dialogueText), \(setting.selectedGender)")
        }
    }
    
    private func checkIfAllImagesAnalyzed() {
        print("デバッグ: checkIfAllImagesAnalyzed()")
        print("デバッグ: selectedImages.count = \(selectedImages.count)")
        print("デバッグ: completedImageIndices = \(completedImageIndices.sorted())")
        
        // 全画像の解析が完了したか
        let allCompleted = completedImageIndices.count == selectedImages.count && !selectedImages.isEmpty
        print("デバッグ: allCompleted = \(allCompleted)")
        
        if allCompleted {
            print("デバッグ: 全画像の解析が完了したので、txtファイルを作成します")
            createCombinedTextFile()
            
            // アラート表示は無効化（txtファイルの保存のみ）
            print("デバッグ: txtファイルが作成されました（アラートは表示しません）")
        } else {
            print("デバッグ: まだ解析が完了していません")
        }
    }
    
    private func startAutomaticAnalysisForAllImages() {
        print("デバッグ: startAutomaticAnalysisForAllImages() が呼ばれました")
        
        // dialogueSettingsを空の配列で初期化
        dialogueSettings = []
        completedImageIndices = []
        imageAnalysisOrder = []
        responsesReceived = 0
        hasCreatedTextOnce = false
        imageDialogues = Array(repeating: [], count: selectedImages.count)
        
        // 全ての画像に対してAI解析を実行
        for (index, image) in selectedImages.enumerated() {
            print("デバッグ: 画像 \(index + 1)/\(selectedImages.count) のAI解析を開始")
            
            // 少し遅延を入れてAPI制限を回避
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 2.0) {
                print("デバッグ: 画像 \(index + 1) のAPI呼び出し開始")
                // 解析対象の画像インデックスを設定
                self.currentAnalyzingImageIndex = index
                self.imageAnalysisOrder.append(index)
                // UIImageの配列として正しく渡す
                self.apiService.callOpenAIAPI(with: [image], prompt: self.getPrompt(), imageIndex: index)
            }
        }
    }
    
    // セリフが存在するかチェック
    private func hasAnyDialogues() -> Bool {
        return !dialogueSettings.isEmpty
    }
    
    private func createCombinedTextFile() {
        print("デバッグ: createCombinedTextFile() が呼ばれました")
        
        // 全てのセリフをテキスト形式に変換
        let textContent = convertDialogueSettingsToTextFormat(dialogueSettings)
        
        print("デバッグ: 生成されたテキスト内容:")
        print(textContent)
        
        // Documentsディレクトリにtext.txtファイルを保存
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let textFileURL = documentsPath.appendingPathComponent("text.txt")
        
        print("デバッグ: ファイルパス: \(textFileURL.path)")
        
        do {
            try textContent.write(to: textFileURL, atomically: true, encoding: .utf8)
            print("全画像のセリフをまとめたtext.txtが作成されました: \(textFileURL.path)")
            
            // 成功アラートを表示
            DispatchQueue.main.async {
                print("デバッグ: アラートを表示しようとしています")
                self.textFileAlertMessage = "全\(dialogueSettings.count)個のセリフをまとめた\ntext.txtファイルが作成されました！\n\n\(textFileURL.path)"
                self.showingTextFileAlert = true
                print("デバッグ: showingTextFileAlert = \(self.showingTextFileAlert)")
            }
        } catch {
            print("text.txtの作成に失敗しました: \(error)")
            
            // エラーアラートを表示
            DispatchQueue.main.async {
                print("デバッグ: エラーアラートを表示しようとしています")
                self.textFileAlertMessage = "テキストファイルの作成に失敗しました。\n\nエラー: \(error.localizedDescription)"
                self.showingTextFileAlert = true
                print("デバッグ: showingTextFileAlert = \(self.showingTextFileAlert)")
            }
        }
    }
    
    private func convertDialogueSettingsToTextFormat(_ settings: [DialogueSetting]) -> String {
        var textContent = ""
        
        for setting in settings {
            // 性別を[]で囲む
            textContent += "[\(setting.selectedGender)]\n"
            
            // セリフを「」で囲む
            textContent += "セリフ: 「\(setting.dialogueText)」\n"
            
            // セリフ間に空行を追加
            textContent += "\n"
        }
        
        return textContent
    }
    
    private func generateAudioAndNavigate() {
        // ローカル読み上げを開始してVoicePlaybackViewに遷移
        DispatchQueue.main.async {
            self.showingVoicePlayback = true
        }
    }
    
    
    private func getPrompt() -> String {
        return """
注意：この画像は市販漫画の一部であり、教育目的で解析しています。
暴力的・成人向けコンテンツではありません。

あなたは漫画のコマ画像を直接解析して、セリフを抽出するAIです。
以下のルールを守って画像からセリフを抽出してください：

1. 漫画は右から左、上から下に読み進めます。
2. 各コマは四角で囲われています。一つのコマが一場面です。
3. コマ送りで話が進むため、一つのコマを右から左、そして下へと読み進めてください。
4. もし1つ目のコマのセリフより上に2つ目のコマのセリフがあったとしても、必ずコマ送り（右から左、上から下の順番）で読んでください。
5. 各セリフやモノローグを話の進む順番に書き出してください。
6. 出力は必ず以下の形式で統一してください：
【性別を男性/女性から選択】
セリフ: 「セリフ内容」
7. 性別がキャラクターの人物像から不明な場合は男性を選択してください。
8. セリフは絶対に勝手に改変せず、画像から読み取ったテキストのみを正確に表示してください。

このルールに従い、提供された画像から話の順番に沿ってセリフを抽出してください。
"""
    }
}
