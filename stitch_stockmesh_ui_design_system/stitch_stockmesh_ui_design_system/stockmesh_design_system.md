---
name: "StockMesh Design System"
description: "Offline-first inventory, sales, and credit management design system for small Nigerian retail shops."
---

## Overview

StockMesh is an offline-first inventory, point-of-sale, and credit tracking application built for small shop owners and attendants in Nigeria—provision stores, pharmacies, boutiques, and phone accessory shops. Designed for mid-range Android phones used in bright retail environments and busy checkout moments, as well as Windows desktop counters, the interface prioritizes speed, legibility, and calm reliability.

The visual language is **Corporate / Modern** with a flat-but-layered surface hierarchy: crisp white cards over a cool off-white canvas, high-contrast Naira (`₦`) tabular figures, and unambiguous semantic status signals. Heavy gradients, glassmorphism, and decorative clutter are strictly avoided.

## Colors

The palette anchors trust and action in a deep **Primary Green** (`#006B2C`), supported by **Secondary Blue** (`#0051D5`) for informational links and **Tertiary Purple** (`#712AE2`) reserved exclusively for analytics and charts. Status colors communicate stock, sync, and payment states clearly even in bright daylight.

```yaml
colors:
  primary: "#006B2C"
  on-primary: "#FFFFFF"
  primary-container: "#00873A"
  on-primary-container: "#FFFFFF"
  primary-tint: "#E9F4E5"
  accent: "#62DF7D"
  on-accent: "#002109"
  secondary: "#0051D5"
  on-secondary: "#FFFFFF"
  tertiary: "#712AE2"
  on-tertiary: "#FFFFFF"
  error: "#BA1A1A"
  on-error: "#FFFFFF"
  error-container: "#FFDAD6"
  on-error-container: "#410002"
  warning: "#B45309"
  on-warning: "#FFFFFF"
  warning-container: "#FEF3C7"
  on-warning-container: "#78350F"
  offline: "#64748B"
  on-offline: "#FFFFFF"
  offline-container: "#E2E8F0"
  on-offline-container: "#0F172A"
  surface: "#F8F9FF"
  on-surface: "#0B1C30"
  surface-card: "#FFFFFF"
  on-surface-card: "#0B1C30"
  surface-container-low: "#EFF4FF"
  surface-container: "#E5EEFF"
  on-surface-variant: "#3E4A3D"
  outline: "#BDCABA"
```

## Typography

**Inter** is used across every role for clean geometric legibility at small sizes on Android screens. All Naira (`₦`) prices, stock quantities, and timestamps must use tabular figures (`tabular-nums`) so columns and totals align cleanly. Metadata labels use uppercase `label-md` with tracked letter-spacing.

Icons: Material Symbols Rounded

```yaml
typography:
  display-lg:
    fontFamily: "Inter"
    fontSize: 48px
    fontWeight: 700
    lineHeight: 56px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Inter"
    fontSize: 32px
    fontWeight: 700
    lineHeight: 40px
    letterSpacing: -0.25px
  headline-lg:
    fontFamily: "Inter"
    fontSize: 24px
    fontWeight: 600
    lineHeight: 32px
    letterSpacing: -0.25px
  title-lg:
    fontFamily: "Inter"
    fontSize: 18px
    fontWeight: 600
    lineHeight: 24px
    letterSpacing: 0px
  body-lg:
    fontFamily: "Inter"
    fontSize: 16px
    fontWeight: 400
    lineHeight: 24px
    letterSpacing: 0px
  body-md:
    fontFamily: "Inter"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Inter"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0px
  label-md:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0.6px
  label-sm:
    fontFamily: "Inter"
    fontSize: 11px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0.5px
```

## Layout & Spacing

Mobile screens target a `412×915` Android viewport with `16px` horizontal screen margins and a strict `8px` spacing grid (`4px` half-step for tight inline icon-text pairs). Desktop Windows layouts target `1280×820` with a `72px` left navigation rail and content capped at `1280px`. Interactive touch targets are at least `48px` tall, and primary full-width CTAs are `56px` tall.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 16px
  gutter-lg: 24px
  gutter-xl: 32px
  section: 48px
  page-margin: 16px
```

## Elevation & Depth

StockMesh uses flat-but-layered surfaces without heavy drop shadows, gradients, or glassmorphism (`backdrop-blur` is never used). The page ground is `#F8F9FF`, subtle container regions use `#EFF4FF` and `#E5EEFF`, and elevated cards sit on `#FFFFFF` with a subtle `1px` border (`#BDCABA` at 30% opacity) and a minimal `0 1px 3px rgba(0,0,0,0.05)` shadow.

## Shapes

Corner radii distinguish hierarchy and touch affordance: inputs and standard buttons use `8px`, cards use `16px`, bottom sheets and primary hero CTAs use `24px`, and status pills (such as `LIVE`, `SYNCING`, `OFFLINE · 3 unsynced`, and stock badges) are fully rounded (`9999px`).

```yaml
rounded:
  sm: 4px
  DEFAULT: 8px
  md: 12px
  lg: 16px
  xl: 24px
  full: 9999px
```

## Motion & Micro-interaction

Transitions are crisp and immediate so busy attendants never wait on animation. Button presses and selection states settle in `100ms`, while sheets and dialogs enter in `220ms` with standard deceleration. Only `transform`, `opacity`, and color properties animate; no decorative looping animations are used.

```yaml
motion:
  state-change:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 220ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 150ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

Copy is plain-spoken, calm, and direct—clear like a modern banking app without feeling stiff or childish. Headings and button labels use sentence case (`Complete sale ₦7,850.00`, `Record purchase`, `Add product`), while metadata badges and sync pills use uppercase (`LIVE`, `SYNCING`, `OFFLINE · 3 unsynced`).

- **Currency & Numbers:** Always format Naira as `₦` with comma thousands separators and two decimal places where appropriate (e.g. `₦12,500.00`), using tabular numerals.
- **Sync & Offline Language:** Reassure the user without jargon (`You're offline — sales are saved and will sync when you reconnect`).
- **Sample Domain Entities:** Use realistic Nigerian shop names, staff names (Chidi Okafor, Aisha Bello, Tunde Adeyemi, Ngozi Eze), and everyday provision/pharmacy/shop products (Indomie Chicken 70g, Peak Milk Tin 400g, Golden Penny Semovita 1kg, Dangote Sugar 500g, Coke 50cl PET).

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Badge** → `@components/badge.html` — `badge-numeric`, `badge-dot`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **Typography** → `@components/typography.html` — `typography-display`, `typography-body`, `typography-label`
