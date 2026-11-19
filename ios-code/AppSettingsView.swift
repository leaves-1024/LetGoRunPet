//
//  AppSettingsView.swift
//  LetGoRunPet
//
//  One sheet for the two app-wide preferences: theme + language.
//

import SwiftUI

struct AppSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appLanguage") private var appLanguage = "zh-Hant"
    @AppStorage("appTheme") private var appTheme = AppTheme.garden.rawValue

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    themeSection
                    languageSection
                }
                .padding(20)
            }
            .background(Color.themeBg.ignoresSafeArea())
            .navigationTitle(Text(L10n.string("Settings")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { dismiss() }) {
                        Text(L10n.string("Done"))
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundColor(.themeGreen)
                    }
                }
            }
        }
    }

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string("Appearance"))
                .font(.display(22))
                .foregroundColor(.themeText)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(AppTheme.allCases) { theme in
                    themeCard(theme)
                }
            }
        }
    }

    private func themeCard(_ theme: AppTheme) -> some View {
        let palette = ThemePalette.forTheme(theme)
        let selected = appTheme == theme.rawValue

        return Button {
            appTheme = theme.rawValue
            ThemeManager.shared.apply(theme)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Circle().fill(palette.green).frame(width: 16, height: 16)
                    Circle().fill(palette.yellow).frame(width: 12, height: 12)
                    Circle().fill(palette.sage).frame(width: 12, height: 12)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(palette.green)
                    }
                }

                Text(theme.localizedTitle)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundColor(palette.text)

                Text(L10n.string(theme.subtitle))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(palette.text.opacity(0.55))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.card)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? palette.green : palette.border, lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string("Language"))
                .font(.display(22))
                .foregroundColor(.themeText)

            Picker(selection: $appLanguage) {
                Text("English").tag("en")
                Text("郢・ｫ比ｸｭ譁・).tag("zh-Hant")
            } label: {
                Text(L10n.string("Language"))
            }
            .pickerStyle(.segmented)
        }
    }
}
