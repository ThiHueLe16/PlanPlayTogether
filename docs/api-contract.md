# PlanPlayTogether API Contract — v1

Source of truth for the REST and WebSocket API. The Spring Boot backend and the iOS app must both match this
document; change it in the same commit as any API change. The generated `docs/openapi.yaml` must agree with it.

## 1. Conventions

| Topic | Rule |
|---|---|
| Base URL | `/api/v1` (e.g. `http://localhost:8080/api/v1` locally) |
| Format | JSON, UTF-8, `camelCase` keys. In **responses**, absent optional fields are omitted (never `null`) |
| PATCH semantics | A field that is **absent** stays unchanged; a field sent as explicit **`null`** is cleared (e.g. `"dayDate": null` moves an event to Ideas). Required fields cannot be cleared (`400 VALIDATION_FAILED`). Unknown fields in request bodies are ignored |
| IDs | UUID strings (v7, time-ordered) |
| Dates / times | `date`: `"2026-12-13"` · `time`: `"12:00"` (local to the plan, 24h) · `instant`: `"2026-12-13T11:00:00Z"` (UTC) |
| Money | `{"amountMinor": 1450, "currency": "EUR"}` — integer minor units + ISO-4217 code. Never floats. Only currencies on the server's fixed allowlist (`CurrencyMinorUnits`, mirrored on iOS) are accepted, else `400 VALIDATION_FAILED`; their exponents (JPY 0, EUR 2, KWD 3 …) never change. |
| Exchange rates | Decimal **string** with up to 8 decimals: `"0.00620000"`. Meaning: 1 unit of `from` = rate × `to`. |
| Auth | `Authorization: Bearer <accessToken>` on every endpoint except those marked **public** |
| Idempotency | `Idempotency-Key: <uuid>` header where marked **(idem)**: required, 1–100 visible ASCII characters (a UUID is recommended), else `400 VALIDATION_FAILED` (field `Idempotency-Key`). Keys are per user. Same key + same body within 24h replays the first **successful** response with the header `Idempotent-Replayed: true` (same JSON; key order may differ); same key + different body → `422 IDEMPOTENCY_KEY_REUSED`; same key while the first request is still running → the server waits up to 3 s for it, then replays its answer or returns `409 REQUEST_IN_PROGRESS` (retry shortly). Failed requests (any non-2xx) are not stored, so the key may be retried with a corrected body. A replay returns the stored answer without re-checking access (the caller already received it); signed URLs in it (`proofUrl`, `receiptUrl`, …) may have expired, so reload the resource before showing them. Bodies of (idem) requests are limited to 256 KB (`400`, field `body`) |
| Optimistic locking | Updatable resources carry `version`. PATCH bodies must include the `version` they were based on; mismatch → `409 VERSION_CONFLICT` |
| Pagination | `?cursor=<opaque>&limit=<n>` → `{"items": [...], "nextCursor": "..."}`. `nextCursor` is omitted on the last page. Default `limit` 30, max 100 |
| Plan scope | Any `/plans/{planId}/…`, `/events/…`, `/expenses/…`, `/settlements/…` call requires the caller to be an **ACTIVE** member of a **non-deleted** plan, else `403 NOT_PLAN_MEMBER` (deleted plans answer `404 PLAN_NOT_FOUND`). Exception: `POST /plans/{planId}/restore`, see §6 |

### Error envelope (every non-2xx response)
```json
{
  "code": "SPLIT_SUM_MISMATCH",
  "message": "Exact amounts add up to €95.00 but the expense is €96.00.",
  "details": { "expectedMinor": 9600, "actualMinor": 9500 },
  "traceId": "4bf92f3577b34da6"
}
```
`message` is human-readable (English) and may be shown to users; clients branch on `code` only.
`traceId` is also sent on every response as the `X-Trace-Id` header. `429` responses carry `Retry-After` (seconds).
Validation errors use `details.fieldErrors: [{"field": "title", "message": "must not be blank"}]`.

## 2. Shared shapes

```jsonc
// Money
{ "amountMinor": 1450, "currency": "EUR" }

// UserSummary — embedded wherever a person is shown
{ "id": "…", "handle": "anna_s", "displayName": "Anna Schmidt", "avatarUrl": "https://…", "isFormerMember": false }
// A guest (§6 "Guests"): only a name, and "isGuest": true (the field is sent only for guests)
{ "id": "…", "displayName": "Anna", "isFormerMember": false, "isGuest": true }

// UserProfile — the signed-in user
{ "id": "…", "handle": "anna_s", "displayName": "Anna Schmidt", "avatarUrl": "https://…",
  "bio": "…", "paymentNote": "PayPal: anna@…", "email": "anna@mail.com", "phone": "+4915112345678",
  "profileComplete": true }

// FxSnapshot — stored on every expense
{ "rate": "0.00620000", "source": "NONE" | "SUGGESTED" | "MANUAL", "asOf": "2026-12-13T09:00:00Z" }
```
In `UserSummary`, `handle` and `displayName` are omitted while that user's profile is incomplete (`profileComplete:
false`, e.g. right after the first sign-in); clients then show a neutral placeholder such as "New member".
`avatarUrl` and all other media URLs are short-lived pre-signed GET URLs (15 min); clients must not persist them
(cache images by media/photo id, not by URL). `thumbUrl` fields are omitted until thumbnails exist.

## 3. Auth (public)

| Method & path | Request | Response |
|---|---|---|
| `POST /auth/otp/request` | `{"channel": "EMAIL"\|"SMS", "identifier": "anna@mail.com"}` | `202 {"challengeId", "expiresAt"}` — email also contains a magic link |
| `POST /auth/otp/verify` | `{"challengeId", "code": "481902"}` | `200 AuthResponse` |
| `POST /auth/magic-link/verify` | `{"token"}` | `200 AuthResponse` |
| `POST /auth/refresh` | `{"refreshToken"}` | `200 AuthResponse` (old refresh token is revoked; reusing it revokes the whole session family) |
| `POST /auth/logout` | `{"refreshToken"}` | `204` |

```jsonc
// AuthResponse
{ "accessToken": "eyJ…", "refreshToken": "…", "expiresIn": 900, "user": UserProfile, "isNewUser": true }
```
Rules: code is 6 digits, valid 10 min, 5 attempts; max 3 sends per identifier per 15 min; max 30 `otp/request` calls per client address per hour (IPv6: per /64); max 100 SMS
sends per hour for the whole server (`SMS_MAX_SENDS_PER_HOUR`). Magic link:
`https://ppt.app/auth/verify?token=…` (Debug iOS builds only: `ppt://auth/verify?token=…`; Release builds register no custom scheme — Universal Links, Phase 4).

- **Identifiers.** `EMAIL`: trimmed and lower-cased. `SMS`: E.164 after removing spaces, `-`, `.`, `(`, `)` (`"+49 151 1234-5678"` → `"+4915112345678"`).
  Anything else → `400 VALIDATION_FAILED` with `details.fieldErrors[0].field = "identifier"`. The account is created on the
  first successful verify (`isNewUser: true`); `otp/request` answers the same whether or not an account exists.
- **`otp/request`:** a new request, once its code was sent, closes the identifier's earlier challenges — only the
  newest code and link work (older ones answer `410 OTP_EXPIRED`). Errors: 4th send within the window, or the client address
  over its hourly limit (counted before the identifier is checked, so identifiers that fail normalisation count too) → `429 RATE_LIMITED` with `Retry-After`
  (seconds) and `details.retryAfterSeconds`; `channel: "SMS"` while the server has no SMS provider →
  `400 VALIDATION_FAILED` with `details.fieldErrors[0].field = "channel"` (the app offers email instead); a number the
  SMS provider refuses (not a mobile number, unsubscribed, a country we cannot send to) → `400 VALIDATION_FAILED` on
  `identifier`; the provider failing → `503 SMS_UNAVAILABLE` with `Retry-After: 30` (try again or use email); the
  server-wide SMS budget used up → `503 SMS_UNAVAILABLE` with `Retry-After` until the budget window ends (email still works; while
  the budget is used up, SMS requests don't count against the identifier's sends). A
  failed send uses up the send, and the previous code stays valid. The client address is the TCP peer; behind a proxy,
  `X-Forwarded-For` is read only from proxies listed in `TRUSTED_PROXIES` (`ppt.http.trusted-proxies`, IPs or CIDRs);
  the container's own forwarded-header handling is off (`server.forward-headers-strategy: none`).
