import SwiftUI
import TaskCore
import TaskFeatures

struct TaskDetailView: View {
    @State private var model: TaskDetailModel
    @Environment(TaskStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var isEditing = false
    @State private var pendingDeletion: TaskItem?

    init(model: TaskDetailModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        content
            .navigationTitle(model.task?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            // Actions sit in the bottom toolbar, within reach of the thumb; the
            // spacer keeps Delete away from Edit task.
            .toolbar {
                if model.state == .loaded, let task = model.task {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            pendingDeletion = task
                        }
                        .accessibilityLabel("Delete \(task.title)")
                        .disabled(model.isDeleting)
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button("Edit task", systemImage: "pencil") { isEditing = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .task { await model.load() }
            .sheet(isPresented: $isEditing) {
                if let task = model.task {
                    TaskFormView(model: TaskFormModel(mode: .edit(task), store: store))
                }
            }
            .deleteConfirmation(task: $pendingDeletion) { _ in
                if await model.delete() { dismiss() }
            }
            .errorAlert("Could not delete the task", message: $model.deleteError)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .notFound:
            ContentUnavailableView("Task not found.", systemImage: "questionmark.folder")
        case .failed(let error):
            ErrorStateView(error: error) { await model.load() }
        case .loaded:
            if let task = model.task {
                details(task)
            } else {
                ContentUnavailableView("Task not found.", systemImage: "questionmark.folder")
            }
        }
    }

    private func details(_ task: TaskItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                StatusBadge(status: task.status)
                Text(task.title)
                    .font(.title.bold())
                    .accessibilityIdentifier("task_detail_title")
                Text(task.description ?? "No description has been added.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task_detail_description")
            }
            .padding()
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.load() }
    }
}

#Preview(traits: .sampleTasks) {
    @Previewable @Environment(TaskStore.self) var store
    NavigationStack {
        if let task = store.tasks.first {
            TaskDetailView(model: TaskDetailModel(id: task.id, store: store))
        }
    }
}
