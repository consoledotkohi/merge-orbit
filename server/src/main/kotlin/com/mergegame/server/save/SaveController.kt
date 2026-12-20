package com.mergegame.server.save

import jakarta.servlet.http.HttpServletResponse
import org.slf4j.LoggerFactory
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.http.converter.HttpMessageNotReadableException
import org.springframework.web.bind.annotation.ExceptionHandler
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.PutMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.ResponseStatus
import org.springframework.web.bind.annotation.RestController
import java.util.Base64

data class TokenResponse(val token: String)
data class SaveResponse(val revision: Long, val payload: String?)
data class SaveRequest(val revision: Long?, val payload: String?)
data class RevisionResponse(val revision: Long)

@RestController
@RequestMapping("/api/v1")
class SaveController(private val repo: SaveRepository) {

    companion object {
        const val MAX_PAYLOAD_BYTES = 1024 * 1024
        private val TOKEN = Regex("^[A-Za-z0-9_-]{43}$")
        private val logger = LoggerFactory.getLogger(SaveController::class.java)
    }

    @PostMapping("/accounts")
    @ResponseStatus(HttpStatus.CREATED)
    fun create(): TokenResponse = TokenResponse(repositoryCall { repo.createAccount() })

    @GetMapping("/save")
    fun get(@RequestHeader("Authorization", required = false) auth: String?): ResponseEntity<SaveResponse> {
        val id = authenticate(auth) ?: return ResponseEntity.status(HttpStatus.UNAUTHORIZED).build()
        val s = repositoryCall { repo.load(id) }
        return ResponseEntity.ok(SaveResponse(s.revision, s.payload?.let { Base64.getEncoder().encodeToString(it) }))
    }

    @PutMapping("/save")
    fun put(
        @RequestHeader("Authorization", required = false) auth: String?,
        @RequestBody body: SaveRequest,
    ): ResponseEntity<RevisionResponse> {
        val id = authenticate(auth) ?: return ResponseEntity.status(HttpStatus.UNAUTHORIZED).build()
        val rev = body.revision
        val text = body.payload
        if (rev == null || rev < 0 || text == null || text.isEmpty()) return ResponseEntity.badRequest().build()
        if (text.length > MAX_PAYLOAD_BYTES / 3 * 4 + 4) return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).build()
        val bytes = try {
            Base64.getDecoder().decode(text)
        } catch (_: IllegalArgumentException) {
            return ResponseEntity.badRequest().build()
        }
        if (bytes.isEmpty()) return ResponseEntity.badRequest().build()
        if (bytes.size > MAX_PAYLOAD_BYTES) return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).build()
        val next = repositoryCall { repo.compareAndSet(id, rev, bytes) }
            ?: return ResponseEntity.status(HttpStatus.CONFLICT).build()
        return ResponseEntity.ok(RevisionResponse(next))
    }

    private fun authenticate(header: String?): Long? {
        if (header == null || !header.startsWith("Bearer ")) return null
        val token = header.substring(7)
        if (!TOKEN.matches(token)) return null
        return repositoryCall { repo.findAccountId(token) }
    }

    @ExceptionHandler(HttpMessageNotReadableException::class)
    fun invalidRequest(response: HttpServletResponse) {
        logger.warn("Invalid save request body")
        response.sendError(HttpServletResponse.SC_BAD_REQUEST)
    }

    @ExceptionHandler(SaveRepositoryFailure::class)
    fun repositoryFailure(response: HttpServletResponse) {
        logger.error("Account save repository operation failed")
        response.sendError(HttpServletResponse.SC_INTERNAL_SERVER_ERROR)
    }

    private inline fun <T> repositoryCall(operation: () -> T): T = try {
        operation()
    } catch (_: RuntimeException) {
        throw SaveRepositoryFailure()
    }

    private class SaveRepositoryFailure : RuntimeException()
}
