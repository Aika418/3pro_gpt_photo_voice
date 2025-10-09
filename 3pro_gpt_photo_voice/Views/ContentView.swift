import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // メインコンテンツエリア
            TabView(selection: $selectedTab) {
                CameraHomeView()
                    .tabItem {
                        Image(systemName: "camera")
                        Text("camera")
                    }
                    .tag(0)
                
                LibraryView()
                    .tabItem {
                        Image(systemName: "book")
                        Text("library")
                    }
                    .tag(1)
            }
            .accentColor(.black)
        }
    }
}
