# Build brief: StockMesh account service and website (Laravel + MySQL)

> **To the agent:** this brief is self-contained, and you do not have access to the mobile app's code. **Section 3 is a binding contract**: a released Flutter app already calls these endpoints, so the paths, field names, JSON types and error codes must match exactly. Where the brief says "must", the app depends on it. Where it says "should", use your judgement. If something is ambiguous, choose the option that keeps the app working, write the choice down in `DECISIONS.md`, and carry on.

---

## 1. What StockMesh is (context)

StockMesh is an **offline-first inventory, point-of-sale and credit app** for small shops in Nigeria: provision stores, pharmacies, boutiques and phone accessory shops. It runs on Android phones and on Windows PCs.

- **One device is the main phone (the "Hub").** It holds the authoritative database and runs a local server. Other phones and PCs in the shop pair with it by QR code and sync over the shop's Wi-Fi or the Hub's hotspot. **No internet is needed for daily work.**
- **All business data stays on the shop's devices:** stock, sales, customers, staff, prices and PINs. **The backend never receives any of it, and must never ask for it.**
- **Money is Naira (₦).**

**The backend has exactly one job for the app:** proving that the business owner controls an email address, with 6-digit email codes (OTPs), in three flows:

1. **Registration:** creating the business account.
2. **Owner PIN reset:** "Forgot PIN".
3. **Owner email change.**

**Beyond the app, you are also building:**

- the public **marketing and landing website**;
- the **download page** for the Android APK and the Windows installer;
- the **legal pages** (privacy policy, terms) and a **web account-deletion flow**, both needed for the Google Play listing;
- a small **admin panel** for the product owner.

---

## 2. Tech stack and project setup

- **Laravel 12** (or the latest stable), **PHP 8.3+**, **MySQL 8**. Use **Pest** for tests. Use Blade, Tailwind CSS and Vite for the website.
- **One Laravel app** serves:
  - the JSON API under `/v1/*`, which the mobile app calls;
  - the public website at `/`, `/download`, `/privacy`, `/terms`, `/support`, `/delete-account`;
  - the admin panel under `/admin`. **Filament** is recommended.
- The API is stateless: no Sanctum tokens and no sessions on `/v1/*`. It is called only by the mobile app, so CORS is not needed.
- **Email:** use Laravel Mail with SMTP or an API driver configured in `.env`, such as Mailgun, Amazon SES, Postmark or Zoho. Production must use a real transactional provider with SPF, DKIM and DMARC set up, because OTP mail must not land in spam.
- Production must serve HTTPS only.
- **Configuration in `.env`:**
  - `APP_URL`, `MAIL_*`, `DB_*`;
  - `STOCKMESH_SUPPORT_EMAIL`, `STOCKMESH_ADMIN_EMAILS`;
  - the OTP limits below, as config values with the defaults shown.

---

## 3. THE CONTRACT: account API the app already calls

### 3.1 How the app calls the API

- **Base URL:** the app is built with `--dart-define=STOCKMESH_API_URL=https://api.example.com`, and the app itself appends `/v1/...`. Document the base URL to give the app owner **without** `/v1` or a trailing slash.
- **Method:** every call is `POST`, with headers `Content-Type: application/json` and `Accept: application/json`, and a JSON body.
- **Timeout:** the client gives up after **20 seconds**. Every endpoint, including sending the email, must respond well within that. Aim for under 10 seconds.
- **Status codes:** any **2xx** status means success. Any other status must return the **error body in section 3.3**.
- **Field names** are `snake_case`. The app trims and lower-cases emails, but **you must also normalise emails** (trim and lower-case) on every input.
- **Connectivity check:** before calling, the app checks it has internet by looking up the public host `one.one.one.one` in DNS. You don't need to do anything for this.

### 3.2 JSON types: the app crashes on the wrong type

The app parses responses with strict casts. **A wrong type breaks the app.**

