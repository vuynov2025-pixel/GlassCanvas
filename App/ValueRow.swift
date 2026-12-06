import SwiftUI

// MARK: - Value row with a slider and an editable number field

struct ValueRow: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double = 0.01
    var format: String = "%.2f"

    @State private var text: String = ""
    @State private var editing = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 14))
                Spacer()

                // Number box next to the slider, as requested
                TextField("", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .frame(width: 62)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(0.10))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        focused ? Color.cyan.opacity(0.8) : Color.white.opacity(0.12),
                                        lineWidth: 1
                                    )
                            }
                    }
                    .focused($focused)
                    .onAppear { text = String(format: format, value) }
                    .onChange(of: value) { newValue in
                        guard !editing else { return }
                        text = String(format: format, newValue)
                    }
                    .onChange(of: focused) { isFocused in
                        editing = isFocused
                        if !isFocused { commit() }
                    }
                    .onSubmit { commit() }

                Stepper("", value: Binding(
                    get: { value },
                    set: { newValue in
                        value = min(max(newValue, range.lowerBound), range.upperBound)
                        text = String(format: format, value)
                    }
                ), in: range, step: step)
                .labelsHidden()
                .scaleEffect(0.85)
            }

            Slider(value: $value, in: range) { _ in
                text = String(format: format, value)
            } onEditingChanged: { active in
                if !active { text = String(format: format, value) }
            }
            .tint(.cyan)
        }
        .padding(.vertical, 2)
    }

    private func commit() {
        let normalised = text
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)
        if let parsed = Double(normalised) {
            value = min(max(parsed, range.lowerBound), range.upperBound)
        }
        text = String(format: format, value)
        editing = false
    }
}
