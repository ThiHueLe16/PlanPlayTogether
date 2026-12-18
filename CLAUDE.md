# PlanPlayTogether

iOS app + Spring Boot backend for friends to plan outings together: plans & invite links, group chat,
day-by-day itinerary (events, links, photos), and expenses with strict pairwise "who owes whom" and
proof-of-payment settlements.

## Repo map
- `backend/` — Java 21 (Gradle toolchain, auto-downloaded), Spring Boot 4.2, Spring Modulith 2.2, Gradle 9 Kotlin DSL. Package root `com.planplaytogether`; one package per module with a `package-info.java`. Flyway migrations in `backend/src/main/resources/db/migration/`.
- `ios/` — Swift 6, SwiftUI, iOS 17+, `@Observable`, `NavigationStack`, async/await. `PlanPlayTogether.xcodeproj` uses **synchronized folders**: files added under `ios/PlanPlayTogether/` or `ios/PlanPlayTogetherTests/` are picked up automatically — don't edit `project.pbxproj` to add files. Environment URLs live in `ios/Config/*.xcconfig` → Info.plist → `AppConfig`. Debug uses `Config/Info-Debug.plist` (adds the dev-only `ppt://` scheme), Release uses `Config/Info.plist` (no custom scheme; keep the two in sync).
- `docs/api-contract.md` — **source of truth** for REST + STOMP contracts and error codes. Update it in the same change as any API change; iOS and backend must match it.
- `docker-compose.yml` — postgres 16, redis 7, Garage (S3-compatible, single-node; config in `infra/garage/`), mailpit. Docker runtime: OrbStack.