| Field | Type | **Must** be |
|---|---|---|
| `request_id` | string | A string, such as `"req_01J9…"` or a UUID. Never a number. |
| `account_id` | string | A string, such as `"acct_01J9…"` (ULID/UUID). **Never a MySQL auto-increment integer.** Store a separate public string ID. |
| `masked_email` | string | First character, then `***`, then `@domain`. For example `"ada@example.com"` becomes `"a***@example.com"`. Match this exactly; the app uses the same rule. |
| `expires_in` | integer | Whole seconds until the current code expires. A JSON integer (`600`), not `"600"` and not `600.0`. |
| `resend_in` | integer | Whole seconds until a resend is allowed. |
| `resends_left` | integer | Resends still allowed in the current window (0–5). |
| `retry_after_seconds` | integer or absent | A JSON **integer**, never a string or float. Round up. |

### 3.3 Error body (every non-2xx response)

```json
{ "error": { "code": "RESEND_COOLDOWN", "retry_after_seconds": 42, "message": "optional text for logs" } }
```

| `code` | When | HTTP | `retry_after_seconds` |
|---|---|---|---|
| `EMAIL_TAKEN` | Registration or email change to an address a **verified** account already uses | 409 | – |
| `EMAIL_NOT_FOUND` | PIN reset where `email` ≠ the account's registered email, or `account_id` unknown | 404 | – |
| `INVALID_OTP` | Wrong code | 400 | – |
| `OTP_EXPIRED` | Code older than its lifetime, or replaced by a resend | 410 | – |
| `TOO_MANY_ATTEMPTS` | 5th wrong code on a request, **and** every verify while locked | 429 | **required** (seconds of lock left) |
| `RESEND_COOLDOWN` | Resend sooner than 60 s after the last send | 429 | **required** |
| `TOO_MANY_RESENDS` | 6th resend in a rolling 30 minutes | 429 | **required** (until the oldest resend leaves the window) |
| `NOT_FOUND` | Unknown, already-used, superseded or expired-and-pruned `request_id` | 404 | – |
| `VALIDATION` | Bad or missing fields | 422 | – |
| `EMAIL_SEND_FAILED` | The mail provider refused or timed out | 503 | – |
| `RATE_LIMITED` | Per-IP or per-email throttle on *start* calls (section 3.6) | 429 | recommended |

**How the app treats codes:** `VALIDATION`, `EMAIL_SEND_FAILED`, `RATE_LIMITED`, and any code not in the table, all show the user the same generic message ("We couldn't send the email right now. Please retry."). The app validates fields itself before sending, so `VALIDATION` should be rare. Always use the exact code strings in the table.

**Laravel specifics:**
- Override the default validation and exception rendering for `/v1/*`, so that *every* error, including 404s on unknown routes, 405s, throttle hits and 500s, is returned in the shape above. Never return HTML or Laravel's default `{"message":…,"errors":…}`.
- 500s use code `SERVER_ERROR` and must not leak the exception message.

### 3.4 The ticket response (every *start* and *resend* call returns it on success)

```json
{ "request_id": "req_01J9ZK…", "masked_email": "a***@example.com", "expires_in": 600, "resend_in": 60, "resends_left": 5 }
```

- On *start*, `resends_left` is 5.
- After a resend, it is 5 minus the number of resends in the last 30 minutes.

### 3.5 OTP rules (the app's demo mode enforces exactly these; match them)

