import SwiftUI

struct LabSegmentBar<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    var accent: Color = LabTheme.cobalt

    var body: some View {
        Group {
            if items.count <= 3 {
                HStack(spacing: 4) {
                    ForEach(items) { item in
                        segmentButton(item, expand: true)
                    }
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(items) { item in
                                segmentButton(item, expand: false)
                                    .id(item.id)
                            }
                        }
                    }
                    .onChange(of: selection.id) { _, newID in
                        withAnimation(.snappy(duration: 0.2)) {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
        }
        .padding(4)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func segmentButton(_ item: T, expand: Bool) -> some View {
        let isSelected = item.id == selection.id
        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                selection = item
            }
        } label: {
            Text(title(item))
                .font(.caption.weight(isSelected ? .bold : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(isSelected ? .white : LabTheme.primaryText)
                .padding(.horizontal, expand ? 6 : 12)
                .frame(maxWidth: expand ? .infinity : nil, minHeight: 36)
                .background(isSelected ? accent : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
