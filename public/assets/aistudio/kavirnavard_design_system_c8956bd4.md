---
name: "KavirNavard Expedition System"
description: "Tactile desert-cartography design system for KavirNavard, a 3D Iranian desert 4x4 off-road survival and adventure game."
---

## Overview

**KavirNavard (کویرنورد)** is a 3D off-road survival and adventure mobile game set across Iran's iconic deserts—Dasht-e Lut, Maranjab, Rig-e Jenn, and Kaluts—featuring heavy-duty 4x4 SUVs (Toyota Land Cruiser, Hilux, and Jeep-class rigs) with realistic soft suspension physics.

The interface uses a **Tactile Expedition Cartography** style in a warm light theme (`dir="rtl"`): sun-baked sandstone surfaces, burnt terracotta primary actions, oasis teal navigation markers, and crisp Persian typography paired with monospace telemetry for fuel, elevation, and coordinates.

## Colors

The palette pairs **Burnt Terracotta** (`#973305`) for primary expedition actions with **Desert Ochre** (`#755A2A`) for terrain metadata and **Oasis Teal** (`#005F5C`) for safe zones, water/fuel caches, and active route markers. Surfaces step cleanly from warm sand-cream (`#FFF8F5`) to deeper dune-stone containers (`#FAEBE1`, `#EFE0D6`), ensuring high outdoor legibility on mobile screens.

```yaml
colors:
  accent: "#B84A1E"
  light:
    primary: "#973305"
    on-primary: "#FFFFFF"
    primary-container: "#B84A1E"
    on-primary-container: "#FFECE6"
    secondary: "#755A2A"
    on-secondary: "#FFFFFF"
    secondary-container: "#FDD79C"
    on-secondary-container: "#785C2C"
    tertiary: "#005F5C"
    on-tertiary: "#FFFFFF"
    tertiary-container: "#1F7975"
    on-tertiary-container: "#ADFFF9"
    error: "#BA1A1A"
    on-error: "#FFFFFF"
    error-container: "#FFDAD6"
    on-error-container: "#93000A"
    background: "#FFF8F5"
    on-background: "#211A14"
    surface: "#FFF8F5"
    surface-dim: "#E6D7CE"
    surface-bright: "#FFF8F5"
    surface-container-lowest: "#FFFFFF"
    surface-container-low: "#FFF1E8"
    surface-container: "#FAEBE1"
    surface-container-high: "#F4E5DB"
    surface-container-highest: "#EFE0D6"
    on-surface: "#211A14"
    surface-variant: "#FCDCD1"
    on-surface-variant: "#57423B"
    outline: "#8B7169"
    outline-variant: "#DFC0B6"
    inverse-surface: "#372F28"
    inverse-on-surface: "#FDEEE4"
    inverse-primary: "#FFB59B"
  dark:
    primary: "#FFB59B"
    on-primary: "#5C1A00"
    primary-container: "#B84A1E"
    on-primary-container: "#FFECE6"
    secondary: "#E5C187"
    on-secondary: "#422C01"
    secondary-container: "#5B4314"
    on-secondary-container: "#D3B078"
    tertiary: "#83D4CF"
    on-tertiary: "#003735"
    tertiary-container: "#1F7975"
    on-tertiary-container: "#ADFFF9"
    error: "#FFB4AB"
    on-error: "#690005"
    error-container: "#93000A"
    on-error-container: "#FFDAD6"
    background: "#19120C"
    on-background: "#EFE0D6"
    surface: "#19120C"
    surface-dim: "#19120C"
    surface-bright: "#403831"
    surface-container-lowest: "#130D08"
    surface-container-low: "#211A14"
    surface-container: "#261E18"
    surface-container-high: "#302822"
    surface-container-highest: "#3C332D"
    on-surface: "#EFE0D6"
    surface-variant: "#57423B"
    on-surface-variant: "#DFC0B6"
    outline: "#A68B82"
    outline-variant: "#57423B"
    inverse-surface: "#EFE0D6"
    inverse-on-surface: "#372F28"
    inverse-primary: "#A53C10"
```

## Typography

**Vazirmatn** serves as both the display and UI body typeface for crisp Persian (`dir="rtl"`) legibility across compact mobile landscape panels, while **JetBrains Mono** renders GPS coordinates, distances, elevation, and fuel/suspension telemetry with `tabular-nums`.

```yaml
typography:
  display-lg:
    fontFamily: "Vazirmatn"
    fontSize: 40px
    fontWeight: 800
    lineHeight: 48px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Vazirmatn"
    fontSize: 28px
    fontWeight: 800
    lineHeight: 34px
    letterSpacing: -0.25px
  headline-lg:
    fontFamily: "Vazirmatn"
    fontSize: 34px
    fontWeight: 700
    lineHeight: 42px
    letterSpacing: -0.25px
  headline-lg-mobile:
    fontFamily: "Vazirmatn"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: 0px
  headline-md:
    fontFamily: "Vazirmatn"
    fontSize: 18px
    fontWeight: 700
    lineHeight: 24px
    letterSpacing: 0px
  title-md:
    fontFamily: "Vazirmatn"
    fontSize: 15px
    fontWeight: 600
    lineHeight: 22px
    letterSpacing: 0px
  body-md:
    fontFamily: "Vazirmatn"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 21px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Vazirmatn"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
  label-sm:
    fontFamily: "Vazirmatn"
    fontSize: 11px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
  mono-md:
    fontFamily: "JetBrains Mono"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
  mono-sm:
    fontFamily: "JetBrains Mono"
    fontSize: 11px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
```

## Layout & Spacing

Designed primarily for **mobile landscape** (`min-h-screen`, responsive split-pane expedition map + floating inspector rail) using CSS Grid and an 8px base spacing rhythm (`4px` half-step for compact badges and HUD telemetry). Safe margins keep interactive controls away from device edges.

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

Hierarchy relies on **tonal surface-container layering** (`surface` → `surface-container-low` → `surface-container` → `surface-container-highest`) paired with crisp `1px` `outline-variant` hairlines for map overlays and floating inspector panels. Avoid heavy drop shadows, neon glows, or backdrop blurs that reduce legibility over detailed desert terrain maps.

## Shapes

Rugged yet approachable geometry: medium-rounded cards (`12px`–`16px`) for region briefs and vehicle telemetry, `8px` for tactical buttons, and pill-shaped (`9999px`) status chips for terrain difficulty and fuel/suspension indicators.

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

Responsive, mechanical-feeling feedback: button presses and route pin selections snap within `100ms`, while region detail panels slide smoothly over `220ms` without layout-thrashing animations.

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

- **Language & Direction:** Persian (`fa`, `dir="rtl"`), adventurous, concise, and grounded in real Iranian desert geography (دشت لوت، کویر مرنجاب، ریگ جن، کلوت‌های شهداد).
- **Action Labels:** Clear verb phrases naming the outcome (e.g., «شروع سفر»، «انتخاب مسیر»، «تنظیم کمک‌فنر»).
- **Numbers & Units:** Use `tabular-nums` for distances (`کیلومتر`), fuel (`لیتر`), elevation (`متر`), and coordinates.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Badge** → `@components/badge.html` — `badge-numeric`, `badge-dot`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