| Rule | Value |
|---|---|
| Code | 6 random digits from a CSPRNG (`random_int`), with leading zeros allowed (`"004213"`) |
| Lifetime | **10 minutes** from when that code was sent |
| Single use | A successful verify **finishes** the request. Any later call with that `request_id` returns `NOT_FOUND`. |
| Resend | Makes a **new** code and invalidates the previous one. It restarts the 10-minute lifetime and resets the wrong-attempt counter. |
| Resend cooldown | **60 s** since the last send (the first send counts) → otherwise `RESEND_COOLDOWN` |
| Resend cap | **5 resends** per request in a **rolling 30 minutes** → otherwise `TOO_MANY_RESENDS` |
| Wrong attempts | The **5th** wrong code locks the request for **15 minutes** (`TOO_MANY_ATTEMPTS`), then resets the counter to 0. While locked, every verify returns `TOO_MANY_ATTEMPTS` with the time remaining. |
| Order of checks on verify | 1) request exists, else `NOT_FOUND`; 2) not locked, else `TOO_MANY_ATTEMPTS`; 3) not expired, else `OTP_EXPIRED`; 4) code matches, else `INVALID_OTP` / `TOO_MANY_ATTEMPTS` |
| Storage | Store **only a hash** of the code (`hash_hmac('sha256', code, APP_KEY)`) and compare with `hash_equals`. Never log codes or full request bodies. |
| OTP input | Must be exactly 6 digits, or `INVALID_OTP`. A wrong-format code counts as a wrong attempt. |
| Pruning | A scheduled command deletes finished requests and requests older than 24 h |

### 3.6 Abuse limits ("should"; tune them in config)

- **Start calls:** at most **5 per IP per 10 minutes** and **3 per email per 10 minutes** → `RATE_LIMITED` (429), with `retry_after_seconds`.
- **Verify calls:** at most **30 per IP per 10 minutes**, on top of the per-request lock.
- Use Laravel `RateLimiter` with your own response renderer, so throttle responses use the error shape in section 3.3.

### 3.7 Email sending

- Send the OTP email **synchronously** during the request, with a provider timeout of **10 s or less**, so failures can be reported to the app.
- If sending fails: return `EMAIL_SEND_FAILED` (503). **Do not count it as a resend**, and do not create or update the request. On *start*, roll back the new request.
- Emails must be branded (section 6), short, mobile-friendly HTML with a plain-text part. Templates:
  - **Registration:** subject `"Your StockMesh code: 123456"`. Body: "Use this code to finish creating {business_name} on StockMesh: **123456**. It expires in 10 minutes. If you didn't request this, ignore this email."
  - **PIN reset:** "Someone asked to reset the Owner PIN for {business_name}. Code: **123456** (10 minutes). If this wasn't you, you can ignore this email — your PIN is unchanged."
  - **Email change:** sent to the **new** address with the code. After a successful change, also send a **notice to the old address**: "The owner email for {business_name} was changed to n***@example.com on {date}. If this wasn't you, contact {support_email}."
  - **Never include anything else** about the business.

### 3.8 Endpoints (nine in total)

#### Registration

**`POST /v1/registrations`**

```json
{ "first_name": "Ada", "last_name": "O'Neil", "business_name": "Ada Stores", "store_name": "Main shop",
  "email": "ada@example.com", "phone": "+2348012345678", "device_id": "0190f5c2-7c1e-7e4a-9d2b-3f1a2b4c5d6e" }
```

