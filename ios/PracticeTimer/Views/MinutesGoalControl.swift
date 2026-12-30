import SwiftUI

/// Minus and plus stay available. Tapping the time opens a minutes field with the number pad.
struct MinutesGoalControl: View {
    var title: String
    @Binding var minutes: Int
    var startsEditing: Bool = false

    @State private var editing = false
    @State private var draft = ""
    @State private var error = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Button {
                minutes = PracticeGoal.clamp(minutes - 1)
            } label: {
                Image(systemName: "minus")
                    .font(.title3.weight(.bold))
                    .frame(width: 44, height: 44)
                    .background(Theme.bg)
                    .clipShape(Circle())
            }
            .disabled(minutes <= PracticeGoal.minimum)
            .accessibilityLabel("Decrease practice time")

            Button {
                draft = String(minutes)
                error = ""
                editing = true
            } label: {
                Text("\(minutes) min")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.ink)
                    .underline()
                    .frame(minWidth: 88)
            }
            .accessibilityLabel("Practice time, \(minutes) minutes")
            .accessibilityHint("Opens a field to type the practice time")
            .accessibilityIdentifier("practiceTimeValue")

            Button {
                minutes = PracticeGoal.clamp(minutes + 1)
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.bold))
                    .frame(width: 44, height: 44)
                    .background(Theme.bg)
                    .clipShape(Circle())
            }
            .disabled(minutes >= PracticeGoal.maximum)
            .accessibilityLabel("Increase practice time")
        }
        .padding(12)
        .background(Theme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .sheet(isPresented: $editing) {
            entrySheet
        }
        .onAppear {
            if startsEditing {
                draft = String(minutes)
                editing = true
            }
        }
    }

    private var entrySheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Type the practice time")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text("Whole minutes, from \(PracticeGoal.minimum) to \(PracticeGoal.maximum).")
                    .foregroundStyle(Theme.soft)
                TextField("Minutes", text: $draft)
                    .keyboardType(.numberPad)
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .padding(16)
                    .background(Theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .focused($fieldFocused)
                    .accessibilityIdentifier("practiceTimeField")
                    .accessibilityLabel("Practice time in minutes")
                if !error.isEmpty {
                    Text(error)
                        .foregroundStyle(Theme.end)
                        .accessibilityIdentifier("practiceTimeError")
                }
                Spacer()
            }
            .padding(24)
            .background(Theme.bg)
            .navigationTitle("Practice time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { editing = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") { applyDraft() }
                        .accessibilityIdentifier("practiceTimeSet")
                }
            }
            .onAppear { fieldFocused = true }
        }
        .presentationDetents([.medium])
    }

    private func applyDraft() {
        switch PracticeGoal.parse(draft) {
        case .success(let value):
            minutes = value
            error = ""
            editing = false
        case .failure(let problem):
            error = problem.message
        }
    }
}
