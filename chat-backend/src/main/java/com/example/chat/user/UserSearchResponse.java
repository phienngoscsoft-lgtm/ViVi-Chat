package com.example.chat.user;

import java.util.List;

public record UserSearchResponse(String query, List<UserSummary> items) {}
