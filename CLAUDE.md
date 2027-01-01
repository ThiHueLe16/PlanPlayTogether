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
- Real iPhone (free Apple ID, same Wi-Fi as the Mac): the Debug app and the dev backend's S3 endpoint use the Mac's
  Bonjour name `this-macbook-pro.local` — **lower case**, since iOS lower-cases hosts and the presigned URL's
  signature covers the host (mixed case → 403, no photos). Garage's S3 port is published on the LAN for this. Renamed
  Mac → update `ios/Config/Debug.xcconfig` and `S3_ENDPOINT` in `application-dev.yml`.
- Backend run: `cd backend && ./gradlew bootRun` — uses the `dev` profile (`application-dev.yml`). The base `application.yml` has no secret defaults; other environments must set `DB_URL`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `REDIS_HOST`, `MAIL_HOST`, `JWT_SECRET`, `PUBLIC_BASE_URL`, `S3_*`; SMS sign-in needs `SMS_PROVIDER=twilio` + `TWILIO_*` (Swagger: http://localhost:8080/swagger-ui)
- Backend unit tests: `./gradlew test` · integration (Docker needed): `./gradlew integrationTest` · all: `./gradlew check`
- Single test: `./gradlew test --tests "*SplitCalculatorTest"`
- iOS tests: `cd ios && xcodebuild test -project PlanPlayTogether.xcodeproj -scheme PlanPlayTogether -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -quiet` (includes the UI tests in `PlanPlayTogetherUITests`, which run the app on sample data via the DEBUG-only `-sample-data` launch argument; add `-skip-testing:PlanPlayTogetherUITests` for unit tests only)

## Running the app (the user's guide — they are new to iOS/servers; explain plainly)
- **Since 2026-12-31 the server is on Render** (see "Hosting" below): the Debug app (simulator and iPhone) talks to
  `https://planplaytogether-api.onrender.com` and works anywhere, with the Mac switched off. Sign-in codes come by
  email from Brevo (may land in spam). The Render data (Neon) started empty; the old local data stays in Docker on the
  Mac and was not moved (the user chose to start fresh).
- **Local backend instead** (development): swap the two address lines in `ios/Config/Debug.xcconfig` (the Mac's lines
  are kept there as a comment), open **OrbStack**, then in Terminal
  `cd ~/SideProjectLearning/PlanPlayTogether && docker compose up -d && cd backend && ./gradlew bootRun`; wait for
  `Started PlanPlayTogetherApplication`, keep that window open (Ctrl+C stops it). Sign-in codes: Mailpit
  http://localhost:8025. Only one backend on port 8080: if Claude started one in its session (`bootRun` in the
  background), stop it before the user starts theirs.
- **Simulator:** Xcode → pick a simulator → ▶. Several simulators share the name "iPhone 18 Pro": use ids with
  `simctl` (`xcrun simctl list devices booted`), names break.