- **Validation:**
  - every field is required;
  - names are 1–50 characters, and letters, spaces, hyphens and apostrophes are allowed (for example O'Neil, Ade-Bayo);
  - `business_name` and `store_name` are 2–80 characters;
  - `email` must be a valid email of at most 254 characters;
  - `phone` is a string of 7–20 characters (the app sends it normalised; store it as given);
  - `device_id` is a string of at most 64 characters.
- **There is no PIN field. Reject any request containing `pin`** with `VALIDATION`, and never store one.
- **Flow:**
  - If a **verified** account already has this email → `EMAIL_TAKEN`.
  - A *pending* registration for the same email doesn't block: create a new request and mark older pending requests for that email as superseded (they return `NOT_FOUND` from then on).
  - Store the registration details on the pending request, email the code, and return the ticket (200 or 201).

**`POST /v1/registrations/{request_id}/resend`**

- Body `{}`. Returns a new ticket, or a section 3.3 error.

**`POST /v1/registrations/{request_id}/verify`**

- Body `{ "otp": "123456" }`.
- On success, **in one DB transaction**:
  - re-check that the email isn't verified elsewhere, else `EMAIL_TAKEN` (covers two pending sign-ups racing);
  - create the `accounts` row (status `active`) with a new public string ID;
  - mark the request finished.
- Returns `{ "account_id": "acct_01J9…" }`.

#### Owner PIN reset

**`POST /v1/pin-resets`**

- Body `{ "account_id": "acct_01J9…", "email": "ada@example.com" }`.
- **`email` must equal the account's current registered email** (case-insensitive), else `EMAIL_NOT_FOUND`. A suspended or deleted account also returns `EMAIL_NOT_FOUND`.
- The code goes to the **registered** address. Returns a ticket.

**`POST /v1/pin-resets/{request_id}/resend`**

- Body `{}`. Returns a ticket.

**`POST /v1/pin-resets/{request_id}/verify`**

- Body `{ "otp": "123456" }`.
- Returns **any 2xx** (use `{ "ok": true }`); the app ignores the body. The new PIN is set **on the phone**; the server never sees PINs. Record the event in the audit log (section 4).

#### Owner email change

**`POST /v1/email-changes`**

- Body `{ "account_id": "acct_01J9…", "new_email": "new@example.com" }`.
- Unknown or inactive account → `NOT_FOUND`.
- `new_email` used by another verified account → `EMAIL_TAKEN`.
- `new_email` the same as the current email → `VALIDATION`.
- The code goes to the **new** address. Returns a ticket.

**`POST /v1/email-changes/{request_id}/resend`**

- Body `{}`. Returns a ticket.

**`POST /v1/email-changes/{request_id}/verify`**

- Body `{ "otp": "123456" }`.
- On success, in a transaction: re-check that the new address isn't taken (else `EMAIL_TAKEN`), replace the account's email, and free the old address so it can be registered again.
- Then notify the old address (section 3.7), audit-log the change, and return `{ "ok": true }`.

### 3.9 Things the backend must never do

- Never accept, store or return a **PIN**, stock, sales, customer, staff or any other business data.
- Never return business details from the API beyond what the section 3.2 ticket fields show (the masked email). None of these endpoints may be usable to look up account information.
- **`account_id` is not a secret:** every paired device in the shop holds it. **The email code is the only authorisation.** So never accept a PIN-reset `email` other than the registered one.

---

## 4. Database (MySQL 8, utf8mb4)

Suggested tables. Adjust as needed, but keep the guarantees.

- **`accounts`**:
  - `id` (bigint PK, internal), `public_id` (char 26 ULID, unique; this is the `account_id`);
  - `email` (varchar 254, **unique**, stored lower-case);
  - `first_name`, `last_name`, `business_name`, `store_name`, `phone`, `registered_device_id`;
  - `status` enum(`active`, `suspended`, `deleted`), `email_verified_at`;
  - timestamps, `deleted_at`.
  - On deletion, scrub the personal fields.
- **`otp_requests`**:
  - `id` (bigint), `public_id` (the `request_id`, unique);
  - `kind` enum(`registration`, `pin_reset`, `email_change`, `account_deletion`);
  - `account_id` (nullable FK), `email` (the destination), `payload` (JSON: registration fields or the new email);
  - `code_hash`, `sent_at`, `attempts` (tinyint), `locked_until` (nullable), `status` enum(`pending`, `finished`, `superseded`);
  - `ip`, `user_agent`, timestamps.
- **`otp_resends`:** `otp_request_id`, `sent_at`. This table drives the rolling 30-minute window; alternatively, keep a JSON array on the request.
- **`audit_logs`:** `account_id`, `event` (`registered`, `pin_reset_verified`, `email_changed`, `deletion_requested`, `deleted`, `suspended` and so on), `meta` JSON with no codes, `ip`, `created_at`.
- **`app_releases`:** `platform` enum(`android`, `windows`), `version` (such as 1.0.0), `build_number`, `file_path` (storage disk), `file_size`, `sha256`, `min_os` (such as "Android 8.0" / "Windows 10"), `release_notes` (markdown), `is_latest` bool, `published_at`.
- **`support_messages`:** name, email, business, message, `ip`, `handled_at`.

**Uniqueness and concurrency:**
- Enforce email uniqueness with the DB unique index *and* the transaction re-check.
- Lock the request row (`lockForUpdate`) during verify and resend, so concurrent calls can't double-count attempts or resends.

---

## 5. Website: pages and content

All pages share one layout: a header with the logo, nav (Features, How it works, Download, FAQ, Support) and a primary "Download" button; and a footer. They are responsive from 360 px to 1440 px+, fast (Lighthouse ≥ 90 on every category), and accessible (WCAG AA contrast, keyboard navigation, alt text). Add SEO meta, Open Graph and Twitter cards (using the logo and the feature graphic), a sitemap.xml, robots.txt and a favicon set.

### 5.1 Landing page `/`

1. **Hero:**
   - headline **"Your shop, in sync — even offline."**;
   - subtext "Sell, track stock and know who owes you — on all your shop's phones and your PC, with or without internet.";
   - buttons **Download for Android** (primary) and **Download for Windows** (secondary), linking to `/download#android` and `/download#windows`;
   - beside them, a phone mockup and a laptop mockup showing app screens (use the screenshots in `resources/brand/screens/` when present, otherwise tasteful placeholders).
2. **Trust strip:** "Works offline" · "Your data stays in your shop" · "Made for Nigerian retail" · "₦ built in".
3. **Three benefits:**
   - *Works offline*: "Keep selling when the network drops. Everything saves on the phone."
   - *Syncs over your shop Wi-Fi*: "Pair staff phones by QR code. Sales and stock update on every device in seconds."
   - *Your data stays with you*: "No cloud. Your sales, stock and customers never leave your devices."
4. **How it works, in 3 steps:** 1) Sign up on your main phone (email code); 2) Add staff phones by scanning a QR code; 3) Start selling — reports update live.
5. **Feature grid (8 tiles):**
   - Fast selling with barcode scan;
   - Split, part and credit payments;
   - Stock across multiple stores (purchases, transfers, adjustments, stock counts);
   - Customers and suppliers ledgers — "know who owes you";
   - Reports and CSV export;
   - Staff roles and permissions with PIN sign-in;
   - Password-encrypted backups;
   - Windows PC version — a PC can be the main device.
