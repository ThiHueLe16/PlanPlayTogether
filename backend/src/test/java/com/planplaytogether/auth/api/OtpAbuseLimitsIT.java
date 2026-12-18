package com.planplaytogether.auth.api;

import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.TestcontainersConfiguration;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.MediaType;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/**
 * The defences of {@code POST /auth/otp/request} against SMS pumping and mail bombing (contract §3), with low limits:
 * per client address (also behind a trusted proxy, whose {@code X-Forwarded-For} is the only one believed) and the
 * global hourly SMS budget. Every test uses fresh addresses; the budget key is reset before each test.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@TestPropertySource(properties = {
        "ppt.otp.max-requests-per-ip=3",
        "ppt.sms.max-sends-per-hour=2",
        "ppt.http.trusted-proxies=10.0.0.0/8",
})
class OtpAbuseLimitsIT {

    @Autowired
    private MockMvc mvc;
    @Autowired
    private StringRedisTemplate redis;
    @MockitoBean
    private JavaMailSender mailSender;

    @BeforeEach
    void resetTheSmsBudget() {
        redis.delete("ppt:sms-sends:global");
    }

    /** An address no other test uses (198.18.0.0/15 is reserved for testing). */
    private static String freshAddress() {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        return "198." + (18 + random.nextInt(2)) + "." + random.nextInt(256) + "." + (1 + random.nextInt(254));
    }

    private static String uniqueEmail() {
        return "limits-" + UUID.randomUUID() + "@mail.com";
    }

    private static String uniquePhone() {
        return "+4915" + String.valueOf(System.nanoTime()).substring(4, 13);
    }

    private ResultActions request(String channel, String identifier, String remote, String... forwardedFor)
            throws Exception {
        var builder = post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                .content("{\"channel\":\"%s\",\"identifier\":\"%s\"}".formatted(channel, identifier))
                .with(r -> {
                    r.setRemoteAddr(remote);
                    return r;
                });
        for (String hop : forwardedFor) {
            builder.header("X-Forwarded-For", hop);
        }
        return mvc.perform(builder);
    }

    @Test
    void oneAddressCantCycleThroughIdentifiers() throws Exception {
        String client = freshAddress();
        for (int i = 0; i < 3; i++) {
            request("EMAIL", uniqueEmail(), client).andExpect(status().isAccepted());
        }

        request("EMAIL", uniqueEmail(), client)
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(header().string("Retry-After", matchesPattern("[1-9]\\d*")));
        // Someone else is not affected.
        request("EMAIL", uniqueEmail(), freshAddress()).andExpect(status().isAccepted());
    }

    @Test
    void behindTheTrustedProxyTheForwardedAddressCounts() throws Exception {
        String client = freshAddress();
        for (int i = 0; i < 3; i++) {
            // A different made-up address each time in front of the real one: only the proxy's entry is believed.
            request("EMAIL", uniqueEmail(), "10.1.2.3", freshAddress() + ", " + client).andExpect(status().isAccepted());
        }

        request("EMAIL", uniqueEmail(), "10.1.2.3", freshAddress() + ", " + client)
                .andExpect(status().isTooManyRequests());
        // Another client behind the same proxy still gets codes.
        request("EMAIL", uniqueEmail(), "10.1.2.3", freshAddress()).andExpect(status().isAccepted());
    }

    @Test
    void anUntrustedSenderCantChooseItsAddress() throws Exception {
        String client = freshAddress();
        for (int i = 0; i < 3; i++) {
            request("EMAIL", uniqueEmail(), client, freshAddress()).andExpect(status().isAccepted());
        }

        request("EMAIL", uniqueEmail(), client, freshAddress()).andExpect(status().isTooManyRequests());
    }

    @Test
    void pastTheHourlyBudgetSmsPausesButEmailWorks() throws Exception {
        request("SMS", uniquePhone(), freshAddress()).andExpect(status().isAccepted());
        request("SMS", uniquePhone(), freshAddress()).andExpect(status().isAccepted());

        request("SMS", uniquePhone(), freshAddress())
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.code").value("SMS_UNAVAILABLE"))
                .andExpect(header().string("Retry-After", matchesPattern("[1-9]\\d*")));
        request("EMAIL", uniqueEmail(), freshAddress()).andExpect(status().isAccepted());
    }
}