- **iPhone** (huệ's iPhone, iPhone 14 Pro Max, iOS 26): free Apple ID, Personal Team `V49WAW59VF` set in the app
  target with **Automatic** signing (Manual hides the team). Developer Mode is on; the device was trusted. Wi-Fi
  installs after "Connect via network" (Xcode → device menu → Manage Run Destinations…). A free-account install
  **expires after 7 days** → ▶ again. No push on the real phone until the paid account (step 4 below).
- **Push test without Apple:** `xcrun simctl push <simulator-id> com.planplaytogether.app ios/PushSamples/chat.apns`
  (also `expense`, `settlement`, `plan`; sample ids → "Plan not available" on a real account unless `planId` is edited).
  A change on one simulator does NOT show a banner on another until APNs (step 4).
- **App Store / TestFlight later** needs the $99/year Apple Developer account (also for APNs), and `Release.xcconfig`
  must then point at the Render URL too (it still has the placeholder `https://api.ppt.app`).

## Hosting (Render free + Neon + Backblaze B2 + Brevo, since 2026-12-31)
- **Where:** Render Web Service `planplaytogether-api` (Docker, Root Directory `backend`, branch **`main`** —
  merging into `main` deploys; feature branches don't touch the live server, region Frankfurt, Free: 512 MB / 0.1 CPU, auto-deploy on push) →
  `https://planplaytogether-api.onrender.com`. Health Check Path **`/actuator/health/liveness`** (Render's default
  `/healthz` answers 401 → the deploy "Timed Out"; plain `/actuator/health` also checks the mail server). Database:
  Neon (AWS Frankfurt), **direct** connection (no `-pooler`: the app sets a session `statement_timeout` and Flyway
  locks). Redis: Render Key Value (free, internal host `red-…`, may lose data on restart — only rate limits and the FX
  cache). Photos: Backblaze B2, private bucket, SSE-B2 encryption, lifecycle "keep only the last version". Email:
  Brevo SMTP **port 2525** (Render free blocks 465/587), sender = the user's Gmail (spam risk; an own domain fixes it).
  Keep-awake ping: cron-job.org → `/actuator/health/liveness` every 10 min (Render free sleeps after 15 min idle).
- **Settings live only in Render → Environment** (never in the repo; it is public): `SPRING_DATASOURCE_URL`
  (`jdbc:postgresql://<neon-host>/neondb?sslmode=require`), `SPRING_DATASOURCE_USERNAME`, `SPRING_DATASOURCE_PASSWORD`,
  `DB_POOL_MAX=5`, `REDIS_HOST`, `REDIS_PORT`, `MAIL_HOST`, `MAIL_PORT=2525`, `MAIL_USERNAME`, `MAIL_PASSWORD`,
  `MAIL_FROM`, `JWT_SECRET`, `PUBLIC_BASE_URL`, `MAGIC_LINK_BASE_URL=ppt://auth/verify`, `INVITE_BASE_URL=ppt://i`
  (**never** the `https://ppt.app` defaults: that domain belongs to someone else and would receive sign-in links),
  `TRUSTED_PROXIES=10.0.0.0/8` (a guess — Render doesn't document its proxy range), `S3_ENDPOINT`, `S3_REGION`,
  `S3_BUCKET`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `S3_PATH_STYLE=true`. `PORT` is set by Render.
- **Memory tuning for the 512 MB instance — all in `backend/Dockerfile`, no code:** the first version
  (`-XX:MaxRAMPercentage=55`) was killed by Render at 512 MB. Measured with native memory tracking under load: ~135 MB
  live heap, ~170 MB metaspace + symbols, ~25 MB code. Now: `JAVA_TOOL_OPTIONS="-Xmx192m -Xss512k -XX:+UseSerialGC
  -XX:TieredStopAtLevel=1 -XX:ReservedCodeCacheSize=48m -XX:MaxDirectMemorySize=32m"`, `MALLOC_ARENA_MAX=2`, and
  `SPRING_AUTOCONFIGURE_EXCLUDE` switching off Spring Modulith's runtime module model + `/actuator/modulith` (ArchUnit
  scans every class at startup, ~100 MB; domain events don't need it; `ApplicationModulesTest` still runs in the
  tests). That variable **replaces** `spring.autoconfigure.exclude` from `application.yml`, so its first entry repeats
  `UserDetailsServiceAutoConfiguration` — change both together. Result: ~366 MB peak under load (was 512 → killed).
- **When there is a bigger server, start here:** raise or remove the limits — either set `JAVA_TOOL_OPTIONS` in Render
  → Environment (it overrides the Dockerfile; no push needed), e.g. `-XX:MaxRAMPercentage=70 -XX:+UseG1GC` (≥ 1 GB)
  or `-Xmx512m`, or edit the `ENV` lines in `backend/Dockerfile`. With ≥ 1 GB: drop `-XX:TieredStopAtLevel=1` (full
  JIT = faster requests), use G1GC, `DB_POOL_MAX` 10–20, and the module model can come back (delete the
  `SPRING_AUTOCONFIGURE_EXCLUDE` line). A paid Render instance also stops the 15-min sleep (drop the ping) and allows
  SMTP 587. Measure before guessing: run the jar on `eclipse-temurin:21-jdk` with `-XX:NativeMemoryTracking=summary`,
  then `jcmd 1 VM.native_memory summary` and `jcmd 1 GC.heap_info` after `jcmd 1 GC.run`.
- Checked live by the user (2026-12-31): sign-in email via Brevo, plans, photo upload and delete via B2. After the
  memory fix the start takes ~90 s on Render.
- Known gaps: cold start ~1.5–2 min after a sleep or deploy (the app shows "Can't reach the server" → Try again);
  scheduled jobs only run while it is awake.

## Where things are (as of 2026-12-31)
- **GitHub:** public repo https://github.com/ThiHueLe16/PlanPlayTogether (remote `origin`, HTTPS, logged in with
  `gh` as ThiHueLe16). **`main` is current**: Phases 1–4 and every approved feature are merged into it; the older
  branches (`phase-*`, `feature/plan-expense-total`, `feature/plans-sort-filter`) are fully contained in `main`.
- Last features done (approved, merged): plan total spending / "who paid what"; plan list sort (Smart / oldest /
  newest) and status filters (All / Ongoing / Upcoming / Past); `README.md` with screenshots from sample data
  (`docs/screenshots/`); **solo mode** (iOS only, 2026-12-31): alone in a plan, no balance on the plan row/detail
  (`PlanSummary.showsBalance`), Expenses shows "Just you so far" instead of Balances (`ExpensesViewModel.isSolo` =
  `balances.me.members` empty), the form shows "Paid by you, all yours" instead of Paid by/Split
  (`ExpenseFormViewModel.isSolo`; not for EXACT splits). Sample data: "Sunday hike" (`p-hike`) is the solo plan, and
  `PreviewExpensesRepository` keeps added/edited/deleted expenses in memory (plans/events in sample data still don't).
  Sample data signs in as `PreviewCurrentUserProvider().id` = `u-anna` (not `ExpenseFixtures.anna`'s UUID).
- GitHub push protection once flagged the **fake** Twilio SID in `TwilioSmsSenderTest` (the user allowed it as
  "used in tests"). Never put a real secret in the repo — it is public.
- Hosting: Render free + Neon + Backblaze B2 + Brevo (see "Hosting"). Considered before: Oracle Cloud Always Free
  (more power, more setup) — the fallback if the free Render instance is too small or too slow.

## What's left (pick up here)
0. **Guest members — A (solo mode) and B (guests) done and merged; next C (claim), same workflow.**
   - **B as built (2027-01-01):** a guest = membership with `plan_members.added_by` set (plan module knows guests
     from its own table; `PlanMembershipQuery.isGuest`) + a `users` row `kind = 'GUEST'` (`UserSummary.isGuest`,
     sent only for guests). `GuestService`/`GuestController`; extension points `GuestExpenseUsage` (expense,
     `ExpenseGuestUsage`) and `GuestAttendance` (itinerary, drops "going" on removal); `GuestAddedEvent` (chat line
     "X added Y as a guest", refId = the adder, + push) and `GuestRenamedEvent` (signal only); removal publishes
     `MembershipEndedEvent(removed=true)`. Leave counts only members with accounts (owner + only guests → plan
     soft-deleted, user's choice); remove/transfer of a guest via the member endpoints → 400 field errors (not 422).
     Max 50 active guests. Plan purge deletes the plan's guest users (`UserAccounts.deleteOrphanGuests`). iOS: "Add
     guest" in plan settings **and** under the members list on the plan screen (`PlanDetailViewModel.addGuest`,
     shared `GuestNameSheet` + `GuestNameProblem`), "Guest" badge, swipe rename/remove (`canManage`: owner or
     `addedBy == me`, needs `PlanScreenRepositories.currentUser`), settle-up blocker. Known gaps: no
     `Idempotency-Key` on `POST /guests` (a retried timeout can add a duplicate); the removal chat line counts as
     unread for whoever removed; "Invite them to settle up" only becomes true with C; old app versions don't know
     guests.
   - **B, approved design:** a guest = `users` row with `kind = 'GUEST'` (no email/phone, can't sign in) + an ACTIVE
     `plan_members` row, so expense/split/balance/spending code stays unchanged. V14 (additive): `users.kind`
     (`REGULAR`|`GUEST`, default REGULAR), `users_has_identifier` check only for REGULAR, guests need a display name,
     `merged_into`. API (contract §6): `POST /plans/{id}/guests {displayName}` → 201 member;
     `PATCH`/`DELETE /plans/{id}/guests/{guestId}` (delete → `409 GUEST_IN_USE` if in any expense); `UserSummary`
     gets `"isGuest": true` only for guests; settling with a guest → `422 GUEST_CANNOT_SETTLE`; a guest as new owner →
     422. User module exports `UserAccounts.createGuest(name)`; plan module owns guest membership. Decisions: any
     member adds; only the guest's creator or the owner renames/removes; `memberCount` includes guests (solo only
     when truly alone); guests can be "going" to events; settle up with a guest disabled ("Anna hasn't joined yet.
     Invite her to settle up"); leaving while owing a guest is accepted as-is. iOS: members screen "Add guest"
     sheet, "Guest" badge, rename, remove with a confirmation stating the impact.
   - **C, claim:** `POST /plans/{id}/guests/{guestId}/claim {memberId}` by the owner or the guest's creator; one
     transaction: lock plan, re-point `expenses.paid_by` (cascades to `expense_splits.paid_by`),
     `expense_splits.user_id`, `event_attendees` via extension points the plan module declares (like
     `PlanBalances`); bump affected expense versions; guest membership → REMOVED + `merged_into`;
     `GuestClaimedEvent` → chat SYSTEM line. Block (return the conflicting expenses) if guest and member share an
     expense. Hide claimed guests from "former members". iOS: "This is…" → pick a member → confirm.
   - Tests: Testcontainers ITs incl. non-member 403, all split types, totals preserved on claim, stale-edit 409,
     permissions. After C: ask the user for the next feature.
1. Polish (backend): session lifetime cap, thumbnails, the `upload/` bucket lifecycle rule.
2. iOS follow-ups: chat image cache, unsent messages kept when the chat closes, link detection; the push gaps listed
   under step 3 below; Universal Links (`https://ppt.app/auth/verify`, needs a domain + Apple account).
3. **Waiting for the user:** APNs (step 4 below) — only when they say they have the Apple Developer account; a bigger
   server — only when they ask (start at "Hosting" → "When there is a bigger server").
4. Phase 5 (implementation plan): offline cache, accessibility, localization (EN/DE/VI), CI.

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
- "Who paid what": `expense/domain/SpendingCalculator` (fed by `SpendingRepository`, one aggregate, + `PairwiseBalances`,
  never re-computed) behind `GET /plans/{id}/spending` (contract §8 "Spending response"); per person
  `share = paidSoFar + stillToPay − toGetBack` (`paidSoFar` < 0 only if an expense was deleted/reduced after a
  confirmed payment). iOS: total row on `ExpensesView` → `PlanSpendingView`; red/green only in my own section.

## Plan list order
`GET /plans?sort=&status=&today=` (contract §6 "Plan list order"): without `sort`/`status` the old newest-joined
list (`PlanService.myPlans`) runs unchanged; with either, `PlanListService` → `PlanDateListRepository` (keyset on
`(group, key1, key2, id)`, cursor `PlanListCursor` bound to sort/status/today). iOS opens with SMART + the local day;
`PlanListOrder` mirrors the server's keys for inserting a new plan; `PlanListControls` = chips + sort menu; the
app-icon badge updates only from the unfiltered list.

## Phase 3 progress (merged into `main`)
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
  - Polish. Done: OTP limits per address and per IP (`OtpIpRateLimiter`) and a global SMS budget (`SmsBudget`), on
    `common/ratelimit` and `common/web/ClientIpResolver` (forwarded headers only from `ppt.http.trusted-proxies`).
    Left: session lifetime cap, thumbnails, the `upload/` bucket lifecycle rule.

## Activity & notifications (merged into `main`; steps 1–3 done, step 4 waits for the Apple account)
Goal: show *where* the news is inside a plan, and push notifications that respect the iOS permission.
Decisions: chat badge counts people's messages only; itinerary/expense activity gets its own badges; the plan-list
badge is the sum. Notification text shows the content ("Anna: See you at 8!") — iOS's own "Show Previews" setting
hides it when the user wants. Never notify a user about their own action; never put OTPs, tokens or proof URLs in a push.
1. **Per-section unread — done (reviewed).** Backend: chat writes `plan_activity` (V12; every itinerary/expense
   change incl. edits and photos, from `ChatEventListener` via `PlanActivityRecorder`) and `plan_section_reads` (seen
   markers); `PlanUnreadRepository` = one SQL for `unread {chat, itinerary, expenses}` (chat: TEXT/IMAGE only;
   sections: distinct entities changed by others); exported `plan/PlanUnread`; `PUT /plans/{id}/seen/{section}`
   (`PlanSeenController`); plan detail now gets the join time (its count used to be always 0); activity signals go
   out after commit; chat also counts others' join/leave lines; `PlanActivityCleanupJob` drops rows after 90 days
   (`ppt.chat.activity-retention`). Known gaps: an event replayed after a restart can show once more as new; a
   change committed in the same instant as a seen marker can lose its badge. iOS: `PlanUnread`, `PlanSeenSection`, badges on the plan rows, `SeenTracking` marks a section
   seen on open and on the way back (open sections stay cleared whatever an older answer says),
   `PlanDetailViewModel.followActivity` keeps them live with one coalesced reload.
2. **Push, backend — done (reviewed).** `notification` module (contract §12): `PUT /devices` +
   `POST /devices/unregister` (token in the body, `push_devices`, V13), `GET/PUT /plans/{id}/notifications` (mute,
   `plan_push_mutes`), `PushEventListener` on the domain events + new `chat/ChatMessagePostedEvent` → `PushQueue`
   (active members − actor − muted − without device; settlements only to the other side; `push_dedupe` keys kept 7
   days) → `push_outbox` (one row per notification **and device**) → `PushDispatchJob`/`PushDispatchService` (every
   5 s: claim with a 2-min lease, send outside any transaction, settle per row; membership and mute re-checked;
   backoff) → `PushSender` returning the sealed `PushResult` (Sent / Retry(after) / Unregistered(at) / Rejected /
   ProviderFailure): `ppt.push.provider` = `none` (default) | `log` (dev/test, `LogPushSender`). New plan export
   `PlanTitles` (also deleted plans). Scheduler pool 4. Known gaps: sign-out that never reached the server; a plan
   deleted twice within 7 days notifies once.
3. **Push, iOS — done (reviewed).**
   - `Core/Notifications`:
     - `PushRegistrar` (`@MainActor @Observable`) keeps `PUT /devices` / `POST /devices/unregister` in step with
       the iOS permission. The token lives in memory only, and only a change is re-sent. It re-checks on every
       activation.
     - Sign-out: `AppCoordinator.beforeSignOut` unregisters (≤ 2 s, while the session still works), then
       `signedOut()` retires the token with iOS and clears delivered notifications and the badge.
     - `NotificationCenterClient` / `RemoteNotificationRegistration` wrap the system; Preview/No-op versions are
       used for sample data and previews.
     - `NotificationTarget` parses the payload. `NotificationRouter` holds a tap until the plans screen takes it.
       `ChatOnScreen` lets the visible chat suppress its banners.
     - `NotificationScreens` (environment) plugs the Notifications feature's screens into Plans.
   - `App/AppDelegate` (`@UIApplicationDelegateAdaptor`) receives the token (buffered until `connect`) and is the
     `UNUserNotificationCenterDelegate`: no banner while signed out or for the chat on screen.
   - `Features/Notifications`:
     - `NotificationPrePromptSheet`: once, after creating or joining a plan, via the sheet's `onDismiss`.
     - `NotificationSettingsView` (Account menu): status, "Turn on", or "Open Settings".
     - `PlanNotificationsSection` + `PlanNotificationsViewModel`: mute, in plan settings.
   - `PlansHomeView` routes a tap: pops to the plan, then pushes chat / event / expense / payments once the plan
     has loaded. The app-icon badge is the sum of the loaded plans' unread.
   - DEBUG launch arguments: `-open-notification planId:KIND[:id]` (a tap without a push) and
     `-notifications-not-determined`.
   - Simulator test payloads: `ios/PushSamples/*.apns` (`xcrun simctl push booted com.planplaytogether.app …`).
   - Known gaps:
     - a tap closes a draft open deeper in a plan (an expense form) without asking;
     - the badge counts only the plan pages loaded;
     - the payment notification opens the payments list, not that payment.
4. **Real APNs — WAITING for the user's paid Apple Developer Program membership; don't start before they say so.**
   Until then a change made on one simulator shows no banner on another (the backend's `log` provider only logs
   it); only `xcrun simctl push` with `ios/PushSamples/*.apns` shows banners. The user knows and agreed (2026-12-18).
   Optional idea, not wanted for now: a dev-only `simctl` provider that delivers via `xcrun simctl push` to the
   simulator each user's app runs on.
   Then: create an APNs auth key (.p8, Key ID, Team ID) at developer.apple.com, enable the Push Notifications
   capability + `aps-environment` entitlement in Xcode, add `APNS` to `PushProvider` and an `ApnsPushSender`
   (`ppt.push.apns.{key-id, team-id, private-key, topic (bundle id), timeouts}`, checked at startup like Twilio):
   HTTP/2 + ES256 JWT cached ~50 min (not more often: TooManyProviderTokenUpdates), host by
   `PushDevice.environment`, headers `apns-push-type: alert`, `apns-priority: 10`, `apns-topic`,
   `apns-collapse-id` = `PushMessage.collapseId`, optional `apns-expiration`; payload as contract §12. Map answers:
   200 → Sent; 410 → Unregistered(timestamp); 400 BadDeviceToken/DeviceTokenNotForTopic → Unregistered(now);
   400 PayloadTooLarge/BadTopic → Rejected; 403 Invalid/ExpiredProviderToken → ProviderFailure; 429/5xx →
   Retry(Retry-After). Never log the URL (it holds the token). Consider `sendAll` for HTTP/2 multiplexing and an
   app-icon `badge` (needs a per-user unread total). Test against a stub HTTP/2 server, then a real iPhone.

## Testing expectations
- Any change to money/FX/split/balance/settlement logic ships with unit tests covering remainders, currency exponents, non-participants and invalid input.
- New endpoints get a Testcontainers integration test (`@Tag("integration")`) incl. a non-member 403 case.
- New ViewModels get tests with a mock repository.

## Workflow
- **Feature workflow the user set (strict, every feature):** one feature at a time; backwards compatibility and
  zero regressions first; additive changes only — no DB migrations, auth or public API shape changes unless strictly
  needed, no new dependencies; if anything is ambiguous, stop and list options (AskUserQuestion).
  1. Pre-check: new branch `feature/<name>` from an up-to-date `main` (never work on `main`), clean status, baseline
     `./gradlew check` + full iOS tests (note the counts).
  2. Minimal implementation + focused tests (backend unit/IT, iOS ViewModel/UI tests).
  3. Re-run all tests, run the code-reviewer, start backend + app on the simulator for the user.
  4. **STOP**: report (a) summary, (b) files touched, (c) exact test/build outputs vs. baseline, (d) how to test it
     in the UI + caveats. **Do not commit until the user explicitly approves.**
  5. On approval: remove what became unnecessary, update CLAUDE.md, `git add` only the feature's files,
     `git commit -m "feat: <short description>"`, then (as the user asked once) merge into `main` with `--no-ff` and
     `git push origin main` + the feature branch.
  6. If the user rejects: roll back cleanly.
- Before larger edits, use the `researcher` agent to map affected files; after edits, run `test-runner` and then `code-reviewer`.
- Keep changes scoped; update `docs/api-contract.md` with any contract change.
- Naming: Java `XxxController`, `XxxService`, `XxxRepository`, `XxxRequest`/`XxxResponse`; Swift `XxxView`, `XxxSheet`, `XxxViewModel`, `XxxRepository` (protocol) + `LiveXxxRepository`.
