---
name: new-backend-module
description: Scaffold or extend a PlanPlayTogether backend feature (Spring Boot module under backend/src/main/java/com/planplaytogether/<module>) with the required package layout, one-class-per-file structure, Flyway migration, API contract update and tests. Use when adding a new endpoint, entity or whole module to the backend.
---

# Adding backend functionality

Follow CLAUDE.md. Work through these steps in order and do not skip the contract or tests.

## 1. Contract first
- Add/adjust the endpoint, request/response shapes and error codes in `docs/api-contract.md`.
- Reuse shared shapes (`Money`, `UserSummary`, `FxSnapshot`, error envelope, cursor page).

## 2. Package layout (one public type per file)
```
com/planplaytogether/<module>/
├── package-info.java                 # @ApplicationModule(displayName = "...") — exists already for known modules
├── api/<Thing>Controller.java        # HTTP only: validate, call service, map to DTO
├── api/dto/<Action><Thing>Request.java   # record + Bean Validation
├── api/dto/<Thing>Response.java          # record
├── api/<Thing>ResponseMapper.java        # entity/result → response DTO
├── domain/<Thing>.java               # JPA entity (@Version if user-editable, soft delete via deletedAt)
├── domain/<Thing>Status.java         # enums in their own files
├── repository/<Thing>Repository.java # Spring Data; read endpoints use projections/records, not entities
├── service/<Thing>Service.java       # business rules, @Transactional boundaries
└── <Exported>Query.java              # optional: interface other modules may call. MUST be in the module ROOT
                                      # package (Modulith exposes only that); implement it in service/
```
- Other modules may use only the module's top-level public types (exported interfaces, events). Never import another module's `domain`, `repository` or `service`.
- Cross-module side effects → publish a domain event record (`common/events` or the module's top-level package) and handle it with `@ApplicationModuleListener` in the consuming module.
- Plan-scoped endpoints: check membership through `PlanAccessGuard` / `PlanMembershipQuery`.
- Money: `long` minor units + currency; rates `BigDecimal`; never `double`.

## 3. Database
- New file `backend/src/main/resources/db/migration/V<next>__<what>.sql` (never edit an applied migration).
- Add FKs, CHECK constraints, and indexes for every new query path (partial `WHERE deleted_at IS NULL` where relevant).

## 4. Tests
- Unit tests for service rules (JUnit 5 + AssertJ; jqwik for math).
- Integration test `<Thing>ControllerIT` tagged `@Tag("integration")` using `TestcontainersConfiguration`: happy path, validation error, non-member → 403, version conflict → 409 where applicable.
- Run `./gradlew test` (must include `ApplicationModulesTest` and `ArchitectureRulesTest`) and `./gradlew integrationTest` when Docker is available.

## 5. Finish
- Use the `code-reviewer` agent on the change before reporting done.
