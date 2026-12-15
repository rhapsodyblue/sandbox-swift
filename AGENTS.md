# Agent guidance

## Documentation maintenance

- Keep `README.md` (how to run things) and this file (how the code is organized and why) in sync with the code. Update them in the same change that makes them stale.
- All comments and strings in source code are in English.
- `tmp/` is gitignored and holds local-only notes; never commit it.

## Project overview

A task management iOS app with the same CRUD features and a similar (simple) UI as `sandbox-swift-axum` (and the other task sandboxes), without a backend: data lives on the device in SwiftData. It doubles as a template for small indie apps, so it is built to allow, later:

- a backend API (a `TaskRepository` over HTTP, then accounts),
- an Android app with the Swift SDK for Android that shares the pure-Swift core.

### Roadmap

| Phase | Scope | Status |
| --- | --- | --- |
| 0 | Xcode project, TaskKit package skeleton, Android build check | Done |
| 1 | `TaskCore`: domain types, validation, repository protocol, export format | Done |
| 2 | `TaskPersistence`: SwiftData schema V1, migration plan, repository, fixtures | Done |
| 3 | `TaskFeatures` and UI: list, detail, form, settings (export / import) | Done |
| 4 | UI tests and accessibility audits | Done |
| 5 | Japanese translations, Privacy Manifest, pre-commit hook, docs | Done |

Specs shared with the other sandboxes:

- Task fields `id`, `title`, `description`, `status`, `priority`, `dueDate`, `createdAt`, `updatedAt` (plus `deletedAt` here, for soft deletion). The UI edits only title, description, and status.
- `status` is `TODO` / `IN_PROGRESS` / `DONE`, labeled "To do" / "In progress" / "Done".
- The title is trimmed, then required with 1–200 characters. The description is optional, with at most 2000 characters. Status is set only when editing.
- Visible texts follow `sandbox-swift-axum` / `sandbox-rails-hotwire`, without the sign-in screen and account menu.

Data conventions (so the data can move to a server or Android later):

- IDs are UUID v7. Every record has `createdAt` / `updatedAt`; deletion sets `deletedAt`.
- Instants serialize as UTC ISO 8601 with milliseconds; date-only values (`dueDate`) as `YYYY-MM-DD` without a time zone.
- Money, where an app needs it, is an integer in minor units plus an ISO 4217 currency code.
- Enum values are stored as stable string codes, never as labels or integers.

## Toolchain and project

