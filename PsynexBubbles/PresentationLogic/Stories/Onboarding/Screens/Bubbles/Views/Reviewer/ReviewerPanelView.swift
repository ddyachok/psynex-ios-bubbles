//
//  ReviewerPanelView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Lets a reviewer reach states that are hard to produce on a desk.
///
/// Edits ``ReviewerOverrides`` on the shared view model: the performance HUD, a forced thermal
/// state or Low Power Mode, a forced still mode or matte look, the film strategy and colour
/// model, and a virtual tilt. A sheet that opens at medium height with the scene interactive
/// behind it, and expands to full height.
struct ReviewerPanelView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    var body: some View {
        @Bindable var bindable = viewModel

        NavigationStack {
            Form {
                Section {
                    Toggle(.reviewerPerformanceOverlay, isOn: $bindable.overrides.isPerformanceOverlayShown)
                    Button {
                        viewModel.didTapReplay()
                    } label: {
                        Label(.onboardingReplay, symbol: .replay)
                    }
                }

                Section {
                    Picker(.reviewerThermal, selection: $bindable.overrides.thermal) {
                        systemOption(viewModel.systemConditions.thermal.label)
                            .tag(DeviceConditions.Thermal?.none)

                        ForEach(DeviceConditions.Thermal.allCases, id: \.self) { thermal in
                            Text(thermal.label).tag(Optional(thermal))
                        }
                    }
                    Picker(.reviewerLowPower, selection: $bindable.overrides.isLowPowerModeEnabled) {
                        systemOption(switchLabel(viewModel.systemConditions.isLowPowerModeEnabled))
                            .tag(Bool?.none)
                        Text(.reviewerOn).tag(Optional(true))
                        Text(.reviewerOff).tag(Optional(false))
                    }
                }

                Section {
                    Picker(.reviewerPresentation, selection: $bindable.overrides.presentation) {
                        systemOption((viewModel.accessibility.prefersStill ? PresentationMode.still : .interactive).label)
                            .tag(PresentationMode?.none)

                        ForEach(PresentationMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(Optional(mode))
                        }
                    }
                    Picker(.reviewerMatte, selection: $bindable.overrides.isMatte) {
                        systemOption(switchLabel(viewModel.accessibility.isReduceTransparencyOn))
                            .tag(Bool?.none)
                        Text(.reviewerOn).tag(Optional(true))
                        Text(.reviewerOff).tag(Optional(false))
                    }
                }

                Section {
                    Picker(.reviewerFilmStrategy, selection: $bindable.overrides.filmStrategy) {
                        ForEach(FilmStrategy.allCases, id: \.self) { strategy in
                            strategy.label
                        }
                    }
                    Picker(.reviewerFilmModel, selection: $bindable.overrides.filmModel) {
                        ForEach(FilmModel.allCases, id: \.self) { model in
                            Text(verbatim: model.label)
                        }
                    }
                }

                Section {
                    Toggle(.reviewerVirtualTilt, isOn: $bindable.overrides.isVirtualTiltOn)

                    if viewModel.overrides.isVirtualTiltOn {
                        LabeledContent(.reviewerTiltHorizontal) {
                            Slider(value: $bindable.overrides.virtualTilt.x, in: -1...1)
                        }
                        LabeledContent(.reviewerTiltVertical) {
                            Slider(value: $bindable.overrides.virtualTilt.y, in: -1...1)
                        }
                    }
                }
            }
            .navigationTitle(.reviewerTitle)
            .navigationBarTitleDisplayMode(.inline)
        }
        // Opens at half height over a live scene; drag it up to reach every section.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

    // MARK: - Methods

    /// The option that follows the device, showing what the device reports now: "Device (On)".
    private func systemOption(_ value: LocalizedStringResource) -> Text {
        Text(.reviewerSystemValue(String(localized: value)))
    }

    private func switchLabel(_ isOn: Bool) -> LocalizedStringResource {
        isOn ? .reviewerOn : .reviewerOff
    }
}

private extension FilmStrategy {
    /// The strategy's short name from the comparison write-up, or "Off" for no film.
    var label: Text {
        switch self {
        case .indexed:
            Text(verbatim: "S3")

        case .loop:
            Text(verbatim: "S1")

        case .perBubble:
            Text(verbatim: "S2")

        case .off:
            Text(.reviewerOff)
        }
    }
}

private extension PresentationMode {
    /// The mode's name for the picker.
    var label: LocalizedStringResource {
        switch self {
        case .interactive:
            .reviewerPresentationInteractive

        case .still:
            .reviewerPresentationStill
        }
    }
}

private extension DeviceConditions.Thermal {
    /// The thermal state's name for the picker.
    var label: LocalizedStringResource {
        switch self {
        case .nominal:
            .reviewerThermalNominal

        case .fair:
            .reviewerThermalFair

        case .serious:
            .reviewerThermalSerious

        case .critical:
            .reviewerThermalCritical
        }
    }
}

private extension FilmModel {
    /// A short name for the picker.
    var label: String {
        switch self {
        case .lookupTable:
            "LUT"

        case .analytic:
            "Analytic"
        }
    }
}