6. **Screens showcase:** a carousel or grid of app screenshots with captions.
7. **Security section:** encrypted device-to-device sync; PINs never leave the device; the internet is used only to verify the owner's email.
8. **Pricing:** **hidden behind a config flag**, off by default. When on, a Free / Pro layout using placeholder copy from config.
9. **FAQ:**
   - Does it need internet? (Only to sign up, reset the Owner PIN or change email.)
   - What happens if my main phone is lost? (Restore from your encrypted backup.)
   - How many phones can I connect?
   - Is my data uploaded anywhere? (No.)
   - Does it work on iPhone? (Not yet: Android and Windows.)
   - How do I move to a new phone?
   - Can staff see my profits? (Only with permission.)
10. **Final CTA band** in green, with the two download buttons.
11. **Footer:** logo, short description, links (Download, Privacy, Terms, Delete account, Support), and "© {year} StockMesh".

### 5.2 Download page `/download`

- Read **`app_releases` where `is_latest`**, one per platform. Show the version, release date, file size, minimum OS, a **SHA-256 checksum** with a copy button, and the release notes.
- **Android section (`#android`):** a big download button for the APK. Steps:
  1. tap Download;
  2. open the file;
  3. allow "Install unknown apps" for your browser when asked;
  4. Install.

  Add a QR code linking to this section, so desktop visitors can scan it with their phone. Add a note: "Google Play listing coming soon" (a config flag swaps in the Play badge and link).
