import SwiftUI
import TeleprompterCore

struct ScriptEditorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("متن تله‌پرامپتر")
                    .font(.title3.bold())
                    .foregroundStyle(.white)

                Spacer()

                Text("\(model.editorText.count) نویسه")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }

            TextEditor(text: $model.editorText)
                .font(.system(size: 17))
                .foregroundStyle(.white)
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
                .environment(\.layoutDirection, .rightToLeft)

            HStack {
                Button("بازگرداندن متن نمونه") {
                    model.restoreSampleScript()
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.muted)

                Spacer()

                Button("انصراف") {
                    model.showScriptEditor = false
                }
                .keyboardShortcut(.cancelAction)

                Button("ذخیره") {
                    model.applyEditor()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
        }
        .padding(24)
        .frame(width: 760, height: 560)
        .background(Theme.background)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
