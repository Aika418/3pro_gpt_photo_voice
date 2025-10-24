import SwiftUI
import AVFoundation
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

//音声再生画面
struct VoicePlaybackView: View {
    let selectedImages: [UIImage] //表示する画像配列
    let dialogueSettings: [DialogueSetting] // セリフ設定
    let imageDialogues: [[DialogueSetting]] // 画像ごとのセリフ配列
    let preGeneratedAudioURL: String? // 事前生成済み音声ファイルのURL
    //再生状態・進行度・時間管理・プレイヤーを管理
    
    @State private var isPlaying = false
    @State private var progress: Double = 0.0
    @State private var currentTime: Double = 0.0
    @State private var duration: Double = 0.0
    @State private var audioPlayer: AVAudioPlayer?
    @State private var audioURL: String?
    @State private var isDownloading = false
    @State private var downloadError: String?
    
    // 画像上のコマタップ処理は NextScreenView へ移動
    
    @Binding var isPresented: Bool
    @Binding var parentIsPresented: Bool
    //保存時に選択状態をリセットするために親から受け取る参照
    @Binding var selectedImagesBinding: [UIImage]
    @Binding var pickerItemsBinding: [PhotosPickerItem]
    
    @StateObject private var apiService = APIService()
    @State private var showNextScreen = false
    
    // NavigationLinkで遷移した場合の戻る処理用
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        VStack(spacing: 0) {
            pageIndicatorSection
            mainContentSection
        }
        .background(Color.white)
        .onAppear {
            // 事前生成済み音声ファイルがある場合はそれを使用
            if let preGeneratedURL = preGeneratedAudioURL {
                print("デバッグ: VoicePlaybackView - 事前生成済み音声ファイルを使用: \(preGeneratedURL)")
                audioURL = preGeneratedURL
                downloadAndSetupAudio(audioURL: preGeneratedURL)
            } else if audioURL == nil && audioPlayer == nil {
                print("デバッグ: VoicePlaybackView - 音声ファイルが存在しないため生成を開始")
                generateAndSetupAudio()
            } else {
                print("デバッグ: VoicePlaybackView - 既に音声ファイルが存在するため再生成をスキップ")
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    // NavigationLinkで遷移した場合はpresentationModeを使用
                    presentationMode.wrappedValue.dismiss()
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
        .fullScreenCover(isPresented: $showNextScreen) {
            NextScreenView(
                images: selectedImages, 
                dialogueSettings: dialogueSettings, 
                imageDialogues: imageDialogues,
                isPresented: $showNextScreen,
                parentIsPresented: $parentIsPresented,
                selectedImagesBinding: $selectedImagesBinding,
                pickerItemsBinding: $pickerItemsBinding
            )
        }
    }
    
    // ページインジケーターセクション
    private var pageIndicatorSection: some View {
        EmptyView()
    }
    
    // メインコンテンツセクション
    private var mainContentSection: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 20) {
                    mangaPanelSection
                    audioControlSection
                }
            }
            saveButtonSection
        }
    }
    
    // 漫画パネルセクション
    private var mangaPanelSection: some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(0..<selectedImages.count, id: \.self) { index in
                        mangaImageCard(index: index, image: selectedImages[index])
                            .frame(width: geo.size.width - 40,
                                   height: min(UIScreen.main.bounds.height * 0.58, 700))
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .frame(height: min(UIScreen.main.bounds.height * 0.58, 700))
    }
    
    // 個別の漫画画像カード
    private func mangaImageCard(index: Int, image: UIImage) -> some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .cornerRadius(12)
                .shadow(radius: 5)
            
            // コマのオーバーレイとタップ処理は NextScreenView に移動
        }
    }
    
    // 音声コントロールセクション
    private var audioControlSection: some View {
        Group {
            if isDownloading {
                downloadingView
            } else if let error = downloadError {
                errorView(error: error)
            } else if audioURL != nil {
                audioPlayerView
            } else {
                // VOICEVOXが失敗した場合は何も表示しない
                EmptyView()
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 80)
    }
    
    // ダウンロード中ビュー
    private var downloadingView: some View {
        VStack(spacing: 16) {
            Image(systemName: "mic.fill")
                .font(.largeTitle)
                .foregroundColor(.blue)
            Text("音声を生成中...")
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
                    Image(systemName: "gobackward.5")
                        .udFont(.title2)
                        .foregroundColor(.black)
                }
                
                Button(action: togglePlayback) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .udFont(.title)
                        .foregroundColor(.black)
                }
                
                Button(action: skipForward) {
                    Image(systemName: "goforward.5")
                        .udFont(.title2)
                        .foregroundColor(.black)
                }
            }
        }
    }
    
    
    // 保存ボタンセクション
    private var saveButtonSection: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                // 音声が生成完了した場合のみ「次へ」ボタンを表示
                if !isDownloading && downloadError == nil && (audioURL != nil || audioPlayer != nil) {
                    Button(action: { 
                        // 音声を停止してから次の画面に遷移
                        stopAudio()
                        showNextScreen = true 
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.right.circle.fill")
                                .udFont(.headline)
                            Text("次へ")
                                .udFont(.headline)
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.blue)
                        .cornerRadius(25)
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
                }
            }
        }
    }
    
    
    private func generateAndSetupAudio() {
        print("デバッグ: generateAndSetupAudio() 開始")
        print("デバッグ: 現在のisDownloading = \(isDownloading)")
        
        // 音声生成開始時にローディング状態を設定
        isDownloading = true
        downloadError = nil
        
        // 音声生成を開始
        apiService.generateAudio(dialogueSettings: dialogueSettings) { audioURL in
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
    
    //isPlayingに応じてplay/pause切替
    private func togglePlayback() {
        if isPlaying {
            audioPlayer?.pause()
        } else {
            audioPlayer?.play()
        }
        isPlaying.toggle()
    }
    
    // 音声を完全に停止する
    private func stopAudio() {
        audioPlayer?.stop()
        audioPlayer?.currentTime = 0.0
        isPlaying = false
        currentTime = 0.0
        progress = 0.0
    }
    
    private func skipForward() {
        currentTime = min(currentTime + 5.0, duration)
        audioPlayer?.currentTime = currentTime
        progress = currentTime / duration
    }
    
    private func skipBackward() {
        currentTime = max(currentTime - 5.0, 0.0)
        audioPlayer?.currentTime = currentTime
        progress = currentTime / duration
    }

    //秒数をmm:ss文字列化
    private func formatTime(_ time: Double) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    // コマ検出と単独セリフ再生は NextScreenView 側で実行
    
    private func saveRecording() {
        // 全ての画像とdialogueSettingsを保存
        if !selectedImages.isEmpty {
            // LibraryStoreの参照を修正
            let libraryStore = LibraryStore.shared
            libraryStore.append(
                images: selectedImages,
                title: "音声化した画像",
                dialogueSettings: dialogueSettings,
                selectedAgeGroup: nil as String? // 年齢は全体設定なので個別セリフには保存しない
            )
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
    
}
