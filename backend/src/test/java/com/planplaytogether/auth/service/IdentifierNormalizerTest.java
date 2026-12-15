package com.planplaytogether.auth.service;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;

class IdentifierNormalizerTest {

    private final IdentifierNormalizer normalizer = new IdentifierNormalizer();

    @ParameterizedTest
    @CsvSource({
            "anna@mail.com,           anna@mail.com",
            "'  Anna.Schmidt@Mail.COM ', anna.schmidt@mail.com",
            "a+tag@sub.example.org,   a+tag@sub.example.org",
            "first_last%x@xn--mnchen-3ya.de, first_last%x@xn--mnchen-3ya.de"
    })
    void emailsAreTrimmedAndLowerCased(String raw, String expected) {
        assertThat(normalizer.normalize(OtpChannel.EMAIL, raw)).isEqualTo(expected);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   ", "anna", "anna@", "@mail.com", "anna@mail", "anna@@mail.com", "an na@mail.com",
            "anna@mail.c", "x1,victim@mail.com", "a;b@mail.com", "\"a b\"@mail.com", "<anna@mail.com>",
            "anna(c)@mail.com", ".anna@mail.com", "anna.@mail.com", "an..na@mail.com", "anna@-mail.com",
            "anna@mail..com", "anna@mail.com,other@mail.com", "änna@mail.com"})
    void invalidEmailsFailOnIdentifierField(String raw) {
        assertDomainError(() -> normalizer.normalize(OtpChannel.EMAIL, raw), ErrorCode.VALIDATION_FAILED)
                .satisfies(e -> assertThat(((DomainException) e).details().get("fieldErrors"))
                        .asInstanceOf(org.assertj.core.api.InstanceOfAssertFactories.LIST)
                        .extracting(error -> ((FieldErrorDetail) error).field())
                        .isEqualTo(List.of("identifier")));
    }

    @ParameterizedTest
    @CsvSource({
            "+4915112345678,         +4915112345678",
            "'+49 151 1234-5678',    +4915112345678",
            "'+1 (415) 555.0100',    +14155550100"
    })
    void phonesAreReducedToE164(String raw, String expected) {
        assertThat(normalizer.normalize(OtpChannel.SMS, raw)).isEqualTo(expected);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "015112345678", "+0151123456", "+49", "+49151123456789012", "+49abc12345678",
            "anna@mail.com"})
    void invalidPhonesAreRejected(String raw) {
        assertDomainError(() -> normalizer.normalize(OtpChannel.SMS, raw), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void tooLongEmailsAreRejected() {
        String raw = "a".repeat(64) + "@" + "b".repeat(190) + ".com";
        assertDomainError(() -> normalizer.normalize(OtpChannel.EMAIL, raw), ErrorCode.VALIDATION_FAILED);
    }
}
