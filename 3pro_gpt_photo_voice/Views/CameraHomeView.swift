import SwiftUI
import PhotosUI
import AVFoundation

//カメラ・画像選択画面

struct CameraHomeView: View {
    @State private var selectedImages: [UIImage] = [] //選択された画像の配列
    @State private var pickerItems: [PhotosPickerItem] = [] //PhotosPickerで選択されたアイテムの配列
    @State private var showingCamera = false //カメラビューを表示するかどうか
    @State private var showingImagePicker = false //画像ピッカービューを表示するかどうか
    @State private var showingFunctionView = false //機能ビューを表示するかどうか
    @StateObject private var apiService = APIService() //APIサービスのインスタンス
    
    var body: some View {
        NavigationStack {
            ZStack {
                VStack(spacing: 0) {
                    // メインコンテンツエリア
                    VStack(spacing: 40) {
                        Spacer()
                        // カメラで撮影ボタン
                        Button(action: {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                showingCamera = true
                            } else {
                                print("カメラが利用できません")
                            }
                        }) {
                            HStack(spacing: 16) {
                                Image(systemName: "camera")
                                    .udFont(.title2)
                                    .foregroundColor(.black)
                                Text("カメラで撮影")
                                    .udFont(.headline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.black)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .background(Color(hex: "#71AAFF"))
                            .cornerRadius(16)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                            )
                        }
                        .padding(.horizontal, 40)
                        
                        // フォルダから画像を選択ボタン
                        PhotosPicker(selection: $pickerItems,
                                     maxSelectionCount: 0,
                                     matching: .images) {
                            HStack(spacing: 16) {
                                Image(systemName: "folder")
                                    .udFont(.title2)
                                    .foregroundColor(.black)
                                Text("フォルダから画像を選択")
                                    .udFont(.headline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.black)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .background(Color(hex: "#65CCC0"))
                            .cornerRadius(16)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(Color.teal.opacity(0.3), lineWidth: 1)
                            )
                        }
                                     .padding(.horizontal, 40)
                                     .onChange(of: pickerItems) { _, newItems in //選択が変更された時の処理
                                         Task {
                                             var imgs: [UIImage] = []
                                             // 順番を保持するために、選択された順番で処理
                                             for item in newItems {
                                                 if let data = try? await item.loadTransferable(type: Data.self),
                                                    let uiImg = UIImage(data: data) {
                                                     imgs.append(uiImg)
                                                 }
                                             }
                                             selectedImages = imgs
                                         }
                                     }
                        
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.98, green: 0.98, blue: 0.98))
                    
                    // 選択された画像のプレビュー
                    if !selectedImages.isEmpty {
                        VStack(spacing: 12) {
                            Text("選択された画像 (\(selectedImages.count)枚)")
                                .udFont(.headline)
                                .fontWeight(.bold)
                                .foregroundColor(.black)
                            
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, img in
                                        VStack(spacing: 4) {
                                            ZStack {
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 80, height: 80)
                                                    .clipped()
                                                    .cornerRadius(8)
                                                
                                                // 選択順番の番号
                                                VStack {
                                                    HStack {
                                                        Spacer()
                                                        ZStack {
                                                            Circle()
                                                                .fill(Color.blue)
                                                                .frame(width: 20, height: 20)
                                                            
                                                            Text("\(index + 1)")
                                                                .udFont(.caption2)
                                                                .fontWeight(.bold)
                                                                .foregroundColor(.white)
                                                        }
                                                        .padding(4)
                                                    }
                                                    Spacer()
                                                }
                                            }
                                            
                                            Button("削除") {
                                                selectedImages.remove(at: index)
                                            }
                                            .udFont(.caption2)
                                            .fontWeight(.bold)
                                            .foregroundColor(.red)
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                            
                            // 次に進むボタン
                            NavigationLink(
                                destination: FunctionView(selectedImages: selectedImages, isPresented: $showingFunctionView, selectedImagesBinding: $selectedImages, pickerItemsBinding: $pickerItems),
                                isActive: $showingFunctionView
                            ) {
                                HStack(spacing: 8) {
                                    Text("次に進む")
                                        .udFont(.headline)
                                        .fontWeight(.bold)
                                        .foregroundColor(.white)
                                    
                                    Image(systemName: "arrow.right")
                                        .udFont(.headline)
                                        .foregroundColor(.white)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color.blue)
                                .cornerRadius(25)
                            }
                            .padding(.horizontal, 20)
                            .simultaneousGesture(
                                TapGesture().onEnded {
                                    // AI画像解析を自動実行
                                    if !selectedImages.isEmpty {
                                        apiService.callOpenAIAPI(with: selectedImages, prompt: getPrompt())
                                    }
                                }
                            )
                        }
                        .padding(.vertical, 16)
                        .background(Color.white)
                        .cornerRadius(16, corners: [.topLeft, .topRight])
                        .shadow(radius: 5)
                    }
                }
                .sheet(isPresented: $showingCamera) {
                    CameraView(selectedImages: $selectedImages) {
                        // カメラ撮影完了時にAI解析を開始
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            if !selectedImages.isEmpty {
                                apiService.callOpenAIAPI(with: selectedImages, prompt: getPrompt())
                            }
                        }
                    }
                }
                .sheet(isPresented: $showingImagePicker) {
                    ImagePicker(selectedImages: $selectedImages)
                }
        }
    }
}
        
        // 画像選択をリセットする関数
        private func resetImageSelection() {
            selectedImages.removeAll()
            pickerItems.removeAll()
        }
        
        private func getPrompt() -> String {
            return """
注意：この画像は市販漫画の一部であり、教育目的で解析しています。
暴力的・成人向けコンテンツではありません。
あなたは、漫画のコマ画像をOCRなどで読み取ったテキストデータを受け取り、それを正しい順番で書き出すAIです。
以下のルールを守ってください。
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

このルールに従い、私が送るテキストデータから話の順番に沿ってテキストを書き出してください。
"""
        }
    }

