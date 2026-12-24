import SwiftUI

@main
struct TeleprompterApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .frame(minWidth: 900, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}

            CommandMenu("تله‌پرامپتر") {
                Button(model.isListening ? "توقف میکروفون" : "شروع میکروفون") {
                    model.toggleListening()
                }
                .keyboardShortcut(.space, modifiers: [])

                Button("شروع دوباره") { model.reset() }
                    .keyboardShortcut("r", modifiers: [.command])

                Button("ویرایش متن") { model.openEditor() }
                    .keyboardShortcut("e", modifiers: [.command])

                Button(model.gradualReveal ? "خاموش کردن نمایش تدریجی" : "روشن کردن نمایش تدریجی") {
                    model.toggleGradualReveal()
                }

                Divider()

                Button("بزرگ‌تر کردن متن") { model.changeFontSize(by: 2) }
                    .keyboardShortcut("+", modifiers: [.command])
                Button("کوچک‌تر کردن متن") { model.changeFontSize(by: -2) }
                    .keyboardShortcut("-", modifiers: [.command])
            }
        }
    }
}
