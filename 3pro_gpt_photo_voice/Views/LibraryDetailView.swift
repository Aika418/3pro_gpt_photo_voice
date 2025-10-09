import SwiftUI
import AVFoundation

// ライブラリ詳細画面（VoicePlaybackViewと同等レイアウト＋編集ボタン）
struct LibraryDetailView: View {
    let item: SavedLibraryItem
    @State private var showingEdit = false
    @State private var isPlaying = false
    @State private var progress: Double = 0.0
    @State private var currentTime: Double = 0.0
    @State private var duration: Double = 0.0
    @State private var audioPlayer: AVAudioPlayer?
    
    var body: some View {
        VStack(spacing: 0) {
            // ヘッダー（戻るはシートのスワイプに任せ、右に編集）
            HStack {
                Button(action: {
                    showingEdit = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.caption)
                        Text("編集")
                            .font(.body)
                    }
                    .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 10)
            
            // メインコンテンツ（VoicePlaybackViewに準拠）
            ZStack {
                ScrollView {
                    VStack(spacing: 20) {
                        // サムネイル（保存時の先頭画像を使用）
                        if let image = UIImage(data: item.thumbnailJPEGData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 300)
                                .cornerRadius(12)
                                .shadow(radius: 5)
                                .padding(.horizontal, 20)
                        }
                        
                        // プログレスバー＋時間表示＋コントロール
                        VStack(spacing: 8) {
                            Slider(value: $progress, in: 0...1)
                                .accentColor(.gray)
                            HStack {
                                Text(formatTime(currentTime))
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Spacer()
                                Text(formatTime(duration))
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            HStack(spacing: 40) {
                                Button(action: { skipBackward() }) {
                                    Image(systemName: "gobackward.30")
                                        .font(.title2)
                                        .foregroundColor(.black)
                                }
                                Button(action: { togglePlayback() }) {
                                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                        .font(.title)
                                        .foregroundColor(.black)
                                }
                                Button(action: { skipForward() }) {
                                    Image(systemName: "goforward.30")
                                        .font(.title2)
                                        .foregroundColor(.black)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }
            }
        }
        .background(Color.white)
        .onAppear { setupAudioPlayer() }
        .sheet(isPresented: $showingEdit) {
            EditView(item: item)
        }
    }
    
    private func setupAudioPlayer() {
        // 実際の音声データがあればここで設定
        do {
            let audioData = Data() // TODO: 実データに置き換え
            audioPlayer = try AVAudioPlayer(data: audioData)
            audioPlayer?.prepareToPlay()
            duration = audioPlayer?.duration ?? 0.0
        } catch {
            print("Audio player setup failed: \(error)")
        }
    }
    
    private func togglePlayback() {
        if isPlaying { audioPlayer?.pause() } else { audioPlayer?.play() }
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
    private func formatTime(_ time: Double) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
