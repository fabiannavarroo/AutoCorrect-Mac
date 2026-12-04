import SwiftUI
import ServiceManagement
import CorrectionCore

@main
struct AutoCorrectApp: App {
    @StateObject private var monitor = Monitor()
    var body: some Scene {
        MenuBarExtra("AutoCorrect Mac", systemImage: monitor.rules.enabled ? "text.badge.checkmark" : "pause.circle") {
            Text("AutoCorrect Mac")
            Text(monitor.status)
            Toggle("Activar autocorrección", isOn: $monitor.rules.enabled)
            Button("Deshacer última corrección") { monitor.undo() }.disabled(!monitor.canUndo)
            Divider()
            SettingsLink { Text("Ajustes…") }.simultaneousGesture(TapGesture().onEnded { NSApp.activate(ignoringOtherApps: true) })
            Button("Salir") { NSApp.terminate(nil) }
        }
        Settings { Preferences(monitor: monitor) }
    }
}

struct Preferences: View {
    @ObservedObject var monitor: Monitor
    @StateObject private var form = PreferencesForm()

    var body: some View {
        TabView {
            Form {
                Section("Al escribir") {
                    Toggle("Ortografía y tildes", isOn: $monitor.rules.spelling)
                    Toggle("Gramática por contexto", isOn: $monitor.rules.context)
                    Toggle("Separar palabras unidas", isOn: $monitor.rules.splitting)
                    Toggle("Expandir abreviaturas", isOn: $monitor.rules.expansion)
                    Toggle("Mayúsculas al empezar una frase", isOn: $monitor.rules.capitals)
                    Toggle("Permitir deshacer desde el menú", isOn: $monitor.rules.undo)
                }
                Section("Sistema") {
                    Toggle("Abrir al iniciar sesión", isOn: Binding(get: { form.login }, set: { enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                            form.message = SMAppService.mainApp.status == .requiresApproval ? "Autoriza la aplicación en Ítems de inicio." : ""
                        } catch { form.message = error.localizedDescription }
                        form.login = SMAppService.mainApp.status == .enabled
                    }))
                    Button("Revisar permiso de Accesibilidad") {
                        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                        monitor.attach()
                    }
                    if !form.message.isEmpty { Text(form.message) }
                }
            }.tabItem { Label("General", systemImage: "switch.2") }
            Form {
                Section("Abreviaturas") {
                    HStack {
                        TextField("Abreviatura", text: $form.key)
                        TextField("Expansión", text: $form.value)
                        Button("Guardar") { monitor.rules.abbreviations[form.key.lowercased()] = form.value; form.key = ""; form.value = "" }
                            .disabled(form.key.isEmpty || !form.key.allSatisfy(\.isLetter) || form.value.isEmpty)
                    }
                    ForEach(monitor.rules.abbreviations.keys.sorted(), id: \.self) { item in
                        row(item + " → " + (monitor.rules.abbreviations[item] ?? "")) { monitor.rules.abbreviations[item] = nil }
                    }
                }
                Section("Palabras que se conservan al escribir") {
                    HStack {
                        TextField("Palabra", text: $form.personal)
                        Button("Añadir") { monitor.rules.dictionary.insert(form.personal.lowercased()); form.personal = "" }
                            .disabled(form.personal.isEmpty || !form.personal.allSatisfy(\.isLetter))
                    }
                    ForEach(monitor.rules.dictionary.sorted(), id: \.self) { item in
                        row(item) { monitor.rules.dictionary.remove(item) }
                    }
                }
            }.tabItem { Label("Diccionario", systemImage: "book") }
            Form {
                Section("Aplicaciones excluidas") {
                    HStack {
                        TextField("Identificador de la aplicación", text: $form.excluded)
                        Button("Añadir") { monitor.rules.excluded.insert(form.excluded); form.excluded = "" }
                            .disabled(!form.excluded.contains(".") || form.excluded.contains(" "))
                    }
                    ForEach(monitor.rules.excluded.sorted(), id: \.self) { item in
                        row(item) { monitor.rules.excluded.remove(item) }
                    }
                }
            }.tabItem { Label("Exclusiones", systemImage: "minus.circle") }
        }.formStyle(.grouped).frame(width: 520, height: 440)
    }
    private func row(_ title: String, remove: @escaping () -> Void) -> some View {
        HStack { Text(title); Spacer(); Button(action: remove) { Image(systemName: "minus.circle") }.accessibilityLabel("Eliminar " + title) }
    }
}

private final class PreferencesForm: ObservableObject {
    @Published var key = ""
    @Published var value = ""
    @Published var personal = ""
    @Published var excluded = ""
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var message = ""

}
