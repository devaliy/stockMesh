# StockMesh account API: contract for the backend

The app is offline-first. It contacts a server for only three flows, each verified by an email code (OTP):

1. **Registration**: creating a business account (SRS §2.1).
2. **Owner PIN reset**: "Forgot PIN" on the login screen (SRS §2.3).
3. **Owner email change**: in Company Info / My Account (SRS §2.4.2).

Stock, sales, users and everything else stay on the phones. They sync between phones over local Wi-Fi and never reach this API.

The client is `lib/account/http_account_api.dart`. Until a server exists, the app runs in **demo mode** (`lib/account/mock_account_api.dart`): every code is `123456` and the limits below are enforced in memory.

## Pointing the app at your server

```
flutter run --dart-define=STOCKMESH_API_URL=https://api.example.com
flutter build apk --dart-define=STOCKMESH_API_URL=https://api.example.com
```

With no `STOCKMESH_API_URL` the app uses demo mode. Before each flow, the app checks connectivity by resolving the API host name with DNS.

## Conventions

- Every call is `POST`, with JSON bodies and `Content-Type: application/json`. Field names are `snake_case`.
- Use HTTPS only. The client times out after 20 seconds.
- Any 2xx status means success. Every other status must carry the error body described below.
- Emails arrive trimmed and lower-cased.

### The "ticket" response

Every *start* and *resend* call returns this:

```json
{
  "request_id": "req_01J…",
  "masked_email": "j***@example.com",
  "expires_in": 600,
  "resend_in": 60,
  "resends_left": 4
}
```

| Field | Meaning |
|---|---|
| `request_id` | Opaque id for this OTP request. It is used in the resend/verify paths. |
| `masked_email` | Shown to the user ("We sent a code to j***@example.com"). |
| `expires_in` | Seconds until the current code expires. The SRS requires 600 (10 min). |
| `resend_in` | Seconds until a resend is allowed. The SRS requires 60. |
| `resends_left` | Resends still allowed in the current window. |

### Errors

```json
{ "error": { "code": "RESEND_COOLDOWN", "retry_after_seconds": 42, "message": "optional, for logs" } }
```

| `code` | When | Suggested HTTP status |
|---|---|---|
| `EMAIL_TAKEN` | Registration or email change to an address that already has an account | 409 |
| `EMAIL_NOT_FOUND` | PIN reset: the email does not belong to `account_id` | 404 |
| `INVALID_OTP` | Wrong code | 400 |
| `OTP_EXPIRED` | Code older than 10 minutes (or replaced by a resend) | 410 |
| `TOO_MANY_ATTEMPTS` | 5 wrong codes on one request. Set `retry_after_seconds` (SRS: 15 min lock). | 429 |
| `RESEND_COOLDOWN` | Resend within 60 s of the last send. Set `retry_after_seconds`. | 429 |
| `TOO_MANY_RESENDS` | More than 5 resends in 30 minutes. Set `retry_after_seconds`. | 429 |
| `NOT_FOUND` | Unknown, finished or expired `request_id` | 404 |
| anything else | Shown to the user as a generic server error | 5xx |

`retry_after_seconds` drives the countdowns the user sees. Send it whenever a wait applies.

### Rules the server must enforce

- OTPs are 6 random digits and **single use**: a successful verify ends the request.
- A resend invalidates the previous code and restarts the 10-minute expiry.
- After 5 wrong codes, lock the request for 15 minutes.
- Allow at most 5 resends per rolling 30 minutes, at least 60 s apart.
- Store OTPs hashed and compare them in constant time.
- Rate-limit *start* calls per IP and per email, so the API cannot be used to spam inboxes.

## 1. Registration

### `POST /v1/registrations`

```json
{
  "first_name": "Ada",
  "last_name": "Obi",
  "business_name": "Ada Stores",
  "store_name": "Main shop",
  "email": "ada@example.com",
  "phone": "+2348012345678",
  "device_id": "0190f5c2-…"
}
```

This creates a *pending* account and emails an OTP. It returns a ticket, or `EMAIL_TAKEN`.

**The PIN is never sent to the server.** It stays on the phone as a salted hash.

### `POST /v1/registrations/{request_id}/resend`

The body is `{}`. It returns a new ticket.

### `POST /v1/registrations/{request_id}/verify`

```json
{ "otp": "123456" }
```

```json
{ "account_id": "acct_01J…" }
```

This makes the account active. The phone then creates the business locally and becomes the main phone (the Hub). `account_id` is stored on the phone and synced to the other phones, which need it for PIN reset and email change.

## 2. Owner PIN reset

### `POST /v1/pin-resets`

```json
{ "account_id": "acct_01J…", "email": "ada@example.com" }
```

This emails an OTP to the account's **registered** address. Return `EMAIL_NOT_FOUND` if `email` is not that address. (The app also checks the email against the locally stored company email first.)

### `POST /v1/pin-resets/{request_id}/resend`

The body is `{}`. It returns a ticket.

### `POST /v1/pin-resets/{request_id}/verify`

```json
{ "otp": "123456" }
```

The response is any 2xx; the body is ignored. The new PIN is set **on the phone** after this succeeds and syncs to the other phones as a hash. The server never sees PINs.

## 3. Owner email change

### `POST /v1/email-changes`

```json
{ "account_id": "acct_01J…", "new_email": "new@example.com" }
```

This emails an OTP to **the new address**. Return `EMAIL_TAKEN` if another account already uses it.

### `POST /v1/email-changes/{request_id}/resend`

The body is `{}`. It returns a ticket.

### `POST /v1/email-changes/{request_id}/verify`

```json
{ "otp": "123456" }
```

The response is any 2xx. On success the server replaces the account's email, and from then on the old address no longer works for PIN reset. The phone updates the company email and the Owner's email locally.

**Recommended:** send a notice to the *old* address too, so a hijacked change does not go unnoticed.

## Security notes

- Registration and email change prove control of an inbox. PIN reset proves control of the registered inbox. None of these calls returns business data.
- `account_id` is not a secret: every paired phone holds it. The OTP to the registered inbox is what authorises a PIN reset, so never accept an `email` in `/v1/pin-resets` other than the registered one.
- Do not log OTPs or full request bodies.
