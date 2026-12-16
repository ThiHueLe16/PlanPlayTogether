package com.planplaytogether.auth.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.TestcontainersConfiguration;
import com.planplaytogether.auth.service.SmsDeliveryException;
import com.planplaytogether.auth.service.SmsRecipientRejectedException;
import com.planplaytogether.auth.service.SmsSender;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/** How {@code POST /auth/otp/request} answers when SMS cannot be sent (contract §3). */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
class SmsDeliveryFailureIT {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JdbcTemplate jdbc;

    @MockitoBean
    private SmsSender sms;

    @Test
    void noProviderRefusesTheSmsChannel() throws Exception {
        when(sms.available()).thenReturn(false);
        requestSms().andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value("channel"));
    }

    @Test
    void aRefusedNumberIsAnIdentifierError() throws Exception {
        when(sms.available()).thenReturn(true);
        doThrow(new SmsRecipientRejectedException("code 21614")).when(sms).send(anyString(), anyString());
        requestSms().andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value("identifier"));
    }

    @Test
    void aFailingProviderIsServiceUnavailable() throws Exception {
        when(sms.available()).thenReturn(true);
        doThrow(new SmsDeliveryException("Twilio answered 500")).when(sms).send(anyString(), anyString());
        requestSms(phone()).andExpect(status().isServiceUnavailable())
                .andExpect(header().string("Retry-After", "30"))
                .andExpect(jsonPath("$.code").value("SMS_UNAVAILABLE"))
                .andExpect(jsonPath("$.message").value("We couldn't send the SMS right now. Try again in a moment or use email."));
    }

    @Test
    void aFailedSendKeepsThePreviousCodeAndItsOwnCodeNeverWorks() throws Exception {
        when(sms.available()).thenReturn(true);
        String phone = phone();
        String first = JsonPath.read(requestSms(phone).andExpect(status().isAccepted())
                .andReturn().getResponse().getContentAsString(), "$.challengeId");
        String firstCode = lastCode();

        doThrow(new SmsDeliveryException("Twilio answered 500")).when(sms).send(anyString(), anyString());
        requestSms(phone).andExpect(status().isServiceUnavailable());
        String unsentCode = lastCode();
        UUID unsent = jdbc.queryForObject("SELECT id FROM otp_challenges WHERE identifier = ? ORDER BY created_at DESC "
                + "LIMIT 1", UUID.class, phone);
        verify(unsent.toString(), unsentCode).andExpect(status().isGone());   // its code never went out

        verify(first, firstCode).andExpect(status().isOk());                  // the previous code still works
        requestSms(phone).andExpect(status().isServiceUnavailable());         // 3rd send of the window
        requestSms(phone).andExpect(status().isTooManyRequests());            // failed sends count too
    }

    private ResultActions requestSms(String phone) throws Exception {
        return mvc.perform(post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                .content("{\"channel\":\"SMS\",\"identifier\":\"" + phone + "\"}"));
    }

    private ResultActions requestSms() throws Exception {
        return requestSms(phone());
    }

    private ResultActions verify(String challengeId, String code) throws Exception {
        return mvc.perform(post("/api/v1/auth/otp/verify").contentType(MediaType.APPLICATION_JSON)
                .content("{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\"}"));
    }

    /** The code in the text of the latest {@code send} call (also when that call threw). */
    private String lastCode() {
        ArgumentCaptor<String> text = ArgumentCaptor.forClass(String.class);
        Mockito.verify(sms, atLeastOnce()).send(anyString(), text.capture());
        Matcher code = Pattern.compile("code is (\\d{6})").matcher(text.getValue());
        assertThat(code.find()).isTrue();
        return code.group(1);
    }

    private static String phone() {
        return "+4915" + (100_000_000L + ThreadLocalRandom.current().nextLong(899_999_999L));
    }
}