## Commands
- Infra: `docker compose up -d` (mailpit UI: http://localhost:8025, Garage S3 API: http://localhost:3900, Garage admin UI: http://localhost:3903)
- Backend run: `cd backend && ./gradlew bootRun` — uses the `dev` profile (`application-dev.yml`). The base `application.yml` has no secret defaults; other environments must set `DB_URL`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `REDIS_HOST`, `MAIL_HOST`, `JWT_SECRET`, `PUBLIC_BASE_URL`, `S3_*`; SMS sign-in needs `SMS_PROVIDER=twilio` + `TWILIO_*` (Swagger: http://localhost:8080/swagger-ui)
- Backend unit tests: `./gradlew test` · integration (Docker needed): `./gradlew integrationTest` · all: `./gradlew check`
- Single test: `./gradlew test --tests "*SplitCalculatorTest"`
- iOS tests: `cd ios && xcodebuild test -project PlanPlayTogether.xcodeproj -scheme PlanPlayTogether -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -quiet` (includes the UI tests in `PlanPlayTogetherUITests`, which run the app on sample data via the DEBUG-only `-sample-data` launch argument; add `-skip-testing:PlanPlayTogetherUITests` for unit tests only)

## Non-negotiable rules
1. **One responsibility per file.** One public class/record/enum/interface (Java) or one primary type/View (Swift) per file. No controllers with business logic, no entities as DTOs, no `Utils`/`Helpers`/`Manager` dumping grounds, no multi-screen SwiftUI files.
2. **Module boundaries.**
   - Backend modules: `auth, user, plan, itinerary, chat, expense, media, fx, notification` + `common`. Each has `api/`, `api/dto/`, `domain/`, `repository/`, `service/`.
   - A module never imports another module's `domain/` or `repository/`. Cross-module = exported service interface (e.g. `PlanMembershipQuery`, `ExpenseBalanceQuery`) or a domain event (`ExpenseLoggedEvent` → chat writes a SYSTEM message). `ApplicationModulesTest` must stay green.
   - Spring Modulith only exposes a module's **root package**: put exported interfaces, their result records and the module's domain events directly in `com.planplaytogether.<module>` (e.g. `plan/PlanMembershipQuery.java`); implement them in `service/`. Everything in sub-packages is internal.
   - iOS: `Features/<X>/{Models,Services,ViewModels,Views}`; features depend only on `Core/*`, never on another feature's internals. View → ViewModel → Repository **protocol** (injected via `DependencyContainer`).
3. **Money.** Integer minor units only (`long` in Java, `Int64` in Swift) + ISO-4217 code. Never `double`/`float`/`Double` for money or rates — use `BigDecimal` / `Decimal`; send rates over JSON as decimal **strings**. Respect currency exponents (JPY 0, EUR 2, KWD 3) via `CurrencyMinorUnits` — a fixed allowlist (never the JDK table); adding a currency is fine, changing an exponent never is.
4. **FX snapshot.** An expense stores original amount + currency, `fx_rate` (NUMERIC(18,8)), `fx_rate_source` (NONE/SUGGESTED/MANUAL), `fx_rate_as_of`, and converted `amount_minor` in plan currency. Convert once at save/edit with HALF_EVEN. Balances read only stored converted amounts — never live rates. The user can always override the suggested rate.
5. **Splits & balances.** Only selected participants get a split row (non-participants owe nothing; event attendees pre-select). Splits sum exactly to the total; remainder cents go deterministically (EQUAL: first N by userId; SHARES: largest remainder, ties by userId) — "by userId" is always `UserIdOrder.CANONICAL` (lower-case UUID string order), never `UUID.compareTo`. Balances are **strict pairwise** (no rerouting via third parties); only CONFIRMED settlements reduce a pair.
6. **Settlements.** `PENDING_CONFIRMATION → CONFIRMED | REJECTED | CANCELLED`. Debtor creates/cancels (proof screenshot required), creditor confirms/rejects. Amount ≤ open pairwise balance.
7. **Resilience.** Schema changes only via a **new** Flyway migration (never edit an applied one). The schema enforces plan currency, membership and one-pending-settlement-per-pair with FKs/unique indexes — map those violations to the contract's error codes, don't bypass them. `@Version` on plans, itinerary_events, expenses, settlements → 409 `VERSION_CONFLICT`. `Idempotency-Key` header on plan create, expense create and settlement create/confirm/reject. Cursor pagination on lists and chat.
8. **Deletion & membership.** Soft delete (`deleted_at`) for plans, events, expenses; plans restorable for 30 days, then purged by `PlanPurgeJob` (which first queues the plan's S3 objects for deletion via `MediaLibrary.releasePlanMedia` — `media_objects.plan_id` → `media_deletions` outbox — then runs `SET CONSTRAINTS ALL DEFERRED` + `DELETE FROM plans` in one transaction — the membership, currency and media FKs are deferrable for exactly this; purged plans leave a `plan_tombstones` row for `410 PLAN_PURGED`). `plan_members` rows are never deleted (status ACTIVE/LEFT/REMOVED). Leaving requires a zero balance with everyone; the owner transfers ownership first. Every destructive UI action uses a confirmation dialog stating the impact; plan delete requires typing the plan name.
9. **Security.** Every plan-scoped endpoint and STOMP subscription checks membership via `PlanAccessGuard`. OTPs and tokens stored hashed. Tokens on iOS only in Keychain. Never log OTPs, tokens or proof URLs.
10. **API layer.** Request DTOs validated with Bean Validation; responses are records; all errors use the envelope `{code, message, details, traceId}` with codes from `docs/api-contract.md`.
11. **Database efficiency.** Read endpoints use DTO projections, not entities; no N+1 (batch fetch / single aggregate queries); keyset pagination; partial indexes `WHERE deleted_at IS NULL`; Hibernate `ddl-auto: validate`, `open-in-view: false`. Balances come from one SQL aggregate per plan, not from loading expenses.
12. **iOS UI.** ViewModels are `@MainActor @Observable`; every async screen shows loading / empty / error-with-retry via `AsyncStateView`; no networking in Views; money via `MoneyFormatter`/`MoneyText`; colors: owed-to-me green, I-owe red, settled grey. Every View has a `#Preview` with fixture data. Swift 6 strict concurrency, warnings = errors.

## Financial core (Phase 2, pure Java — no Spring, no DB)
- `common/money/`: `Money`, `CurrencyMinorUnits`, `FxRate` (+`FxRateSource`), `FxSnapshot`, `FxConverter`; `common/error/`: `ErrorCode` (mirrors contract §11), `DomainException`.
- `expense/domain/`: `SplitCalculator`, `PairwiseBalanceCalculator` → `PairwiseBalances` (`viewFor`, `debtOf`, `hasOpenBalance`), `SettlementStateMachine`, `SettlementCreationPolicy`, `UserIdOrder`.
- Phase 3 services feed these from SQL aggregates and map `DomainException` to the error envelope; don't re-implement the math elsewhere.

## Phase 3 progress (branch `phase-3-auth-and-api`)
Details and the full deferred list: `docs/implementation-plan.md` → "Phase 3 status".
- **Done:**
  - auth (OTP/magic link, rotating refresh tokens, error envelope; SMS via Twilio with `ppt.sms.provider`)
  - users (`PATCH /users/me`, handle availability, avatars)
  - plans, members, invites, plan covers (`coverMediaId` / `coverUrl`)
  - plan deletion, restore and `PlanPurgeJob`
  - itinerary (events, attendees, event photos)
  - expenses and balances
  - `Idempotency-Key` handling (`common/idempotency`)
  - media/S3 slice (uploads, `complete`, `MediaLibrary`, `media_deletions` outbox and `MediaCleanupJob`, receipts)
  - settlements (create, list, confirm, reject, cancel; `SettlementChangedEvent`)
  - fx `GET /fx/suggested-rate` (Frankfurter/ECB, Redis cache)
  - chat REST + STOMP (`/ws`, simple broker; SYSTEM messages and activity signals from domain events of every module, incl. expense/event edits and deletes; read markers in `chat_read_states`)
  - `GET /users/{userId}` (plan module `PeopleController`; only people sharing an active plan, else 404)
  - hardening: `/actuator/modulith` dev-only, invite guessing limit (`InviteLookupLimiter`), `AuthCleanupJob` (OTP/refresh-token purge)
- **Cross-module patterns in use:**
  - Content writes start with `PlanAccessGuard.lockForContentChange`; lock order is plan → event → expense/settlement.
  - Media is a bottom module: other modules call the exported `MediaLibrary` (attach every reference **before** changing the owning entity — `attach` flushes, so a later change would bump `version` twice; release after flushing).
  - Domain events (module root package) are handled with `@ApplicationModuleListener` (async after commit, `@EnableAsync`); chat turns them into SYSTEM messages and STOMP activity signals.
  - Extension points the lower module declares (`PlanBalances`, `PlanContentCounter`, `EventExpenseLinks`, `EventExpenseTotals`) are implemented by the higher module.
- **Next:**
  - Polish: per-IP rate limits (per-IP or a global SMS cap is a prod blocker for Twilio: SMS pumping), session lifetime cap, thumbnails, the `upload/` bucket lifecycle rule.

## Testing expectations
- Any change to money/FX/split/balance/settlement logic ships with unit tests covering remainders, currency exponents, non-participants and invalid input.
- New endpoints get a Testcontainers integration test (`@Tag("integration")`) incl. a non-member 403 case.
- New ViewModels get tests with a mock repository.

## Workflow
- Before larger edits, use the `researcher` agent to map affected files; after edits, run `test-runner` and then `code-reviewer`.
- Keep changes scoped; update `docs/api-contract.md` with any contract change.
- Naming: Java `XxxController`, `XxxService`, `XxxRepository`, `XxxRequest`/`XxxResponse`; Swift `XxxView`, `XxxSheet`, `XxxViewModel`, `XxxRepository` (protocol) + `LiveXxxRepository`.
