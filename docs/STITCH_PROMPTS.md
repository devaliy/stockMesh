# StockMesh: Google Stitch prompt pack

This pack is for making the product look of StockMesh in Google Stitch: the logo, splash screens, every app screen, the desktop layouts, and the store and marketing graphics.

## How to use this

1. Create **one Stitch project** named "StockMesh".
2. Run **Prompt 0 (Brand brief)** first. Then run the other prompts **in order**, in the same project, so Stitch keeps the style consistent.
3. **Every prompt starts with the STYLE BLOCK.** Copy it in front of each prompt, exactly as written. Stitch follows a repeated style much better than one it has to remember.
4. Ask for **one screen per prompt**, or two at most. If a result drifts, reply in Stitch with a fix such as "Keep everything, but make the primary button green #006B2C and 56px tall".
5. Export each screen (HTML/code and PNG). Put each one in its own folder under `design/stitch/<screen_name>/`, using the names in brackets after each prompt. I will turn them into the Flutter screens.

> **About the logo:** Stitch designs app screens, so it can lay out a logo, but it does not produce real vector logo files. Use **Prompt 1** in Stitch to explore ideas. Then give the **standalone logo prompt (1b)** to an image or vector tool, or to a designer, to get clean SVG files. The deliverables list at the end says exactly which files I need.

---

## STYLE BLOCK (paste at the start of every prompt)

```
STYLE — StockMesh design system (apply exactly):
Product: StockMesh, an offline-first inventory, sales and credit app for small shops in Nigeria (provision stores, pharmacies, boutiques, phone accessory shops). Users: shop owners and attendants, often on mid-range Android phones, in bright shops, sometimes in a hurry. Money is Naira (₦), e.g. ₦12,500.00.
Feel: trustworthy, calm, fast, modern-African-retail; clean like a banking app, friendly not childish. Flat-but-layered surfaces, no heavy gradients, no glassmorphism.
Colors: primary green #006B2C (on-primary #FFFFFF), primary container #00873A, accent green #62DF7D; secondary blue #0051D5 for links/info; tertiary purple #712AE2 only for analytics/charts; error #BA1A1A on #FFDAD6; warning amber #B45309 on #FEF3C7 (low stock); offline slate #64748B on #E2E8F0. Background #F8F9FF, cards #FFFFFF, subtle containers #EFF4FF / #E5EEFF, text #0B1C30, secondary text #3E4A3D, borders #BDCABA.
Type: Inter. Display 48/56 bold; headline 24/32 semibold; title 18/24 semibold; body 16/24; labels 12/16 medium uppercase with letter-spacing for metadata. All prices and quantities use tabular (monospaced) figures.
Shape: 8px spacing grid; screen margin 16px; card radius 16px; inputs and buttons radius 8px; sheets and big CTAs radius 24px; pills fully rounded. Cards: white, 1px border #BDCABA at 30% opacity, shadow 0 1px 3px rgba(0,0,0,0.05).
Touch: minimum target 48px; primary button 56px tall, full width, green, bold label. Icons: Material Symbols Rounded, outlined when inactive, filled when active.
Sync status pill in the top app bar on signed-in screens: green "LIVE", amber "SYNCING", slate "OFFLINE · 3 unsynced".
Mobile frame: Android phone, 412×915. Use realistic Nigerian sample data (names like Chidi Okafor, Aisha Bello, Tunde Adeyemi; products like Indomie Chicken 70g, Peak Milk Tin 400g, Golden Penny Semovita 1kg, Dangote Sugar 500g, Coke 50cl PET).
```

---

## 0. Brand brief (run first)

```
[STYLE BLOCK]
Create a one-page brand board for StockMesh. Show: the product name in Inter Bold; the tagline "Your shop, in sync — even offline."; the full colour palette as labelled swatches with hex codes (primary, containers, secondary, tertiary, warning, error, offline, surfaces, text); the type scale with sample text; button styles (primary filled green, secondary outlined, text button, destructive red); input field states (default, focused, error, disabled); the three sync pills (LIVE, SYNCING, OFFLINE · 3 unsynced); a product card and a low-stock badge; and icon style examples.
```

Folder: `brand_board`

---

## 1. Logo exploration (in Stitch)

