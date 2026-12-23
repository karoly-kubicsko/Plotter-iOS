import SwiftUI
import UIKit

/// The sidebar: one row per function, each with a typeset preview and a LaTeX field.
struct FunctionListView: View {
    let document: PlotDocument
    /// Shows the graph, on a narrow screen (iPhone) where the list covers it; nil where both are visible.
    let showGraph: (() -> Void)?

    var body: some View {
        List {
            ForEach(document.functions) { function in
                FunctionRow(function: function, document: document)
                    .listRowSeparator(.hidden)
            }
            .onMove { document.move(from: $0, to: $1) }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.smooth) { document.addFunction() }
                } label: {
                    Label("Add Function", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.glass)
                .help("Add a function")
                if let showGraph {
                    Button {
                        showGraph()
                    } label: {
                        Label("Graph", systemImage: "chart.xyaxis.line")
                            .padding(.vertical, 2)
                    }
                    .buttonStyle(.glassProminent)
                }
            }
            .controlSize(.large)
            .padding(12)
        }
        .toolbar {
            ToolbarItem {
                Button {
                    withAnimation(.smooth) { document.addFunction() }
                } label: {
                    Label("Add Function", systemImage: "plus")
                }
                .help("Add a function")
            }
        }
    }
}

struct FunctionRow: View {
    let function: PlotFunction
    let document: PlotDocument
    @FocusState private var isEditing: Bool
    @State private var showsColors = false
    @State private var isHovering = false

    private func badge(_ kind: PlotKind, _ system: CoordinateSystem?) -> String {
        switch system {
        case .polar?: "Polar"
        case .spherical?: "Spherical"
        case .implicit?: "Level"
        default: kind == .curve ? "2D" : "3D"
        }
    }

