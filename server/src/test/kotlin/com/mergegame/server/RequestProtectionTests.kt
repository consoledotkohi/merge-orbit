package com.mergegame.server

import com.mergegame.server.save.AccountCreationLimit
import com.mergegame.server.save.RequestProtectionFilter
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.springframework.mock.web.MockFilterChain
import org.springframework.mock.web.MockHttpServletRequest
import org.springframework.mock.web.MockHttpServletResponse
import java.util.concurrent.TimeUnit

class RequestProtectionTests {
    @Test
    fun `직접 요청과 인증된 루프백 프록시 요청은 별도로 제한`() {
        val testToken = "test-only-" + "x".repeat(32)
        val filter = RequestProtectionFilter(testToken)

        fun post(peer: String, client: String, token: String? = null): MockHttpServletResponse {
            val request = MockHttpServletRequest("POST", "/api/v1/accounts").apply {
                remoteAddr = peer
                addHeader("X-Forwarded-For", client)
                addHeader("X-Merge-Orbit-Client-IP", client)
                if (token != null) addHeader("X-Merge-Orbit-Proxy-Token", token)
            }
            val response = MockHttpServletResponse()
            filter.doFilter(request, response, MockFilterChain())
            return response
        }

        repeat(10) { assertEquals(200, post("127.0.0.1", "192.0.2.$it").status) }
        val limited = post("127.0.0.1", "192.0.2.20", "invalid")
        assertEquals(429, limited.status)
        assertEquals("no-store", limited.getHeader("Cache-Control"))
        assertEquals(true, limited.getHeader("Retry-After")!!.toInt() in 1..60)

        repeat(10) { assertEquals(200, post("127.0.0.1", "2001:db8::1", testToken).status) }
        assertEquals(429, post("127.0.0.1", "2001:0db8::0001", testToken).status)
        assertEquals(200, post("127.0.0.1", "192.0.2.21", testToken).status)
        assertEquals(400, post("127.0.0.1", "192.0.2.21, 192.0.2.22", testToken).status)

        repeat(10) { assertEquals(200, post("192.0.2.100", "192.0.2.$it", testToken).status) }
        assertEquals(429, post("192.0.2.100", "192.0.2.21", testToken).status)
    }

    @Test
    fun `버킷이 가득 차면 활성 제한을 유지하고 다음 구간에서 초기화`() {
        var time = 0L
        val limiter = AccountCreationLimit(now = { time }, maxClients = 2, maxRequests = 2)
        assertEquals(0L, limiter.retryAfterSeconds("first"))
        assertEquals(0L, limiter.retryAfterSeconds("second"))
        assertEquals(60L, limiter.retryAfterSeconds("third"))
        assertEquals(0L, limiter.retryAfterSeconds("first"))
        time = TimeUnit.SECONDS.toNanos(59)
        assertEquals(1L, limiter.retryAfterSeconds("first"))
        assertEquals(1L, limiter.retryAfterSeconds("third"))
        time = TimeUnit.SECONDS.toNanos(60)
        assertEquals(0L, limiter.retryAfterSeconds("third"))
        assertEquals(0L, limiter.retryAfterSeconds("first"))
    }
}
