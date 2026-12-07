package com.example.chat.chat.call.interaction;

import com.example.chat.chat.call.CallEntity;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import org.hibernate.exception.ConstraintViolationException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;

/**
 * Feature 022 — bình chọn trong cuộc gọi. Host tạo/đóng; participant bỏ phiếu
 * (khoá sau submit, R3); tối đa một poll mở/lúc (R6); tự đóng khi cuộc gọi kết
 * thúc (R4). Realtime qua {@link CallInteractionRealtimePublisher}.
 */
@Service
public class CallPollService {

    public static final String EVENT_OPENED = "call.poll.opened";
    public static final String EVENT_RESULTS = "call.poll.results";
    public static final String EVENT_CLOSED = "call.poll.closed";

    private static final String ONE_OPEN_POLL_PER_CALL = "uq_call_polls_one_open_per_call";

    private final CallPollRepository pollRepo;
    private final CallPollOptionRepository optionRepo;
    private final CallPollVoteRepository voteRepo;
    private final CallInteractionAccess access;
    private final CallInteractionRealtimePublisher publisher;
    private final CallInteractionProperties props;

    public CallPollService(CallPollRepository pollRepo,
                           CallPollOptionRepository optionRepo,
                           CallPollVoteRepository voteRepo,
                           CallInteractionAccess access,
                           CallInteractionRealtimePublisher publisher,
                           CallInteractionProperties props) {
        this.pollRepo = pollRepo;
        this.optionRepo = optionRepo;
        this.voteRepo = voteRepo;
        this.access = access;
        this.publisher = publisher;
        this.props = props;
    }

    @Transactional
    public CallInteractionDtos.PollView createPoll(String userId, String callId,
                                                   CallInteractionDtos.CreatePollRequest req) {
        CallEntity call = access.requireLiveCall(callId);
        access.requireHost(call, userId);

        String type = req.type();
        if (!CallPollEntity.TYPE_SINGLE.equals(type) && !CallPollEntity.TYPE_MULTIPLE.equals(type)) {
            throw ApiException.badRequest("INVALID_POLL_TYPE", "Kiểu bình chọn không hợp lệ");
        }
        List<String> options = normalizeOptions(req.options());

        // Một poll mở tại một thời điểm cho mỗi cuộc gọi (R6).
        if (pollRepo.findFirstByCallIdAndClosedFalse(callId).isPresent()) {
            throw pollAlreadyOpen();
        }

        String pollId = "cpoll_" + UlidCreator.nextUlid();
        Instant now = Instant.now();
        insertOpenPoll(new CallPollEntity(
                pollId, callId, userId, req.question().trim(), type, false, now, null));

        int position = 0;
        for (String text : options) {
            optionRepo.save(new CallPollOptionEntity(
                    "cpopt_" + UlidCreator.nextUlid(), pollId, text, position++));
        }

        CallPollEntity poll = pollRepo.findById(pollId).orElseThrow();
        publisher.broadcast(callId, EVENT_OPENED, buildView(poll, null));
        return buildView(poll, userId);
    }

    @Transactional
    public CallInteractionDtos.PollView vote(String userId, String callId, String pollId,
                                             List<String> optionIds) {
        access.requireLiveCall(callId);
        access.requireParticipant(callId, userId);
        CallPollEntity poll = requirePollInCall(pollId, callId);

        if (poll.isClosed()) {
            throw ApiException.conflict("POLL_CLOSED", "Bình chọn đã đóng");
        }
        // Khoá sau submit (R3): đã có phiếu thì không cho đổi.
        if (voteRepo.existsByPollIdAndUserId(pollId, userId)) {
            throw ApiException.conflict("ALREADY_VOTED", "Bạn đã bỏ phiếu cho bình chọn này");
        }

        List<String> requested = optionIds == null ? List.of()
                : new ArrayList<>(new LinkedHashSet<>(optionIds));
        if (requested.isEmpty()) {
            throw ApiException.badRequest("NO_OPTION", "Cần chọn ít nhất một phương án");
        }
        if (!poll.isMultiple() && requested.size() > 1) {
            throw ApiException.badRequest("SINGLE_CHOICE_ONLY",
                    "Bình chọn này chỉ cho phép chọn 1 phương án");
        }
        var validOptionIds = optionRepo.findByPollIdOrderByPositionAsc(pollId).stream()
                .map(CallPollOptionEntity::getId)
                .collect(java.util.stream.Collectors.toSet());
        for (String optionId : requested) {
            if (!validOptionIds.contains(optionId)) {
                throw ApiException.badRequest("INVALID_OPTION",
                        "Phương án không thuộc bình chọn này");
            }
        }

        Instant now = Instant.now();
        for (String optionId : requested) {
            voteRepo.save(new CallPollVoteEntity(optionId, userId, pollId, now));
        }

        publisher.broadcast(callId, EVENT_RESULTS, buildView(poll, null));
        return buildView(poll, userId);
    }