```
[STYLE BLOCK]
Design a logo exploration sheet for StockMesh. The idea: several phones in one shop staying in sync with no internet: a "mesh" of connected nodes that also reads as stacked stock/boxes or a shop shelf. Show 6 distinct logo mark concepts on a grid, each with the wordmark "StockMesh" beside it: (1) three connected dots forming a stylised S; (2) an isometric box made of mesh lines; (3) a hexagon of nodes with a centre hub; (4) a shopping bag whose handle is a sync loop; (5) stacked bars that double as signal bars; (6) a monogram "SM" built from connected nodes. Each concept shown in primary green #006B2C on white, white on green, and single-colour black. Marks must stay recognisable at 24px. Flat, geometric, no gradients, no text inside the mark.
```

Folder: `logo_exploration`. Choose a favourite, then use 1b.

### 1b. Standalone logo prompt (for an image/vector tool or designer)

```
Flat vector logo for "StockMesh", an offline inventory and point-of-sale app for small shops. Concept: [paste your chosen concept, e.g. "a hexagon of six connected nodes with a central hub node, suggesting phones syncing around a main phone"]. Geometric, minimal, balanced, works at 16px and on a shop sign. Primary colour #006B2C, optional accent #62DF7D. Deliver: the symbol alone; a horizontal lockup (symbol + "StockMesh" wordmark in a geometric sans like Inter Bold); a stacked lockup; versions in full colour, white-on-green, and black. Transparent background, no gradients, no shadows, no mockups, no extra text.
```

---

## 2. App icon and splash screens

### 2a. App icon

```
[STYLE BLOCK]
Design the StockMesh app icon set using the logo symbol. Show: an Android adaptive icon (108×108dp canvas, symbol inside the 66dp safe circle, foreground layer white symbol, background layer solid #006B2C), previewed in circle, squircle and rounded-square masks; an Android 13 monochrome themed icon; a Windows app icon at 256, 48, 32 and 16px (green tile with white symbol, readable at 16px); and a Play Store icon at 512×512. Show them on a phone home screen and a Windows taskbar for context.
```

Folder: `app_icon`

### 2b. Splash screen (mobile)

```
[STYLE BLOCK]
Design the StockMesh launch (splash) screen for Android, matching the Android 12+ splash rules: solid background #006B2C, the white logo symbol centred inside a 240dp circle area (no text inside that area), and the wordmark "StockMesh" in white Inter Semibold at the bottom with the small caption "Works offline". Also show a light variant (background #F8F9FF, green symbol). Then show a second frame: the "opening your shop" loading state with the symbol, a thin indeterminate progress bar, and the text "Getting your shop ready…".
```

Folder: `splash_screen`

### 2c. Splash and window (desktop)

```
[STYLE BLOCK]
Design the StockMesh Windows desktop launch window, 1280×820: a centred card on #F8F9FF with the green logo symbol, the wordmark, the version "v1.0.0" in small grey text, and an indeterminate progress bar. Also design the window title bar treatment (app icon + "StockMesh").
```

Folder: `splash_desktop`

---

## 3. Onboarding and sign-in (mobile)

Run each block separately.

```
[STYLE BLOCK]
Welcome screen. Top: logo symbol and "StockMesh". A simple friendly illustration of a shop counter with two phones linked by a dotted line (flat, 3–4 colours from the palette). Headline "Inventory and sales for your shop". Body "Works offline. Syncs between your phones over Wi-Fi." Three large option cards, stacked: "Sign Up — Create a new business. This phone becomes the main phone." (primary, green icon); "Join an existing business — Scan the pairing code on the main phone."; "Restore from backup — Bring back a business from a backup file." Footer link "Already set up? Sign in".
```
Folder: `welcome`

```
[STYLE BLOCK]
Sign-up form, scrollable. Title "Create your business". Fields with labels and helper text: First name, Last name, Business name, Store name (helper: "Your selling point, e.g. Main shop"), Email (helper: "We'll send a 6-digit code"), Phone (+234 prefix chip), Create 4-digit PIN, Confirm PIN (masked, numeric). Show one field in error state ("PINs don't match"). Sticky bottom primary button "Continue". Small privacy note: "Your shop data stays on your phones."
```
Folder: `register`

```
[STYLE BLOCK]
Email code (OTP) screen. Title "Check your email". Text "We sent a 6-digit code to a***@gmail.com". Six large separate digit boxes, the third focused. Below: "Code expires in 09:42" and a disabled "Resend code in 0:48" link, plus "4 resends left". Primary button "Verify". Also show the error state: boxes outlined red and the message "That code is not right. 3 attempts left."
```
Folder: `otp`

```
[STYLE BLOCK]
PIN sign-in screen. Top: business name "Mama Ngozi Stores" and the store name. A horizontal row of staff avatar chips to pick who is signing in (initials in coloured circles: Ngozi (Owner), Chidi, Aisha), with Ngozi selected. Four PIN dots, two filled. A large 3×4 numeric keypad (1–9, a fingerprint-free blank, 0, backspace) with 64px keys. Link "Forgot PIN?". Also show the locked state: dots greyed, red banner "Too many tries. Try again in 4:59."
```
Folder: `login_pin`

