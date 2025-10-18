import Foundation
import SwiftUI
import AVFoundation
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

struct NextScreenView: View {
    let images: [UIImage]
    let dialogueSettings: [DialogueSetting]
    let imageDialogues: [[DialogueSetting]] // 画像ごとのセリフ配列
    
    @Binding var isPresented: Bool // モーダルを閉じるためのBinding
    @Binding var parentIsPresented: Bool // 親のモーダルも閉じるためのBinding
    @Binding var selectedImagesBinding: [UIImage] // 画像選択をリセットするためのBinding
    @Binding var pickerItemsBinding: [PhotosPickerItem] // ピッカー選択をリセットするためのBinding
    
    @StateObject private var apiService = APIService()
    
    // リスト・コマ共通の再生状態
    @State private var audioPlayer: AVAudioPlayer?
    @State private var isLoadingIndex: Int? = nil
    @State private var errorMessage: String? = nil
    
    // コマ検出・オーバーレイ
    @State private var comicPanels: [ComicPanel] = []
    @State private var isDetectingPanels = false
    @State private var panelDetectionError: String?
    
    // 画像切り替え用
    @State private var currentImageIndex = 0
    
    // 画像ごとのコマ検出結果を保存
    @State private var imageComicPanels: [[ComicPanel]] = []
    @State private var analyzedImageIndices: Set<Int> = []

    var body: some View {
        VStack(spacing: 16) {
            // 画像切り替えナビゲーション
            if images.count > 1 {
                HStack {
                    Button(action: {
                        if currentImageIndex > 0 {
                            withAnimation(.easeInOut) {
                                currentImageIndex -= 1
                            }
                        }
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundColor(currentImageIndex > 0 ? .blue : .gray)
                            .frame(width: 44, height: 44)
                            .background(Color.gray.opacity(currentImageIndex > 0 ? 0.15 : 0.08))
                            .clipShape(Circle())
                    }
                    .disabled(currentImageIndex <= 0)

                    Spacer()

                    Text("\(currentImageIndex + 1)/\(images.count)")
                        .udFont(.headline)
                        .foregroundColor(.black)

                    Spacer()

                    Button(action: {
                        if currentImageIndex < images.count - 1 {
                            withAnimation(.easeInOut) {
                                currentImageIndex += 1
                            }
                        }
                    }) {
                        Image(systemName: "chevron.right")
                            .font(.title2)
                            .foregroundColor(currentImageIndex < images.count - 1 ? .blue : .gray)
                            .frame(width: 44, height: 44)
                            .background(Color.gray.opacity(currentImageIndex < images.count - 1 ? 0.15 : 0.08))
                            .clipShape(Circle())
                    }
                    .disabled(currentImageIndex >= images.count - 1)
                }
                .padding(.horizontal, 20)
            }

            GeometryReader { outer in
                if currentImageIndex < images.count {
                    ZStack {
                        Image(uiImage: images[currentImageIndex])
                            .resizable()
                            .scaledToFit()
                            .frame(width: outer.size.width - 40,
                                   height: min(UIScreen.main.bounds.height * 0.58, 700))
                            .cornerRadius(12)
                            .shadow(radius: 5)

                        // コマオーバーレイ（Buttonを使用）
                        ZStack {
                            ForEach(comicPanels.indices, id: \.self) { index in
                                let panel = comicPanels[index]
                                let rect = CGRect(
                                    x: panel.boundingBox.minX * (outer.size.width - 40),
                                    y: panel.boundingBox.minY * min(UIScreen.main.bounds.height * 0.58, 700),
                                    width: panel.boundingBox.width * (outer.size.width - 40),
                                    height: panel.boundingBox.height * min(UIScreen.main.bounds.height * 0.58, 700)
                                )

                                Button(action: {
                                    print("タップされたコマ: index=\(index), dialogueIndex=\(panel.dialogueIndex), rect=\(rect)")
                                    playDialogue(at: panel.dialogueIndex)
                                }) {
                                    // 再生ボタンのみ表示（枠なし）
                                    Group {
                                        if isLoadingIndex == panel.dialogueIndex {
                                            ProgressView()
                                                .scaleEffect(0.8)
                                                .foregroundColor(.blue.opacity(0.8))
                                        } else {
                                            Image(systemName: "play.circle.fill")
                                                .font(.title2)
                                                .foregroundColor(.blue.opacity(0.8))
                                        }
                                    }
                                    .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                                }
                                .buttonStyle(PlainButtonStyle())
                                .position(x: rect.midX, y: rect.midY)
                            }
                        }
                    }
                    .frame(width: outer.size.width - 40,
                           height: min(UIScreen.main.bounds.height * 0.58, 700))
                    .padding(.horizontal, 20)
                }
            }
            .frame(height: min(UIScreen.main.bounds.height * 0.58, 700))

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .udFont(.footnote)
                    .foregroundColor(.red)
            }
            
            // 保存ボタン
            Button(action: saveToLibrary) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.down")
                        .udFont(.headline)
                    Text("Libraryに保存")
                        .udFont(.headline)
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color.blue)
                .cornerRadius(25)
            }
            .padding(.top, 20)
        }
        .padding()
        .onAppear {
            initializeComicPanels()
            detectComicPanelsForAllImages()
        }
        .onChange(of: currentImageIndex) { _, newIndex in
            // 画像切り替え時に現在の画像のコマを表示
            updateComicPanelsForCurrentImage()
        }
    }
}

