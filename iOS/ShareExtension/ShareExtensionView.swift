import SwiftUI

/// The sheet shown in another app: the shared files, a password, then save or share the results.
struct ShareExtensionView: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var session: ShareSession
    let saveToFiles: ([URL]) -> Void
    let share: ([URL]) -> Void
    let close: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Files") {
                    if session.isLoading {
                        HStack {
                            ProgressView()
                            Text("Preparing…").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(viewModel.items) { item in
                        PhoneFileRow(item: item, isLoadingPreview: false)
                    }
                    if !session.unreadable.isEmpty {
                        Label(
                            String(localized: "Could not read: \(session.unreadable.joined(separator: ", "))"),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.footnote)
                        .foregroundStyle(.red)
                    }
                }
                Section {
                    PhonePasswordFields(viewModel: viewModel)
                } header: {
                    Text("Password")
                } footer: {
                    Text("There is no way to recover a file if its password is lost.")
                }
                Section {
                    if viewModel.isProcessing {
                        ProgressView(value: viewModel.overallProgress)
                    } else if outputs.isEmpty {
                        Button {
                            viewModel.start()
                        } label: {
                            Label(viewModel.actionTitle, systemImage: "bolt.shield")
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(session.isLoading || !viewModel.canStart)
                    } else {
                        Button { saveToFiles(outputs) } label: {
                            Label("Save to Files…", systemImage: "folder")
                        }
                        Button { share(outputs) } label: {
                            Label("Share…", systemImage: "square.and.arrow.up")
                        }
                    }
                } footer: {
                    if !outputs.isEmpty {
                        Text("Save the results before closing: nothing is kept after Done.")
                    }
                }
            }
            .navigationTitle("ProEncrypter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(outputs.isEmpty ? LocalizedStringKey("Cancel") : "Done", action: close)
                }
            }
        }
    }

    private var outputs: [URL] {
        viewModel.items.compactMap(\.status.output)
    }
}