```
[STYLE BLOCK]
Join an existing business screen. Step indicator "Step 1 of 2". Card: "Connect this phone to the same Wi-Fi as the main phone (or its hotspot)." with a Wi-Fi illustration. A "Shops found nearby" list showing "Mama Ngozi Stores · Main phone" with a green dot. Primary button "Scan pairing QR". Then a second frame: the pairing progress state "Connecting to the main phone…" with an animated-looking sync icon, followed by a success state "This phone is paired. Products and prices are downloading." with a progress bar.
```
Folder: `join_business`

```
[STYLE BLOCK]
Restore from backup screen: a file card ("stockmesh-backup-2026-12-13-0930.smbk · 2.4 MB"), a password field "Backup password", a warning card in amber "This phone becomes the main phone. Other phones must pair again.", and the primary button "Restore". Include a success state.
```
Folder: `restore`

---

## 4. Selling (the most important screens)

```
[STYLE BLOCK]
Sell screen (main tab). Top app bar: "Sell" with the store name "Main shop" as a dropdown, the LIVE sync pill, and a history icon. Search field "Search or scan" with a barcode scan icon button. Category filter chips (All, Drinks, Provisions, Toiletries). A 2-column grid of product tiles: product name (2 lines max), price ₦ in bold tabular figures, stock badge ("24 in stock" grey, "3 left" amber, "Out of stock" red and the tile dimmed), and a "+" add button; tiles already in the cart show a quantity stepper instead. Bottom: a floating green cart bar "4 items · ₦7,850.00 — Checkout →". Bottom navigation: Sell (active), Stock, Products, Reports, More.
```
Folder: `sell`

```
[STYLE BLOCK]
Checkout screen. List of cart lines: product name, unit price (tap to edit, pencil icon), quantity stepper, line total. Customer selector ("Walk-in customer" with a change link). Discount row (₦ or %). Tax chips (VAT 7.5% selected). A summary card: Subtotal, Discount, VAT, Total in large bold. Payment section with segmented options: Cash, Transfer, POS, Split, Part payment, Credit. Show "Split" selected with two amount rows (Cash ₦5,000, Transfer ₦2,850) and a "Balance: ₦0.00" indicator in green. Sticky primary button "Complete sale ₦7,850.00".
```
Folder: `checkout`

```
[STYLE BLOCK]
Receipt screen after a sale. A large green success check, "Sale complete". A receipt-styled card (perforated edge feel, white): business name, store, date and time, receipt number "#S-000231", served by "Chidi", customer, line items with qty × price, subtotal, discount, VAT, total, payments, and "Balance owed: ₦0.00". Actions: "Share receipt" (outlined), "New sale" (primary). A small overflow action "Reverse sale" in red. Also a second frame showing a reversed receipt with a diagonal "REVERSED" stamp and the reason.
```
Folder: `receipt`

```
[STYLE BLOCK]
Sales history: search field, date filter chips (Today, Yesterday, This week, Custom), and a list grouped by day with a day total in the header. Each row: receipt number, time, customer, staff initials, amount, and a payment tag (Cash/Transfer/Credit); reversed rows struck through with a "Reversed" tag. Empty state included.
```
Folder: `sales_history`

---

## 5. Stock

```
[STYLE BLOCK]
Stock tab. Store selector dropdown at top. A 2×3 grid of large action tiles with icons: Purchase (receive stock), Transfer, Adjust (damage/expiry), Stock count, Suppliers, Purchase history. Below: a "Low stock in Main shop" section with rows (product, "3 left", reorder level 10, amber badge) and a "See all" link.
```
Folder: `stock_home`

```
[STYLE BLOCK]
Purchase (receive stock) screen: supplier selector ("Dangote Distributors"), store "Warehouse", product search with scan, list of added lines (product, cost price editable, quantity stepper, line total), summary card, payment options (Paid in full, Part payment, On credit) with "On credit" selected showing "Supplier balance after: ₦45,000.00 owed". Primary button "Record purchase".
```
Folder: `purchase`

```
[STYLE BLOCK]
Transfer stock screen: "From" store and "To" store selectors with a swap arrow between them, product lines with available quantity in the source store and a quantity stepper, a note field, and the primary button "Transfer 3 products". Then the Adjust stock screen: reason chips (Damaged, Expired, Lost, Found, Correction), product, current quantity, quantity change (+/−), resulting quantity, note, and a red-tinted primary button "Record adjustment".
```
Folder: `transfer_adjust`