#Preview {
    NextScreenView(
        images: [], 
        dialogueSettings: [], 
        imageDialogues: [], 
        isPresented: Binding.constant(false), 
        parentIsPresented: Binding.constant(false),
        selectedImagesBinding: Binding.constant([]),
        pickerItemsBinding: Binding.constant([])
    )
}

private extension NextScreenView {
    // コマ検出結果の配列を初期化
    func initializeComicPanels() {
        imageComicPanels = Array(repeating: [], count: images.count)
        analyzedImageIndices = []
    }
    
    // 全ての画像のコマ検出を順次実行
    func detectComicPanelsForAllImages() {
        print("全画像のコマ検出を開始: \(images.count)枚")
        
        // 現在の画像のコマを表示
        updateComicPanelsForCurrentImage()
        
        // 全ての画像に対してコマ検出を実行
        for (index, image) in images.enumerated() {
            // 少し遅延を入れてAPI制限を回避
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 2.0) {
                self.detectComicPanelsForImage(at: index)
            }
        }
    }
    
    // 指定された画像のコマ検出を実行
    func detectComicPanelsForImage(at imageIndex: Int) {
        guard imageIndex < images.count else { return }
        
        // 既に解析済みの場合はスキップ
        if analyzedImageIndices.contains(imageIndex) {
            print("画像 \(imageIndex + 1) は既に解析済みです")
            return
        }
        
        let image = images[imageIndex]
        isDetectingPanels = true
        panelDetectionError = nil
        
        print("画像 \(imageIndex + 1) のコマ検出を開始")
        
        // 現在の画像に対応するセリフのみを使用
        let currentImageDialogues = imageIndex < imageDialogues.count ? imageDialogues[imageIndex] : []
        apiService.detectComicPanels(in: image, dialogueSettings: currentImageDialogues) { panels in
            DispatchQueue.main.async {
                self.isDetectingPanels = false
                if panels.isEmpty {
                    self.panelDetectionError = "画像 \(imageIndex + 1) のコマ認識に失敗しました"
                } else {
                    // 検出結果を保存
                    self.imageComicPanels[imageIndex] = panels
                    self.analyzedImageIndices.insert(imageIndex)
                    
                    // 現在表示中の画像の場合はコマを更新
                    if imageIndex == self.currentImageIndex {
                        self.updateComicPanelsForCurrentImage()
                    }
                    
                    print("画像 \(imageIndex + 1) のコマ認識完了: \(panels.count)個のコマを検出")
                    for (panelIndex, panel) in panels.enumerated() {
                        print("コマ\(panelIndex): dialogueIndex=\(panel.dialogueIndex), boundingBox=\(panel.boundingBox)")
                    }
                }
            }
        }
    }
    
    // 現在の画像のコマ検出結果を表示用に更新
    func updateComicPanelsForCurrentImage() {
        guard currentImageIndex < imageComicPanels.count else { return }
        comicPanels = imageComicPanels[currentImageIndex]
        print("画像 \(currentImageIndex + 1) のコマを表示: \(comicPanels.count)個")
    }
    
    func playDialogue(at index: Int) {
        // 現在の画像のセリフ配列から該当するセリフを取得
        guard currentImageIndex < imageDialogues.count else { return }
        let currentImageDialogues = imageDialogues[currentImageIndex]
        guard index < currentImageDialogues.count else { return }
        
        let setting = currentImageDialogues[index]
        isLoadingIndex = index
        errorMessage = nil
        audioPlayer?.stop()
        
        // テキストマッチングで最適な音声を選択
        let matchedDialogueIndex = findBestMatchingDialogue(for: setting.dialogueText)
        
        let apiKey = "k7Q-67K2r566059"
        let baseURL = "https://deprecatedapis.tts.quest/v2/voicevox/audio/"
        var components = URLComponents(string: baseURL)!
        let speaker = setting.selectedGender == "男性" ? 11 : 10
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "speaker", value: String(speaker)),
            URLQueryItem(name: "pitch", value: "0"),
            URLQueryItem(name: "intonationScale", value: "1"),
            URLQueryItem(name: "speed", value: "1"),
            URLQueryItem(name: "text", value: setting.dialogueText)
        ]
        guard let url = components.url else {
            isLoadingIndex = nil
            errorMessage = "URL生成に失敗しました"
            return
        }
        let request = URLRequest(url: url, timeoutInterval: 30)
        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.isLoadingIndex = nil
            }
            if let error = error {
                DispatchQueue.main.async { self.errorMessage = error.localizedDescription }
                return
            }
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200, let data = data else {
                DispatchQueue.main.async { self.errorMessage = "音声取得に失敗しました" }
                return
            }
            DispatchQueue.main.async {
                do {
                    self.audioPlayer = try AVAudioPlayer(data: data)
                    self.audioPlayer?.prepareToPlay()
                    self.audioPlayer?.play()
                } catch {
                    self.errorMessage = "音声再生に失敗しました"
                }
            }
        }.resume()
    }
    
    // テキストマッチングで最適な音声を選択
    private func findBestMatchingDialogue(for targetText: String, in dialogueTexts: [String]) -> Int {
        // レーベンシュタイン距離で最も近いテキストを検索
        var bestMatch = 0
        var minDistance = Int.max
        
        for (index, dialogueText) in dialogueTexts.enumerated() {
            let distance = levenshteinDistance(targetText, dialogueText)
            if distance < minDistance {
                minDistance = distance
                bestMatch = index
            }
        }
        
        print("テキストマッチング: '\(targetText)' → インデックス \(bestMatch) (距離: \(minDistance))")
        return bestMatch
    }
    
    // テキストマッチングで最適な音声を選択（従来の方法）
    private func findBestMatchingDialogue(for targetText: String) -> Int {
        // FunctionViewで作成されたテキストファイルを読み込み
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let textFileURL = documentsPath.appendingPathComponent("text.txt")
        
        do {
            let textContent = try String(contentsOf: textFileURL, encoding: .utf8)
            let dialogueTexts = extractDialogueTexts(from: textContent)
            return findBestMatchingDialogue(for: targetText, in: dialogueTexts)
            
        } catch {
            print("テキストファイルの読み込みに失敗: \(error)")
            return 0 // フォールバック
        }
    }
    
    // テキストファイルからセリフテキストを抽出
    private func extractDialogueTexts(from textContent: String) -> [String] {
        let pattern = "セリフ: 「([^」]+)」"
        let regex = try! NSRegularExpression(pattern: pattern, options: [])
        let matches = regex.matches(in: textContent, options: [], range: NSRange(location: 0, length: textContent.utf16.count))
        
        var dialogueTexts: [String] = []
        for match in matches {
            if let range = Range(match.range(at: 1), in: textContent) {
                let dialogueText = String(textContent[range])
                dialogueTexts.append(dialogueText)
            }
        }
        
        return dialogueTexts
    }
    
    // レーベンシュタイン距離を計算
    private func levenshteinDistance(_ s1: String, _ s2: String) -> Int {
        let a = Array(s1)
        let b = Array(s2)
        let m = a.count
        let n = b.count

        // ✅ 空文字を安全に処理
        if m == 0 { return n }
        if n == 0 { return m }

        var matrix = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)

        for i in 0...m { matrix[i][0] = i }
        for j in 0...n { matrix[0][j] = j }

        if m >= 1 && n >= 1 {
            for i in 1...m {
                for j in 1...n {
                    if a[i - 1] == b[j - 1] {
                        matrix[i][j] = matrix[i - 1][j - 1]
                    } else {
                        matrix[i][j] = min(
                            matrix[i - 1][j] + 1,    // 削除
                            matrix[i][j - 1] + 1,    // 挿入
                            matrix[i - 1][j - 1] + 1 // 置換
                        )
                    }
                }
            }
        }

        return matrix[m][n]
    }
    
    // ライブラリに保存
    func saveToLibrary() {
        // 画像ごとのコマ検出結果をまとめて保存
        let allComicPanels = imageComicPanels.flatMap { $0 }
        
        // 音声ファイルを取得
        let audioData = getAudioDataFromDocuments()
        
        // LibraryStoreに保存
        LibraryStore.shared.append(
            images: images,
            title: "コマ解析済み画像",
            dialogueSettings: dialogueSettings,
            selectedAgeGroup: nil,
            audioData: audioData,
            comicPanels: allComicPanels
        )
        
        print("ライブラリに保存完了: \(images.count)枚の画像と\(allComicPanels.count)個のコマ")
        if let audioData = audioData {
            print("音声ファイルも保存: \(audioData.count) bytes")
        }
        
        // 保存完了後、すべてを閉じてCameraHomeViewに戻る
        DispatchQueue.main.async {
            // 画像選択をリセット
            selectedImagesBinding.removeAll()
            pickerItemsBinding.removeAll()
            // 現在のモーダルを閉じる
            isPresented = false
            // 親のモーダルも閉じる
            parentIsPresented = false
        }
    }
    
    // Documentsディレクトリから音声ファイルを取得
    private func getAudioDataFromDocuments() -> Data? {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let audioFileURL = documentsPath.appendingPathComponent("combined_voice.m4a")
        
        do {
            let audioData = try Data(contentsOf: audioFileURL)
            print("音声ファイルを取得: \(audioFileURL.path)")
            return audioData
        } catch {
            print("音声ファイルの取得に失敗: \(error.localizedDescription)")
            return nil
        }
    }
}
