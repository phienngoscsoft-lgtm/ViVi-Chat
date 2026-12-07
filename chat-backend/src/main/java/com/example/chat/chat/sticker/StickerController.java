package com.example.chat.chat.sticker;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 011 — Endpoint catalog sticker (FR-010, FR-011, FR-021).
 *
 * <p>Auth: yêu cầu JWT app token (qua {@code AuthFilter}). Chỉ trả pack/sticker
 * thuộc pack <strong>active=true</strong>; pack bị soft-disable ẩn khỏi đây.
 */
@RestController
@RequestMapping("/api/stickers")
public class StickerController {

    private final StickerService service;

    public StickerController(StickerService service) {
        this.service = service;
    }

    @GetMapping("/packs")
    public StickerDtos.PackListResponse listPacks() {
        return service.listActivePacks();
    }

    @GetMapping("/packs/{packId}")
    public StickerDtos.PackDetailResponse getPack(@PathVariable String packId) {
        return service.getPackDetail(packId);
    }
}