- Xcode 27, Swift 6 language mode with complete strict concurrency and Approachable Concurrency (`SWIFT_APPROACHABLE_CONCURRENCY`), iOS 26 deployment target. The app target uses default MainActor isolation (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`).
- `TaskManager.xcodeproj` is committed and uses synchronized folders (`PBXFileSystemSynchronizedRootGroup`, object version 77): files added under `TaskManager/` or `TaskManagerUITests/` join their target without project edits. It was generated once with XcodeGen; edit it in Xcode from now on (there is no `project.yml`).
- The Info.plist is generated from `INFOPLIST_KEY_*` build settings (`GENERATE_INFOPLIST_FILE`).
- Formatting: `.swift-format` (copied from `sandbox-swift-axum`: 4-space indentation, 120 columns). `.githooks/pre-commit` (enable with `git config core.hooksPath .githooks`) runs `swift format lint --strict` on the staged Swift files only; it does not fix them, and tests are left to the developer (README).
- Localization: English is the development language, Japanese (`ja`) the only translation. `SWIFT_EMIT_LOC_STRINGS = YES` on the app target so string literals are extracted into `TaskManager/Resources/Localizable.xcstrings`.
- `TaskManager/Resources/PrivacyInfo.xcprivacy`: no tracking, no collected data, no required reason APIs. Update it when the app starts using one (for example `UserDefaults` / `@AppStorage`, file timestamps, disk space) or an SDK that collects data.

## Code structure

- `Packages/TaskKit/` (iOS 26 / macOS 26, so `swift test` runs on the Mac). Targets are split by dependency, so the compiler enforces the boundaries:
  - `TaskCore`: Foundation only, no default actor isolation. Domain types, validation, `TaskRepository`, export format. Must also build with the Swift SDK for Android (and on a server). Never import SwiftUI, SwiftData, or other Apple-only frameworks here.
  - `TaskFeatures`: `@Observable` view models on top of `TaskCore`, default MainActor isolation.
  - `TaskPersistence`: SwiftData models and `SwiftDataTaskRepository`. The only place that imports SwiftData.
  - Approachable Concurrency upcoming features (`NonisolatedNonsendingByDefault`, `InferIsolatedConformances`) are on for every target.
- `TaskManager/`: the app target. Views never import SwiftData.
  - `TaskManagerApp` and `AppDependencies` (composition root): picks the repository (`SwiftDataTaskRepository` at the default location, or an in-memory store with `-ui-testing`; `-ui-testing-sample-data` also seeds `SampleTasks`), creates the `TaskStore`, and `RootView` injects it with `.environment`. A store that cannot be opened shows an error screen instead of crashing.
  - `Views/`: `RootView` (navigation stack), `TaskListView`, `TaskDetailView`, `TaskFormView`, `SettingsView` (export with `fileExporter`, import with `fileImporter`; version, privacy policy and support links), `StatusBadge`, `SharedViews` (error state, delete confirmation, error alert). Visible texts and accessibility identifiers follow `sandbox-swift-axum`.
  - Actions sit at the bottom of the screen, within reach of the thumb: the list and details screens use the bottom toolbar (Settings / New task; Delete / Edit task, apart), and the form pins its submit button (`task_submit`) to the bottom with `safeAreaBar`, so it rides above the keyboard. Only Cancel and Done stay at the top of their sheets (sheets also close with a swipe down); the back button stays where the system puts it. The accent color is `AccentColor` in `Resources/Assets.xcassets` (blue-600 #07659f, dark blue-500 #157eb8), from the shared iOS design system.
  - `Preview/PreviewTraits.swift`: `PreviewModifier`s (`.sampleTasks`, `.noTasks`) backed by `InMemoryTaskRepository`.
- `TaskManagerUITests/`: XCUITest, see "UI tests" below.

### TaskFeatures

- `TaskStore.swift`: the shared `@Observable` task list and the only caller of `TaskRepository` from the UI (list state, load, create, update, delete, export, import). Deleting a task that is already gone counts as success.
- `TaskDetailModel.swift`, `TaskFormModel.swift`: ported from `sandbox-swift-axum` (loading state, delete confirmation, field errors from `TaskError.validation`; editing sends title, description, and status).
- `SettingsModel.swift`: export / import state and result messages; the export filename is `TaskManager-YYYY-MM-DD.json` in the local time zone.
- `SampleTasks.swift`: seed data for previews and UI tests.
- Tests (`Tests/TaskFeaturesTests/`) run the models against `InMemoryTaskRepository` and a failing repository.
### Android build check (Phase 0 result)

- Verified on 2026-12-03 with the swift.org Swift 6.4.3 toolchain (swiftly), the Swift SDK for Android 6.4.3 (`swift-6.4.3-RELEASE_android`), and Android NDK r30: `TaskCore` and `TaskFeatures` (including `@Observable` from Observation) build for `aarch64-unknown-linux-android28`; `TaskPersistence` fails with "no such module 'SwiftData'", as intended.
- So view models may live in `TaskFeatures` and still be shared with Android. `TaskFeatures` stays a separate target anyway: it is MainActor-isolated by default, while `TaskCore` must stay nonisolated so a server can share it.
- The SDK version must match the swift.org host toolchain exactly; Xcode's toolchain cannot be used for it. The command is in README ("Android build check").

### TaskCore

- `TaskItem.swift`: the domain task (`Codable`, `Sendable`; `deletedAt` for soft deletion) and the mutation rules every repository uses: `TaskItem.make(from:now:)` (validate, trim the title, status `TODO`, UUID v7), `apply(_:now:)` (validate, then change only the set fields), `markDeleted(now:)` (sets `deletedAt` and `updatedAt`). Timestamps are rounded to whole milliseconds here, so they equal what an export round trip returns.
- `TaskStatus.swift`, `TaskRequests.swift` (`CreateTaskRequest`; `UpdateTaskRequest` with `Field<Value>` to tell "unchanged" from "set to nil"; both encode like the axum API's bodies).
- `LocalDate.swift`: date without time or time zone, `YYYY-MM-DD`, validated (leap years), converted to and from instants only with an explicit time zone.
- `UUIDv7.swift`: `UUID.v7(now:)` (RFC 9562; IDs created in the same millisecond are not ordered among themselves), `version`, `v7Timestamp`.
- `Money.swift`: integer minor units plus ISO 4217 code (template; tasks do not use it).
- `TaskError.swift`: `ValidationIssue` and `TaskError` (`validation`, `notFound`, `persistence` with a log-only detail, `importFailed(.unreadable / .unsupportedSchemaVersion)`), with `userMessage` and `isRetryable`. A future HTTP repository adds cases.
- `TaskValidator.swift`: title trimmed then 1–200 code points, description at most 2000 code points, with the shared messages; `normalizedTitle`.
- `TaskJSON.swift`: encoder / decoder for UTC ISO 8601 with milliseconds. `formatDate` rounds instead of truncating (the format style truncates, and `.123` is stored as `.12299…`); `parseDate` rounds too. `Date.roundedToMilliseconds`.
- `TaskRepository.swift`: the protocol (`listTasks`, `getTask`, `createTask`, `updateTask`, `deleteTask`, `exportTasks`, `importTasks`; `async throws(TaskError)`). Deleted tasks are hidden and `notFound`; lists are newest first; `updateTask` validates before the lookup.
- `TaskExport.swift`: the export file (`schemaVersion`, `exportedAt`, `tasks`), indented JSON with sorted keys. `decode` checks the schema version first, so a newer app's file is reported as such.
- `TaskImport.swift`: the import rules as a pure function (`TaskImport.plan`): invalid entries counted, deleted entries skipped, match by `id`, replace only when the file's `updatedAt` is newer (this also restores a locally deleted task), every entry counted once.
- `InMemoryTaskRepository.swift`: actor with the same rules and an injectable clock (strictly increasing timestamps), for view model tests.
- Tests (`Tests/TaskCoreTests/`, Swift Testing) cover each file; the in-memory repository tests also check export / import between two stores.

### TaskPersistence

- `TaskSchemaV1.swift`: `VersionedSchema` 1.0.0 with the `@Model` `TaskRecord` (`taskDescription`, `statusRawValue` and `dueDate` as string codes, `#Index` on `id` and `createdAt`, defaults on every property, no `#Unique` so CloudKit stays possible). `typealias TaskRecord` points at the current version.
- `TaskMigrationPlan.swift`: all schema versions and their stages (none yet).
- `TaskStoreContainer.swift`: `make(location:)` (`.default` = Application Support, configuration name `Tasks`; `.inMemory`; `.file(URL)`), always with the migration plan.
- `TaskRecord+Mapping.swift`: `TaskRecord(TaskItem)`, `update(from:)`, `item`.
- `SwiftDataTaskRepository.swift`: a `@ModelActor` (own `ModelContext`, autosave off, off the main actor) with an injectable clock. Applies the TaskCore rules, saves after every change, rolls back and throws `persistence` when a save fails. Only `TaskItem` values leave it. `SwiftDataTaskRepository.make(location:)` for the composition root.
- Tests: `RepositoryContractTests` runs the same behavior checks against `InMemoryTaskRepository` and `SwiftDataTaskRepository` (so they cannot drift); `SwiftDataStoreTests` reopens a store file; `MigrationTests` opens `Fixtures/TaskStoreV<n>.store` of every released schema version and expects `FixtureTasks`.

#### Adding a schema version

1. Copy `TaskSchemaV1` to `TaskSchemaV2` (version 2.0.0), change the copy, and point `typealias TaskRecord` at it.
2. Append `TaskSchemaV2` to `TaskMigrationPlan.schemas` and add a stage (lightweight when possible).
3. Generate the new fixture once (`GENERATE_TASK_STORE_FIXTURE=1 swift test --filter generateFixture`, macOS only; it refuses to overwrite) and add the version to `MigrationTests.opensTheReleasedStore`. Never edit `FixtureTasks` entries or older fixtures.

- `AppInfo` in `SettingsView.swift` holds placeholder privacy policy and support URLs (`example.com`); replace them before a release.

### Localization

- TaskCore and TaskFeatures produce English messages and labels (they are shared with Android and a future server, where Xcode String Catalogs are not built). The app translates them in `TaskManager/Localization.swift`: `Localized.message(_:)` maps each TaskKit message to a `String(localized:)` literal, so the catalog extracts it; `TaskStatus.localizedLabel`, `TaskError.localizedMessage`, and `SettingsModel.Result.localizedMessage` (which builds the import summary with its numbers) use it. When TaskKit adds or changes a message, update that map; an unknown message is shown in English.
- In views, only literals are localized: `Text("a" + "b")` or `cond ? "a" : "b"` are plain `String`s and show as is. Use one literal, or `String(localized:)` in each branch.
- Sample tasks and user data are not translated.
- After changing visible text, check that every key has a Japanese translation (README, "Localization").

### UI tests

- `UITestSupport.swift`: `XCUIApplication.launchForTesting(sampleData:testingFiles:)` and typing helpers (ported from `sandbox-swift-axum`). Every test starts with a fresh in-memory store (`-ui-testing`), so tests are independent and never touch the real store.
- `TaskFlowUITests`: create / edit / delete, validation errors, swipe-to-delete confirmation, export then import into an empty store.
- `AccessibilityAuditUITests`: `performAccessibilityAudit` on every screen (empty list, create form with errors, details, edit form, list, settings). `isKnownSystemIssue` lists the ignored findings, each with its reason; anything else fails the test.
- The system file pickers run in another process that XCUITest cannot drive. With `-ui-testing-files` (`AppDependencies.testingFilesArgument`), export writes and import reads a fixed file in the app's temporary directory instead, so the flow is tested end to end except the picker itself.
- iOS gotchas (from `sandbox-swift-axum`): tests launch with `-AppleLanguages (en) -AppleLocale en_US -AppleKeyboards (en_US@sw=QWERTY;hw=Automatic)`, since other keyboards drop or convert typed text; a fresh simulator's "slide to type" tip swallows keystrokes until dismissed (`dismissKeyboardTip()`); the multi-line description field commits its text asynchronously, so `TaskFormView.submit()` ends editing and yields before saving.
- Dynamic Type: at accessibility sizes the list row stacks the status badge under the text and allows more lines; the badge never wraps.

## Not implemented yet

- Before a release: replace the placeholder privacy policy and support URLs (`AppInfo`), the bundle identifier (`com.example.sandboxswift.TaskManager`), and set the signing team.
- CI, in-app purchases, and remote configuration are out of scope for now.
