package com.mergegame.server

import com.mergegame.server.save.SaveRepository
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.mockito.BDDMockito.given
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.system.CapturedOutput
import org.springframework.boot.test.system.OutputCaptureExtension
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.test.context.ActiveProfiles
import org.springframework.test.context.bean.override.mockito.MockitoBean
import tools.jackson.databind.json.JsonMapper
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@ExtendWith(OutputCaptureExtension::class)
class SaveErrorLoggingTests {

    @LocalServerPort
    private var port: Int = 0

    @MockitoBean
    private lateinit var repo: SaveRepository

    private val http = HttpClient.newHttpClient()
    private val json = JsonMapper.builder().build()

    @Test
    fun syntheticBinding400(output: CapturedOutput) {
        val marker = "synthetic-invalid-revision"
        val response = put("""{"revision":"$marker","payload":"eA=="}""")

        assertError(response, 400, "Bad Request")
        assertTrue(output.all.contains("Invalid save request body"))
        assertFalse(output.all.contains(marker))
        assertFalse(response.body().contains(marker))
    }

    @Test
    fun syntheticRepository500(output: CapturedOutput) {
        val messageMarker = "synthetic-repository-message"
        val causeMarker = "synthetic-repository-cause"
        given(repo.findAccountId("A".repeat(43))).willReturn(1L)
        given(repo.compareAndSet(1L, 0L, byteArrayOf(120))).willThrow(
            IllegalStateException(messageMarker, IllegalArgumentException(causeMarker))
        )
        val response = put("""{"revision":0,"payload":"eA=="}""")

        assertError(response, 500, "Internal Server Error")
        assertTrue(output.all.contains("Account save repository operation failed"))
        for (marker in listOf(messageMarker, causeMarker)) {
            assertFalse(output.all.contains(marker))
            assertFalse(response.body().contains(marker))
        }
    }

    private fun put(body: String): HttpResponse<String> {
        val request = HttpRequest.newBuilder(URI("http://127.0.0.1:$port/api/v1/save"))
            .header("Authorization", "Bearer " + "A".repeat(43))
            .header("Content-Type", "application/json")
            .PUT(HttpRequest.BodyPublishers.ofString(body))
            .build()
        return http.send(request, HttpResponse.BodyHandlers.ofString())
    }

    private fun assertError(response: HttpResponse<String>, status: Int, error: String) {
        assertEquals(status, response.statusCode())
        val body = json.readTree(response.body())
        assertEquals(setOf("timestamp", "status", "error", "path"), body.propertyNames().toSet())
        assertTrue(body.get("timestamp").isString)
        assertEquals(status, body.get("status").asInt())
        assertEquals(error, body.get("error").asString())
        assertEquals("/api/v1/save", body.get("path").asString())
    }
}
