package com.planplaytogether.common.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import org.junit.jupiter.api.Test;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;

/**
 * Swagger UI and the OpenAPI JSON must be off unless the dev or test profile switches them on, so a prod/staging
 * deploy (base config only) never exposes them.
 */
class ApiDocsProfilesTest {

    @Test
    void baseConfigurationDisablesApiDocs() throws IOException {
        PropertySource<?> base = load("application.yml");
        assertThat(base.getProperty("springdoc.api-docs.enabled")).isEqualTo(false);
        assertThat(base.getProperty("springdoc.swagger-ui.enabled")).isEqualTo(false);
    }

    @Test
    void devProfileEnablesApiDocs() throws IOException {
        PropertySource<?> dev = load("application-dev.yml");
        assertThat(dev.getProperty("springdoc.api-docs.enabled")).isEqualTo(true);
        assertThat(dev.getProperty("springdoc.swagger-ui.enabled")).isEqualTo(true);
    }

    private static PropertySource<?> load(String file) throws IOException {
        return new YamlPropertySourceLoader().load(file, new ClassPathResource(file)).getFirst();
    }
}