    @Transactional
    public CallInteractionDtos.PollView close(String userId, String callId, String pollId) {
        CallEntity call = access.requireLiveCall(callId);
        access.requireHost(call, userId);
        CallPollEntity poll = requirePollInCall(pollId, callId);

        if (!poll.isClosed()) {
            poll.setClosed(true);
            poll.setClosedAt(Instant.now());
            pollRepo.save(poll);
        }
        publisher.broadcast(callId, EVENT_CLOSED, buildView(poll, null));
        return buildView(poll, userId);
    }

    /**
     * Đóng mọi poll đang mở khi cuộc gọi kết thúc (R4). Gọi từ {@code
     * CallLifecycleService.endCall} — chạy trong cùng transaction, không có
     * user context nên không kiểm quyền host.
     */
    @Transactional
    public void closeAllOpenPolls(String callId) {
        Instant now = Instant.now();
        for (CallPollEntity poll : pollRepo.findByCallIdAndClosedFalse(callId)) {
            poll.setClosed(true);
            poll.setClosedAt(now);
            pollRepo.save(poll);
            publisher.broadcast(callId, EVENT_CLOSED, buildView(poll, null));
        }
    }

    @Transactional(readOnly = true)
    public CallInteractionDtos.PollsSnapshot getPolls(String userId, String callId) {
        access.requireLiveCall(callId);
        access.requireParticipant(callId, userId);

        CallInteractionDtos.PollView active = pollRepo.findFirstByCallIdAndClosedFalse(callId)
                .map(poll -> buildView(poll, userId))
                .orElse(null);
        List<CallInteractionDtos.PollView> history = pollRepo.findByCallIdOrderByCreatedAtAsc(callId).stream()
                .map(poll -> buildView(poll, userId))
                .toList();
        return new CallInteractionDtos.PollsSnapshot(active, history);
    }

    /**
     * Host bấm đúp "Tạo" thì cả hai lượt cùng qua bước kiểm "đang có poll mở" ở
     * trên; index {@value #ONE_OPEN_POLL_PER_CALL} (V72) chặn lượt sau, và lượt đó
     * nhận cùng lỗi 409 như khi tạo tuần tự.
     */
    private void insertOpenPoll(CallPollEntity poll) {
        try {
            pollRepo.saveAndFlush(poll);
        } catch (DataIntegrityViolationException e) {
            if (e.getCause() instanceof ConstraintViolationException violation
                    && ONE_OPEN_POLL_PER_CALL.equals(violation.getConstraintName())) {
                throw pollAlreadyOpen();
            }
            throw e;
        }
    }

    private static ApiException pollAlreadyOpen() {
        return ApiException.conflict("POLL_ALREADY_OPEN",
                "Đang có một bình chọn mở — hãy đóng trước khi tạo bình chọn mới");
    }

    /** Khoá dòng poll — mọi lối gọi hàm này đều sắp bỏ phiếu hoặc đóng poll. */
    private CallPollEntity requirePollInCall(String pollId, String callId) {
        CallPollEntity poll = pollRepo.findByIdForUpdate(pollId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy bình chọn"));
        if (!poll.getCallId().equals(callId)) {
            throw ApiException.notFound("Không tìm thấy bình chọn");
        }
        return poll;
    }

    private List<String> normalizeOptions(List<String> raw) {
        List<String> options = raw == null ? List.of()
                : raw.stream()
                        .filter(s -> s != null && !s.isBlank())
                        .map(String::trim)
                        .toList();
        if (options.size() < props.pollMinOptions() || options.size() > props.pollMaxOptions()) {
            throw ApiException.badRequest("INVALID_OPTIONS",
                    "Bình chọn cần " + props.pollMinOptions() + " đến "
                            + props.pollMaxOptions() + " phương án");
        }
        for (String text : options) {
            if (text.length() > props.pollOptionMaxLength()) {
                throw ApiException.badRequest("OPTION_TOO_LONG", "Phương án quá dài");
            }
        }
        return options;
    }

    /** {@code forUserId=null} → view chung (không kèm myVote) để broadcast. */
    private CallInteractionDtos.PollView buildView(CallPollEntity poll, String forUserId) {
        List<CallPollOptionEntity> options = optionRepo.findByPollIdOrderByPositionAsc(poll.getId());
        List<CallPollVoteEntity> votes = voteRepo.findByPollId(poll.getId());

        List<CallInteractionDtos.OptionResult> results = options.stream()
                .map(opt -> new CallInteractionDtos.OptionResult(
                        opt.getId(), opt.getText(),
                        (int) votes.stream().filter(v -> v.getOptionId().equals(opt.getId())).count()))
                .toList();

        List<String> myVote = null;
        if (forUserId != null) {
            List<String> mine = votes.stream()
                    .filter(v -> v.getUserId().equals(forUserId))
                    .map(CallPollVoteEntity::getOptionId)
                    .toList();
            if (!mine.isEmpty()) {
                myVote = mine;
            }
        }
        return new CallInteractionDtos.PollView(
                poll.getId(), poll.getQuestion(), poll.getPollType(), poll.isClosed(), results, myVote);
    }
}
