-- V58: Migrate conversation_nicknames to global user_nicknames
CREATE TABLE user_nicknames (
    user_id VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    target_id VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    nickname VARCHAR(128) NOT NULL,
    PRIMARY KEY (user_id, target_id)
);

-- Copy existing nicknames, picking an arbitrary one if there are conflicts (max)
INSERT INTO user_nicknames (user_id, target_id, nickname)
SELECT user_id, target_id, MAX(nickname)
FROM conversation_nicknames
GROUP BY user_id, target_id;

DROP TABLE conversation_nicknames;
