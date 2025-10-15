import SwiftUI
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

// ライブラリ詳細画面（NextScreenViewと同等の機能）
struct LibraryDetailView: View {
    let item: SavedLibraryItem
    
    @StateObject private var apiService = APIService()
    
    // リスト・コマ共通の再生状態
    @State private var audioPlayer: AVAudioPlayer?
    @State private var isLoadingIndex: Int? = nil
    @State private var errorMessage: String? = nil
    
    // 音声再生用の状態
    @State private var isPlaying = false
    @State private var progress: Double = 0.0
    @State private var currentTime: Double = 0.0
    @State private var duration: Double = 0.0
    @State private var audioURL: String?
    @State private var isDownloading = false
    @State private var downloadError: String?
    
    // コマ検出・オーバーレイ
    @State private var comicPanels: [ComicPanel] = []
    @State private var isDetectingPanels = false
    @State private var panelDetectionError: String?
    
    // 画像切り替え用
    @State private var currentImageIndex = 0
    
    // 画像ごとのコマ検出結果を保存
    @State private var imageComicPanels: [[ComicPanel]] = []
    @State private var analyzedImageIndices: Set<Int> = []
    
    // 保存された画像データをUIImageに変換
    private var images: [UIImage] {
        item.imagesJPEGData.compactMap { UIImage(data: $0) }
    }
    
    // 画像ごとのセリフ配列（保存されたdialogueSettingsを画像数に分割）
    private var imageDialogues: [[DialogueSetting]] {
        let dialoguesPerImage = max(1, item.dialogueSettings.count / max(1, images.count))
        var result: [[DialogueSetting]] = []
        var currentIndex = 0
        
        for _ in 0..<images.count {
            let endIndex = min(currentIndex + dialoguesPerImage, item.dialogueSettings.count)
            let dialogues = Array(item.dialogueSettings[currentIndex..<endIndex])
            result.append(dialogues)
            currentIndex = endIndex
        }
        
        return result
    }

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
            
            // 音声コントロールセクション
            audioControlSection
        }
        .padding()
        .onAppear {
            initializeComicPanels()
            detectComicPanelsForAllImages()
            generateAndSetupAudio()
        }
        .onChange(of: currentImageIndex) { _, newIndex in
            // 画像切り替え時に現在の画像のコマを表示
            updateComicPanelsForCurrentImage()
        }
    }


    // 音声コントロールセクション
    private var audioControlSection: some View {
        Group {
            if isDownloading {
                downloadingView
            } else if let error = downloadError {
                errorView(error: error)
            } else if audioURL != nil || audioPlayer != nil {
                audioPlayerView
            } else {
                // 音声ファイルがない場合の表示
                VStack(spacing: 16) {
                    Image(systemName: "speaker.slash")
                        .udFont(.largeTitle)
                        .foregroundColor(.gray)
                    Text("音声ファイルがありません")
                        .udFont(.headline)
                        .foregroundColor(.gray)
                }
                .padding(.vertical, 40)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
    
    // ダウンロード中ビュー
    private var downloadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("音声をダウンロード中...")
                .udFont(.headline)
                .foregroundColor(.gray)
        }
        .padding(.vertical, 40)
    }
    
    // エラービュー
    private func errorView(error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .udFont(.largeTitle)
                .foregroundColor(.red)
            Text("音声生成エラー")
                .udFont(.headline)
                .foregroundColor(.red)
            Text(error)
                .udFont(.body)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            
            // 再試行ボタン
            Button(action: {
                downloadError = nil
                generateAndSetupAudio()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .udFont(.headline)
                    Text("再試行")
                        .udFont(.headline)
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color.blue)
                .cornerRadius(25)
            }
            .padding(.top, 10)
        }
        .padding(.vertical, 40)
    }
    
    // 音声プレイヤービュー
    private var audioPlayerView: some View {
        VStack(spacing: 8) {
            Slider(value: $progress, in: 0...1)
                .accentColor(.gray)
            
            // 時間表示
            HStack {
                Text(formatTime(currentTime))
                    .udFont(.caption)
                    .foregroundColor(.gray)
                Spacer()
                Text(formatTime(duration))
                    .udFont(.caption)
                    .foregroundColor(.gray)
            }
            
            // 再生コントロール
            HStack(spacing: 40) {
                Button(action: skipBackward) {
                    Image(systemName: "gobackward.30")
                        .udFont(.title2)
                        .foregroundColor(.black)
                }
                
                Button(action: togglePlayback) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .udFont(.title)
                        .foregroundColor(.black)
                }
                
                Button(action: skipForward) {
                    Image(systemName: "goforward.30")
                        .udFont(.title2)
                        .foregroundColor(.black)
                }
            }
        }
    }


}
private extension LibraryDetailView {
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
    
