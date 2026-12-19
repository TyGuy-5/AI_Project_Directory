import SwiftUI

struct LabSegmentBar<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    var accent: Color = LabTheme.cobalt

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = item.id == selection.id
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(.system(size: 11.5, weight: isSelected ? .bold : .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(isSelected ? .white : LabTheme.primaryText)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .padding(.horizontal, 6)
                        .background(isSelected ? accent : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
