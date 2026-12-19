package com.mergegame.server

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.test.context.ActiveProfiles
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.util.Base64
import java.util.concurrent.Callable
import java.util.concurrent.Executors

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
class SaveApiTests {

    @LocalServerPort var port: Int = 0
    @Autowired lateinit var jdbc: JdbcClient
    private val http = HttpClient.newHttpClient()

    private fun call(method: String, path: String, token: String? = null, body: String? = null): HttpResponse<String> {
        val b = HttpRequest.newBuilder(URI("http://127.0.0.1:$port$path"))
        if (token != null) b.header("Authorization", "Bearer $token")
        if (body != null) b.header("Content-Type", "application/json")
        b.method(method, if (body == null) HttpRequest.BodyPublishers.noBody() else HttpRequest.BodyPublishers.ofString(body))
        return http.send(b.build(), HttpResponse.BodyHandlers.ofString())
    }

    private fun newToken(): String {
        val r = call("POST", "/api/v1/accounts")
        assertEquals(201, r.statusCode())
        return Regex("\"token\":\"([^\"]+)\"").find(r.body())!!.groupValues[1]
    }

    private fun b64(s: String) = Base64.getEncoder().encodeToString(s.toByteArray())
    private fun put(t: String?, rev: Long, payload: String) =
        call("PUT", "/api/v1/save", t, """{"revision":$rev,"payload":"$payload"}""")

    @Test
    fun `토큰 형식과 해시만 저장`() {
        val t = newToken()
        assertEquals(43, t.length)
        assertEquals(32, Base64.getUrlDecoder().decode(t).size)
        assertTrue(!t.contains("="))
        val stored = jdbc.sql("SELECT count(*) FROM accounts WHERE token_hash = :h")
            .param("h", t.toByteArray()).query(Long::class.java).single()
        assertEquals(0L, stored)
        assertTrue(newToken() != t)
    }

    @Test
    fun `최초 조회 저장 재조회 왕복`() {
        val t = newToken()
        assertEquals("""{"revision":0,"payload":null}""", call("GET", "/api/v1/save", t).body().replace(" ", ""))
        val p = b64("""{"coins":1}""")
        val r = put(t, 0, p)
        assertEquals(200, r.statusCode())
        assertTrue(r.body().contains("\"revision\":1"))
        val g = call("GET", "/api/v1/save", t)
        assertTrue(g.body().contains("\"revision\":1") && g.body().contains(p))
        assertEquals(200, put(t, 1, b64("two")).statusCode())
        assertTrue(call("GET", "/api/v1/save", t).body().contains(b64("two")))
    }

    @Test
    fun `인증 실패`() {
        assertEquals(401, call("GET", "/api/v1/save").statusCode())
        assertEquals(401, call("GET", "/api/v1/save", "x").statusCode())
        assertEquals(401, call("GET", "/api/v1/save", "A".repeat(43)).statusCode())
        assertEquals(401, put(null, 0, b64("a")).statusCode())
        assertEquals(401, put("A".repeat(43), 0, b64("a")).statusCode())
    }

    @Test
    fun `타 계정 분리`() {
        val a = newToken(); val b = newToken()
        assertEquals(200, put(a, 0, b64("A-data")).statusCode())
        assertTrue(call("GET", "/api/v1/save", b).body().contains("\"payload\":null"))
        assertEquals(200, put(b, 0, b64("B-data")).statusCode())
        assertTrue(call("GET", "/api/v1/save", a).body().contains(b64("A-data")))
        assertTrue(call("GET", "/api/v1/save", b).body().contains(b64("B-data")))
    }

    @Test
    fun `리비전 불일치 409`() {
        val t = newToken()
        assertEquals(409, put(t, 5, b64("x")).statusCode())
        assertEquals(200, put(t, 0, b64("x")).statusCode())
        assertEquals(409, put(t, 0, b64("y")).statusCode())
        assertEquals(409, put(t, 7, b64("y")).statusCode())
        assertTrue(call("GET", "/api/v1/save", t).body().contains(b64("x")))
    }

    @Test
    fun `동시 경합에서 정확히 하나만 성공`() {
        val t = newToken()
        assertEquals(200, put(t, 0, b64("base")).statusCode())
        val pool = Executors.newFixedThreadPool(16)
        val results = pool.invokeAll((1..16).map { i -> Callable { put(t, 1, b64("w$i")).statusCode() } }).map { it.get() }
        pool.shutdown()
        assertEquals(1, results.count { it == 200 })
        assertEquals(15, results.count { it == 409 })
        assertTrue(call("GET", "/api/v1/save", t).body().contains("\"revision\":2"))
        // 최초 저장 경합
        val t2 = newToken()
        val pool2 = Executors.newFixedThreadPool(16)
        val r2 = pool2.invokeAll((1..16).map { i -> Callable { put(t2, 0, b64("f$i")).statusCode() } }).map { it.get() }
        pool2.shutdown()
        assertEquals(1, r2.count { it == 200 })
        assertEquals(15, r2.count { it == 409 })
    }

    @Test
    fun `입력 검증`() {
        val t = newToken()
        assertEquals(400, put(t, 0, "***not base64***").statusCode())
        assertEquals(400, put(t, 0, "").statusCode())
        assertEquals(400, put(t, -1, b64("x")).statusCode())
        assertEquals(400, call("PUT", "/api/v1/save", t, """{"payload":"${b64("x")}"}""").statusCode())
        assertEquals(400, call("PUT", "/api/v1/save", t, "not json").statusCode())
        val big = Base64.getEncoder().encodeToString(ByteArray(1024 * 1024 + 1) { 1 })
        assertEquals(413, put(t, 0, big).statusCode())
        val ok = Base64.getEncoder().encodeToString(ByteArray(1024 * 1024) { 1 })
        assertEquals(200, put(t, 0, ok).statusCode())
    }
}
