import SwiftUI

struct InspectorDisclosureStyle: DisclosureGroupStyle {
    var nested = false

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Header(configuration: configuration, height: nested ? 34 : 44)
            if configuration.isExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    configuration.content
                }
                .disclosureGroupStyle(InspectorDisclosureStyle(nested: true))
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .padding(.bottom, 10)
            }
        }
    }

    private struct Header: View {
        let configuration: DisclosureGroupStyleConfiguration
        let height: CGFloat
        @State private var hovering = false

        var body: some View {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                        .accessibilityHidden(true)
                    configuration.label
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(hovering ? 0.07 : 0)))
            .onHover { hovering = $0 }
            .accessibilityValue(
                configuration.isExpanded ? Text("inspect.expanded") : Text("inspect.collapsed"))
        }
    }
}
