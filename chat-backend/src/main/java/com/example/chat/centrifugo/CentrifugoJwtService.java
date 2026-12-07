package com.example.chat.centrifugo;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Date;

@Service
public class CentrifugoJwtService {

    private final SecretKey key;
    private final int ttlMinutes;

    public CentrifugoJwtService(CentrifugoProperties props) {
        this.key = Keys.hmacShaKeyFor(props.hmacSecret().getBytes());
        this.ttlMinutes = props.tokenTtlMinutes();
    }

    public String generateConnectionToken(String userId) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(userId)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(ttlMinutes, ChronoUnit.MINUTES)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    public String generateSubscriptionToken(String userId, String channel) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(userId)
                .claim("channel", channel)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(ttlMinutes, ChronoUnit.MINUTES)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }
}
