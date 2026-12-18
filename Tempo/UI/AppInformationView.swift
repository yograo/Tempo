import SwiftUI

struct AppInformationView: View {
    let document: AppInformation.Document

    var body: some View {
        Form {
            Section {
                Text(document.introduction)
                Text("Updated \(AppInformation.updated)").font(.footnote).foregroundStyle(TempoTheme.muted)
            }
            Section {
                NavigationLink { FeatureRequestView() } label: {
                    Label("Contact the developer", systemImage: "envelope")
                }.accessibilityIdentifier("contact-developer")
            } footer: {
                Text("Send a feature, support, or privacy question with an email for a reply.")
            }
            ForEach(document.sections) { section in
                Section { Text(section.body).textSelection(.enabled) } header: { Text(section.title) }
            }
        }
        .listSectionSpacing(16).scrollContentBackground(.hidden).tempoBackground()
        .navigationTitle(document.title).navigationBarTitleDisplayMode(.inline)
    }
}
