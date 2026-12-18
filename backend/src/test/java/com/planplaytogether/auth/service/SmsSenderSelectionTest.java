package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;
import org.springframework.mail.javamail.JavaMailSender;

/** {@code ppt.sms.provider} picks exactly one {@link SmsSender}; an unusable choice stops the start, saying why. */
class SmsSenderSelectionTest {

    @Configuration
    @EnableConfigurationProperties({SmsProperties.class, TwilioProperties.class})
    @Import({TwilioSmsSender.class, UnavailableSmsSender.class, MailCaptureSmsSender.class})
    static class Senders {
    }

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withUserConfiguration(Senders.class)
            .withBean(JavaMailSender.class, () -> mock(JavaMailSender.class))
            .withBean(OtpProperties.class, () -> new OtpProperties(Duration.ofMinutes(10), 5, 3, Duration.ofMinutes(15),
                    20, Duration.ofHours(1), 30, Duration.ofHours(1), "https://ppt.app/auth/verify", "noreply@ppt.app"))
            .withPropertyValues("ppt.sms.max-sends-per-hour=100");   // the base config's default

    @Test
    void none() {   // application.yml's default (SMS_PROVIDER unset)
        runner.withPropertyValues("ppt.sms.provider=none")
                .run(context -> assertThat(context).getBean(SmsSender.class).isInstanceOf(UnavailableSmsSender.class));
    }

    @Test
    void twilioWhenConfigured() {
        runner.withPropertyValues("ppt.sms.provider=twilio", "ppt.sms.twilio.base-url=https://api.twilio.com",
                        "ppt.sms.twilio.account-sid=AC1", "ppt.sms.twilio.auth-token=t",
                        "ppt.sms.twilio.from=+15005550006", "ppt.sms.twilio.timeout=5s")
                .run(context -> assertThat(context).getBean(SmsSender.class).isInstanceOf(TwilioSmsSender.class));
    }

    @Test
    void twilioWithoutCredentialsDoesNotStart() {
        runner.withPropertyValues("ppt.sms.provider=twilio", "ppt.sms.twilio.base-url=https://api.twilio.com",
                        "ppt.sms.twilio.timeout=5s")
                .run(context -> assertThat(context).hasFailed()
                        .getFailure().rootCause().hasMessageContaining("TWILIO_ACCOUNT_SID"));
    }

    @Test
    void mailCaptureOnlyInDevAndTest() {
        runner.withPropertyValues("ppt.sms.provider=mail-capture", "spring.profiles.active=test")
                .run(context -> assertThat(context).getBean(SmsSender.class)
                        .isInstanceOf(MailCaptureSmsSender.class));
        runner.withPropertyValues("ppt.sms.provider=mail-capture")
                .run(context -> assertThat(context).hasFailed()
                        .getFailure().rootCause().hasMessageContaining("dev and test profiles only"));
    }

    @Test
    void aTypoOrAnEmptyValueDoesNotStartAndNamesTheSetting() {
        runner.withPropertyValues("ppt.sms.provider=twillio")
                .run(context -> assertThat(context).hasFailed()
                        .getFailure().hasStackTraceContaining("ppt.sms.provider"));
        runner.withPropertyValues("ppt.sms.provider=")
                .run(context -> assertThat(context).hasFailed()
                        .getFailure().hasStackTraceContaining("ppt.sms.provider"));
    }
}
