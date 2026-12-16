package com.planplaytogether;

import java.time.Duration;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.springframework.test.context.DynamicPropertyRegistrar;
import org.testcontainers.containers.GenericContainer;
import org.testcontainers.containers.wait.strategy.Wait;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;
import org.testcontainers.utility.MountableFile;

/** Containers matching docker-compose.yml versions, wired into Spring via @ServiceConnection or properties. */
@TestConfiguration(proxyBeanMethods = false)
public class TestcontainersConfiguration {

    /** Test-only Garage credentials (key id: "GK" + 24 hex digits, secret: 64 hex digits). */
    static final String S3_BUCKET = "ppt-test";
    static final String S3_ACCESS_KEY = "GK000000000000000000000001";
    static final String S3_SECRET_KEY = "0000000000000000000000000000000000000000000000000000000000000001";

    @Bean
    @ServiceConnection
    PostgreSQLContainer postgresContainer() {
        return new PostgreSQLContainer(DockerImageName.parse("postgres:16-alpine"));
    }

    @Bean
    @ServiceConnection(name = "redis")
    GenericContainer<?> redisContainer() {
        return new GenericContainer<>(DockerImageName.parse("redis:7-alpine")).withExposedPorts(6379);
    }

    /** Garage single-node with a default bucket and key, configured like docker-compose.yml. */
    @Bean
    GenericContainer<?> garageContainer() {
        return new GenericContainer<>(DockerImageName.parse("dxflrs/garage:v2.6.0"))
                .withCommand("/garage", "server", "--single-node", "--default-bucket")
                .withEnv("GARAGE_RPC_SECRET", "0000000000000000000000000000000000000000000000000000000000000002")
                .withEnv("GARAGE_ADMIN_TOKEN", "test-admin-token")
                .withEnv("GARAGE_DEFAULT_BUCKET", S3_BUCKET)
                .withEnv("GARAGE_DEFAULT_ACCESS_KEY", S3_ACCESS_KEY)
                .withEnv("GARAGE_DEFAULT_SECRET_KEY", S3_SECRET_KEY)
                .withCopyFileToContainer(MountableFile.forHostPath("../infra/garage/garage.toml"), "/etc/garage.toml")
                .withExposedPorts(3900)
                .waitingFor(Wait.forHttp("/").forPort(3900).forStatusCodeMatching(status -> status < 500)
                        .withStartupTimeout(Duration.ofSeconds(60)));
    }

    @Bean
    DynamicPropertyRegistrar garageProperties(GenericContainer<?> garageContainer) {
        return registry -> {
            registry.add("ppt.s3.endpoint",
                    () -> "http://" + garageContainer.getHost() + ":" + garageContainer.getMappedPort(3900));
            registry.add("ppt.s3.region", () -> "garage");
            registry.add("ppt.s3.bucket", () -> S3_BUCKET);
            registry.add("ppt.s3.access-key", () -> S3_ACCESS_KEY);
            registry.add("ppt.s3.secret-key", () -> S3_SECRET_KEY);
        };
    }
}