    // 音声生成とセットアップ
    private func generateAndSetupAudio() {
        print("デバッグ: generateAndSetupAudio() 開始")
        
        // 保存された音声ファイルがある場合はそれを使用
        if let savedAudioData = item.audioData {
            print("デバッグ: 保存された音声ファイルを使用")
            audioURL = "saved_audio" // 音声プレイヤービューを表示するためのフラグ
            setupAudioPlayer(with: savedAudioData)
            return
        }
        
        // 保存された音声ファイルがない場合は新しく生成
        print("デバッグ: 音声ファイルを新規生成")
        apiService.generateAudio(dialogueSettings: item.dialogueSettings) { audioURL in
            DispatchQueue.main.async {
                print("デバッグ: 音声生成完了、audioURL = \(audioURL ?? "nil")")
                if let audioURL = audioURL {
                    self.audioURL = audioURL
                    print("デバッグ: downloadAndSetupAudio() を呼び出し")
                    self.downloadAndSetupAudio(audioURL: audioURL)
                } else {
                    print("デバッグ: 音声生成失敗、エラーメッセージを設定")
                    // VOICEVOX APIが失敗した場合、エラーメッセージを表示
                    self.downloadError = "VOICEVOX APIでの音声生成に失敗しました。\n\n考えられる原因:\n• レート制限に達している（429エラー）\n• APIポイントが不足している\n• APIキーが無効または未設定\n• インターネット接続の問題\n\n解決方法:\n1. しばらく待ってから再試行（レート制限回避）\n2. 残りポイントを確認してください\n3. APIキーを確認してください\n\n（WEB版VOICEVOX APIを使用しています）"
                    self.isDownloading = false
                }
            }
        }
    }
    
    private func downloadAndSetupAudio(audioURL: String) {
        print("デバッグ: downloadAndSetupAudio() 開始")
        print("デバッグ: audioURL = \(audioURL)")
        
        isDownloading = true
        downloadError = nil
        
        guard let url = URL(string: audioURL) else {
            print("デバッグ: 無効なURL")
            downloadError = "無効なURLです"
            isDownloading = false
            return
        }

        // file://（ローカルファイル）の場合はキャッシュを使わず直接再生
        if url.isFileURL {
            print("デバッグ: ローカルファイルURLのためキャッシュをスキップして直接再生します")
            isDownloading = false
            setupAudioPlayerFromFile(url: url)
            return
        }
        
        // キャッシュディレクトリにファイルを保存
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let audioFilename = url.lastPathComponent
        let localAudioURL = cacheDir.appendingPathComponent(audioFilename)
        
        // 既にキャッシュされている場合はそれを使用
        if FileManager.default.fileExists(atPath: localAudioURL.path) {
            print("デバッグ: キャッシュされた音声ファイルを使用します: \(localAudioURL.path)")
            isDownloading = false
            setupAudioPlayerFromFile(url: localAudioURL)
            return
        }
        
        print("デバッグ: キャッシュファイルが存在しないため、ダウンロードを開始")
        
        URLSession.shared.dataTask(with: url) { data, response, error in
            DispatchQueue.main.async {
                print("デバッグ: URLSession完了")
                self.isDownloading = false
                
                if let error = error {
                    print("デバッグ: ダウンロードエラー: \(error.localizedDescription)")
                    self.downloadError = "ダウンロードエラー: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data else {
                    self.downloadError = "音声データが取得できませんでした"
                    return
                }
                
                // キャッシュディレクトリに保存
                do {
                    try data.write(to: localAudioURL)
                    print("音声ファイルをキャッシュに保存しました: \(localAudioURL.path)")
                    self.setupAudioPlayerFromFile(url: localAudioURL)
                } catch {
                    print("キャッシュ保存に失敗、メモリから再生: \(error)")
                    self.setupAudioPlayer(with: data)
                }
            }
        }.resume()
    }
    
    private func setupAudioPlayerFromFile(url: URL) {
        print("デバッグ: setupAudioPlayerFromFile() 開始")
        print("デバッグ: ファイルURL = \(url.path)")
        
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.prepareToPlay()
            duration = audioPlayer?.duration ?? 0.0
            
            print("デバッグ: 音声プレイヤー設定完了、duration = \(duration)")
            
            // プログレス更新用のタイマーを設定
            Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                if let player = audioPlayer {
                    currentTime = player.currentTime
                    progress = duration > 0 ? currentTime / duration : 0.0
                }
            }
        } catch {
            print("デバッグ: 音声ファイル読み込みエラー: \(error.localizedDescription)")
            downloadError = "音声プレイヤーの設定に失敗しました: \(error.localizedDescription)"
        }
    }
    
    private func setupAudioPlayer(with data: Data) {
        do {
            audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer?.prepareToPlay()
            duration = audioPlayer?.duration ?? 0.0
            
            // プログレス更新用のタイマーを設定
            Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                if let player = audioPlayer {
                    currentTime = player.currentTime
                    progress = duration > 0 ? currentTime / duration : 0.0
                }
            }
        } catch {
            downloadError = "音声プレイヤーの設定に失敗しました: \(error.localizedDescription)"
        }
    }
    
    // 再生/一時停止の切り替え
    private func togglePlayback() {
        if isPlaying {
            audioPlayer?.pause()
        } else {
            audioPlayer?.play()
        }
        isPlaying.toggle()
    }
    
    private func skipForward() {
        currentTime = min(currentTime + 5.0, duration)
        audioPlayer?.currentTime = currentTime
        progress = duration > 0 ? currentTime / duration : 0
    }
    
    private func skipBackward() {
        currentTime = max(currentTime - 5.0, 0.0)
        audioPlayer?.currentTime = currentTime
        progress = duration > 0 ? currentTime / duration : 0
    }

    // 秒数をmm:ss文字列化
    private func formatTime(_ time: Double) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
