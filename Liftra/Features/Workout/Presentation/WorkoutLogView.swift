import AppIntents
import SwiftUI

/// Phase 0 の検証用画面。本番の記録画面（設計書 3.3）は Phase 2 で作り直す。
struct WorkoutLogView: View {
    @Bindable var viewModel: WorkoutLogViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                siriSection
                logSection
                recentSection
                customExerciseSection
            }
            .navigationTitle("Liftra")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Undo Last Set", systemImage: "arrow.uturn.backward") {
                        Task { await viewModel.undoLastSet() }
                    }
                    .disabled(viewModel.recentSets.isEmpty || viewModel.isBusy)
                }
            }
            .alert(
                "Something went wrong",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                if let message = viewModel.errorMessage {
                    Text(message)
                }
            }
        }
        .task { await viewModel.load() }
        // Siri はアプリの外で記録するため、前面に戻ったときに読み直して反映する。
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await viewModel.load() }
            }
        }
    }

    private var siriSection: some View {
        Section {
            ShortcutsLink()
                .shortcutsLinkStyle(.automaticOutline)
        } header: {
            Text("Try with Siri")
        } footer: {
            Text("Say “Log Bench Press in Liftra”, then answer the weight and reps.")
        }
    }

    private var logSection: some View {
        Section("Log a Set") {
            Picker("Exercise", selection: $viewModel.selectedExerciseID) {
                ForEach(viewModel.exercises) { exercise in
                    Text(viewModel.displayName(of: exercise)).tag(Optional(exercise.id))
                }
            }
            TextField("Weight (kg)", text: $viewModel.weightText)
                .keyboardType(.decimalPad)
            TextField("Reps", text: $viewModel.repsText)
                .keyboardType(.numberPad)
            Button("Log Set") {
                Task { await viewModel.logSet() }
            }
            .disabled(viewModel.isBusy)
        }
    }

    private var recentSection: some View {
        Section("Recent Sets") {
            if viewModel.recentSets.isEmpty {
                Text("No sets yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(viewModel.recentSets) { set in
                RecentSetRow(set: set)
            }
        }
    }

    private var customExerciseSection: some View {
        Section("Custom Exercise") {
            TextField("Exercise name", text: $viewModel.customExerciseName)
            Button("Add") {
                Task { await viewModel.addCustomExercise() }
            }
            .disabled(viewModel.customExerciseName.isEmpty || viewModel.isBusy)
        }
    }
}

private struct RecentSetRow: View {
    let set: WorkoutSet

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(set.exerciseName)
                Text(SetMessages.summary(set))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if set.source == .siri {
                Image(systemName: "waveform")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Logged with Siri"))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
