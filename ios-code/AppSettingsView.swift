//
//  AppSettingsView.swift
//  LetGoRunPet
//
//  One sheet for the two app-wide preferences: theme + language.
//

import SwiftUI

struct AppSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appLanguage") private var appLanguage = ""
    @AppStorage("appTheme") private var appTheme = AppTheme.garden.rawValue
    @AppStorage("reminderEnabled") private var reminderEnabled = false
    @AppStorage("reminderHour") private var reminderHour = 20
    @AppStorage("reminderMinute") private var reminderMinute = 0

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    themeSection
                    languageSection
                    reminderSection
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

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string("提醒"))
                .font(.display(22))
                .foregroundColor(.themeText)

            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(
                    get: { reminderEnabled },
                    set: { enabled in
                        reminderEnabled = enabled
                        if enabled {
                            LocalNotifier.shared.requestAuthorization { granted in
                                if granted {
                                    LocalNotifier.shared.scheduleDailyReminder(hour: reminderHour,
                                                                                minute: reminderMinute)
                                } else {
                                    reminderEnabled = false
                                }
                            }
                        } else {
                            LocalNotifier.shared.cancelDailyReminder()
                        }
                    }
                )) {
                    Text(L10n.string("每日提醒我專注一次"))
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundColor(.themeText)
                }
                .tint(.themeGreen)

                if reminderEnabled {
                    DatePicker(selection: Binding(
                        get: {
                            Calendar.current.date(bySettingHour: reminderHour,
                                                  minute: reminderMinute,
                                                  second: 0,
                                                  of: Date()) ?? Date()
                        },
                        set: { newValue in
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                            reminderHour = parts.hour ?? 20
                            reminderMinute = parts.minute ?? 0
                            LocalNotifier.shared.scheduleDailyReminder(hour: reminderHour,
                                                                        minute: reminderMinute)
                        }
                    ), displayedComponents: .hourAndMinute) {
                        Text(L10n.string("提醒時間"))
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(.themeText.opacity(0.8))
                    }
                }
            }
            .padding(14)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.themeBorder, lineWidth: 1))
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
        .accessibilityLabel(theme.localizedTitle)
        .accessibilityValue(selected ? L10n.string("已选中") : L10n.string("未选中"))
        .accessibilityHint(L10n.string("切换到这个主题"))
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string("Language"))
                .font(.display(22))
                .foregroundColor(.themeText)

            // 空字串＝跟隨系統（L10n.languageCode 會回退到系統語言）。
            // 四個選項用 segmented 會擠爆，所以改成 menu。
            Picker(selection: $appLanguage) {
                Text(L10n.string("跟隨系統")).tag("")
                Text(L10n.string("繁體中文")).tag("zh-Hant")
                Text(L10n.string("简体中文")).tag("zh-Hans")
                Text("English").tag("en")
            } label: {
                Text(L10n.string("Language"))
            }
            .pickerStyle(.menu)
            .tint(.themeGreen)
            .accessibilityLabel(L10n.string("语言"))
            .accessibilityValue(languageName)
        }
    }

    /// 当前语言选项的中文说法，VoiceOver 才听得出选的是哪一个
    private var languageName: String {
        switch appLanguage {
        case "zh-Hant": return "繁體中文"
        case "zh-Hans": return "简体中文"
        case "en": return "English"
        default: return L10n.string("跟随系统")
        }
    }
}
