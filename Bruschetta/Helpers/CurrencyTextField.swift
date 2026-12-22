import SwiftUI
import UIKit

struct CurrencyTextField: View {
    let placeholder: String
    @Binding var text: String
    var fontSize: CGFloat = 17

    var body: some View {
        HStack(spacing: 2) {
            Text("$")
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            SelectAllOnFocusTextField(
                placeholder: "0.00",
                text: $text,
                keyboardType: .numberPad,
                font: .systemFont(ofSize: fontSize, weight: .semibold),
                centsEntry: true
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension String {
    /// "1500.00" → "1,500.00" (display only; bindings keep the raw value).
    var groupedCurrencyDigits: String {
        let parts = split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard let whole = parts.first, whole.allSatisfy(\.isNumber) else { return self }
        var out = ""
        for (i, ch) in whole.reversed().enumerated() {
            if i > 0, i % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        let grouped = String(out.reversed())
        return parts.count > 1 ? grouped + "." + parts[1] : grouped
    }
}

struct SelectAllOnFocusTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var textAlignment: NSTextAlignment = .natural
    var font: UIFont = .preferredFont(forTextStyle: .body)
    /// Digits fill in from the right as cents ("1" → 0.01, "15" → 0.15), so no decimal point is typed.
    var centsEntry = false

    func makeUIView(context: Context) -> UITextField {
        let textField = UITextField()
        textField.keyboardType = keyboardType
        textField.textAlignment = textAlignment
        textField.font = font
        textField.delegate = context.coordinator
        context.coordinator.centsEntry = centsEntry
        textField.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textChanged(_:)),
            for: .editingChanged
        )
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return textField
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        uiView.placeholder = placeholder
        uiView.font = font
        let display = centsEntry ? text.groupedCurrencyDigits : text
        if uiView.text != display {
            uiView.text = display
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        let text: Binding<String>
        var centsEntry = false

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func textChanged(_ textField: UITextField) {
            if centsEntry {
                let digits = (textField.text ?? "").filter(\.isNumber).prefix(9)
                let cents = Int(digits) ?? 0
                let formatted = String(format: "%d.%02d", cents / 100, cents % 100)
                textField.text = formatted.groupedCurrencyDigits
                text.wrappedValue = formatted
                return
            }
            text.wrappedValue = textField.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if centsEntry, (textField.text ?? "").isEmpty {
                textField.text = "0.00"
                text.wrappedValue = "0.00"
            }
            DispatchQueue.main.async {
                textField.selectAll(nil)
            }
        }
    }
}