- **Windows section (`#windows`):** a download button for `StockMesh-Setup-x.y.z.exe`. Steps:
  1. run the installer;
  2. if Windows SmartScreen shows "Windows protected your PC", click **More info → Run anyway** (until the installer is code-signed);
  3. when Windows Firewall asks, allow StockMesh on **private networks**, so phones can connect.
- Serve downloads through a controller that streams from storage with the right `Content-Type`, `Content-Disposition` and `Content-Length`, and counts downloads per release. APK MIME type: `application/vnd.android.package-archive`.
- **Optional JSON endpoint for future app versions** (the current app does **not** call it): `GET /v1/releases/latest?platform=android|windows`, returning `{ "version", "build_number", "url", "sha256", "size", "notes", "published_at" }`. Write it, test it and document it, but mark it "not yet used by the app".

### 5.3 Legal and support pages (required before a Play Store listing)

- **`/privacy`: a privacy policy** that accurately says:
  - **what the server stores:** the owner's name, business and store name, email, phone, a device identifier and request logs;
  - **why:** account verification;
  - **what never leaves the shop's devices:** business data;
  - **app permissions:** camera (barcode and QR scanning), contacts (optional import of customers and suppliers, kept on the device), local network (device sync), notifications;
  - **retention:** pending sign-up requests are deleted after 24 h; audit logs are kept for 12 months;
  - **the user's rights:** access, correction and deletion, with deletion via `/delete-account`;
  - **a contact email.**

  Write it in plain English, mention compliance with **Nigeria's NDPA 2023**, and leave clear `TODO:` markers for the legal entity name and address.
- **`/terms`: terms of use** (template with `TODO:` markers).
- **`/support`:** a contact form (name, email, business, message) with server-side validation, a honeypot field and rate limiting. Store each message, email it to `STOCKMESH_SUPPORT_EMAIL`, and show a success state. Also link the FAQ.
- **`/delete-account`: web account deletion**, because Google Play requires a web deletion path for any app that creates accounts:
  1. the user enters the registered email;
  2. if an active account exists, email a 6-digit code (same OTP rules, kind `account_deletion`); **always show the same "If an account exists, we've sent a code" message**, so the page can't be used to discover emails;
  3. the user enters the code;
  4. the account is deleted: status `deleted`, personal fields scrubbed, email freed, and the deletion audit-logged.

  Explain on the page that this deletes the **online account only**. Business data lives on the user's devices and is removed by uninstalling the app or using in-app options.

### 5.4 Admin panel `/admin` (Filament)

- **Access:** only for emails listed in `STOCKMESH_ADMIN_EMAILS`. Use password login plus TOTP 2FA.
- **Accounts:** list and search (email, business, phone, status, created); a detail view with the audit log; actions **Suspend / Reactivate / Delete (scrub)**.
- **OTP requests:** a read-only list of recent requests (kind, masked email, status, attempts, resends, IP), with no codes. Add a filter for locked requests.
- **Releases:** upload a new APK or installer (a direct upload, or a path on the storage disk). The admin computes the SHA-256 and size, edits notes, and has a "Make latest" button.
- **Support messages:** a list, with a "mark handled" action.
- **Dashboard widgets:** sign-ups per day, verification rate (verified ÷ started), downloads per platform, and email send failures.

---

## 6. Brand and design system (use it everywhere: website, emails, admin theme)

The mobile app was designed in Google Stitch with the design system below. **Match it** so the website and the app feel like one product.

**Logo.** The mark is the Material Symbols **`inventory_2`** glyph (a filled storage box) in primary green, beside the wordmark **"StockMesh"** in Inter Bold. The app icon is a white mark on a green rounded square (corner radius about 22%). The "logo tile" is the green mark on a white rounded square (corner radius about 25%) with a 1px `#BDCABA` border.

