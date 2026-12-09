import SwiftUI
import TaskCore
import TaskFeatures

struct TaskListView: View {
    @Environment(TaskStore.self) private var store
    @Binding var path: [UUID]

    @State private var isCreating = false
    @State private var isShowingSettings = false
    @State private var pendingDeletion: TaskItem?
    @State private var deleteError: String?

    var body: some View {
        List {
            Section {
                if case .failed(let error) = store.listState, !store.tasks.isEmpty {
                    // A reload failed: keep the stale list and offer a retry.
                    ErrorRow(error: error) { Task { await store.loadTasks() } }
                }
                ForEach(store.tasks) { task in
                    NavigationLink(value: task.id) {
                        TaskRow(task: task)
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            pendingDeletion = task
                        }
                        .accessibilityLabel("Delete \(task.title)")
                    }
                }
            } header: {
                Text("Create and manage your tasks.")
                    .textCase(nil)
            }
        }
        .accessibilityIdentifier("tasks")
        .overlay { overlay }
        .navigationTitle("Tasks")
        // Actions sit in the bottom toolbar, within reach of the thumb.
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
                    .accessibilityIdentifier("settings")
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button("New task", systemImage: "plus") { isCreating = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .task {
            if store.listState == .idle { await store.loadTasks() }
        }
        .refreshable { await store.loadTasks() }
        .sheet(isPresented: $isCreating) {
            TaskFormView(model: TaskFormModel(mode: .create, store: store)) { task in
                // Like the web apps, show the new task after creating it.
                path.append(task.id)
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(model: SettingsModel(store: store))
        }
        .deleteConfirmation(task: $pendingDeletion) { task in
            do throws(TaskError) {
                try await store.deleteTask(id: task.id)
            } catch {
                deleteError = error.userMessage
            }
        }
        .errorAlert("Could not delete the task", message: $deleteError)
    }

    @ViewBuilder private var overlay: some View {
        if store.tasks.isEmpty {
            switch store.listState {
            case .idle, .loading:
                ProgressView()
            case .failed(let error):
                ErrorStateView(error: error) { await store.loadTasks() }
            case .loaded:
                ContentUnavailableView {
                    Label("No tasks yet", systemImage: "checklist")
                } description: {
                    Text("Create a task to get started.")
                } actions: {
                    Button("Create task") { isCreating = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

private struct TaskRow: View {
    let task: TaskItem
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the badge moves under the text, and the text
        // gets more lines, so titles are not cut down to a few letters.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.body.weight(.medium))
                    .lineLimit(isLarge ? 4 : 2)
                if let description = task.description {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isLarge ? 3 : 1)
                }
            }
            if !isLarge {
                Spacer(minLength: 0)
            }
            StatusBadge(status: task.status)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ErrorRow: View {
    let error: TaskError
    let retry: () -> Void

    var body: some View {
        HStack {
            Label(error.localizedMessage, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
            if error.isRetryable {
                Spacer()
                Button("Retry", action: retry)
                    .font(.footnote)
            }
        }
    }
}

#Preview("Tasks", traits: .sampleTasks) {
    NavigationStack {
        TaskListView(path: .constant([]))
    }
}

#Preview("Empty", traits: .noTasks) {
    NavigationStack {
        TaskListView(path: .constant([]))
    }
}
