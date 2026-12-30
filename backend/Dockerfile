# Production image of the backend (Render, or any Docker host). Build context: this folder (backend/).
#   docker build -t ppt-backend backend
# Configuration comes only from environment variables (see application.yml); the "dev" profile is never active here.

# --- 1. Build the Spring Boot jar ------------------------------------------------------------------------------------
FROM eclipse-temurin:21-jdk AS build
WORKDIR /workspace

# Gradle wrapper and build scripts first: the dependency download stays cached until they change.
COPY gradlew settings.gradle.kts build.gradle.kts ./
COPY gradle gradle
RUN chmod +x gradlew && ./gradlew --no-daemon dependencies > /dev/null

COPY src src
# Tests run before deploying (./gradlew check, needs Docker for Testcontainers), not inside the image build.
RUN ./gradlew --no-daemon bootJar \
    && find build/libs -name '*.jar' ! -name '*-plain.jar' -exec cp {} /workspace/app.jar \;

# --- 2. Run it on a JRE only -----------------------------------------------------------------------------------------
FROM eclipse-temurin:21-jre
WORKDIR /app
RUN groupadd --system app && useradd --system --gid app --no-create-home app
COPY --from=build /workspace/app.jar app.jar
USER app

# server.port = ${PORT:8080} (application.yml): Render sets PORT itself; elsewhere 8080.
ENV PORT=8080
EXPOSE 8080
# Small instances (Render free: 512 MB, 0.1 CPU): heap at 55 % of the container's memory (the rest is metaspace, code
# cache, threads and buffers), a GC with little overhead, quick JIT only. Override with JAVA_TOOL_OPTIONS on a
# bigger instance.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=55 -XX:+UseSerialGC -XX:TieredStopAtLevel=1 -XX:ReservedCodeCacheSize=64m"
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
