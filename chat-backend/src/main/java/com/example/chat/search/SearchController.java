package com.example.chat.search;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/search")
public class SearchController {

    private final SearchService service;

    public SearchController(SearchService service) {
        this.service = service;
    }

    @GetMapping
    @RateLimit(type = RateLimitType.USER, capacity = 15, refillTokens = 15, refillSeconds = 60)
    public SearchDtos.SearchResponse search(
            @RequestParam("q") String q,
            @RequestParam(name = "scope", required = false) String scope,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false) Long fromMs,
            @RequestParam(name = "to", required = false) Long toMs,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.search(q, SearchScope.parse(scope), senderId, fromMs, toMs, viewerId);
    }
}
