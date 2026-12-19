package com.mergegame.server.save

import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.stereotype.Repository
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

data class StoredSave(val revision: Long, val payload: ByteArray?)

/** 계정·세이브 저장소. 토큰은 SHA-256 해시만 보관한다. */
@Repository
class SaveRepository(private val jdbc: JdbcClient) {

    private val random = SecureRandom()

    fun hash(token: String): ByteArray =
        MessageDigest.getInstance("SHA-256").digest(token.toByteArray(Charsets.US_ASCII))

    /** 새 계정을 만들고 복구키(32바이트 난수, base64url 패딩 없음)를 반환 */
    fun createAccount(): String {
        val bytes = ByteArray(32).also(random::nextBytes)
        val token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
        jdbc.sql("INSERT INTO accounts (token_hash) VALUES (:h)").param("h", hash(token)).update()
        return token
    }

    fun findAccountId(token: String): Long? =
        jdbc.sql("SELECT id FROM accounts WHERE token_hash = :h")
            .param("h", hash(token)).query(Long::class.java).optional().orElse(null)

    fun load(accountId: Long): StoredSave =
        jdbc.sql("SELECT revision, payload FROM saves WHERE account_id = :a")
            .param("a", accountId)
            .query { rs, _ -> StoredSave(rs.getLong(1), rs.getBytes(2)) }
            .optional().orElse(StoredSave(0, null))

    /** 원자적 비교·갱신. 성공 시 새 revision, 불일치 시 null */
    fun compareAndSet(accountId: Long, expected: Long, payload: ByteArray): Long? =
        if (expected == 0L) {
            val n = jdbc.sql(
                "INSERT INTO saves (account_id, revision, payload) VALUES (:a, 1, :p) ON CONFLICT (account_id) DO NOTHING"
            ).param("a", accountId).param("p", payload).update()
            if (n == 1) 1L else null
        } else {
            jdbc.sql(
                "UPDATE saves SET revision = revision + 1, payload = :p, updated_at = now() " +
                    "WHERE account_id = :a AND revision = :r RETURNING revision"
            ).param("a", accountId).param("r", expected).param("p", payload)
                .query(Long::class.java).optional().orElse(null)
        }
}