    private func badgeHelp(_ kind: PlotKind, _ system: CoordinateSystem?) -> String {
        switch system {
        case .polar?: "Polar curve r = f(θ), shown in the 2D graph"
        case .spherical?: "Spherical surface r = f(θ, φ), shown in the 3D graph"
        case .implicit?: "Level surface F(x, y, z) = G, shown in the 3D graph. r = √(x²+y²+z²)"
        default: kind == .curve ? "Curve y = f(x), shown in the 2D graph" : "Surface z = f(x, y), shown in the 3D graph"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            sourceField
            if let error = function.error {
                ErrorMessage(source: function.source, error: error)
                    .transition(.opacity)
            }
            if let parameters = function.equation?.parameters, !parameters.isEmpty, function.error == nil {
                VStack(spacing: 4) {
                    ForEach(parameters, id: \.self) { parameter in
                        ParameterSlider(symbol: parameter, function: function, document: document)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .opacity(function.isVisible ? 1 : 0.5)
        .onHover { isHovering = $0 }
        .animation(.smooth(duration: 0.2), value: function.error)
        .contextMenu {
            Button("Duplicate") { document.duplicate(function) }
            Button("Copy LaTeX") {
                UIPasteboard.general.string = function.source
            }
            Divider()
            Button("Delete", role: .destructive) {
                withAnimation(.smooth) { document.remove(function) }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                showsColors.toggle()
            } label: {
                Circle()
                    .fill(function.color)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .help("Colour")
            .accessibilityLabel("Colour of \(function.displayName)")
            .popover(isPresented: $showsColors, arrowEdge: .bottom) {
                ColorSwatches(selected: function.colorIndex) { index in
                    document.setColor(function, index)
                    showsColors = false
                }
                .presentationCompactAdaptation(.popover)
            }

            preview
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { isEditing = true }

            if let kind = function.kind {
                Text(badge(kind, function.system))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.quaternary))
                    .help(badgeHelp(kind, function.system))
            }

            Button {
                document.setVisible(function, !function.isVisible)
            } label: {
                Image(systemName: function.isVisible ? "eye" : "eye.slash")
                    .frame(width: 18)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(function.isVisible ? "Hide" : "Show")
            .accessibilityLabel(function.isVisible ? "Hide \(function.displayName)" : "Show \(function.displayName)")

            Button {
                withAnimation(.smooth) { document.remove(function) }
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.tertiary)
            .opacity(isHovering ? 1 : 0)
            .help("Delete")
            .accessibilityLabel("Delete \(function.displayName)")
        }
    }

    @ViewBuilder private var preview: some View {
        if let formula = function.formula {
            FormulaView(box: formula)
                .allowsHitTesting(false)
                .opacity(function.error == nil ? 1 : 0.4)
                .accessibilityLabel(function.source)
        } else {
            Text("Type a function below")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }

    /// An example in the coordinates chosen in the toolbar.
    private var placeholder: String {
        switch document.mode {
        case .curve:
            document.plane == .polar ? "LaTeX, e.g. 1 + \\cos\\theta  (r of θ)" : "LaTeX, e.g. \\frac{1}{x}"
        case .surface:
            document.space == .spherical ? "LaTeX, e.g. \\sin\\theta \\cos\\varphi  (r of θ, φ)" : "LaTeX, e.g. \\sin x \\cos y"
        }
    }

    private var sourceField: some View {
        TextField(placeholder, text: Binding(
            get: { function.source },
            set: { text in
                // A formula is one line, however often it wraps: Return ends the input.
                if text.contains(where: \.isNewline) {
                    isEditing = false
                    // Return in the middle of a formula must not split it there; only pasted lines are joined.
                    if text.filter({ !$0.isNewline }) == function.source { return }
                }
                document.setSource(function, text.split(whereSeparator: \.isNewline).joined(separator: " "))
            }
        ), axis: .vertical)
        .font(.system(size: 12.5, design: .monospaced))
        .textFieldStyle(.plain)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .submitLabel(.done)
        .focused($isEditing)
        .lineLimit(1...6)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(uiColor: .systemBackground).opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .accessibilityLabel("LaTeX source of \(function.displayName)")
    }

    private var borderWidth: CGFloat {
        isEditing || function.error != nil ? 1.5 : 1
    }

    private var borderColor: Color {
        if function.error != nil { return .red.opacity(0.75) }
        if isEditing { return .accentColor.opacity(0.85) }
        return .primary.opacity(0.1)
    }
}

/// The error message plus the source with the offending characters marked.
private struct ErrorMessage: View {
    let source: String
    let error: MathError

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(error.message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.red)
            if !source.isEmpty {
                Text(marked)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.leading, 2)
        .accessibilityElement(children: .combine)
    }

    private var marked: AttributedString {
        var result = AttributedString()
        let range = error.range
        for (i, character) in source.enumerated() {
            var piece = AttributedString(String(character))
            if range.contains(i) {
                piece.foregroundColor = .red
                piece.backgroundColor = .red.opacity(0.15)
                piece.underlineStyle = Text.LineStyle(pattern: .solid, color: .red)
            }
            result += piece
        }
        if range.isEmpty || range.lowerBound >= source.count {
            var caret = AttributedString(" ‸")
            caret.foregroundColor = .red
            result += caret
        }
        return result
    }
}

private struct ParameterSlider: View {
    let symbol: Symbol
    let function: PlotFunction
    let document: PlotDocument

    var body: some View {
        let value = function.parameterValues[symbol.name] ?? 1
        let limit = max(5, (abs(value)).rounded(.up))
        let binding = Binding<Double>(
            get: { function.parameterValues[symbol.name] ?? 1 },
            set: { document.setParameter(function, symbol.name, $0) }
        )
        HStack(spacing: 8) {
            Text(symbol.displayName)
                .font(.custom("STIXTwoText-Italic", size: 15))
                .frame(minWidth: 18, alignment: .leading)
            Slider(value: binding, in: -limit...limit)
                .controlSize(.small)
            TextField("", value: binding, format: .number.precision(.fractionLength(0...3)))
                .font(.caption.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: 58)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Parameter \(symbol.displayName)")
    }
}

private struct ColorSwatches: View {
    let selected: Int
    let choose: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<CurvePalette.count, id: \.self) { index in
                Button {
                    choose(index)
                } label: {
                    Circle()
                        .fill(CurvePalette.color(index))
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.primary.opacity(index == selected ? 0.8 : 0.1), lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Colour \(index + 1)")
            }
        }
        .padding(12)
    }
}