- **`otp/verify` errors:** every call, right or wrong, uses one of the 5 attempts. Wrong code or unknown `challengeId` →
  `400 OTP_INVALID` (`details.remainingAttempts` when the challenge exists); code expired or challenge already used (by a
  code or its magic link) → `410 OTP_EXPIRED`; attempts used up → `429 OTP_TOO_MANY_ATTEMPTS` with `Retry-After` = seconds
  until a new code may be requested (`0` = now). The client then requests a new code. Independently, after 10 wrong
  codes for one identifier within 24 h (across all its challenges) code sign-in for that identifier answers
  `429 OTP_TOO_MANY_ATTEMPTS` with `Retry-After` until the window ends; the magic link keeps working.
- **`magic-link/verify` errors:** unknown token → `400 OTP_INVALID`; expired or already used → `410 OTP_EXPIRED`. Code and
  magic link belong to one challenge: whichever is used first wins.
- **Retention.** Challenges are deleted 1 day after they expire; after that their code or link answers
  `400 OTP_INVALID` instead of `410 OTP_EXPIRED` (the client asks for a new code either way).
- **Sessions.** `expiresIn` is the access-token lifetime in seconds (900). Refresh tokens are opaque, valid 30 days, and
  single-use: each `refresh` returns a new one. One sign-in = one session; sessions on different devices are independent.
  `refresh` with an unknown, expired or revoked token → `401 UNAUTHENTICATED` (sign in again). Presenting an **already
  rotated** token ends that whole session, including its newest token — so the client must serialize refreshes (one
  in flight at a time) and store the new refresh token before using it. `logout` ends the session and always answers
  `204`, also for unknown tokens.
- **Bearer errors** on protected endpoints: missing/invalid token → `401 UNAUTHENTICATED`; expired → `401 TOKEN_EXPIRED`
  (refresh, then retry once).

## 4. Users

| Method & path | Request | Response |
|---|---|---|
| `GET /users/me` | – | `UserProfile` |
| `PATCH /users/me` | `{"handle"?, "displayName"?, "bio"?, "paymentNote"?, "avatarMediaId"?}` | `UserProfile` |
| `GET /users/handle-availability?handle=anna_s` | – | `{"handle", "available": true}` |
| `GET /users/{userId}` | – | `UserSummary` + `paymentNote` (only for people sharing a plan with you; see below) |

Handle: 3–30 chars, `[a-z0-9_.]`, case-insensitive unique. `displayName` 1–60 chars.

- **`PATCH /users/me`** (PATCH semantics, §1): `handle` is trimmed and lower-cased before the format check; `displayName`
  is trimmed. Both can be changed but not cleared (`null`/blank → `400 VALIDATION_FAILED`); `profileComplete` becomes
  `true` once both are set. `bio` (≤ 280) and `paymentNote` (≤ 200) are trimmed; `null` or blank clears them.
  Lengths count **Unicode code points** after trimming (iOS: `unicodeScalars.count`). Control and format characters
  (NUL, zero-width, bidi overrides …) are refused (`400 VALIDATION_FAILED`); `bio` and `paymentNote` may contain `\n`.
  The profile has no `version`: this PATCH is last-write-wins (only the owner edits it).
  A handle held by someone else (any case) → `409 HANDLE_TAKEN` with `details.handle`; re-sending your own handle is fine.
  `avatarMediaId`: id of a READY `AVATAR` upload of yours (rules in §5), or `null` to remove the avatar. The previous
  avatar's file is deleted.
- **`GET /users/handle-availability`**: answers the **normalized** handle (`?handle=Anna_S` → `"handle": "anna_s"`).
  Your own current handle counts as available. Missing or invalid `handle` → `400 VALIDATION_FAILED` (field `handle`).
  Availability is advisory: the PATCH can still answer `409 HANDLE_TAKEN` if someone claims the handle first.
- **`GET /users/{userId}`**: `{"id", "handle", "displayName", "avatarUrl"?, "isFormerMember": false, "paymentNote"?}` —
  for yourself, or for someone who is an ACTIVE member of at least one non-deleted plan together with you (e.g. to
  read their payment note before settling up). Everyone else — strangers, people you only shared a plan with before
  one of you left, plans that were deleted, unknown ids — gets the same `404 USER_NOT_FOUND`, so the endpoint does not
  reveal whether an account exists. Never contains email, phone or bio. A malformed id → `400 VALIDATION_FAILED`.

## 5. Media

| Method & path | Request | Response |
|---|---|---|
| `POST /media/uploads` | `{"kind": "AVATAR"\|"PLAN_COVER"\|"EVENT_PHOTO"\|"RECEIPT"\|"PROOF"\|"CHAT_IMAGE", "contentType": "image/jpeg"\|"image/png"\|"image/heic", "sizeBytes"}` | `201 {"mediaId", "uploadUrl", "method": "PUT", "headers": {"Content-Type": "image/png", "Content-Length": "48213"}, "expiresAt"}` |
| `POST /media/{mediaId}/complete` | – | `{"mediaId", "status": "READY", "url", "thumbUrl"?}` |

Flow: request upload → client `PUT`s the bytes to `uploadUrl` (valid 10 min) with exactly the given `headers` →
`complete` → use the `mediaId` (avatar, event photo, receipt, proof …).
- **Upload request:** `contentType` one of the three image types (field `contentType`), `sizeBytes` 1–10 485 760
  (10 MB, field `sizeBytes`); else `400 VALIDATION_FAILED`. At most 60 upload requests per user and hour (requests
  count even if their uploads are later deleted), then `429 RATE_LIMITED` with `Retry-After` until a slot frees. The URL
  is signed for the declared `Content-Type` and `Content-Length` (another type is refused by the storage).
- **`complete`:** only by the uploader (anyone else → `404 MEDIA_NOT_FOUND`). Nothing uploaded yet, or the stored file's
  size/type differ from the request → `422 MEDIA_NOT_READY` (upload again). The completed bytes are then fixed: PUTting
  to the upload URL again changes nothing. Completing a READY upload again answers the same.
- **Attaching** (sending a `mediaId` in another request): it must be your own upload of the matching `kind`
  (`avatarMediaId` → `AVATAR`, `coverMediaId` → `PLAN_COVER`, event photo → `EVENT_PHOTO`, `receiptMediaId` →
  `RECEIPT`, `proofMediaId` → `PROOF`, chat → `CHAT_IMAGE`) and not attached anywhere yet — else `404 MEDIA_NOT_FOUND`;
  not completed → `422 MEDIA_NOT_READY`. Both carry `details.field` (the request field). An upload is used **once**: upload again to reuse an image.
- **Lifetime:** uploads not completed within 24 h, or completed but never attached within 24 h, are deleted. Replacing or
  removing an avatar, plan cover, photo or receipt deletes its file; purging a plan deletes all of its files.

## 6. Plans, members, invites

```jsonc
// PlanSummary
{ "id", "title", "destination", "startDate", "endDate", "currency": "EUR", "coverUrl"?,
  "memberAvatars": [UserSummary] /* first 4 */, "memberCount": 5, "unreadCount": 3,
  "unread": { "chat": 1, "itinerary": 1, "expenses": 1 }, "myNetBalance": Money /* signed: + owed to me, − I owe */ }

// PlanDetail = PlanSummary + 
{ "description", "days": ["2026-12-12", "2026-12-13", "2026-12-14"], "myRole": "OWNER"|"MEMBER",
  "createdBy": UserSummary, "version": 3 }
```