The owner will copy these files into **`resources/brand/`**. Use them, and fall back to rendering the Material Symbols glyph if a file is missing:
- `logo_mark.png` (1024, green mark, transparent);
- `app_icon.png` (1024);
- `play_store_icon.png` (512);
- `splash_logo.png` (logo tile, 288);
- optional `screens/*.png` app screenshots;
- optional `feature_graphic.png` (1024×500).

Generate the favicon set from `app_icon.png`.

**Colours (Material 3 roles):**

| Role | Hex |
|---|---|
| primary | `#006B2C` (on-primary `#FFFFFF`) |
| primary-container | `#00873A` |
| inverse-primary / accent | `#62DF7D` |
| secondary (links, info) | `#0051D5` |
| tertiary (charts and analytics only) | `#712AE2` |
| error | `#BA1A1A` on `#FFDAD6` |
| warning (low stock) | `#B45309` on `#FEF3C7` |
| offline/neutral | `#64748B` on `#E2E8F0` |
| background / surface | `#F8F9FF` |
| card | `#FFFFFF` |
| surface-container low / mid / high | `#EFF4FF` / `#E5EEFF` / `#DCE9FF` |
| text | `#0B1C30` (secondary text `#3E4A3D`) |
| outline / outline-variant | `#6E7B6C` / `#BDCABA` |
| inverse-surface (dark bands, footer) | `#213145` |

