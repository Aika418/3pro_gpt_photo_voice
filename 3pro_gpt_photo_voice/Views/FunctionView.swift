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
    @State private var showVoiceButton: Bool = false // 音声化ボタンの表示制御
    @State private var generatedAudioURL: String? // 生成済み音声ファイルのURL
    @State private var editingTexts: [UUID: String] = [:] // TextEditor用の編集中テキスト（IME安定化）
    @State private var isWaitingForProcessing = false // セリフ解析・音声生成待機中
    @State private var isKeyboardVisible = false
    
    @Binding var isPresented: Bool
    @Binding var selectedImagesBinding: [UIImage]
    @Binding var pickerItemsBinding: [PhotosPickerItem]
    
    @StateObject private var apiService = APIService()
    
    let ageGroups = ["子供", "学生", "大人", "高齢"]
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
                destination: VoicePlaybackView(
                    selectedImages: selectedImages,
                    dialogueSettings: dialogueSettings,
                    imageDialogues: imageDialogues,
                    preGeneratedAudioURL: generatedAudioURL,
                    isPresented: $showingVoicePlayback,
                    parentIsPresented: $isPresented,
                    selectedImagesBinding: $selectedImagesBinding,
                    pickerItemsBinding: $pickerItemsBinding
                ),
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
        .alert("セリフ確定", isPresented: $showingTextFileAlert) {
            Button("OK") { }
        } message: {
            Text(textFileAlertMessage)
        }
        .onChange(of: currentImageIndex) { _, newIndex in
            // 横スクロール方式では画像切り替え処理は不要
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    isPresented = false
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .udFont(.headline)
                        Text("戻る")
                            .udFont(.headline)
                    }
                    .foregroundColor(.blue)
                }
            }
        }
    }
    
    // 画像表示セクション
    private var imageDisplaySection: some View {
        Group {
            if !selectedImages.isEmpty {
                VStack(spacing: 16) {
                    // 画像表示（横スクロール方式）
                    GeometryReader { geo in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 16) {
                                ForEach(0..<selectedImages.count, id: \.self) { index in
                                    imageCard(index: index, image: selectedImages[index])
                                        .frame(width: geo.size.width - 40,
                                               height: min(UIScreen.main.bounds.height * 0.58, 700))
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .frame(height: min(UIScreen.main.bounds.height * 0.58, 700))
                    
                    // 音声作成ボタン（画像の下、セリフ解析中のみ表示）
                    if dialogueSettings.isEmpty && apiService.isLoading {
                        let _ = print("デバッグ: 新しく追加したボタンを表示します - dialogueSettings.isEmpty: \(dialogueSettings.isEmpty), apiService.isLoading: \(apiService.isLoading)")
                        VStack(spacing: 12) {
                            Button(action: {
                                print("デバッグ: 新しく追加したボタンが押されました")
                                print("デバッグ: 現在のisWaitingForProcessing = \(isWaitingForProcessing)")
                                // セリフ解析を完了してからVoicePlaybackViewに遷移
                                isWaitingForProcessing = true
                                print("デバッグ: isWaitingForProcessingをtrueに設定しました")
                                waitForAnalysisCompletion()
                            }) {
                                HStack(spacing: 8) {
                                    if apiService.isGeneratingAudio || isWaitingForProcessing {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                            .foregroundColor(.white)
                                    } else {
                                        Image(systemName: "mic.fill")
                                            .foregroundColor(.white)
                                    }
                                    Text(isWaitingForProcessing ? "全画像解析中..." : "音声を作成")
                                        .foregroundColor(.white)
                                        .udFont(.headline)
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background((apiService.isGeneratingAudio || isWaitingForProcessing) ? Color.gray : Color.blue)
                                .cornerRadius(25)
                            }
                            .disabled(apiService.isGeneratingAudio || isWaitingForProcessing)
                        }
                        .padding(.top, 16)
                    }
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
                                .udFont(.headline)
                                .foregroundColor(.gray)
                        }
                    )
                    .padding(.horizontal, 20)
            }
        }
    }
    
    // 個別画像カード
    private func imageCard(index: Int, image: UIImage) -> some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .cornerRadius(12)
                .shadow(radius: 5)
                .id(index)
        }
    }
    
    // セリフ表示セクション
    private var dialogueSections: some View {
        Group {
            if !selectedImages.isEmpty {
                // 全画像のセリフを表示
                dialogueSectionForAllImages()
            } else {
                // 画像が選択されていない場合の表示
                VStack(alignment: .leading, spacing: 12) {
                    Text("セリフ")
                        .udFont(.headline)
                        .foregroundColor(.black)

                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.1))
                        .frame(height: 100)
                        .overlay(
                            Text("画像を選択してください")
                                .udFont(.body)
                                .foregroundColor(.gray)
                        )
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    // 全画像のセリフセクション
    private func dialogueSectionForAllImages() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !dialogueSettings.isEmpty && !isWaitingForProcessing {
                dialogueListSection
            } else if isWaitingForProcessing {
                // 処理中はセリフリストを非表示にして、処理中メッセージを表示
                processingDialogueSection
            } else if !isWaitingForProcessing {
                // 通常のローディングセクション（処理中でない場合のみ表示）
                loadingDialogueSection
            }
        }
        .padding(.horizontal, 20)
    }
    
    // セリフリストセクション
    private var dialogueListSection: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(Array(dialogueSettings.enumerated()), id: \.element.id) { index, dialogue in
                    VStack(spacing: 8) {
                        dialogueItemView(for: index, dialogue: dialogue)
                        
                        // セリフ追加ボタン（+マークのみ）
                        Button(action: {
                            addDialogueAfter(index: index)
                        }) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(.green)
                                .udFont(.title2)
                                .frame(width: 30, height: 30)
                                .background(Color.green.opacity(0.1))
                                .clipShape(Circle())
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
    
    // 個別セリフアイテムビュー
    private func dialogueItemView(for index: Int, dialogue: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            dialogueHeader(for: index)
            dialogueContentSection(for: index, dialogue: dialogue)
            
            // 年齢と性別の選択セクション
            HStack(spacing: 20) {
                ageSelectionSection(for: index, setting: dialogue)
                genderSelectionSection(for: index, setting: dialogue)
            }
            
            doneButtonSection
        }
        .padding()
        .background(Color.blue.opacity(0.05))
        .cornerRadius(12)
    }
    
    // セリフヘッダー（番号と移動ボタン）
    private func dialogueHeader(for index: Int) -> some View {
        HStack {
            Text("セリフ \(index + 1)")
                .udFont(.headline)
                .foregroundColor(.black)
            
            Spacer()
            
            // 移動ボタン
            HStack(spacing: 8) {
                // 上に移動ボタン
                Button(action: {
                    moveDialogueUp(index: index)
                }) {
                    Image(systemName: "chevron.up")
                        .foregroundColor(index > 0 ? .blue : .gray)
                        .font(.title3)
                        .frame(width: 30, height: 30)
                        .background(Color.gray.opacity(index > 0 ? 0.15 : 0.08))
                        .clipShape(Circle())
                }
                .disabled(index <= 0)
                
                // 下に移動ボタン
                Button(action: {
                    moveDialogueDown(index: index)
                }) {
                    Image(systemName: "chevron.down")
                        .foregroundColor(index < dialogueSettings.count - 1 ? .blue : .gray)
                        .font(.title3)
                        .frame(width: 30, height: 30)
                        .background(Color.gray.opacity(index < dialogueSettings.count - 1 ? 0.15 : 0.08))
                        .clipShape(Circle())
                }
                .disabled(index >= dialogueSettings.count - 1)
            }
        }
    }
    
    // セリフ内容セクション
    private func dialogueContentSection(for index: Int, dialogue: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("セリフ内容")
                .udFont(.subheadline)
                .foregroundColor(.gray)
            
            dialogueTextEditor(for: index, dialogue: dialogue)
        }
    }
    
    // セリフテキストエディター
    private func dialogueTextEditor(for index: Int, dialogue: DialogueSetting) -> some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: Binding(
                get: { editingTexts[dialogue.id, default: dialogue.dialogueText] },
                set: { newValue in
                    editingTexts[dialogue.id] = newValue
                }
            ))
            .udFont(.body)
            .foregroundColor(.black)
            .frame(minHeight: 80)
            .padding(8)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(8)
            .onAppear {
                if editingTexts[dialogue.id] == nil {
                    editingTexts[dialogue.id] = dialogue.dialogueText
                }
            }
            .onChange(of: editingTexts[dialogue.id] ?? "") { newValue in
                if index < dialogueSettings.count {
                    dialogueSettings[index].dialogueText = newValue
                }
            }
            .onTapGesture {
                isKeyboardVisible = true
            }
            .textInputAutocapitalization(.never)
            .disableAutocorrection(false)
            .autocorrectionDisabled(false)
            .submitLabel(.done)
            
            // プレースホルダー
            if (editingTexts[dialogue.id] ?? dialogue.dialogueText).isEmpty {
                Text("セリフを入力してください")
                    .udFont(.body)
                    .foregroundColor(.gray.opacity(0.6))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
    }
    
    // 完了ボタンセクション
    private var doneButtonSection: some View {
        Group {
            if isKeyboardVisible {
                Button(action: {
                    hideKeyboard()
                }) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.white)
                        Text("完了")
                            .foregroundColor(.white)
                            .udFont(.headline)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.blue)
                    .cornerRadius(20)
                }
            }
        }
    }
    
    // 処理中セクション
    private var processingDialogueSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.bubble")
                .font(.largeTitle)
                .foregroundColor(.blue)
            Text("全画像を解析中...")
                .udFont(.headline)
                .foregroundColor(.blue)
            Text("全ての画像からセリフを抽出しています")
                .udFont(.body)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            }
        .padding(.vertical, 40)
    }
    
    // ローディングセクション
    private var loadingDialogueSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.bubble")
                .font(.largeTitle)
                .foregroundColor(.gray)
            Text("AI解析中...")
                .udFont(.headline)
                .foregroundColor(.gray)
            Text("画像からセリフを抽出しています")
                .udFont(.body)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
    }
    
    // 個別セリフセクション
    private func dialogueSection(for index: Int, setting: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("セリフ \(index + 1)")
                .udFont(.headline)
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
                    .udFont(.body)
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
                    .udFont(.headline)
                    .foregroundColor(.black)

                // 年齢・性別選択
                HStack(spacing: 20) {
                    ageSelectionSection(for: index, setting: setting)
                    genderSelectionSection(for: index, setting: setting)
                }
            }
        }
        .padding(.horizontal, 20)
    }
    
    // 年齢選択セクション（個別セリフ用）
    private func ageSelectionSection(for index: Int, setting: DialogueSetting) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("年齢")
                .udFont(.subheadline)
                .foregroundColor(.black)

            Menu {
                ForEach(ageGroups, id: \.self) { ageGroup in
                    Button(action: {
                        if index < dialogueSettings.count {
                            dialogueSettings[index].selectedAge = ageGroup
                        }
                    }) {
                        ageMenuRow(for: ageGroup)
                    }
                }
            } label: {
                HStack {
                    Image(imageNameForAge(setting.selectedAge))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                    Text("▼ \(setting.selectedAge)")
                        .udFont(.body)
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
                .udFont(.subheadline)
                .foregroundColor(.black)

            Menu {
                ForEach(genders, id: \.self) { gender in
                    Button(action: {
                        if index < dialogueSettings.count {
                            dialogueSettings[index].selectedGender = gender
                        }
                    }) {
                        genderMenuRow(for: gender)
                    }
                }
            } label: {
                HStack {
                    Image(imageNameForGender(setting.selectedGender))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                    Text("▼ \(setting.selectedGender)")
                        .udFont(.body)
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
            // AI解析中のテキストとアニメーションを削除
        }
    }
    
    // 音声ボタンセクション
    private var voiceButtonSection: some View {
        VStack(spacing: 16) {
            // txtファイル作成ボタン（セリフリストが表示されるまで非表示）
            if !isWaitingForProcessing && !dialogueSettings.isEmpty {
                let _ = print("デバッグ: セリフを確定するボタンを表示します - isWaitingForProcessing: \(isWaitingForProcessing), dialogueSettings.count: \(dialogueSettings.count)")
                HStack {
                    Spacer()
                    Button(action: {
                        createCombinedTextFile()
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .foregroundColor(.white)
                            Text("セリフを確定する")
                                .foregroundColor(.white)
                                .udFont(.headline)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(Color.green)
                        .cornerRadius(25)
                    }
                    .disabled(!hasAnyDialogues())
                }
            } else {
                let _ = print("デバッグ: セリフを確定するボタンを非表示にします - isWaitingForProcessing: \(isWaitingForProcessing), dialogueSettings.isEmpty: \(dialogueSettings.isEmpty)")
            }
            
            // 音声生成ボタン（txtファイル作成後に表示、処理中は非表示）
            if showVoiceButton && !isWaitingForProcessing {
                HStack {
                    Spacer()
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
                                .udFont(.headline)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(apiService.isGeneratingAudio ? Color.gray : Color.blue)
                        .cornerRadius(25)
                    }
                    .disabled(apiService.isGeneratingAudio || !hasAnyDialogues())
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
    
    private func parseAIResponse(_ response: String) {
        print("デバッグ: parseAIResponse() が呼ばれました")
        print("デバッグ: 現在のapiService.currentAnalyzingImageIndex = \(apiService.currentAnalyzingImageIndex)")
        print("デバッグ: AI応答内容:")
        print(response)
        
        // 複数のセリフブロックを抽出（性別＋任意の年齢に対応／改行対応）
        // パターン1: 【男性】年齢: 大人 セリフ: 「...」
        // パターン2: 【男性】セリフ: 「...」
        let blockPattern = "【([^】]+)】(?:年齢:\\s*([^\\s]+)\\s*)?セリフ:?\\s*「([^」]+)」"
        let regex = try! NSRegularExpression(pattern: blockPattern, options: [.dotMatchesLineSeparators])
        let matches = regex.matches(in: response, options: [], range: NSRange(location: 0, length: response.utf16.count))
        
        print("デバッグ: 正規表現マッチ数: \(matches.count)")
        
        var newSettings: [DialogueSetting] = []
        
        for match in matches {
            if match.numberOfRanges >= 4 {
                let genderRange = match.range(at: 1)
                let ageRange = match.range(at: 2) // 任意
                let dialogueRange = match.range(at: 3)
                
                if let genderString = Range(genderRange, in: response),
                   let dialogueString = Range(dialogueRange, in: response) {
                    
                    let gender = String(response[genderString]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let dialogue = String(response[dialogueString])
                    let age: String = {
                        if ageRange.location != NSNotFound, let ageString = Range(ageRange, in: response) {
                            let extractedAge = String(response[ageString]).trimmingCharacters(in: .whitespacesAndNewlines)
                            return extractedAge.isEmpty ? "大人" : extractedAge
                        } else { return "大人" }
                    }()
                    
                    print("デバッグ: 抽出された性別: '\(gender)'")
                    print("デバッグ: 抽出された年齢: '\(age)'")
                    print("デバッグ: 抽出されたセリフ: '\(dialogue)'")
                    
                    // 性別の正規化
                    let normalizedGender = gender.contains("男性") ? "男性" : (gender.contains("女性") ? "女性" : "男性")
                    
                    // 年齢の正規化
                    let normalizedAge: String
                    if age.contains("子供") { normalizedAge = "子供" }
                    else if age.contains("学生") { normalizedAge = "学生" }
                    else if age.contains("高齢") { normalizedAge = "高齢" }
                    else { normalizedAge = "大人" }
                    
                    let setting = DialogueSetting(
                        dialogueText: dialogue,
                        selectedGender: normalizedGender,
                        selectedAge: normalizedAge
                    )
                    newSettings.append(setting)
                    
                    print("デバッグ: セリフ設定を追加: \(dialogue) (\(normalizedGender), \(normalizedAge))")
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
            
            // 受信レスポンス数を更新（txtファイル作成は手動に変更）
            responsesReceived += 1
            print("デバッグ: responsesReceived = \(responsesReceived)/\(selectedImages.count)")
            print("デバッグ: AI解析完了。セリフを編集してから「txtファイル作成」ボタンを押してください。")
        } else {
            print("デバッグ: セリフが解析されませんでした。フォールバック処理を試行します")
            
            // フォールバック: より柔軟なパターンで解析を試行
            // パターン1: 【男性】年齢: 大人 セリフ: 「...」
            // パターン2: 【男性】セリフ: 「...」
            // パターン3: 男性 セリフ: 「...」
            let fallbackPattern = "(?:【([^】]+)】|([男女]性)).*?セリフ:?\\s*「([^」]+)」"
            let fallbackRegex = try! NSRegularExpression(pattern: fallbackPattern, options: [.dotMatchesLineSeparators])
            let fallbackMatches = fallbackRegex.matches(in: response, options: [], range: NSRange(location: 0, length: response.utf16.count))
            
            print("デバッグ: フォールバック正規表現マッチ数: \(fallbackMatches.count)")
            
            var fallbackSettings: [DialogueSetting] = []
            
            for match in fallbackMatches {
                if match.numberOfRanges >= 4 {
                    let genderRange1 = match.range(at: 1) // 【男性】パターン
                    let genderRange2 = match.range(at: 2) // 男性パターン
                    let dialogueRange = match.range(at: 3)
                    
                    if let dialogueString = Range(dialogueRange, in: response) {
                        let dialogue = String(response[dialogueString])
                        let gender: String
                        
                        if genderRange1.location != NSNotFound, let genderString = Range(genderRange1, in: response) {
                            // 【男性】パターン
                            let extractedGender = String(response[genderString]).trimmingCharacters(in: .whitespacesAndNewlines)
                            gender = extractedGender.contains("男性") ? "男性" : (extractedGender.contains("女性") ? "女性" : "男性")
                        } else if genderRange2.location != NSNotFound, let genderString = Range(genderRange2, in: response) {
                            // 男性パターン
                            gender = String(response[genderString]).trimmingCharacters(in: .whitespacesAndNewlines)
                        } else {
                            gender = "男性" // デフォルト
                        }
                        
                        print("デバッグ: フォールバック - 性別: '\(gender)', セリフ: '\(dialogue)'")
                        
                        let setting = DialogueSetting(
                            dialogueText: dialogue,
                            selectedGender: gender,
                            selectedAge: "大人" // フォールバック時はデフォルトで大人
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
                
                // 受信レスポンス数を更新（txtファイル作成は手動に変更）
                responsesReceived += 1
                print("デバッグ: responsesReceived = \(responsesReceived)/\(selectedImages.count)")
                print("デバッグ: AI解析完了。セリフを編集してから「txtファイル作成」ボタンを押してください。")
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
    
    // セリフ解析完了を待ってからVoicePlaybackViewに遷移
    private func waitForAnalysisCompletion() {
        print("デバッグ: セリフ解析完了を待機中...")
        
        // 既にセリフが解析済みの場合は即座に遷移
        if !dialogueSettings.isEmpty {
            print("デバッグ: セリフが既に解析済み、VoicePlaybackViewに遷移")
            isWaitingForProcessing = false
            showingVoicePlayback = true
            return
        }
        
        // 全画像の解析完了を監視
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
            print("デバッグ: 解析完了チェック中... dialogueSettings.count = \(self.dialogueSettings.count)")
            print("デバッグ: completedImageIndices = \(self.completedImageIndices.sorted())")
            print("デバッグ: selectedImages.count = \(self.selectedImages.count)")
            
            // 全画像の解析が完了したかチェック
            let allImagesAnalyzed = self.completedImageIndices.count == self.selectedImages.count && !self.selectedImages.isEmpty
            
            if allImagesAnalyzed && !self.dialogueSettings.isEmpty {
                timer.invalidate()
                print("デバッグ: 全画像の解析完了、VoicePlaybackViewに遷移")
                DispatchQueue.main.async {
                    self.isWaitingForProcessing = false
                    self.showingVoicePlayback = true
                }
            }
        }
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
                self.textFileAlertMessage = "セリフを確定しました"
                self.showingTextFileAlert = true
                // txtファイル作成後に音声化ボタンを表示
                self.showVoiceButton = true
                print("デバッグ: showingTextFileAlert = \(self.showingTextFileAlert)")
                print("デバッグ: showVoiceButton = \(self.showVoiceButton)")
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
    
    
    // キーボードを下げる関数
    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isKeyboardVisible = false
    }
    
    // セリフの順番を移動する関数（上に移動）
    private func moveDialogueUp(index: Int) {
        guard index > 0 && index < dialogueSettings.count else { return }
        
        // セリフを一つ上に移動
        let item = dialogueSettings.remove(at: index)
        dialogueSettings.insert(item, at: index - 1)
        
        // imageDialoguesも更新
        updateImageDialogues()
        
        print("セリフ \(index + 1) を上に移動しました")
    }
    
    // セリフの順番を移動する関数（下に移動）
    private func moveDialogueDown(index: Int) {
        guard index >= 0 && index < dialogueSettings.count - 1 else { return }
        
        // セリフを一つ下に移動
        let item = dialogueSettings.remove(at: index)
        dialogueSettings.insert(item, at: index + 1)
        
        // imageDialoguesも更新
        updateImageDialogues()
        
        print("セリフ \(index + 1) を下に移動しました")
    }
    
    // セリフを追加する関数（指定位置の後）
    private func addDialogueAfter(index: Int) {
        let newDialogue = DialogueSetting(
            dialogueText: "",
            selectedGender: "男性",
            selectedAge: "大人"
        )
        
        // 指定位置の後に挿入
        dialogueSettings.insert(newDialogue, at: index + 1)
        
        // imageDialoguesも更新
        updateImageDialogues()
        
        print("セリフ \(index + 2) の位置に新しいセリフを追加しました")
    }
    
    // セリフを最後に追加する関数
    private func addDialogueAtEnd() {
        let newDialogue = DialogueSetting(
            dialogueText: "",
            selectedGender: "男性",
            selectedAge: "大人"
        )
        
        // 最後に追加
        dialogueSettings.append(newDialogue)
        
        // imageDialoguesも更新
        updateImageDialogues()
        
        print("最後に新しいセリフを追加しました（総数: \(dialogueSettings.count)）")
    }
    
    // imageDialoguesを更新する関数
    private func updateImageDialogues() {
        // 現在の画像のセリフを更新（簡易的な実装）
        if currentImageIndex < imageDialogues.count {
            // 実際の実装では、どの画像のセリフかを正確に判定する必要がある
            // 現在は全てのセリフを現在の画像に割り当て
            imageDialogues[currentImageIndex] = dialogueSettings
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
【年齢を子供/大人/学生/高齢から選択】
セリフ: 「セリフ内容」
7. 性別がキャラクターの人物像から不明な場合は男性を選択してください。
8. 年齢がキャラクターの人物像から不明な場合は大人を選択してください。
9. セリフは絶対に勝手に改変せず、画像から読み取ったテキストのみを正確に表示してください。

このルールに従い、提供された画像から話の順番に沿ってセリフを抽出してください。
"""
    }
    
    private func imageNameForAge(_ age: String) -> String {
        switch age {
        case "子供":
            return "child"
        case "学生":
            return "student"
        case "大人":
            return "adult"
        default:
            return "eldery"
        }
    }
    
    private func imageNameForGender(_ gender: String) -> String {
        return gender == "男性" ? "man" : "woman"
    }
    
    private func ageMenuRow(for age: String) -> some View {
        HStack {
            Image(imageNameForAge(age))
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
            Text(age)
                .udFont(.body)
        }
    }
    
    private func genderMenuRow(for gender: String) -> some View {
        HStack {
            Image(imageNameForGender(gender))
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
            Text(gender)
                .udFont(.body)
        }
    }
}
