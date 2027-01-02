//
//  PollEditView.swift
//  YuMinigroup
//
//  Android ui.PollEditDialog 대응 — 투표를 새로 만들거나, 아직 아무도 투표하지 않은 투표를 고치는 화면.
//

import SwiftUI

struct PollEditView: View {
    private struct Option: Identifiable {
        let id = UUID()
        var text: String
    }

    private static let maxQuestionLength = 100
    private static let maxOptionLength = 50

    let poll: PollItem?
    let onEdited: (PollItem) -> Void

    @Environment(\.presentationMode) private var presentationMode

    @State private var question: String
    @State private var options: [Option]
    @State private var isAnonymous: Bool
    @State private var message: String?

    init(poll: PollItem?, onEdited: @escaping (PollItem) -> Void) {
        let texts = poll?.options ?? []
        let emptyCount = max(0, PollItem.minOptionCount - texts.count)

        self.poll = poll
        self.onEdited = onEdited
        _question = State(initialValue: poll?.question ?? "")
        _options = State(initialValue: (texts + Array(repeating: "", count: emptyCount)).map { Option(text: $0) })
        _isAnonymous = State(initialValue: poll?.anonymous ?? false)
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextField("투표 제목", text: $question)
                }

                Section {
                    ForEach($options) { $option in
                        HStack {
                            TextField("항목 입력", text: $option.text)

                            Button(action: { removeOption(id: option.id) }) {
                                Image(systemName: "xmark.circle")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("항목 삭제")
                        }
                    }

                    Button("+ 항목 추가") {
                        options.append(Option(text: ""))
                    }
                    .disabled(options.count >= PollItem.maxOptionCount)
                }

                Section {
                    Toggle("익명 투표", isOn: $isAnonymous)
                } footer: {
                    Text("익명 투표는 누가 투표했는지 표시하지 않습니다.")
                }
            }
            .navigationTitle(poll != nil ? "투표 수정" : "투표 첨부")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("취소") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .toolbarItemStyle()
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("확인") {
                        confirm()
                    }
                    .toolbarItemStyle()
                }
            }
            .toast(message: $message)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func removeOption(id: UUID) {
        if options.count > PollItem.minOptionCount {
            options.removeAll { $0.id == id }
        } else if let index = options.firstIndex(where: { $0.id == id }) {
            options[index].text = ""
        }
    }

    private func confirm() {
        let question = trimmed(self.question, maxLength: PollEditView.maxQuestionLength)
        // 비워 둔 칸은 항목으로 치지 않는다
        let texts = options
            .map { trimmed($0.text, maxLength: PollEditView.maxOptionLength) }
            .filter { !$0.isEmpty }

        if let validationMessage = PollItem.validationMessage(question: question, options: texts) {
            message = validationMessage
        } else {
            var edited = PollItem(question: question, options: texts, anonymous: isAnonymous)

            // 고친 투표는 같은 투표로 남아야 한다
            if let poll = poll {
                edited.createdAt = poll.createdAt
            }
            onEdited(edited)
            presentationMode.wrappedValue.dismiss()
        }
    }

    private func trimmed(_ text: String, maxLength: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }
}
