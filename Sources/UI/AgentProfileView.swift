import SwiftUI

/// Карточка выбора характера/инструкции агента (показывается в «Моделях»).
struct AgentProfileCard: View {
    @AppStorage(AgentProfileStore.selectedKey) private var selectedID = "standard"
    @AppStorage(AgentProfileStore.customPromptKey) private var customPrompt = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(title: "Характер агента", systemImage: "person.crop.circle.fill", tint: Theme.violet)
                Spacer()
                PillBadge(text: AgentProfileStore.selectedPreset.title, color: Theme.violet)
            }
            Text("Выберите, как агент должен себя вести и насколько подробно отвечать. Настройка влияет на системный промпт.")
                .font(.caption)
                .foregroundColor(.secondary)
            VStack(spacing: 8) {
                ForEach(AgentProfileStore.presets) { preset in
                    Button {
                        selectedID = preset.id
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: selectedID == preset.id ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(selectedID == preset.id ? Theme.indigo : .secondary.opacity(0.5))
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                                    .foregroundColor(.primary)
                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selectedID == preset.id
                                      ? Theme.indigo.opacity(0.12)
                                      : Color(.tertiarySystemGroupedBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(selectedID == preset.id ? Theme.indigo.opacity(0.45) : .clear, lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            if selectedID == "custom" {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Свой системный промпт")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    TextEditor(text: $customPrompt)
                        .font(.system(size: 13))
                        .frame(minHeight: 120)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                }
            }
        }
        .card()
    }
}