```
[STYLE BLOCK]
Stock count screen: store selector, progress "18 of 64 counted", search/scan, list of products with "Expected 24" and an editable "Counted" field; rows with a difference show "−2" in red or "+1" in green. Sticky bottom bar: "Review 5 differences". Then the review sheet listing differences and the primary button "Apply count".
```
Folder: `stock_count`

---

## 6. Products

```
[STYLE BLOCK]
Products list: search, category chips, sort menu, rows with a square thumbnail placeholder (initials on tinted background), name, SKU/barcode in small grey text, price, total stock across stores, low-stock badge. Extended floating button "Add product". Empty state: friendly illustration of an empty shelf, "No products yet", button "Add your first product".
```
Folder: `products_list`

```
[STYLE BLOCK]
Product details: header with name, category chip, selling and cost price, margin %. A "Stock by store" card (Main shop 24, Warehouse 120, total 144). A "History" timeline (Sale −2 · Chidi · 10:42; Purchase +48 · Ngozi · yesterday; Transfer; Adjustment Damaged −1) with coloured icons. Top actions: edit, delete (by permission). Then the Add/Edit product form: name, category dropdown, barcode field with scan button, SKU, cost price, selling price, reorder level, unit, with inline uniqueness error "Another product already uses this barcode".
```
Folder: `product_details_form`

---

## 7. Customers, suppliers and credit

```
[STYLE BLOCK]
Customers list: search, summary card "Customers owe you ₦182,400.00", rows with avatar initials, name, phone, and balance (red "owes ₦12,000" or grey "settled"). App bar action "Add from contacts". Then the customer ledger: header with name, phone, call/WhatsApp buttons, big balance, a primary button "Record payment", and a history list of sales on credit and payments received with running balance.
```
Folder: `customers_ledger`

```
[STYLE BLOCK]
Suppliers list and supplier ledger, mirroring the customers design but framed as money you owe: summary "You owe suppliers ₦96,000.00", balances in amber, primary button "Record payment to supplier".
```
Folder: `suppliers_ledger`

---

## 8. Reports

```
[STYLE BLOCK]
Reports tab: date range chips (Today, 7 days, 30 days, Custom). KPI tiles: Net sales ₦1,245,000, Gross profit ₦312,000, Transactions 186, Credit given ₦82,000 (tabular figures, small trend arrows). A bar chart of daily sales (purple #712AE2 bars). "Top products" ranked list with mini bars. "Sales by staff" list. "Low stock" list. App bar export menu: Sales CSV, Staff CSV, Stock CSV. Include an empty state "No sales in this period".
```
Folder: `reports`

---

## 9. More, admin and settings

```
[STYLE BLOCK]
More tab: a profile card (avatar, "Ngozi Eze · Owner", business name), then grouped list sections: Business (Company info, Stores, Users & permissions), Sales setup (Categories, Taxes, Payment types, Preferences), People (Customers, Suppliers), Data (Backup & restore, Devices, Connection), Account (My account, Change PIN, Sign out in red). Each row has an icon, label, and chevron; a backup reminder banner at top in amber: "Last backup 9 days ago — Back up now".
```
Folder: `more`

```
[STYLE BLOCK]
Users & permissions: list of staff with role chips (Owner, Admin, Staff) and active/inactive state. Then the user form: name, email, phone, role segmented control, 4-digit PIN, "Stores this person can use" checklist, and a grouped permissions checklist (Sales: make sales, edit price, give discount, reverse sales; Stock: purchase, transfer, adjust, count; Products: create, edit, delete; Reports: view, export; Admin: manage users, change email (Owner only, shown locked)). Active toggle at bottom.
```
Folder: `users`

```
[STYLE BLOCK]
Devices screen (main phone only): "This phone — Main phone (Hub)" card with IP address "192.168.0.104:47800" and "3 devices connected"; a list of paired devices (name, last seen, LIVE/OFFLINE pill, remove action). Primary button "Add device". Then the pairing screen: a large QR code in a white rounded card, "On the new phone, choose Join an existing business and scan this code", countdown "Expires in 4:32", "Copy code (for a computer)" text button, and "New code" outlined button.
```
Folder: `devices_pairing`

```
[STYLE BLOCK]
Backup & restore screen: last backup date card, primary button "Back up now", a "Restore from file" outlined button, an explanation "Backups are encrypted with a password you choose. Keep it safe — we can't recover it." Then the backup password dialog (password, confirm, strength hint). Also design Stores (list + form with "Selling point" badge protected), Taxes (list with rate %, enabled toggle), and Payment types (Cash, Transfer, POS, toggles) as three compact list screens on one canvas.
```
Folder: `settings_screens`