| Method & path | Who | Request | Response |
|---|---|---|---|
| `GET /plans?cursor=&limit=&sort=&status=&today=` | me | – | page of `PlanSummary` (my ACTIVE plans). Without `sort` and `status`: newest joined first (unchanged). With either, ordered and filtered by the plans' dates, see "Plan list order" below |
| `POST /plans` **(idem)** | any user | `{"title", "description"?, "destination"?, "startDate", "endDate", "currency", "coverMediaId"?}` | `201 PlanDetail` (creator = OWNER) |
| `GET /plans/{planId}` | member | – | `PlanDetail` |
| `PUT /plans/{planId}/seen/{section}` | member | – (`section` = `itinerary` \| `expenses`) | `204`; clears that section's `unread` count (the chat uses its read marker, §9). Another section → `400 VALIDATION_FAILED` on field `section` |
| `PATCH /plans/{planId}` | OWNER | any of the create fields + `version` (`coverMediaId`: id / `null` / absent, see **Cover**) | `PlanDetail`. Shrinking dates that orphan events → `422 EVENT_OUTSIDE_PLAN_DATES` with `details.eventIds`. `currency` can change only while the plan has no expenses or settlements (incl. soft-deleted ones), else `409 PLAN_CURRENCY_LOCKED` — stored amounts are in the plan currency |
| `GET /plans/{planId}/deletion-preview` | OWNER | – | `{"eventCount", "photoCount", "expenseCount", "messageCount", "openBalances": [{"from": UserSummary, "to": UserSummary, "amount": Money}]}` |
| `DELETE /plans/{planId}` | OWNER | `{"confirmTitle": "Munich Weekend"}` | `200 {"deletedAt", "purgeAfter"}`; title mismatch → `422 CONFIRMATION_MISMATCH` |
| `GET /plans/deleted` | me | – | `[{"id", "title", "deletedAt", "purgeAfter"}]` — deleted plans I can restore (`deleted_by` = me) |
| `POST /plans/{planId}/restore` | the user who deleted it (`deleted_by`), even if their membership is no longer ACTIVE | – | `PlanDetail`; the restorer becomes ACTIVE OWNER again (any previous owner becomes MEMBER). After purge → `410 PLAN_PURGED` |
| `GET /plans/{planId}/members?includeFormer=false` | member | – | `[{"user": UserSummary, "role", "status": "ACTIVE"\|"LEFT"\|"REMOVED", "joinedAt", "leftAt"?, "addedBy"?}]` — `addedBy` (a user id) only for guests; removed guests are never listed |
| `POST /plans/{planId}/leave` | member | – | `204`. Non-zero balance, or a settlement with someone still `PENDING_CONFIRMATION` → `409 MEMBER_HAS_OPEN_BALANCE` (`details.balances: [{"with": UserSummary, "net": Money, "pendingSettlementId"?}]`; `net` may be 0 when only a settlement is pending); OWNER with other active members → `409 OWNER_MUST_TRANSFER` (guests don't count). Last active member leaving soft-deletes the plan — guests don't count here either, so with only guests left the plan is soft-deleted (they come back with a restore) |
| `DELETE /plans/{planId}/members/{userId}` | OWNER | – | `204`; same balance rule. A guest → `400 VALIDATION_FAILED` on field `userId` (use `DELETE …/guests/{guestId}`) |
| `POST /plans/{planId}/transfer-ownership` | OWNER | `{"newOwnerId"}` | `204` (old owner becomes MEMBER). A guest → `400 VALIDATION_FAILED` on field `newOwnerId` |
| `POST /plans/{planId}/guests` | member | `{"displayName": "Anna"}` | `201` the new member entry (as in the list above, with `addedBy` = me). At most 50 active guests per plan (`400 VALIDATION_FAILED` on field `displayName`) |
| `PATCH /plans/{planId}/guests/{guestId}` | who added the guest, or OWNER | `{"displayName"}` | `200` the member entry; anyone else → `403 FORBIDDEN`; not a guest of this plan → `404 USER_NOT_FOUND` |
| `DELETE /plans/{planId}/guests/{guestId}` | who added the guest, or OWNER | – | `204`; the guest also stops "going" to every event. In any non-deleted expense (payer or participant) → `409 GUEST_IN_USE` with `details.expenseCount` |
| `POST /plans/{planId}/invites` | member | `{"expiresInHours": 72, "maxUses"?}` (1–720 h) | `201 {"inviteId", "url": "https://ppt.app/i/<token>", "joinCode": "K7Q2M9XD", "expiresAt", "maxUses"?}` |
| `GET /plans/{planId}/invites` | member | – | usable invites (not revoked, expired or used up), no tokens: `[{"inviteId", "joinCode", "expiresAt", "useCount", "maxUses"?}]` |
| `DELETE /plans/{planId}/invites/{inviteId}` | member who created it, or OWNER | – | `204` |
| `GET /invites/{tokenOrCode}` | any signed-in user | – | `{"planId", "planTitle", "destination", "startDate", "endDate", "coverUrl"?, "inviter"?: UserSummary /* incl. avatarUrl, also for non-members; omitted only if the inviter's account no longer exists */, "memberCount", "alreadyMember": false}`; `410 INVITE_EXPIRED` / `INVITE_REVOKED` |
| `POST /invites/{tokenOrCode}/accept` | any signed-in user | – | `PlanDetail` (idempotent: already a member → same result). A member who **LEFT** is reactivated by any valid invite. A member who was **REMOVED** can rejoin only through an invite created **after** their removal, else `403 INVITE_NOT_VALID_FOR_USER` |

- **Guests.** A person in the plan without an account yet, known only by a `displayName` (1–60, same text rules as
  §4). A guest is an ACTIVE member like everyone else: they count in `memberCount`, can pay or share expenses, appear
  in balances and "who paid what", and can be marked as going to events. They can never sign in, own the plan or
  settle up (§8). Adding one posts a SYSTEM chat line ("Ben added Anna as a guest") and a push to the others.
  `GET /users/{guestId}` also carries `"isGuest": true`. When the plan is purged, its guests are deleted with it.
- **Plan fields.** `title` 1–100, `destination` ≤ 120 (single line), `description` ≤ 2000 (may contain `\n`); all
  trimmed, lengths in Unicode code points, control/format characters refused (same text rules as §4). `destination` and
  `description` sent as `null` or blank are cleared; `title`, `startDate`, `endDate`, `currency` cannot be cleared.
  `endDate` ≥ `startDate` and a plan spans at most 366 days (both errors on field `endDate`). `currency` must be on the
  allowlist (§1). Every violation → `400 VALIDATION_FAILED` with the field name.
- **Plan list order** (`GET /plans`). All three parameters are optional; without `sort` and `status` the list is
  newest joined first, exactly as before. With either (the other defaults to `SMART` / `ALL`):
  - `today` = the caller's **local** calendar day (`YYYY-MM-DD`; default: today in UTC). Plans are compared by
    calendar day only, so the answer never depends on time zones.
  - `sort`: `SMART` — ongoing and upcoming plans first (`endDate >= today`), soonest `startDate` first, then past
    plans, most recently ended first; `OLDEST_FIRST` — by `startDate`, earliest first; `NEWEST_FIRST` — by
    `startDate`, latest first. Ties: `SMART` ongoing/upcoming by `endDate` earliest first, `SMART` past by
    `startDate` latest first, `OLDEST_FIRST` / `NEWEST_FIRST` by `endDate` in the same direction; then plan id
    ascending. A caller that leaves out `today` and pages past UTC midnight gets `400` on `cursor`: send `today`.
  - `status`: `ALL` · `ONGOING` (`startDate <= today <= endDate`) · `UPCOMING` (`startDate > today`) · `PAST`
    (`endDate < today`). Every plan has both dates, so there is no "undated" status.
  - `nextCursor` belongs to that `sort`, `status` and `today`: send all three again with it. A cursor from another
    order (or from the default list) → `400 VALIDATION_FAILED` on field `cursor`. Unknown `sort` / `status` values or
    a malformed `today` → `400 VALIDATION_FAILED`.
- **`POST /plans`** is **(idem)** (§1): a create whose answer was lost is retried with the same key and gets the
  same plan back instead of a second one. A retry with the same key but a changed body answers
  `422 IDEMPOTENCY_KEY_REUSED`, which means the first create succeeded (reload the plan list). A replayed
  `PlanDetail` is a snapshot from the first create: `version`, `myRole`, `unreadCount`, `unread`, `myNetBalance` and `coverUrl`
  may be out of date and the plan may have been deleted since — reload it with `GET /plans/{planId}`.
- **`GET /plans`:** `limit` 1–100 (else `400`, field `limit`); a malformed `cursor` → `400` (field `cursor`); an empty `cursor=` means the first page.
  `unread` (also on `PlanDetail`), each counted only after my (latest) join and capped at 100 (show "99+"):
  `chat` = TEXT/IMAGE messages newer than my read marker (§9), not sent by me, plus the SYSTEM lines about members
  (joined/left/removed; not my own join) — the other SYSTEM lines count in their sections;
  `itinerary` = events others added, edited (incl. photos and who's going) or removed since my last `seen/itinerary`;
  `expenses` = expenses and payments others added, edited, deleted, confirmed… since my last `seen/expenses`.
  Both section counts are things, not changes: an event edited three times counts once. They follow changes shortly
  (recorded asynchronously, like SYSTEM messages); changes older than 90 days no longer count. `unreadCount` =
  `chat + itinerary + expenses` (the plan list badge).
- **Cover.** `coverMediaId` is a `PLAN_COVER` upload (§5) of the caller: on create, or in `PATCH` by the OWNER (an id
  replaces the cover, `null` removes it, absent keeps it; sending the current cover changes nothing). A replaced or
  removed cover's file is deleted. Errors: `404 MEDIA_NOT_FOUND` / `422 MEDIA_NOT_READY` with `details.field` =
  `coverMediaId`. `coverUrl` (absent while there is no cover) is a pre-signed URL valid 15 min, like every media URL.
- **Not found vs not a member.** An unknown **or deleted** plan → `404 PLAN_NOT_FOUND`; an existing plan where the caller
  is not ACTIVE (never joined, LEFT, REMOVED) → `403 NOT_PLAN_MEMBER`; a member calling an OWNER-only endpoint →
  `403 FORBIDDEN`.
- **`PATCH /plans/{planId}`:** `version` is required (`400`, field `version`); a stale `version` →
  `409 VERSION_CONFLICT` with `details.currentVersion`. Sending values equal to the current ones changes nothing and
  keeps `version`.
- **Members.** `DELETE …/members/{userId}`: removing yourself → `403 FORBIDDEN` (transfer ownership, then leave); a
  target who is not an ACTIVE member → `404 USER_NOT_FOUND`. `transfer-ownership`: `newOwnerId` missing, yourself, or
  not an ACTIVE member → `400 VALIDATION_FAILED` (field `newOwnerId`). Leave, remove and transfer on one plan are
  serialized: when the last two members leave at the same time, exactly one of them is "last" and the plan is
  soft-deleted (restorable by them, see restore).
- **Invites.** The link is `https://ppt.app/i/<token>` (Debug iOS builds also open `ppt://i/<token>` for local
  testing; Release builds need Universal Links, Phase 4 — until then the link can be pasted in the app). `maxUses`
  1–1000 (omitted = unlimited). Any ACTIVE member may create invites. The `url` token is shown
  only in the `201` answer (stored hashed). `joinCode` is 8 characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no
  `0 O 1 I`) and is matched case-insensitively. Revoking twice → `204`; an invite id that does not exist or belongs to
  another plan → `404 INVITE_NOT_FOUND`; revoking someone else's invite as a non-owner → `403 FORBIDDEN`.
- **Invite preview/accept errors** (checked in this order): unknown token/code or the plan is deleted →
  `404 INVITE_NOT_FOUND`; REMOVED caller with an invite older than the removal → `403 INVITE_NOT_VALID_FOR_USER`;
  revoked → `410 INVITE_REVOKED`; expired or used up (`useCount` = `maxUses`) → `410 INVITE_EXPIRED`. For a caller who
  is already an ACTIVE member, preview (`alreadyMember: true`) and accept succeed without these checks and accept takes
  no use. Concurrent accepts never exceed `maxUses`. `inviter.isFormerMember` is `true` when the inviter has since left.
- **Guessing limit.** Each user may look up at most 20 unknown tokens/codes per hour (preview and accept together;
  real invites — also expired or revoked ones — do not count). After that, preview and accept answer
  `429 RATE_LIMITED` with `Retry-After` until the hour ends, even for a valid invite.
- **Deletion preview.** Counts are what the plan currently holds (soft-deleted items excluded): events, event photos,
  expenses, chat messages. `openBalances` lists every open pairwise balance once, debtor → creditor, `amount` > 0 in the
  plan currency; people who left are marked `isFormerMember`. Open balances are shown, they do **not** block deletion.
- **`DELETE /plans/{planId}`:** `confirmTitle` is required (`400`, field `confirmTitle`) and must equal the title
  exactly — case-sensitive, surrounding spaces ignored — else `422 CONFIRMATION_MISMATCH`. Memberships are left as they
  are; the plan disappears for everyone (`404 PLAN_NOT_FOUND`; its invites answer `404 INVITE_NOT_FOUND`, and work again after a restore while still valid) and `purgeAfter` = `deletedAt` + 30
  days. The last ACTIVE member leaving deletes the plan the same way, with that member as `deleted_by`.
- **`GET /plans/deleted`:** only plans still inside their window (`purgeAfter` in the future), newest deletion first, at
  most 100 (not paged).
- **Restore.** Anyone other than `deleted_by` → `404 PLAN_NOT_FOUND`. `purgeAfter` reached → `410 PLAN_PURGED`, also
  before the purge job has run. After the purge the server remembers the plan id for 90 days and keeps answering
  `deleted_by` with `410 PLAN_PURGED` (everyone else `404`). Restoring a plan that is not deleted answers like
  `GET /plans/{planId}` (a retried restore succeeds). Apart from the previous OWNER becoming MEMBER, other members are unchanged by a restore.
- **Purge.** A daily job hard-deletes plans past `purgeAfter` with all their content (events, photos, chat, expenses,
  settlements, invites, media files). It cannot be undone.

## 7. Itinerary

```jsonc
// EventSummary
{ "id", "dayDate"? /* omitted = Ideas */, "startTime"?, "endTime"?, "title", "placeName"?, "address"?,
  "lat"?, "lng"?, "linkCount": 2, "photoCount": 7, "expenseTotal": Money?, "attendeeCount": 3,
  "everyoneGoing": false, "version" }

// EventDetail = EventSummary +
{ "notes"?, "links": [{"label"?: "Menu", "url": "https://…"}],
  "attendees": [UserSummary] /* the listed people; empty when everyoneGoing */, "createdBy": UserSummary,
  "photos": [{"id", "url", "thumbUrl"?, "uploadedBy": UserSummary, "createdAt"}] }
// An event's expenses: GET /plans/{planId}/expenses?eventId=… (§8). expenseTotal = their sum, omitted when none.
```

| Method & path | Who | Request | Response |
|---|---|---|---|
| `GET /plans/{planId}/itinerary` | member | – | `{"days": [{"date", "events": [EventSummary]}], "ideas": [EventSummary]}` — every plan day (also empty ones); events sorted by start time, untimed last |
| `POST /plans/{planId}/events` | member | `{"dayDate"?, "startTime"?, "endTime"?, "title", "placeName"?, "address"?, "lat"?, "lng"?, "notes"?, "links"?: [{"label"?,"url"}], "attendeeIds"?: []}` | `201 EventDetail` |
| `GET /events/{eventId}` | member | – | `EventDetail` |
| `PATCH /events/{eventId}` | member | any create field + `version` (set `dayDate` to move between days / to Ideas with `"dayDate": null`) | `EventDetail` |
| `PUT /events/{eventId}/attendees` | member | `{"userIds": []}` or `{"everyone": true}` | `EventDetail` |
| `POST /events/{eventId}/attendees/me` · `DELETE …/me` | member | – | `204` ("I'm going" / "not going") |
| `DELETE /events/{eventId}?deleteExpenses=false` | event creator or OWNER | – | `200 {"movedExpenseCount", "deletedExpenseCount", "deletedPhotoCount"}` |
| `POST /events/{eventId}/photos` | member | `{"mediaId"}` (a READY `EVENT_PHOTO` upload of yours, §5) | `201 {"id", "url", "thumbUrl"?, "uploadedBy": UserSummary, "createdAt"}` |
| `DELETE /events/{eventId}/photos/{photoId}` | uploader or OWNER | – | `204`; the file is deleted. Unknown photo → `404 MEDIA_NOT_FOUND`; another member → `403 FORBIDDEN` |

- **Fields.** `title` 1–120, `placeName` ≤ 120 (single line), `address` ≤ 300 and `notes` ≤ 4000 (may contain `\n`);
  same text rules as §4/§6. `startTime`/`endTime` are `"HH:mm"` (seconds sent are dropped); `endTime` needs a
  `startTime` and must be after it (field `endTime`). `lat` −90…90 and `lng` −180…180 come together (else `400` on the
  missing one) and are rounded to 6 decimals (at most 20 decimals may be sent). Links: at most 10 (field `links`); `url` is an absolute `http`/`https`
  URL with a host and no user info (`https://a@b` is refused), ≤ 2048 (field `links[i].url`); `label` optional, ≤ 60, single line. `dayDate` outside the plan →
  `422 EVENT_OUTSIDE_PLAN_DATES` with `details.startDate`/`details.endDate` (the plan's).
- **Who's going.** `everyoneGoing: true` (the default) = every ACTIVE member; `attendees` is then empty. Otherwise
  exactly the listed people go — possibly nobody. `attendeeCount` counts ACTIVE members going; listed people who
  left the plan stay in `attendees` with `isFormerMember: true` but are not counted. Create: `attendeeIds` absent or
  `null` = everyone, a list = exactly those. PATCH: `"attendeeIds": null` = everyone. `PUT …/attendees`: exactly one of
  `{"everyone": true}` and `{"userIds": [...]}` (else `400`, field `userIds`). Anyone not an ACTIVE member →
  `422 PARTICIPANT_NOT_MEMBER` with `details.userIds`. "I'm going" while everyone goes changes nothing; "not going"
  while everyone goes lists every other ACTIVE member. Attendance changes never change `version`.
- **PATCH** needs `version` (`400`, field `version`); stale → `409 VERSION_CONFLICT` with `details.currentVersion`.
  `title` cannot be cleared; `null` clears the other fields (`"links": null` = no links). Sending current values keeps
  `version`.
- **Delete** (soft): the event disappears (`404 EVENT_NOT_FOUND`) and its photos are removed. Its expenses move to plan
  level. With `deleteExpenses=true`, the expenses the caller may delete (§8: creator, payer or OWNER, and no former
  member involved) are deleted instead and the rest still move; the counts say how many of each. Anyone but the event's
  creator or the OWNER → `403 FORBIDDEN`.
- **Access.** Event endpoints check membership through the event's plan: unknown or deleted event →
  `404 EVENT_NOT_FOUND`; deleted plan → `404 PLAN_NOT_FOUND`; not an ACTIVE member → `403 NOT_PLAN_MEMBER`.
- **Photos:** at most 200 per event (`400`, field `mediaId`); `photos` in `EventDetail` are oldest first; adding or
  removing photos never changes `version`. Plan `PATCH` refuses date changes that would
  leave events outside the plan (`422 EVENT_OUTSIDE_PLAN_DATES` with `details.eventIds`; Ideas never count).

## 8. Expenses, balances, settlements

```jsonc
// ExpenseSummary
{ "id", "title", "paidBy": UserSummary, "amount": Money /* plan currency */,
  "original": Money, "fx": FxSnapshot, "eventId"?, "eventTitle"?, "participantCount": 3,
  "myShare": Money? /* omitted if I'm not a participant */, "createdAt", "version" }

// ExpenseDetail = ExpenseSummary +
{ "splitType": "EQUAL"|"EXACT"|"SHARES",
  "splits": [{"user": UserSummary, "share": Money, "sharesWeight"?}],
  "receiptMediaId"?, "receiptUrl"?, "createdBy": UserSummary }
```

| Method & path | Who | Request | Response |
|---|---|---|---|
| `GET /fx/suggested-rate?from=JPY&to=EUR` | any signed-in user | – | `200 {"from", "to", "rate": "0.00620000", "source": "ECB", "asOf"}` or `204` when no rate is available (client shows an empty, editable field); see "Suggested rate" below |
| `GET /plans/{planId}/expenses?eventId=&cursor=&limit=` | member | – | page of `ExpenseSummary`, newest first; `eventId` = only that event's expenses |
| `POST /plans/{planId}/expenses` **(idem)** | member | see below | `201 ExpenseDetail` |
| `GET /expenses/{expenseId}` | member | – | `ExpenseDetail` |
| `PATCH /expenses/{expenseId}` | creator, payer or OWNER | same shape as create (all fields) + `version` | `ExpenseDetail` |
| `DELETE /expenses/{expenseId}` | creator, payer or OWNER | – | `204` (soft delete) |
| `GET /plans/{planId}/balances` | member | – | see below |
| `GET /plans/{planId}/balances/with/{userId}` | member | – | `{"with": UserSummary, "net": Money, "items": [{"type": "EXPENSE"\|"SETTLEMENT", "id", "title"?, "date", "effect": Money /* signed, my view */}]}` — the audit trail behind one pairwise number, newest first: every non-deleted expense where one paid and the other has a non-zero share, and every CONFIRMED settlement between the two (`title` = its note, `date` = when confirmed); `net` = sum of `effect`. `userId` must be or have been a member (`404 USER_NOT_FOUND`); yourself → `400` (field `userId`) |
| `GET /plans/{planId}/spending` | member | – | "who paid what": the plan's total and each person's part; see "Spending response" below |
| `POST /plans/{planId}/settlements` **(idem)** | debtor | `{"toUserId", "amount": Money, "proofMediaId", "note"?}` | `201 Settlement` (`PENDING_CONFIRMATION`) |
| `GET /plans/{planId}/settlements?status=&cursor=&limit=` | member | – | page of `Settlement`, newest first; `status` = only that status (unknown value → `400 VALIDATION_FAILED`); `limit` 1–100, default 30 (field `limit`) |
| `POST /settlements/{settlementId}/confirm` **(idem)** | creditor | – | `Settlement` (`CONFIRMED`) |
| `POST /settlements/{settlementId}/reject` **(idem)** | creditor | `{"reason"}` | `Settlement` (`REJECTED`) |
| `POST /settlements/{settlementId}/cancel` | debtor | – | `Settlement` (`CANCELLED`) |

### Create / update expense
```jsonc
{
  "title": "Ramen",
  "eventId": "…",                       // optional; omit for plan-level
  "paidBy": "<userId>",                 // must be an ACTIVE member
  "original": { "amountMinor": 3000, "currency": "JPY" },
  "fx": { "rate": "0.0062", "source": "SUGGESTED"|"MANUAL", "asOf": "…" },  // required iff currency ≠ plan currency
  "splitType": "EQUAL",
  "participants": [                     // ONLY the people who share this cost; others owe nothing
    { "userId": "A" }, { "userId": "B" }, { "userId": "C" }
    // EXACT:  { "userId": "A", "amountMinor": 620 }  — amounts in PLAN currency, must sum to the converted total
    // SHARES: { "userId": "A", "shares": 2 }
  ],
  "receiptMediaId": "…"                 // optional
}
```
Server rules:
- Converted amount = `round_half_even(original.amountMinor × rate × 10^(planExponent − originalExponent))`, computed once and stored with the rate (the FX snapshot). Later market changes never alter it.
- EQUAL: remainder cents go one each to the first participants ordered by user id. SHARES: largest-remainder method, ties by user id.
  "Ordered by user id" always means the **canonical lower-case UUID string, compared lexicographically** (= unsigned
  byte order = PostgreSQL uuid order; on iOS sort by `uuidString.lowercased()`). Example: €10.00 EQUAL over A, B, C → 334/333/333 (A lowest id).
- Split fields must match the split type: EQUAL takes neither `amountMinor` nor `shares`; EXACT needs `amountMinor ≥ 0` for every
  participant; SHARES needs `shares ≥ 1` for every participant. A person may appear only once. Otherwise `VALIDATION_FAILED`.
- `fx.rate` is a plain decimal string (no sign/exponent), > 0, at most 10 integer digits and **8 decimals** — more decimals are
  rejected (`VALIDATION_FAILED`), never silently rounded, so the stored snapshot is exactly what the user confirmed.
  `source: "SUGGESTED"` requires `asOf` (the provider's timestamp); `"MANUAL"` may omit it. `/fx/suggested-rate` always returns the
  provider rate already rounded half-even to 8 decimals (so echoing it back is always valid); for very small rates (e.g. VND→KWD)
  that limits precision to 8 decimals, and a rate that would round to 0 is answered with `204` (user enters a manual rate).
- Fields: `title` 1–120 (single line, same text rules as §4); `original.amountMinor` 1…10^12; `original.currency` on the
  allowlist (field `original.currency`); `fx.rate` format → field `fx.rate`, `SUGGESTED` without `asOf` → field
  `fx.asOf`, `source: "NONE"` → field `fx.source`; `fx.asOf` is stored to the microsecond. `participants` ≤ 500, `shares` ≤ 10 000.
  `receiptMediaId`: a READY `RECEIPT` upload of the caller (§5). PATCH replaces the whole expense, so **echo the current
  `receiptMediaId` from `ExpenseDetail` to keep the receipt**; a different id replaces it and leaving it out removes it
  (the old file is deleted either way). Deleting the expense deletes its receipt. A receipt stays editable even when a
  former member is involved.
- `PATCH` replaces the whole expense (absent optional fields are cleared, e.g. no `eventId` = plan level) and needs
  `version` (`400`, field `version`); stale → `409 VERSION_CONFLICT` with `details.currentVersion`. Sending the current
  values keeps `version`. Only the creator, the payer or the plan OWNER may change or delete (`403 FORBIDDEN`).
- `participantCount` counts split rows; `myShare` is the caller's share. `eventTitle` is omitted once the event is deleted.
- Errors: `NO_PARTICIPANTS`, `PARTICIPANT_NOT_MEMBER`, `SPLIT_SUM_MISMATCH`, `FX_RATE_REQUIRED`, `CURRENCY_MISMATCH` (fx given although the expense is in the plan currency), `AMOUNT_TOO_SMALL` (converted amount rounds to 0), `EVENT_NOT_FOUND` (eventId from another plan), `VALIDATION_FAILED`.

### Balances response
```jsonc
{
  "currency": "EUR",
  "me": {
    "net": { "amountMinor": 750, "currency": "EUR" },          // + owed to me overall, − I owe overall
    "totalOwedToMe": { "amountMinor": 2200, "currency": "EUR" },
    "totalIOwe":     { "amountMinor": 1450, "currency": "EUR" },
    "members": [                                                // EVERY other ACTIVE member, even at 0 (former members always have 0, see rules below)
      { "user": UserSummary /* Ben */,  "net": { "amountMinor":  2200, "currency": "EUR" } },  // Ben owes me
      { "user": UserSummary /* Anna */, "net": { "amountMinor": -1450, "currency": "EUR" }, "pendingSettlementId": "…" },
      { "user": UserSummary /* Maya */, "net": { "amountMinor":     0, "currency": "EUR" } }
    ]
  },
  "groupPairs": [ { "from": UserSummary, "to": UserSummary, "amount": Money } ]   // all non-zero pairs, for "others" view
}
```
`members` are ordered by user id (canonical order, see above); `groupPairs` by debtor, then creditor.
Balances are strict pairwise: for each expense, every participant other than the payer owes the payer their share;
per pair the two directions are netted; only `CONFIRMED` settlements reduce a pair. No re-routing via third parties.

Former members: leaving/removal requires a zero balance, and a former member can never gain a new balance —
the payer and every participant of a **new** expense must be ACTIVE (`422 PARTICIPANT_NOT_MEMBER`), and an expense
that involves a former member can no longer change amount, payer, split or participants (`409 EXPENSE_HAS_FORMER_MEMBER`;
title, event link and receipt stay editable). Deleting such an expense is blocked the same way.

### Spending response
```jsonc
{
  "currency": "EUR",
  "total": { "amountMinor": 1300, "currency": "EUR" },   // what was paid for the plan's non-deleted expenses
  "members": [                                            // ordered by user id (canonical order)
    {
      "user": UserSummary,                                // former members carry "isFormerMember": true
      "share":            Money,   // their part: sum of their split rows
      "paidForExpenses":  Money,   // what they paid for expenses
      "paymentsSent":     Money,   // CONFIRMED settlements they paid to others
      "paymentsReceived": Money,   // CONFIRMED settlements others paid to them
      "paidSoFar":        Money,   // paidForExpenses + paymentsSent − paymentsReceived
      "stillToPay":       Money,   // sum of `owes`
      "toGetBack":        Money,   // sum of `owedBy`
      "owes":   [ { "person": UserSummary, "amount": Money } ],   // whom they still have to pay (strict pairwise)
      "owedBy": [ { "person": UserSummary, "amount": Money } ]    // who still has to pay them
    }
  ]
}
```
Every person adds up: `share = paidSoFar + stillToPay − toGetBack`. All amounts are in the plan currency, from the
stored converted amounts only, and ≥ 0 — except `paidSoFar`, which is negative when someone was paid back more than
they paid for the expenses that still exist (an expense deleted or reduced after a confirmed payment; they then owe
that money back, in `owes`). `members` = every ACTIVE member (at 0 if they took part in nothing), plus
anyone else with a share, an expense, a confirmed settlement or an open balance in the plan. `total` never counts
settlements (they only move money back between people). `owes` / `owedBy` are the same pairs as `groupPairs`,
ordered by debtor, then creditor. Errors: `403 NOT_PLAN_MEMBER`, `404 PLAN_NOT_FOUND`.

### Suggested rate
- `from`/`to`: upper-case codes on the currency allowlist, and different (`400`, field `from` / `to`; same currency needs no rate).
- 1 `from` = `rate` `to` (major units), the European Central Bank reference rate via Frankfurter (`source: "ECB"`), rounded
  half-even to 8 decimals so it can be echoed unchanged as `fx.rate` with `source: "SUGGESTED"` and this `asOf`.
  `asOf` = the ECB reference day at 16:00 Frankfurt time (CET/CEST; rates are published on working days, weekends show Friday's).
- `204` when the provider does not quote the pair (ECB covers ~30 currencies — e.g. no VND, KWD, AED), is unreachable,
  or the rate rounds to 0. Answers are cached for 1 h (provider failures for 1 min), so the rate can be up to an hour old.
- A suggestion only: expenses store the rate the user confirmed and never re-read it.

### Settlement
```jsonc
{ "id", "from": UserSummary, "to": UserSummary, "amount": Money, "proofUrl", "note"?,
  "status": "PENDING_CONFIRMATION"|"CONFIRMED"|"REJECTED"|"CANCELLED", "rejectReason"?,
  "createdAt", "decidedAt"?, "version" }
```
Rules:
- The caller is always the debtor (`from`); `toUserId` is the creditor and must be another ACTIVE member (yourself → `400`,
  field `toUserId`; not an active member → `422 PARTICIPANT_NOT_MEMBER` with `details.userIds`; a guest (§6) →
  `422 GUEST_CANNOT_SETTLE` with `details.userIds` — a guest can't confirm a payment until they have an account).
- amount ≤ current pairwise debt from → to (`422 SETTLEMENT_EXCEEDS_BALANCE` with `details.owedMinor`, `details.requestedMinor`;
  a caller who owes the recipient nothing gets this too, with `owedMinor: 0`); `amount.amountMinor` ≥ 1;
  `amount.currency` on the allowlist (field `amount.currency`) and = plan currency (`422 CURRENCY_MISMATCH`).
- `proofMediaId` is required: a READY `PROOF` upload of the caller (§5; `404 MEDIA_NOT_FOUND` / `422 MEDIA_NOT_READY`, field
  `proofMediaId`). `note` ≤ 500 characters, trimmed, newlines allowed; blank = none.
- Only one PENDING settlement per pair (either direction) at a time: `409 SETTLEMENT_ALREADY_PENDING` with
  `details.settlementId` of the pending one.
- confirm/reject: the creditor; cancel: the debtor. Anyone else (incl. other members) → `403 FORBIDDEN`, checked before the
  state; a decided settlement → `409 INVALID_SETTLEMENT_TRANSITION`. `reject` needs `reason` (1–500 characters, field `reason`).
  Unknown settlement, or one of a plan you can't see → `404 SETTLEMENT_NOT_FOUND` / `403 NOT_PLAN_MEMBER` (plan scope, §1).
- Neither party can leave or be removed while the settlement is pending (`409 MEMBER_HAS_OPEN_BALANCE` with
  `pendingSettlementId`, §6): cancel/reject or confirm it first. Parties who left later are shown with `isFormerMember`.
- Creates for one pair are serialised: of two concurrent requests one wins, the other gets `409 SETTLEMENT_ALREADY_PENDING`
  with its id. A confirmation racing a create is seen by it, so a debt is never paid twice.
- Every create/confirm/reject/cancel publishes `SettlementChangedEvent` (chat writes a SYSTEM message, §9).
The balance limit is checked when the settlement is **created**, not again on confirm: if the debt shrank meanwhile (an
expense was deleted), the money still moved, so the pair flips and the creditor now owes the difference.

## 9. Chat (REST)

```jsonc
// ChatMessage
{ "id", "clientMsgId"?, "type": "TEXT"|"IMAGE"|"SYSTEM", "sender": UserSummary? /* omitted for SYSTEM */,
  "body"?, "imageUrl"?, "ref"?: {"type": "EVENT"|"EXPENSE"|"SETTLEMENT"|"MEMBER", "id"}, "createdAt" }
```

| Method & path | Request | Response |
|---|---|---|
| `GET /plans/{planId}/messages?cursor=&limit=` | – | page of `ChatMessage`, newest first; `limit` 1–100, default 50 (field `limit`); the whole history, also from before I joined |
| `POST /plans/{planId}/messages` | `{"clientMsgId", "type": "TEXT"\|"IMAGE", "body"?, "mediaId"?}` | `201 ChatMessage` — REST fallback when the socket is down; a resent `clientMsgId` answers `200` with the original message |
| `POST /plans/{planId}/messages/read` | `{"lastReadMessageId"}` | `204` |

Rules (REST and STOMP alike):
- `clientMsgId` (UUID, required) is generated by the client once per message and makes resends idempotent: the same id
  returns the original message (whatever the new body says) and broadcasts it again — clients dedupe by `id`. An id
  already used in another plan → `400` (field `clientMsgId`).
- `TEXT`: `body` 1–4000 characters (trimmed, newlines allowed, emoji sequences fine; control/bidi-override characters
  → `400`); no `mediaId`. `IMAGE`: `mediaId` = a READY `CHAT_IMAGE` upload of the sender (§5; `404 MEDIA_NOT_FOUND` /
  `422 MEDIA_NOT_READY`, field `mediaId`), `body` = optional caption. `type: "SYSTEM"` cannot be sent (field `type`).
- At most 60 messages per user and minute (REST + STOMP) → `429 RATE_LIMITED` with `Retry-After`.
- `SYSTEM` messages are written by the server (English text snapshot, `ref` for tap-through, no `sender`): an expense
  was added or deleted (`EXPENSE`), a settlement was recorded/confirmed/rejected/cancelled (`SETTLEMENT`), an event was
  added or removed (`EVENT`; one message for the event and the expenses deleted with it, e.g. "… removed “Boat” from
  the itinerary with its 3 expenses"), someone joined/left/was removed (`MEMBER`, `ref.id` = that user). They appear
  shortly after the change (written asynchronously). Edits of expenses and events are only signalled (§10), never
  written to the chat.
- `read`: the message must belong to the plan (`404 MESSAGE_NOT_FOUND`); the marker only moves forward, so calls from
  several devices in any order are fine. It drives `unread.chat` (§6).

## 10. WebSocket (STOMP)

Endpoint: `wss://<host>/ws` (dev `ws://localhost:8080/ws`). CONNECT frame header `Authorization: Bearer <accessToken>`.
Frames the server refuses get an ERROR frame whose `message` header is the error code and whose body is the error
envelope; STOMP then closes the connection: no/invalid token on CONNECT → `UNAUTHENTICATED`; an expired token →
`TOKEN_EXPIRED` (also sent unprompted within ~30 s of expiry; the client refreshes and reconnects); a subscription
the caller may not have → `NOT_PLAN_MEMBER` / `PLAN_NOT_FOUND` / `FORBIDDEN`; a SEND outside `/app/…` → `FORBIDDEN`.
Heartbeats: the server offers 10 s / 10 s.

| Direction | Destination | Payload |
|---|---|---|
| client → server | `/app/plans/{planId}/messages` | `{"clientMsgId", "type": "TEXT"\|"IMAGE", "body"?, "mediaId"?}` |
| client → server | `/app/plans/{planId}/typing` | `{}` (≤ 1 per 3 s per user and plan; extra signals are dropped) |
| server → client | `/topic/plans/{planId}/messages` | `ChatMessage` |
| server → client | `/topic/plans/{planId}/activity` | `{"type": "EVENT_CHANGED"\|"EXPENSE_CHANGED"\|"BALANCES_CHANGED"\|"SETTLEMENT_CHANGED"\|"MEMBER_CHANGED"\|"PLAN_DELETED"\|"TYPING", "entityId"?, "actor": UserSummary}` — a signal to refetch, not the data itself; sent only after the change (incl. the `unread` counts, §6) was committed, so a refetch sees it |
| server → client | `/user/queue/errors` | error envelope: a refused message (`details.clientMsgId`; the connection stays open), or `NOT_PLAN_MEMBER` with `details.planId` when my subscriptions to a plan were dropped |

SUBSCRIBE to `/topic/plans/{planId}/messages|activity` is allowed only for ACTIVE members; besides those only
`/user/queue/errors`. `{planId}` is the lower-case UUID (the server broadcasts to that spelling; destinations match
exactly). The broker sends no RECEIPT for SUBSCRIBE; a SUBSCRIBE carrying a `receipt` header that is refused gets
that value back as the ERROR's `receipt-id`, so the client knows which subscription to drop. On `PLAN_DELETED`, or when the caller leaves or is removed, the server drops their subscriptions
to that plan (and says so on `/user/queue/errors`); the connection stays open for other plans.
Activity signals (`entityId` = the changed entity):
- `EXPENSE_CHANGED` — an expense was added, edited or deleted (`entityId` = the expense). With
  `BALANCES_CHANGED` (no `entityId`) whenever balances may have moved: added, deleted, or an edit of amount, currency,
  rate, payer or split (a title, note, receipt or event-link edit does not). An expense change can also change an
  event's `expenseTotal`: refetch the itinerary on `EXPENSE_CHANGED` too.
- `SETTLEMENT_CHANGED` — any settlement transition; `BALANCES_CHANGED` too when it is confirmed.
- `EVENT_CHANGED` — an event was added, edited (fields, who is going, photos) or removed. Removing an event whose
  expenses were moved to plan level or deleted adds one `EXPENSE_CHANGED` without `entityId` (refetch the list), plus
  `BALANCES_CHANGED` if any were deleted.
- `MEMBER_CHANGED`, `PLAN_DELETED`, `TYPING`.
A request that changes nothing sends no signal. Signals are sent shortly after the change (asynchronously) and may
arrive in any order.
The broker runs in-process (one backend node); scaling out needs a STOMP broker relay.

## 11. Error codes

| HTTP | Code | When |
|---|---|---|
| 400 | `VALIDATION_FAILED` | Bean validation (`details.fieldErrors`) / malformed JSON. Other malformed-request errors (wrong HTTP method, unsupported content type …) keep their HTTP status (405, 415 …) with this code |
| 400 | `OTP_INVALID` | Wrong code |
| 401 | `UNAUTHENTICATED` | Missing/invalid token |
| 401 | `TOKEN_EXPIRED` | Access token expired → refresh |
| 403 | `FORBIDDEN` | Member but not allowed (e.g. non-owner deleting plan) |
| 403 | `NOT_PLAN_MEMBER` | Not an ACTIVE member of the plan |
| 403 | `INVITE_NOT_VALID_FOR_USER` | REMOVED member using an invite created before their removal |
| 404 | `MESSAGE_NOT_FOUND` | `lastReadMessageId` is not a message of this plan |
| 404 | `USER_NOT_FOUND`, `PLAN_NOT_FOUND`, `EVENT_NOT_FOUND`, `EXPENSE_NOT_FOUND`, `SETTLEMENT_NOT_FOUND`, `INVITE_NOT_FOUND`, `MEDIA_NOT_FOUND` | |
| 404 | `NOT_FOUND` | No such endpoint (unknown path) |
| 409 | `HANDLE_TAKEN` | Handle already used |
| 409 | `VERSION_CONFLICT` | Stale `version`; `details.currentVersion` |
| 409 | `MEMBER_HAS_OPEN_BALANCE` | Leave/remove with a non-zero balance or a pending settlement |
| 409 | `OWNER_MUST_TRANSFER` | Owner leaving while others remain |
| 409 | `GUEST_IN_USE` | Removing a guest who is in expenses |
| 409 | `INVALID_SETTLEMENT_TRANSITION` | e.g. confirming a cancelled settlement |
| 409 | `SETTLEMENT_ALREADY_PENDING` | A pending settlement already exists for this pair (either direction) |
| 409 | `PLAN_CURRENCY_LOCKED` | Changing plan currency after expenses/settlements exist |
| 409 | `EXPENSE_HAS_FORMER_MEMBER` | Changing money fields of an expense that involves a former member |
| 409 | `REQUEST_IN_PROGRESS` | Same `Idempotency-Key` still being processed |
| 410 | `OTP_EXPIRED`, `INVITE_EXPIRED`, `INVITE_REVOKED`, `PLAN_PURGED` | |
| 422 | `IDEMPOTENCY_KEY_REUSED` | Same key, different request |
| 422 | `CONFIRMATION_MISMATCH` | Typed plan title doesn't match |
| 422 | `SPLIT_SUM_MISMATCH`, `NO_PARTICIPANTS`, `PARTICIPANT_NOT_MEMBER` | Expense split problems; `PARTICIPANT_NOT_MEMBER` also for event attendees (§7) |
| 422 | `FX_RATE_REQUIRED`, `CURRENCY_MISMATCH`, `AMOUNT_TOO_SMALL` | FX / currency problems (`CURRENCY_MISMATCH`: a rate sent for a plan-currency expense, or a settlement not in the plan currency) |
| 422 | `SETTLEMENT_EXCEEDS_BALANCE` | Paying more than owed |
| 422 | `MEDIA_NOT_READY` | Upload not completed |
| 422 | `EVENT_OUTSIDE_PLAN_DATES` | Event day outside plan dates |
| 422 | `GUEST_CANNOT_SETTLE` | Settling up with a guest (no account yet) |
| 429 | `OTP_TOO_MANY_ATTEMPTS`, `RATE_LIMITED` | `Retry-After` header set |
| 500 | `INTERNAL_ERROR` | Unexpected; `traceId` for support |
| 503 | `SMS_UNAVAILABLE` | The SMS provider could not be reached or failed, or the hourly SMS budget is used up (`otp/request`); `Retry-After` set; offer email |

## 12. Push notifications

| Method & path | Who | Request | Response |
|---|---|---|---|
| `PUT /devices` | me | `{"token", "environment": "SANDBOX"\|"PRODUCTION"}` (Debug builds: `SANDBOX`) | `204`. `token` = the APNs device token as hex, even length, 32–200 chars, any case, else `400` on field `token`. A token registered by someone else moves to me (last sign-in on that device wins) and their queued notifications for it are dropped. I keep my newest 10 devices |
| `POST /devices/unregister` | me | `{"token"}` | `204`, also when the token is unknown or not mine (then nothing changes) |
| `GET /plans/{planId}/notifications` | member | – | `{"muted": false}` |
| `PUT /plans/{planId}/notifications` | member | `{"muted": true}` | `{"muted": true}`; `muted` required (`400`) |

- **The app** registers its token whenever notifications are allowed (iOS settings) and on every launch while they
  are; it calls `POST /devices/unregister` **before** `POST /auth/logout` and when the user turned notifications off.
  Tokens travel only in bodies, never in URLs (those get logged). The server never learns the iOS permission
  itself — no registered device, no pushes. Known gap: a sign-out that never reached the server leaves the device
  registered until it registers for someone else (the app also unregisters from APNs on sign-out, which retires the
  token).
- **What notifies whom** (never the one who did it; edits don't notify; membership and mute are checked again when
  sending, so former members and muted plans get nothing; a mute is kept when leaving and rejoining):
  chat TEXT/IMAGE → all other members (`CHAT`); expense added (`EXPENSE`) or deleted (`PLAN`); event added (`EVENT`)
  or removed (`PLAN`); member joined (`PLAN`); plan deleted (`PLAN`); payment recorded → only its creditor,
  confirmed/rejected → only its debtor, cancelled → only its creditor (`SETTLEMENT`).
- **Texts** are English snapshots: title = the plan's title, body e.g. `Anna: See you at 8!`, `Ben added “Taxi” ·
  EUR 24.00`, `Ben says they paid you EUR 32.00. Check the proof and confirm.` Message previews are cut at 180
  characters. (The user hides previews with iOS's own "Show Previews" setting.)
- **Payload** (APNs):
  ```jsonc
  { "aps": { "alert": { "title": "Lisbon", "body": "Anna: See you at 8!" }, "thread-id": "<planId>", "sound": "default" },
    "planId": "<planId>", "target": { "type": "CHAT"|"EVENT"|"EXPENSE"|"SETTLEMENT"|"PLAN", "id"?: "<uuid>" } }
  ```
  `thread-id` groups a plan's notifications; `apns-collapse-id` = a per-notification id, so a retried send replaces
  rather than repeats. Tapping opens the target in its plan (`PLAN`: the plan screen; a plan that is gone shows
  "Plan not available").
- **Delivery** is asynchronous (seconds), at least once (a server crash mid-send can repeat one); a failing send is
  retried with backoff (30 s doubling, ≤ 1 h, 8 attempts) to the devices that didn't get it; tokens the provider
  rejects are forgotten. A change replayed within 7 days queues nothing twice. Server setting `PUSH_PROVIDER`: `none` (default: nothing is sent) |
  `log` (dev/test: logged without token or text) | `apns` (not built yet — needs an Apple Developer account).
