import SwiftUI

struct PasteModeView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var text: String = ""
  @State private var stripSmartQuotes = true
  @State private var disableAutocorrection = true
  @State private var appendNewline = false
  @State private var showDiscardAlert = false

  let onInsert: (String) -> Void
  let onRun: (String) -> Void

  var body: some View {
    NavigationView {
      VStack(spacing: 0) {
        TextEditor(text: $text)
          .font(.system(size: 15, design: .monospaced))
          .disableAutocorrection(disableAutocorrection)
          .keyboardType(.asciiCapable)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .padding(.horizontal, 12)
          .padding(.top, 8)

        Divider()

        VStack(alignment: .leading, spacing: 4) {
          Toggle("Strip Smart Quotes", isOn: $stripSmartQuotes)
          Toggle("Disable Autocorrection", isOn: $disableAutocorrection)
          Toggle("Append Newline", isOn: $appendNewline)
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)

        HStack(spacing: 12) {
          Button {
            CommandHistoryStore.shared.record(text)
            onInsert(_processedText)
            dismiss()
          } label: {
            Label("Insert", systemImage: "arrow.turn.down.left")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
          .controlSize(.large)

          Button {
            CommandHistoryStore.shared.record(text)
            onRun(_processedText)
            dismiss()
          } label: {
            Label("Run", systemImage: "play")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
      }
      .navigationTitle("Paste Mode")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") {
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
              showDiscardAlert = true
            } else {
              dismiss()
            }
          }
        }
        ToolbarItem(placement: .primaryAction) {
          Button {
            text = UIPasteboard.general.string ?? ""
          } label: {
            Image(systemName: "doc.on.clipboard")
          }
        }
      }
      .alert("Discard text?", isPresented: $showDiscardAlert) {
        Button("Discard", role: .destructive) { dismiss() }
        Button("Keep Editing", role: .cancel) {}
      }
    }
  }

  private var _processedText: String {
    var result = text
    if stripSmartQuotes {
      result = result
        .replacingOccurrences(of: "\u{201C}", with: "\"")
        .replacingOccurrences(of: "\u{201D}", with: "\"")
        .replacingOccurrences(of: "\u{2018}", with: "'")
        .replacingOccurrences(of: "\u{2019}", with: "'")
        .replacingOccurrences(of: "\u{2013}", with: "--")
        .replacingOccurrences(of: "\u{2014}", with: "---")
    }
    if appendNewline {
      result += "\n"
    }
    return result
  }
}