**Type: Inter** (self-host the font files, don't hotlink Google Fonts).

| Style | Size / line height | Weight |
|---|---|---|
| Display | 48/56 | 700, tracking −0.02em |
| Headline | 32/40 (24/32 on mobile) | 600 |
| Title | 18/24 | 600 |
| Body | 16/24 | 400 |
| Label | 12/16 | 500, uppercase, +0.05em |

Prices and numbers use tabular figures (`font-variant-numeric: tabular-nums`).

**Shape and spacing:**
- An 8 px grid, with 16 px mobile margins.
- Card radius 16 px; inputs and buttons 8 px; big CTAs and sheets 24 px; pills fully rounded.
- Cards are white, with a 1px `#BDCABA` border at 30% opacity and shadow `0 1px 3px rgba(0,0,0,.05)`. Floating elements use `0 8px 20px rgba(0,0,0,.08)`.
- The overall look is flat but layered: **no heavy gradients, no glassmorphism**.
- Primary buttons are green, 56 px tall, with a bold label.
- Icons: Material Symbols Rounded.

**Voice:** plain, confident and friendly. Write for a shop owner, not a developer. Avoid jargon such as "Hub", "sync engine" or "mesh". Say "main phone", "your shop's phones", "works without internet". Sample names and products for mockups: Chidi Okafor, Aisha Bello, Tunde Adeyemi; Indomie Chicken 70g, Peak Milk Tin 400g, Golden Penny Semovita 1kg, Dangote Sugar 500g, Coke 50cl PET.

**Emails:** a 600 px max width, a white card on `#F8F9FF`, the logo tile at the top, the code in large monospace digits with letter spacing, and a footer with the support email. No images other than the logo.

---

## 7. Security and operations checklist

- HTTPS with HSTS. Security headers: CSP on the website, `X-Content-Type-Options`, `Referrer-Policy`, and `frame-ancestors 'none'`.
- Don't log request bodies on `/v1/*`. Mask emails in logs.
- Hash OTPs (section 3.5). Compare in constant time. Generate codes with a CSPRNG.
- Rate limits (section 3.6). Row locks on verify and resend.
- Scheduler (`schedule:run` via cron):
  - prune OTP requests older than 24 h;
  - prune audit logs older than 12 months;
  - prune support messages older than 24 months.
- `GET /up` health check (the Laravel default).
- Database backups (daily `mysqldump` to off-server storage; document it).
- Error tracking hook (Sentry or similar, optional in `.env`).
- `README.md` with local setup (Docker Compose or Laravel Sail with MySQL 8 and Mailpit), production deploy steps (Forge, Ploi or a plain VPS with Nginx, PHP-FPM and Supervisor), environment variables, and "how to publish a new app release".

---

## 8. Tests (Pest) and acceptance criteria

Write feature tests that cover at least the following. **The build is not done until they all pass.**

1. **Registration happy path:**
   - start returns a ticket with the **exact types** (`request_id` string, ints for the three numbers, masked email format);
   - the email is sent (`Mail::fake`) and contains a 6-digit code;
   - verify returns `account_id` **as a string**;
   - a second verify with the same id returns `NOT_FOUND`.
2. `EMAIL_TAKEN` when an account is verified; a pending registration doesn't block a new one; the superseded request returns `NOT_FOUND`; the verify race returns `EMAIL_TAKEN`.
3. **Resend:**
   - within 60 s → `RESEND_COOLDOWN` with an integer `retry_after_seconds`;
   - after the cooldown → a new code works and the old code returns `INVALID_OTP`;
   - the 6th resend in 30 minutes → `TOO_MANY_RESENDS`.

   Use `Carbon::setTestNow` for time travel.
4. **Attempts:** 4 wrong codes → `INVALID_OTP`; the 5th → `TOO_MANY_ATTEMPTS` (retry about 900 s); even the correct code returns `TOO_MANY_ATTEMPTS` while locked; after 15 minutes the correct code works.
5. **Expiry:** after 10 min and 1 s → `OTP_EXPIRED`.
6. **PIN reset:** a wrong email or unknown account → `EMAIL_NOT_FOUND`; the code goes to the registered email; verify → 2xx.
7. **Email change:** taken → `EMAIL_TAKEN`; the code goes to the new address; after verify, the account email is updated, the old address gets a notice and can be registered again.
8. **Error shape on every failure:** 404 on an unknown route, 405, 422, a throttle 429 and a forced 500 all return `{error:{code}}` JSON, never HTML.
9. A body containing `pin` → `VALIDATION`. No PIN column exists anywhere in the schema.
10. A mail transport failure → `EMAIL_SEND_FAILED`, with no resend consumed and no request left behind.
11. **Website:** `/`, `/download`, `/privacy`, `/terms`, `/support` and `/delete-account` return 200. The deletion flow works and doesn't reveal whether an email exists. The download endpoint streams the latest release with the correct headers.
12. Admin routes are not reachable without admin login.

Also deliver **`scripts/smoke.sh`**: curl calls against a running server that walk through registration, PIN reset and email change. It reads the code from Mailpit's API in local dev. It prints PASS/FAIL per step.

---

## 9. Deliverables (summary)

1. A Laravel 12 repository: the `/v1` API (section 3), the database (section 4), the website (section 5), the admin panel (section 5.4), the brand theme (section 6), tests (section 8), `README.md`, `DECISIONS.md` and `scripts/smoke.sh`.
2. `docs/API.md`: the contract as implemented, kept in step with section 3. Include an OpenAPI 3.1 file `docs/openapi.yaml`.
3. **A short handover note for the app owner:**
   - the production base URL for `STOCKMESH_API_URL` (with no `/v1`, for example `https://api.stockmesh.ng`);
   - how to upload the APK and the Windows installer in the admin panel;
   - the DNS and mail (SPF/DKIM/DMARC) records to add;
   - which `TODO:`s in the legal pages need their input.

**The app owner then rebuilds the apps with:**
```
flutter build apk --release --dart-define=STOCKMESH_API_URL=https://<your-domain>
flutter build windows --release --dart-define=STOCKMESH_API_URL=https://<your-domain>
```

**Out of scope:** syncing or storing business data, payments or subscriptions, push notifications, an iOS app, and any API the app doesn't list in section 3 (apart from the optional releases endpoint).
