import SwiftUI

@main
struct SmartKeyboardApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var testText = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("开启键盘")) {
                    Text("1. 打开 设置 → 通用 → 键盘 → 键盘")
                    Text("2. 点「添加新键盘」，选「智能键盘」")
                    Text("3. 打字时按左下角的地球键切换过来")
                    Button("打开设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                Section(header: Text("删除键用法")) {
                    Text("点一下：删一个字")
                    Text("长按：连续删除")
                    Text("上滑：键变红后松手，全部删除")
                }
                Section(header: Text("在这里试一下")) {
                    TextEditor(text: $testText)
                        .frame(minHeight: 120)
                }
            }
            .navigationTitle("智能键盘")
        }
    }
}
