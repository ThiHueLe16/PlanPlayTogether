package com.planplaytogether.plan.service;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashSet;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class JoinCodeGeneratorTest {

    private final JoinCodeGenerator generator = new JoinCodeGenerator();

    @Test
    void generatedCodesMatchTheSchemaCheck() {
        Set<String> codes = new HashSet<>();
        for (int i = 0; i < 1000; i++) {
            String code = generator.next();
            assertThat(code).matches("[A-HJ-NP-Z2-9]{8}");
            codes.add(code);
        }
        assertThat(codes).hasSizeGreaterThan(990);
    }

    @Test
    void everyAlphabetSymbolIsAllowedByTheSchemaCheck() {
        assertThat(JoinCodeGenerator.ALPHABET).hasSize(32).matches("[A-HJ-NP-Z2-9]+").doesNotContain("0", "O", "1", "I");
    }

    @Test
    void joinCodesAreRecognizedCaseInsensitivelyAndTrimmed() {
        assertThat(generator.asJoinCode("K7Q2M9XD")).isEqualTo("K7Q2M9XD");
        assertThat(generator.asJoinCode("k7q2m9xd")).isEqualTo("K7Q2M9XD");
        assertThat(generator.asJoinCode("  K7Q2M9XD \n")).isEqualTo("K7Q2M9XD");
    }

    @ParameterizedTest
    @ValueSource(strings = {"K7Q2M9X", "K7Q2M9XDA", "K7Q2M9X0", "K7Q2M9XO", "K7Q2M9X1", "K7Q2M9XI", "K7Q2-M9X",
            "Zm9vYmFyYmF6cXV4LXRva2Vu"})
    void anythingElseIsTreatedAsAUrlToken(String value) {
        assertThat(generator.asJoinCode(value)).isNull();
    }
}
