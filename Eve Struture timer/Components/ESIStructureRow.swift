//
//  ESIStructureRow.swift
//  Eve Struture timer
//

import SwiftUI

/// Read-only ESI corporation structure reinforcement cell.
struct ESIStructureRow: View {
    let item: ESIStructureListItem
    let isSelected: Bool
    var onSelect: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerView
            footerView
        }
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .opacity(item.isPastDue ? DSSpacing.pastOpacity : 1)
        .glassEffect(rowGlass, in: .rect(cornerRadius: DSSpacing.rowCorner))
        .accessibleAnimation(.spring(duration: 0.28), value: isSelected, reduceMotion: reduceMotion)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityRowLabel)
        .accessibilityValue(accessibilityRowValue)
        .accessibilityHint(Text(LocalizedStringResource("Accessibility ESI Structure Hint")))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    private var rowGlass: Glass {
        if isSelected {
            .regular.tint(.accentColor).interactive()
        } else {
            .regular.interactive()
        }
    }

    private var localTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: item.dueDate)
    }

    private var utcTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: item.dueDate)
    }

    private var accessibilityRowLabel: Text {
        Text(LocalizedStringResource("Accessibility ESI Structure Row \(item.systemName) \(item.name)"))
    }

    private var accessibilityRowValue: Text {
        var parts: [String] = []
        parts.append(String(localized: LocalizedStringResource("ESI")))
        parts.append(item.isDefence ? String(localized: .defence) : String(localized: .offence))
        parts.append(String(localized: .due(localTimeString)))
        parts.append(String(localized: .utc(utcTimeString)))
        if !item.viewers.isEmpty {
            parts.append(item.characterNamesLabel)
        }
        if item.isPastDue { parts.append(String(localized: .accessibilityPastDue)) }
        if isSelected { parts.append(String(localized: .accessibilitySelected)) }
        return Text(parts.joined(separator: ", "))
    }

    private var headerView: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(item.systemName)
                        .font(DSTypography.rowTitle)
                        .strikethrough(item.isPastDue)
                    Text(item.name)
                        .font(DSTypography.rowTitleSecondary)
                        .foregroundStyle(.secondary)
                        .strikethrough(item.isPastDue)
                        .lineLimit(1)
                }
                if !item.viewers.isEmpty {
                    Text(item.characterNamesLabel)
                        .font(DSTypography.rowCaption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Text(LocalizedStringResource("ESI"))
                    .font(DSTypography.rowBadge)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                Label {
                    Text(item.isDefence ? String(localized: .defence) : String(localized: .offence))
                } icon: {
                    Image(systemName: item.isDefence ? "shield.lefthalf.filled" : "bolt.fill")
                }
                .font(DSTypography.rowBadge)
                .foregroundStyle(item.isDefence ? Color.red : Color.orange)
                .labelStyle(.titleAndIcon)
                .fixedSize()
            }
        }
        .accessibilityHidden(true)
    }

    private var footerView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(.due(localTimeString))
                .font(DSTypography.rowMeta)
                .foregroundStyle(.secondary)
            Text(.utc(utcTimeString))
                .font(DSTypography.rowCaption)
                .foregroundStyle(.tertiary)
            Text(humanizedState)
                .font(DSTypography.rowCaption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private var humanizedState: String {
        item.state
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }
}

#Preview {
    ZStack {
        AppBackground()
        ESIStructureRow(
            item: ESIStructureListItem(
                structureId: 1,
                name: "Astrahus",
                systemName: "Jita",
                state: "armor_reinforce",
                dueDate: Date().addingTimeInterval(3600 * 12),
                isDefence: true,
                viewers: [
                    ESIStructureViewer(characterId: 1, characterName: "Pilot One"),
                    ESIStructureViewer(characterId: 2, characterName: "Pilot Two")
                ]
            ),
            isSelected: true,
            onSelect: {}
        )
        .padding()
    }
    .frame(minWidth: 400, minHeight: 160)
}