---

## 10. States, feedback and offline

```
[STYLE BLOCK]
A sheet of system states for StockMesh: offline banner ("You're offline — sales are saved and will sync when you reconnect"), "Main phone not found" full-screen state with troubleshooting tips and "Enter address manually", sync conflict notice toast ("Your change to Peak Milk price was undone by the main phone"), success toast, error toast, confirmation dialog (destructive), loading skeletons for a list and for a card grid, and empty-state illustrations (no products, no sales, no customers, no results) in one consistent flat style with 3–4 palette colours.
```
Folder: `states`

---

## 11. Desktop (Windows) layouts

```
[STYLE BLOCK]
Desktop version, 1280×820 window. Left navigation rail (72px) with icons and labels: Sell, Stock, Products, Reports, More, with the logo at the top and the sync pill at the bottom. Sell screen as a two-pane point-of-sale layout: left 60% product grid (4 columns, search with "Scan with USB scanner or type"), right 40% persistent cart panel with lines, customer, totals and a big "Complete sale" button; keyboard shortcut hints (F2 search, F9 checkout). Content capped at 1280px.
```
Folder: `desktop_sell`

```
[STYLE BLOCK]
Desktop Reports dashboard (1280×820, navigation rail): KPI tiles in one row, a wide sales chart, and three side-by-side cards (Top products, Sales by staff, Low stock). And a desktop Products screen as a data table (name, category, barcode, cost, price, stock, status) with a right-side detail panel for the selected product.
```
Folder: `desktop_reports_products`

---

## 12. Store listing and marketing

```
[STYLE BLOCK]
Google Play feature graphic, 1024×500: green #006B2C background, the logo and "StockMesh" on the left, tagline "Your shop, in sync — even offline.", and on the right two angled phone mockups showing the Sell screen and Reports screen. No small text, safe margins.
```
Folder: `play_feature_graphic`

```
[STYLE BLOCK]
Eight Play Store screenshots (1080×1920 portrait), each with a short headline above a phone mockup: 1 "Sell fast, even with no internet" (Sell); 2 "Every phone in your shop, in sync" (Devices); 3 "Know who owes you" (Customers ledger); 4 "Stock you can trust" (Product history); 5 "Reports that make sense" (Reports); 6 "Your staff, your rules" (Permissions); 7 "Backups locked with your password" (Backup); 8 "Works on your PC too" (desktop mockup). Consistent green top band, Inter headlines.
```
Folder: `play_screenshots`

```
[STYLE BLOCK]
A one-page marketing website for StockMesh, desktop 1440 wide and mobile: hero with headline "Your shop, in sync — even offline.", subtext, "Download for Android" and "Download for Windows" buttons, hero phone + laptop mockup; three benefit columns (Works offline, Syncs over your shop Wi-Fi, Your data stays with you); how it works in 3 steps (Sign up on your main phone, Add staff phones by QR, Sell); feature grid; pricing placeholder (Free / Pro); FAQ; footer.
```
Folder: `website`

```
[STYLE BLOCK]
Printable assets: an 80mm thermal receipt layout (monochrome, logo, business details, items, totals, "Powered by StockMesh"); an A5 counter sign "We use StockMesh — ask for your receipt"; and a business card for the shop owner with the StockMesh mark.
```
Folder: `print_assets`

---

## Deliverables checklist: what to bring back to me

| What | Format | Notes |
|---|---|---|
| Logo symbol | **SVG** + PNG 1024×1024 transparent | Colour, white and black versions |
| Logo lockups | SVG | Horizontal and stacked, with wordmark |
| App icon foreground | SVG or PNG 432×432 | White symbol, 66dp safe zone (I generate all Android sizes) |
| Monochrome icon | SVG | For Android 13 themed icons |
| Windows icon | PNG 256×256 | I convert it to `.ico` |
| Splash | The `splash_screen` export | I wire it in with `flutter_native_splash` |
| Screen designs | Stitch HTML + PNG per folder above | Into `design/stitch/<folder>/` |
| Illustrations | SVG preferred | Welcome, empty states, offline states |
| Store graphics | PNG at the stated sizes | Feature graphic and 8 screenshots |
| Font | Inter (Google Fonts, free) | Already the app font |

When the files are in the project, tell me. I'll update the theme, generate the icons and splash for Android and Windows, restyle the screens to match, and rebuild the APK and the Windows installer.
