package com.mergegame.server.hello

import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController
import java.time.Instant

data class HelloResponse(
    val message: String,
    val serverTime: Instant,
)

/** 서버 동작 확인용 API */
@RestController
class HelloController {

    /** 인사 메시지와 서버 시간을 반환 */
    @GetMapping("/hello")
    fun hello(@RequestParam(defaultValue = "player") name: String): HelloResponse =
        HelloResponse(
            message = "안녕, $name!",
            serverTime = Instant.now(),
        )
}
