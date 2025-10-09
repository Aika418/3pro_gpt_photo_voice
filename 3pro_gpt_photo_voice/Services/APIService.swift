import Foundation
import AVFoundation
import SwiftUI
import UIKit

class APIService: ObservableObject {
    @Published var responseText: String = "ここにAPIの返答が表示されます"
    @Published var savedFilePath: String?
    @Published var isLoading: Bool = false
    @Published var audioURL: String?
    @Published var isGeneratingAudio: Bool = false
    
    private let apiKey = ""
    
    @Published var currentAnalyzingImageIndex: Int = 0
    
    func callOpenAIAPI(with images: [UIImage], prompt: String, imageIndex: Int = 0) {
        currentAnalyzingImageIndex = imageIndex
        isLoading = true
        
        // Build the content array: text + image data
        var content: [[String: Any]] = [["type": "text", "text": prompt]]
        
        // 画像をBase64エンコードしてAPIに送信
        for image in images {
            if let imageData = image.jpegData(compressionQuality: 0.8) {
                let base64String = imageData.base64EncodedString()
                content.append([
                    "type": "image_url",
                    "image_url": [
                        "url": "data:image/jpeg;base64,\(base64String)"
                    ]
                ])
            }
        }

        let requestBody: [String: Any] = [
            "model": "gpt-4o",
            "messages": [[
                "role": "user",
                "content": content
            ]]
        ]
        
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions"),
              let httpBody = try? JSONSerialization.data(withJSONObject: requestBody) else {
            print("Invalid request.")
            isLoading = false
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = httpBody
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isLoading = false
            }
            
            // ここでHTTPステータスコードをチェック
            if let httpResponse = response as? HTTPURLResponse {
                print("Status Code: \(httpResponse.statusCode)")
            }

            // ここでAPIから返されたJSONをそのまま表示
            if let data = data {
                if let jsonString = String(data: data, encoding: .utf8) {
                    print("API Raw Response: \(jsonString)")
                }
            }
        
            if let error = error {
                DispatchQueue.main.async {
                    self.responseText = "Error: \(error.localizedDescription)"
                }
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                DispatchQueue.main.async {
                    self.responseText = "Invalid response."
                }
                return
            }
            DispatchQueue.main.async {
                // レスポンス適用直前に、このリクエストのimageIndexを再設定して紐付けを安定化
                self.currentAnalyzingImageIndex = imageIndex
                print("デバッグ: APIService - レスポンス受信時にimageIndex = \(imageIndex)を設定")
                print("デバッグ: APIService - responseTextを更新: '\(content)'")
                self.responseText = content
                if let url = self.saveTextToDocuments(content) {
                    self.savedFilePath = url.lastPathComponent
                    print("Saved ChatGPT output to: \(url.path)")
                } else {
                    self.savedFilePath = "保存に失敗しました"
                }
            }
        }.resume()
    }
    
    private func saveTextToDocuments(_ text: String) -> URL? {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let filename = "chatgpt_output_\(formatter.string(from: Date())).txt"
        let url = docs.appendingPathComponent(filename)
        do {
            try text.data(using: .utf8)?.write(to: url, options: .atomic)
            return url
        } catch {
            print("Failed to write file: \(error)")
            return nil
        }
    }
    
    // 音声生成機能（WEB版VOICEVOX API使用）
    func generateAudio(dialogueSettings: [DialogueSetting], completion: @escaping (String?) -> Void) {
        isGeneratingAudio = true
        
        // WEB版VOICEVOX APIを使用
        generateAudioWithWebAPI(dialogueSettings: dialogueSettings) { [weak self] result in
            DispatchQueue.main.async {
                self?.isGeneratingAudio = false
                switch result {
                case .success(let audioURL):
                    self?.audioURL = audioURL
                    completion(audioURL)
                case .failure(let error):
                    print("VOICEVOX API音声生成エラー: \(error)")
                    print("エラーの詳細: \(error.localizedDescription)")
                    completion(nil)
                }
            }
        }
    }
    
    // ローカル開発用の音声生成（AVSpeechSynthesizer使用）
    private func generateLocalAudio(dialogueSettings: [DialogueSetting]) -> String? {
        // 簡易版：サンプル音声ファイルを使用
        // 実際のアプリでは、AVSpeechSynthesizerで音声を生成してファイルに保存
        if let sampleAudioPath = Bundle.main.path(forResource: "sample_audio", ofType: "mp3") {
            return "file://\(sampleAudioPath)"
        }
        
        // サンプルファイルがない場合は、一時的な音声ファイルを作成
        return createTemporaryAudioFile(dialogueSettings: dialogueSettings)
    }
    
    private func createTemporaryAudioFile(dialogueSettings: [DialogueSetting]) -> String? {
        // 一時ディレクトリに空の音声ファイルを作成
        let tempDir = FileManager.default.temporaryDirectory
        let audioFilename = "temp_audio_\(Date().timeIntervalSince1970).mp3"
        let audioURL = tempDir.appendingPathComponent(audioFilename)
        
        // 空のファイルを作成（実際の音声データは後で生成）
        do {
            try Data().write(to: audioURL)
            return audioURL.absoluteString
        } catch {
            print("一時音声ファイルの作成に失敗: \(error)")
            return nil
        }
    }
    
    // WEB版VOICEVOX APIを使用した音声生成（順次処理でレート制限回避）
    private func generateAudioWithWebAPI(dialogueSettings: [DialogueSetting], completion: @escaping (Result<String, Error>) -> Void) {
        // APIキー（実際のアプリでは設定画面で入力）
        let apiKey = "" // 実際のAPIキーに置き換え
        
        // 順次処理でレート制限を回避
        var audioFiles: [URL] = []
        var currentIndex = 0
        
        func processNextDialogue() {
            guard currentIndex < dialogueSettings.count else {
                // 全ての音声生成が完了したら結合
                if audioFiles.isEmpty {
                    completion(.failure(NSError(domain: "VOICEVOXError", code: -1, userInfo: [NSLocalizedDescriptionKey: "音声ファイルが生成されませんでした"])))
                    return
                }
                
                // 音声ファイルを結合
                self.combineAudioFiles(audioFiles) { combinedURL in
                    if let url = combinedURL {
                        completion(.success(url.absoluteString))
                    } else {
                        completion(.failure(NSError(domain: "VOICEVOXError", code: -1, userInfo: [NSLocalizedDescriptionKey: "音声ファイルの結合に失敗しました"])))
                    }
                }
                return
            }
            
            let setting = dialogueSettings[currentIndex]
            let index = currentIndex
            
            print("音声生成開始 (セリフ \(index + 1)/\(dialogueSettings.count)): \(setting.dialogueText)")
            
            // WEB版VOICEVOX APIで音声生成
            generateSingleAudio(text: setting.dialogueText, speaker: setting.selectedGender == "男性" ? 11 : 10, apiKey: apiKey) { result in
                switch result {
                case .success(let audioData):
                    // 音声データをファイルに保存
                    if let audioURL = self.saveAudioData(audioData, index: index) {
                        audioFiles.append(audioURL)
                        print("音声生成成功 (セリフ \(index + 1))")
                    }
                case .failure(let error):
                    print("音声生成エラー (セリフ \(index + 1)): \(error)")
                }
                
                currentIndex += 1
                // レート制限回避のため少し待機
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    processNextDialogue()
                }
            }
        }
        
        // 最初のセリフから開始
        processNextDialogue()
    }
    
    // WEB版VOICEVOX APIで単一音声を生成
    private func generateSingleAudio(text: String, speaker: Int, apiKey: String, completion: @escaping (Result<Data, Error>) -> Void) {
        let baseURL = "https://deprecatedapis.tts.quest/v2/voicevox/audio/"
        var components = URLComponents(string: baseURL)!
        
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "speaker", value: String(speaker)),
            URLQueryItem(name: "pitch", value: "0"),
            URLQueryItem(name: "intonationScale", value: "1"),
            URLQueryItem(name: "speed", value: "1"),
            URLQueryItem(name: "text", value: text)
        ]
        
        guard let url = components.url else {
            completion(.failure(NSError(domain: "VOICEVOXError", code: -1, userInfo: [NSLocalizedDescriptionKey: "URLの生成に失敗しました"])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(NSError(domain: "VOICEVOXError", code: -1, userInfo: [NSLocalizedDescriptionKey: "無効なレスポンス"])))
                return
            }
            
            // エラーレスポンスのチェック
            if httpResponse.statusCode != 200 {
                var errorMessage = "音声生成に失敗しました"
                var errorText = ""
                if let data = data,
                   let responseText = String(data: data, encoding: .utf8) {
                    errorText = responseText
                    if responseText.contains("invalidApiKey") {
                        errorMessage = "無効なAPIキーです"
                    } else if responseText.contains("notEnoughPoints") {
                        errorMessage = "APIポイントが不足しています"
                    } else if responseText.contains("failed") {
                        errorMessage = "音声合成に失敗しました"
                    }
                }
                
                // 429エラーの場合は特別な処理
                if httpResponse.statusCode == 429 {
                    errorMessage = "レート制限に達しました。しばらく待ってから再試行してください。"
                    print("レート制限エラー: \(errorText)")
                }
                
                completion(.failure(NSError(domain: "VOICEVOXError", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: errorMessage])))
                return
            }
            
            guard let data = data else {
                completion(.failure(NSError(domain: "VOICEVOXError", code: -1, userInfo: [NSLocalizedDescriptionKey: "音声データの取得に失敗しました"])))
                return
            }
            
            completion(.success(data))
        }.resume()
    }
    
    // 音声データをファイルに保存
    private func saveAudioData(_ data: Data, index: Int) -> URL? {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let audioURL = documentsURL.appendingPathComponent("voice_\(index).wav")
        
        do {
            try data.write(to: audioURL)
            return audioURL
        } catch {
            print("音声ファイル保存エラー: \(error)")
            return nil
        }
    }
    
    // 音声ファイルを結合（AVMutableCompositionで連結し、M4Aで書き出し）
    private func combineAudioFiles(_ audioFiles: [URL], completion: @escaping (URL?) -> Void) {
        guard !audioFiles.isEmpty else {
            print("結合対象の音声ファイルが空です")
            completion(nil)
            return
        }

        let composition = AVMutableComposition()
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            print("コンポジショントラックの作成に失敗")
            completion(nil)
            return
        }

        var insertTime = CMTime.zero
        for (idx, fileURL) in audioFiles.enumerated() {
            let asset = AVURLAsset(url: fileURL)
            let audioTracks = asset.tracks(withMediaType: .audio)
            guard let track = audioTracks.first else {
                print("音声トラックが見つかりませんでした: index=\(idx), url=\(fileURL.lastPathComponent)")
                continue
            }

            let timeRange = CMTimeRange(start: .zero, duration: asset.duration)
            do {
                try compositionTrack.insertTimeRange(timeRange, of: track, at: insertTime)
                insertTime = CMTimeAdd(insertTime, asset.duration)
                print("結合に追加: index=\(idx), duration=\(CMTimeGetSeconds(asset.duration))s")
            } catch {
                print("トラック挿入エラー: index=\(idx), error=\(error)")
            }
        }

        // 出力先（m4a）
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let outputURL = documentsURL.appendingPathComponent("combined_voice.m4a")

        if FileManager.default.fileExists(atPath: outputURL.path) {
            do {
                try FileManager.default.removeItem(at: outputURL)
                print("既存の結合ファイルを削除しました: \(outputURL.lastPathComponent)")
            } catch {
                print("既存ファイル削除エラー: \(error)")
            }
        }

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            print("エクスポートセッションの作成に失敗")
            completion(nil)
            return
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .m4a
        exportSession.metadata = nil

        exportSession.exportAsynchronously {
            DispatchQueue.main.async {
                switch exportSession.status {
                case .completed:
                    print("音声ファイル結合完了: \(outputURL.path)")
                    completion(outputURL)
                case .failed, .cancelled:
                    let errDesc = exportSession.error?.localizedDescription ?? "不明なエラー"
                    print("音声ファイル結合エラー: \(errDesc)")
                    completion(nil)
                default:
                    // waiting or exporting のまま終了した場合
                    if FileManager.default.fileExists(atPath: outputURL.path) {
                        completion(outputURL)
                    } else {
                        print("音声ファイル結合ステータス異常: \(exportSession.status.rawValue)")
                        completion(nil)
                    }
                }
            }
        }
    }
    
    
    private func convertDialogueSettingsToText(_ settings: [DialogueSetting]) -> String {
        var textContent = ""
        for setting in settings {
            let gender = setting.selectedGender == "男性" ? "男性" : "女性"
            textContent += "[\(gender)]\n"
            textContent += "\(setting.dialogueText)\n\n"
        }
        return textContent
    }
    
    private func createTextFileAndSendToAPI(textContent: String, apiURL: String, completion: @escaping (Result<String, Error>) -> Void) {
        // Documentsフォルダのtext.txtファイルを読み込んで送信
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let textFileURL = documentsURL.appendingPathComponent("text.txt")
        
        // Documents/text.txtファイルが存在する場合はそれを使用、なければtextContentを使用
        var finalTextContent = textContent
        if fileManager.fileExists(atPath: textFileURL.path) {
            do {
                finalTextContent = try String(contentsOf: textFileURL, encoding: .utf8)
                print("デバッグ: Documents/text.txtファイルを読み込みました")
            } catch {
                print("デバッグ: Documents/text.txtの読み込みに失敗、dialogueSettingsの内容を使用: \(error)")
            }
        } else {
            print("デバッグ: Documents/text.txtが存在しないため、dialogueSettingsの内容を使用")
        }
        
        // JSONでテキスト内容を送信
        var request = URLRequest(url: URL(string: apiURL)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60 // 無料プランの起動時間を考慮してタイムアウトを延長
        
        let requestBody: [String: Any] = [
            "text_content": finalTextContent
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        } catch {
            completion(.failure(error))
            return
        }
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(.failure(NSError(domain: "APIError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response"])))
                return
            }
            
            if let error = json["error"] as? String {
                completion(.failure(NSError(domain: "APIError", code: -1, userInfo: [NSLocalizedDescriptionKey: error])))
                return
            }
            
            if let filename = json["filename"] as? String {
                let audioURL = "https://3pro2-gpt-photo-render.onrender.com/audio/\(filename)"
                completion(.success(audioURL))
            } else {
                completion(.failure(NSError(domain: "APIError", code: -1, userInfo: [NSLocalizedDescriptionKey: "No audio file generated"])))
            }
        }.resume()
    }
}
