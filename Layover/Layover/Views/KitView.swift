import SwiftUI

struct KitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var editing = false
    @State private var newGroup = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker("MY PACKING LIST")
                .padding(.top, 10)
                .padding(.bottom, 3)
            HStack(alignment: .firstTextBaseline) {
                ScreenTitle("Kit")
                Spacer()
                Button(editing ? "Done" : "Edit") {
                    withAnimation(.easeInOut(duration: 0.2)) { editing.toggle() }
                }
                .font(.hanken(13, .heavy))
                .foregroundStyle(p.accentText)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(p.accentSoft, in: Capsule())
                .buttonStyle(PressScale())
            }
            .padding(.bottom, 16)
            ProgressCard()
                .padding(.bottom, 8)
            ForEach(model.kitGroups) { group in
                HStack {
                    SectionHeader(group.name)
                    Spacer()
                    if editing {
                        Button("Delete list", role: .destructive) {
                            withAnimation { model.removeKitGroup(group.id) }
                        }
                        .font(.hanken(12.5, .bold))
                        .foregroundStyle(p.secondary)
                    }
                }
                KitGroupCard(group: group, editing: editing)
            }
            if editing {
                SectionHeader("New list")
                AddField(placeholder: "List name (e.g. Winter layover)", text: $newGroup) {
                    model.addKitGroup(newGroup)
                    newGroup = ""
                }
                .card()
            } else if model.kitGroups.isEmpty {
                Text("Tap Edit to make your own packing lists.")
                    .font(.hanken(13))
                    .foregroundStyle(p.secondary)
                    .padding(.top, 12)
            }
        }
    }
}

private struct AddField: View {
    @Environment(\.palette) private var p
    let placeholder: String
    @Binding var text: String
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            TextField(placeholder, text: $text)
                .font(.hanken(14, .semibold))
                .submitLabel(.done)
                .onSubmit(onAdd)
            Button(action: onAdd) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(text.trimmingCharacters(in: .whitespaces).isEmpty ? p.tertiary : p.accent)
            }
            .buttonStyle(.plain)
            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Add")
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 50)
    }
}

// MARK: - Progress

private struct ProgressCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let fraction = model.kitTotal > 0 ? CGFloat(model.kitDoneCount) / CGFloat(model.kitTotal) : 0
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                (Text("\(model.kitDoneCount)")
                    .font(.hanken(27, .heavy))
                + Text("/\(model.kitTotal)")
                    .font(.hanken(16, .bold))
                    .foregroundStyle(p.secondary))
                    .monospacedDigit()
                Text(model.kitHint)
                    .font(.hanken(12.5, .semibold))
                    .foregroundStyle(p.secondary)
                Spacer()
                Button("Reset") {
                    model.kitDone.removeAll()
                }
                .disabled(model.kitDone.isEmpty)
                .font(.hanken(13, .heavy))
                .foregroundStyle(p.accentText)
                .buttonStyle(PressScale(0.96))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.fill)
                    Capsule()
                        .fill(p.accent)
                        .frame(width: geo.size.width * fraction)
                        .animation(.easeOut(duration: 0.3), value: fraction)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .card()
    }
}

// MARK: - Checklist groups

private struct KitGroupCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    let group: KitGroup
    let editing: Bool
    @State private var newItem = ""

    var body: some View {
        VStack(spacing: 0) {
            ForEach(group.items.indices, id: \.self) { index in
                VStack(spacing: 0) {
                    if index > 0 { Hairline() }
                    HStack(spacing: 0) {
                        KitRow(item: group.items[index])
                        if editing {
                            Button {
                                withAnimation { model.removeKitItem(group.items[index].id) }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(p.secondary)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 8)
                            .accessibilityLabel("Remove \(group.items[index].label)")
                        }
                    }
                }
            }
            if editing || group.items.isEmpty {
                if !group.items.isEmpty { Hairline() }
                AddField(placeholder: "Add item", text: $newItem) {
                    model.addKitItem(newItem, to: group.id)
                    newItem = ""
                }
            }
        }
        .padding(.vertical, 4)
        .card()
    }
}

private struct KitRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    let item: KitItem

    var body: some View {
        let done = model.kitDone.contains(item.id)
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
                model.toggleKitItem(item.id)
            }
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    if done {
                        Circle()
                            .fill(p.accent)
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(p.onAccent)
                            )
                            .frame(width: 23, height: 23)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(p.tertiary, lineWidth: 1.5)
                            .frame(width: 23, height: 23)
                    }
                }
                .frame(width: 44, height: 44)
                Text(item.label)
                    .font(.hanken(14, .semibold))
                    .strikethrough(done)
                    .foregroundStyle(done ? p.secondary : p.ink)
                Spacer(minLength: 0)
            }
            .padding(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 16))
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(done ? [.isSelected] : [])
    }
}
