import SwiftUI

/// 絞り込みボタンの文言。
enum IssueFilterText {
    static func labels(_ names: Set<String>) -> String {
        guard let name = names.first else { return "Label" }
        return names.count == 1 ? name : "\(names.count) Labels"
    }

    static func projects(_ ids: Set<Int>, includeNoProject: Bool) -> String {
        let count = ids.count + (includeNoProject ? 1 : 0)
        switch count {
        case 0: return "Project"
        case 1: return "1 Project"
        default: return "\(count) Projects"
        }
    }
}

/// Label の絞り込みボタンと選択シート。
struct IssueLabelFilterPill<ViewModel: IssueListFiltering>: View {
    @ObservedObject var viewModel: ViewModel
    let countFor: (IssueLabel) -> Int
    @State private var isPresented = false
    @State private var selection: Set<String> = []

    var body: some View {
        FilterPill(
            label: IssueFilterText.labels(viewModel.labelFilters),
            isActive: !viewModel.labelFilters.isEmpty
        ) {
            selection = viewModel.labelFilters
            isPresented = true
        }
        .sheet(isPresented: $isPresented, onDismiss: { viewModel.setLabelFilters(selection) }) {
            LabelPickerModal(
                allLabels: viewModel.allLabels,
                selectedNames: $selection,
                onDismiss: { isPresented = false },
                showClear: true,
                countFor: countFor,
                onLabelCreated: { label in
                    viewModel.allLabels.append(label)
                    selection.insert(label.name)
                }
            )
            .presentationDetents([.medium, .large])
        }
    }
}

/// Project の絞り込みボタンと選択シート。
struct IssueProjectFilterPill<ViewModel: IssueListFiltering>: View {
    @ObservedObject var viewModel: ViewModel
    @State private var isPresented = false
    @State private var selection: Set<Int> = []
    @State private var includesNoProject = false

    var body: some View {
        FilterPill(
            label: IssueFilterText.projects(viewModel.projectFilters, includeNoProject: viewModel.includeNoProject),
            isActive: !viewModel.projectFilters.isEmpty || viewModel.includeNoProject
        ) {
            selection = viewModel.projectFilters
            includesNoProject = viewModel.includeNoProject
            isPresented = true
        }
        .sheet(isPresented: $isPresented, onDismiss: {
            viewModel.setProjectFilters(selection, includeNone: includesNoProject)
        }) {
            ProjectPickerModal(
                allProjects: viewModel.allProjects,
                selectedIds: $selection,
                onDismiss: { isPresented = false },
                showClear: true,
                includeNoProject: $includesNoProject
            )
            .presentationDetents([.medium, .large])
        }
    }
}

struct IssueBookmarkFilterPill<ViewModel: IssueListFiltering>: View {
    @ObservedObject var viewModel: ViewModel

    var body: some View {
        FilterPill(
            label: viewModel.bookmarkFilter ? "Bookmarked" : "Bookmark",
            isActive: viewModel.bookmarkFilter,
            activeColor: .accent,
            action: viewModel.toggleBookmarkFilter
        )
    }
}

/// 日付の範囲の絞り込みボタンと選択シート。
struct IssueDateFilterPill: View {
    let from: Date?
    let to: Date?
    let onChange: (Date?, Date?) -> Void
    @State private var isPresented = false
    @State private var selectedFrom: Date?
    @State private var selectedTo: Date?

    var body: some View {
        FilterPill(
            label: DateFilterHelpers.displayLabel(from: from, to: to),
            isActive: from != nil || to != nil
        ) {
            selectedFrom = from
            selectedTo = to
            isPresented = true
        }
        .sheet(isPresented: $isPresented, onDismiss: { onChange(selectedFrom, selectedTo) }) {
            DateRangePickerModal(
                dateFrom: $selectedFrom,
                dateTo: $selectedTo,
                onDismiss: { isPresented = false }
            )
        }
    }
}

/// 1つだけ選ぶ絞り込み（Status / Origin / Target）のボタンと選択シート。
struct IssueChoiceFilterPill<Option: Hashable>: View {
    let title: String
    let options: [Option]
    let selected: Option
    /// ボタンの文言。シートの選択肢と違う文言を出すときだけ渡す。
    var pillLabel: String?
    let isActive: Bool
    let label: (Option) -> String
    let onSelect: (Option) -> Void
    @State private var isPresented = false

    var body: some View {
        FilterPill(label: pillLabel ?? label(selected), isActive: isActive) {
            isPresented = true
        }
        .sheet(isPresented: $isPresented) {
            SingleChoiceFilterSheet(
                title: title,
                options: options,
                selected: selected,
                label: label,
                onSelect: { option in
                    onSelect(option)
                    isPresented = false
                },
                onDismiss: { isPresented = false }
            )
            .presentationDetents([.medium])
        }
    }
}
