# PlanPlayTogether

PlanPlayTogether is an iOS app with a Spring Boot backend that helps a group of friends plan an outing together:
one shared plan with an invite link, a group chat, a day-by-day itinerary, and shared expenses.
Each expense is split between the people it was for. The app then shows exactly who owes whom, and debts are
settled with a proof-of-payment screenshot that the other person confirms.

## Screenshots / Demo

| Plans list | Plan details | Expenses |
|:---:|:---:|:---:|
| ![Plans list](docs/screenshots/plans-list.png) | ![Plan details](docs/screenshots/plan-details.png) | ![Expenses](docs/screenshots/expenses.png) |
| All my plans, sorted by date (ongoing and upcoming first), with filters for Ongoing, Upcoming and Past. Each row shows my balance (green: I'm owed, red: I owe) and an unread badge. | One plan: dates, place, my balance, then the itinerary, chat and expenses, each with its own unread badge, and the members. | The plan's total spent and my balance (owed to me vs. what I owe). Expenses can be in any currency (here JPY converted to EUR). Tap the total for "who paid what". |

## How It Works

1. **Sign in with email.** Enter your email address and get a one-time code or a magic link. No password.
2. **Create or join plans.** Create a plan with dates and a currency, invite friends by link or code, and browse
   your plans sorted by date or filtered by Ongoing, Upcoming or Past.
3. **Plan and log expenses together.** Build the itinerary day by day, chat with the group, and add shared
   expenses. Choose who took part, split equally or by shares, and use any currency (the exchange rate is suggested
   and can be overridden).
4. **See balances and settle up.** See exactly who owes whom, pair by pair. Pay someone back with a
   proof-of-payment screenshot, and they confirm it or reject it.

## Tech Stack

| Area | Technology |
|---|---|
| Backend | Java 21, Spring Boot 4.2, Spring Modulith 2.2 (9 modules with enforced boundaries), Spring Security with JWT, REST and STOMP WebSockets, Gradle 9 (Kotlin DSL) |
| Data | PostgreSQL 16 with Flyway migrations (`backend/src/main/resources/db/migration`), Redis 7 (rate limits, FX-rate cache), S3-compatible object storage (Garage) for photos and receipts |
| Money | Integer minor units and ISO-4217 codes only; `BigDecimal` exchange rates snapshotted per expense; strict pairwise balances from one SQL aggregate |
| iOS | Swift 6 with strict concurrency, SwiftUI, iOS 17+, `@Observable` view models, `NavigationStack`, async/await, no third-party packages |
| Testing | JUnit 5, Testcontainers, jqwik (property-based), ArchUnit, and Spring Modulith tests on the backend; Swift Testing and XCUITest on iOS |
| Tooling | Docker Compose (Postgres, Redis, Garage, Mailpit for sign-in emails), OpenAPI / Swagger UI, API contract in [`docs/api-contract.md`](docs/api-contract.md) |

## Local Setup & Running Tests

**Requirements:** macOS with Xcode (iOS 17+ simulator), Docker (for example OrbStack). Java 21 is downloaded
automatically by Gradle.

```bash
# 1. Start Postgres, Redis, Garage (S3) and Mailpit
docker compose up -d

# 2. Run the backend (dev profile; Flyway migrates the database on start)
cd backend && ./gradlew bootRun
#    API:          http://localhost:8080/api/v1
#    Swagger UI:   http://localhost:8080/swagger-ui
#    Sign-in mail: http://localhost:8025 (Mailpit)

# 3. Backend tests
./gradlew test               # unit tests, no Docker needed
./gradlew integrationTest    # integration tests with Testcontainers (Docker needed)
./gradlew check              # both

# 4. iOS tests (unit and UI tests; the UI tests run on built-in sample data)
cd ../ios
xcodebuild test -project PlanPlayTogether.xcodeproj -scheme PlanPlayTogether \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -quiet
```

**Run the app:** open `ios/PlanPlayTogether.xcodeproj` in Xcode, pick a simulator, and press Run.
- The Debug build talks to the backend at `this-macbook-pro.local:8080`. To use another host, change
  `API_BASE_URL` in `ios/Config/Debug.xcconfig`.
- To look around without a backend, add the launch argument `-sample-data` to the scheme (Debug builds only).
