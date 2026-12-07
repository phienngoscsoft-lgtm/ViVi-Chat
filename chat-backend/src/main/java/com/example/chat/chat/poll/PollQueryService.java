package com.example.chat.chat.poll;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Đọc trạng thái bình chọn và dựng {@link PollDtos.PollRef}. Tách khỏi
 * {@link PollService} (ghi) để {@code MessageService} tái sử dụng khi build
 * payload mà không tạo phụ thuộc vòng (PollService → MessageService → poll).
 */
@Service
public class PollQueryService {

    private final PollRepository pollRepo;
    private final PollOptionRepository optionRepo;
    private final PollVoteRepository voteRepo;

    public PollQueryService(PollRepository pollRepo,
                            PollOptionRepository optionRepo,
                            PollVoteRepository voteRepo) {
        this.pollRepo = pollRepo;
        this.optionRepo = optionRepo;
        this.voteRepo = voteRepo;
    }

    /** Dựng snapshot poll. Trả null nếu pollId rỗng hoặc poll không tồn tại. */
    @Transactional(readOnly = true)
    public PollDtos.PollRef buildRef(String pollId) {
        if (pollId == null || pollId.isBlank()) return null;
        PollEntity poll = pollRepo.findById(pollId).orElse(null);
        if (poll == null) return null;

        List<PollOptionEntity> options = optionRepo.findByPollIdOrderByPositionAsc(pollId);
        List<PollVoteEntity> votes = voteRepo.findByPollIdOrderByCreatedAtAscUserIdAsc(pollId);

        Set<String> distinctVoters = new HashSet<>();
        List<PollDtos.PollOptionRef> optionRefs = new ArrayList<>(options.size());
        for (PollOptionEntity opt : options) {
            List<String> voterIds = votes.stream()
                    .filter(v -> v.getOptionId().equals(opt.getId()))
                    .map(PollVoteEntity::getUserId)
                    .toList();
            distinctVoters.addAll(voterIds);
            optionRefs.add(new PollDtos.PollOptionRef(
                    opt.getId(), opt.getText(), voterIds.size(), voterIds));
        }

        return new PollDtos.PollRef(
                poll.getId(),
                poll.getConversationId(),
                poll.getCreatorId(),
                poll.getQuestion(),
                poll.isAllowMultiple(),
                poll.isClosed(),
                distinctVoters.size(),
                optionRefs);
    }
}
