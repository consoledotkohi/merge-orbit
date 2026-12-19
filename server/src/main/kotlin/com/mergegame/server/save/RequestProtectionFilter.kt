package com.mergegame.server.save

import jakarta.servlet.FilterChain
import jakarta.servlet.ReadListener
import jakarta.servlet.ServletInputStream
import jakarta.servlet.http.HttpServletRequest
import jakarta.servlet.http.HttpServletRequestWrapper
import jakarta.servlet.http.HttpServletResponse
import org.springframework.beans.factory.annotation.Value
import org.springframework.core.annotation.Order
import org.springframework.http.HttpStatus
import org.springframework.http.server.PathContainer
import org.springframework.stereotype.Component
import org.springframework.web.filter.OncePerRequestFilter
import org.springframework.web.util.pattern.PathPatternParser
import java.io.BufferedReader
import java.io.ByteArrayInputStream
import java.io.InputStreamReader
import java.net.InetAddress
import java.net.UnknownHostException
import java.nio.charset.Charset
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

@Component
@Order(-10000)
internal class RequestProtectionFilter(
    @Value("\${merge-orbit.account-proxy-token}") proxyToken: String,
) : OncePerRequestFilter() {
    companion object {
        // iOS JSONEncoder can escape each Base64 slash as two wire bytes.
        internal const val MAX_SAVE_BODY_BYTES = 2 * ((SaveController.MAX_PAYLOAD_BYTES + 2) / 3 * 4) + 4096
        private val ACCOUNTS = PathPatternParser.defaultInstance.parse("/api/v1/accounts")
        private val SAVE = PathPatternParser.defaultInstance.parse("/api/v1/save")
        private val IPV4 = Regex("[0-9]{1,3}(\\.[0-9]{1,3}){3}")
        private val IPV6 = Regex("[0-9a-fA-F:.]{2,45}")
    }

    init {
        require(proxyToken.isEmpty() || proxyToken.length >= 32) {
            "Account proxy token must be empty or at least 32 characters"
        }
    }

    private val trustedProxyToken = proxyToken.takeIf { it.isNotEmpty() }?.toByteArray()
    private val accountLimit = AccountCreationLimit()

    override fun doFilterInternal(
        request: HttpServletRequest,
        response: HttpServletResponse,
        chain: FilterChain,
    ) {
        if (request.method != "POST" && request.method != "PUT") {
            chain.doFilter(request, response)
            return
        }
        val path = PathContainer.parsePath(request.requestURI.removePrefix(request.contextPath))
        when {
            request.method == "POST" && ACCOUNTS.matches(path) -> {
                val key = accountClient(request)
                if (key == null) {
                    response.status = HttpStatus.BAD_REQUEST.value()
                    return
                }
                val retryAfter = accountLimit.retryAfterSeconds(key)
                if (retryAfter > 0) {
                    response.setHeader("Retry-After", retryAfter.toString())
                    response.setHeader("Cache-Control", "no-store")
                    response.status = HttpStatus.TOO_MANY_REQUESTS.value()
                    return
                }
                chain.doFilter(request, response)
            }
            request.method == "PUT" && SAVE.matches(path) -> {
                if (request.contentLengthLong > MAX_SAVE_BODY_BYTES) {
                    response.status = HttpStatus.CONTENT_TOO_LARGE.value()
                    return
                }
                val body = request.inputStream.readNBytes(MAX_SAVE_BODY_BYTES + 1)
                if (body.size > MAX_SAVE_BODY_BYTES) {
                    response.status = HttpStatus.CONTENT_TOO_LARGE.value()
                    return
                }
                chain.doFilter(BufferedSaveRequest(request, body), response)
            }
            else -> chain.doFilter(request, response)
        }
    }

    private fun accountClient(request: HttpServletRequest): String? {
        val peer = literalAddress(request.remoteAddr)
        val direct = "direct:${peer?.hostAddress ?: request.remoteAddr}"
        val token = trustedProxyToken
        if (peer?.isLoopbackAddress != true || token == null) return direct
        val presented = request.getHeaders("X-Merge-Orbit-Proxy-Token").toList().singleOrNull() ?: return direct
        if (!MessageDigest.isEqual(token, presented.toByteArray())) return direct
        val forwarded = request.getHeaders("X-Merge-Orbit-Client-IP").toList().singleOrNull() ?: return null
        val client = literalAddress(forwarded) ?: return null
        return "proxy:${client.hostAddress}"
    }

    private fun literalAddress(value: String): InetAddress? {
        if (IPV4.matches(value)) {
            val octets = value.split('.').map(String::toInt)
            if (octets.any { it > 255 }) return null
            return InetAddress.getByAddress(octets.map(Int::toByte).toByteArray())
        }
        if (':' !in value || !IPV6.matches(value)) return null
        return try {
            InetAddress.getByName(value)
        } catch (_: UnknownHostException) {
            null
        }
    }
}

internal class AccountCreationLimit(
    private val now: () -> Long = System::nanoTime,
    private val maxClients: Int = 4096,
    private val maxRequests: Int = 10,
) {
    private data class Window(val start: Long, var requests: Int = 1)

    private val windowNanos = TimeUnit.MINUTES.toNanos(1)
    private val windows = LinkedHashMap<String, Window>()

    @Synchronized
    fun retryAfterSeconds(key: String): Long {
        val current = now()
        val entries = windows.values.iterator()
        while (entries.hasNext() && current - entries.next().start >= windowNanos) {
            entries.remove()
        }
        val window = windows[key]
        if (window != null) {
            if (window.requests >= maxRequests) return retryAfter(current, window)
            window.requests++
        } else {
            if (windows.size >= maxClients) return retryAfter(current, windows.values.first())
            windows[key] = Window(current)
        }
        return 0
    }

    private fun retryAfter(current: Long, window: Window): Long =
        TimeUnit.NANOSECONDS.toSeconds(windowNanos - (current - window.start) - 1) + 1
}

private class BufferedSaveRequest(request: HttpServletRequest, body: ByteArray) : HttpServletRequestWrapper(request) {
    private val stream = object : ServletInputStream() {
        private val bytes = ByteArrayInputStream(body)

        override fun read(): Int = bytes.read()
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int = bytes.read(buffer, offset, length)
        override fun isFinished(): Boolean = bytes.available() == 0
        override fun isReady(): Boolean = true
        override fun setReadListener(listener: ReadListener) {
            throw UnsupportedOperationException("Save request body uses blocking I/O")
        }
    }

    override fun getInputStream(): ServletInputStream = stream
    override fun getReader(): BufferedReader =
        BufferedReader(InputStreamReader(stream, Charset.forName(characterEncoding ?: "ISO-8859-1")))
}
