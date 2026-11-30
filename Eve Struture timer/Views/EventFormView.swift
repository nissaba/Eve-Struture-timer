//
//  EventFormView.swift
//  Eve Struture timer
//

import AppKit
import SwiftData
import SwiftUI

/// Sheet for creating or editing a reinforcement event — matches list Liquid Glass language.
struct EventFormView: View {
    @Binding var isVisible: Bool
    var onSave: (EventDraft) -> Void
    @State private var viewModel: EventFormViewModel

    init(
        isVisible: Binding<Bool>,
        context: ModelContext,
        selectedEvent: ReinforcementTimeEvent? = nil,
        onSave: @escaping (EventDraft) -> Void = { _ in }
    ) {
        self._isVisible = isVisible
        self.onSave = onSave
        self._viewModel = State(
            initialValue: EventFormViewModel(
                context: context,
                editingEvent: selectedEvent
            )
        )
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.lg) {
                    inputFields
                    resultView
                    actionButtons
                }
                .padding(DSSpacing.xxl)
            }
        }
        .onChange(of: viewModel.duration) { _, _ in
            if viewModel.isAllValid {
                viewModel.calculateFutureTime()
            }
        }
        .onChange(of: viewModel.eventStartDate) { _, _ in
            if viewModel.isAllValid {
                viewModel.calculateFutureTime()
            }
        }
        .frame(minWidth: 360, idealWidth: 400, minHeight: 520, idealHeight: 600)
    }

    private var inputFields: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            ValidationTextField(
                text: $viewModel.systemName,
                errorMessage: $viewModel.systemNameError,
                placeHolder: String(localized: .systemNamePlaceholder),
                label: String(localized: .systemName)
            )

            ValidationTextField(
                text: $viewModel.location,
                errorMessage: $viewModel.planetNumberError,
                placeHolder: String(localized: .locationPlaceholder),
                label: String(localized: .locationInformation)
            )

            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(.enteredReinforcementAt)
                    .font(DSTypography.formLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                DatePicker(
                    String(localized: .enteredReinforcementAt),
                    selection: $viewModel.eventStartDate
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .padding(.vertical, DSSpacing.xs)
                .padding(.horizontal, DSSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: DSSpacing.fieldCorner, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .environment(
                    \.timeZone,
                    viewModel.isUTC ? TimeZone(identifier: "UTC")! : .current
                )
                .accessibilityLabel(Text(.enteredReinforcementAt))
                .accessibilityHint(Text(viewModel.isUTC ? .timesAreUtc : .timesAreLocal))

                Text(viewModel.isUTC ? String(localized: .timesAreUtc) : String(localized: .timesAreLocal))
                    .font(DSTypography.formFootnote)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            HStack {
                Text(.duration)
                    .font(DSTypography.formLabel)
                    .accessibilityHidden(true)
                Spacer()
                DurationPicker(duration: $viewModel.duration)
                    .accessibilityLabel(Text(.duration))
            }

            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Toggle(isOn: $viewModel.isDefenseTimer) {
                    Text(.isDefenceTimer)
                }
                Toggle(isOn: $viewModel.isUTC) {
                    Text(.showTimeInUtc)
                }
            }
        }
        .padding(DSSpacing.lg)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private var resultView: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(viewModel.resultText)
                .font(DSTypography.result)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(viewModel.resultText, forType: .string)
            } label: {
                Label(.copyResult, systemImage: "doc.on.doc")
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(viewModel.resultText.isEmpty)
        }
        .padding(DSSpacing.lg)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private var actionButtons: some View {
        HStack(spacing: DSSpacing.sm) {
            Spacer()
            Button(.cancel, action: cancelAction)
                .keyboardShortcut(.cancelAction)
            Button(.save, action: saveEvent)
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.isAllValid)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func cancelAction() {
        isVisible = false
    }

    private func saveEvent() {
        guard let draft = viewModel.makeDraft() else { return }
        onSave(draft)
        isVisible = false
    }
}

#Preview {
    let context = try! ModelContainer(for: ReinforcementTimeEvent.self).mainContext
    let mockEvent = ReinforcementTimeEvent(
        dueDate: Date().addingTimeInterval(3600 * 24),
        systemName: "Jita",
        locationInfo: "4",
        isDefence: false
    )
    EventFormView(
        isVisible: .constant(true),
        context: context,
        selectedEvent: mockEvent
    )
}
