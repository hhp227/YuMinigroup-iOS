//
//  PollSection.swift
//  YuMinigroup
//
//  Android ui.PollView 대응 — 게시글 상세의 투표. 항목을 고르고 버튼을 눌러야 투표되며, 이미 투표한 항목을
//  고른 상태에서는 버튼이 투표 취소가 된다.
//

import SwiftUI

// 공개 투표에서 한 항목에 투표한 사람들의 이름
struct PollVoters: Identifiable {
    let option: String
    let names: [String]

    var id: String {
        option
    }
}

struct PollSection: View {
    let poll: PollItem
    let uid: String?
    let isVoting: Bool
    @Binding var voters: PollVoters?
    let onVote: (Int?) -> Void // nil이면 투표 취소
    let onVotersClick: (Int) -> Void

    @State private var selectedIndex: Int?

    private static let primaryColor = Color(red: 53 / 255, green: 73 / 255, blue: 182 / 255) // Android colorPrimary #3549B6

    private var myVote: Int? {
        poll.vote(of: uid)
    }

    private var isVoted: Bool {
        selectedIndex != nil && selectedIndex == myVote
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(poll.question)
                .font(.system(size: 15, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)

            ForEach(poll.options.indices, id: \.self) { index in
                optionRow(index)
            }

            HStack {
                Text("\(poll.totalVoteCount)명 참여 · \(poll.anonymous ? "익명 투표" : "공개 투표")")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)

                Spacer()

                voteButton
            }
        }
        .padding(12)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color(uiColor: .systemGray3), lineWidth: 0.5)
        )
        // 다른 사람의 투표로 갱신될 때는 아직 보내지 않은 내 선택을 지우지 않도록, 내 투표나 투표 자체가 바뀔 때만 맞춘다
        .onAppear { selectedIndex = myVote }
        .onChange(of: myVote) { selectedIndex = $0 }
        .onChange(of: poll.createdAt) { _ in selectedIndex = myVote }
        .onChange(of: poll.options.count) { _ in selectedIndex = myVote }
        .alert(item: $voters) { voters in
            Alert(
                title: Text("\(voters.option) (\(voters.names.count)명)"),
                message: Text(voters.names.joined(separator: "\n")),
                dismissButton: .default(Text("확인"))
            )
        }
    }

    private func optionRow(_ index: Int) -> some View {
        let voteCount = poll.voters(at: index).count
        let isVotersVisible = !poll.anonymous && voteCount > 0

        return HStack(spacing: 0) {
            Button(action: { selectedIndex = index }) {
                HStack(spacing: 10) {
                    Image(systemName: selectedIndex == index ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 20))
                        .foregroundColor(PollSection.primaryColor)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(poll.options[index])
                            .font(.system(size: 14))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        ProgressView(value: Double(voteCount), total: Double(max(poll.totalVoteCount, 1)))
                            .tint(PollSection.primaryColor)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 공개 투표는 인원수를 누르면 투표한 사람을 보여준다
            Button(action: { onVotersClick(index) }) {
                Text("\(voteCount)명")
                    .font(.system(size: 13))
                    .underline(isVotersVisible)
                    .foregroundColor(.secondary)
                    .frame(width: 52, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(isVotersVisible)
        }
    }

    private var voteButton: some View {
        Button(action: { onVote(isVoted ? nil : selectedIndex) }) {
            Text(isVoted ? "투표 취소" : myVote != nil ? "투표 변경" : "투표하기")
                .font(.system(size: 14))
                .foregroundColor(.white)
                .frame(width: 84, height: 36)
                .background(selectedIndex == nil ? Color(uiColor: .systemGray3) : isVoted ? Color(uiColor: .darkGray) : PollSection.primaryColor)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
        .disabled(selectedIndex == nil || isVoting)
    }
}
