package com.planplaytogether;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.scheduling.annotation.EnableAsync;
import org.springframework.scheduling.annotation.EnableScheduling;

/**
 * Entry point. Each direct sub-package (auth, user, plan, itinerary, chat, expense, media, fx,
 * notification) is a Spring Modulith application module; {@code common} is shared infrastructure.
 */
@SpringBootApplication
@ConfigurationPropertiesScan
@EnableAsync   // @ApplicationModuleListener runs after commit on its own (virtual) thread
@EnableScheduling
public class PlanPlayTogetherApplication {

    public static void main(String[] args) {
        SpringApplication.run(PlanPlayTogetherApplication.class, args);
    }
}
