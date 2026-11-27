# MyTools — Offline PDF Editor & Indonesian Salary Slip Generator

Offline-first document toolkit for editing financial/bank statement PDFs while preserving original embedded fonts and table alignment, and generating Indonesian payroll slips (PPh 21 TER & BPJS) across **Mobile (Flutter Native)** and **Web (React + WebAssembly)** with **zero backend servers**.

## Features

- **In-Place PDF Content-Stream Editor:** Modifies PDF operators (`Tj`, `TJ`, `Td`, `TD`, `Tm`, `T*`) directly in memory via `lopdf`, reading embedded font `/Widths` so right-aligned currency amounts stay anchored to their decimal column without whiteout overlays.
- **Password-Protected PDF Support:** Unlocks and edits encrypted PDFs locally in memory without uploading files over the network.
- **Indonesian Salary Slip Generator (PP 58/2023):** Calculates gross pay, PPh 21 TER (Categories A, B, C across PTKP `TK/0`–`K/I/3`), BPJS Kesehatan, and BPJS Ketenagakerjaan (JKK, JKM, JHT, JP) with 3 formal A4 layouts (`Standar Umum`, `Slip Rahasia`, `Korporat`) in portrait or landscape.
- **100% Offline History & Cross-Platform Backup:** Persists salary slip history locally in SQLite (`apps/mobile`) and IndexedDB (`apps/web`), with compatible JSON backup/import files between Web and Mobile.

## Tech Stack

| Layer | Technology | Version | Purpose |
| --- | --- | --- | --- |
| Shared Core Engine | Rust + `lopdf` | `rustc >= 1.88`, `lopdf 0.47.0` | PDF decryption, content-stream editing, text coordinate extraction, and payroll math |
| Mobile App | Flutter + Dart | `Flutter 3.50.x`, `Dart ^3.14.0` | Native Android, iOS, and macOS UI calling `packages/rust-core` over C-ABI FFI |
| Mobile PDF & Print | `pdfrx`, `pdf`, `printing` | `^3.1.0`, `^3.13.1`, `^5.15.1` | 120fps PDFium rendering + interactive overlays and vector A4 slip export |
| Mobile Storage | `sqflite` | `^2.4.6` | Persistent local SQLite storage for salary slips and company defaults |
| Web App | React + Vite + Tailwind CSS | `React ^19.2.7`, `Vite ^8.1.3`, `Tailwind 4.3.2` | Standalone browser app calling `packages/rust-core` via WebAssembly (`wasm-bindgen`) |
| Web PDF & Storage | `pdfjs-dist`, `idb-keyval`, `zustand` | `^6.1.200`, `6.2.6`, `^5.0.14` | Browser canvas rendering, coordinate extraction, and IndexedDB persistence |
| Tooling | `pnpm`, Turborepo, Biome, `wasm-pack` | `pnpm 9.15.0`, `turbo ^2.10.3`, `biome 2.5.2` | Monorepo builds, TypeScript/JSON linting & formatting, and WASM packaging |

## Architecture

```mermaid
flowchart LR
    Core["packages/rust-core\n(Rust + lopdf)"]
    Mobile["apps/mobile\n(Flutter Native)"]
    Web["apps/web\n(React + Vite)"]
    Shared["packages/shared\n(TypeScript Schemas & HTML Templates)"]

    Core -->|"C-ABI FFI (dart:ffi)"| Mobile
    Core -->|"WebAssembly (.wasm)"| Web
    Shared --> Web
```

All document parsing, stream mutation, tax calculation, and storage execute inside the user's device. No API server, database server, or queue service is required.

## Getting Started

### Prerequisites

- **Node.js** `>=20.0.0` (pinned in `package.json` `engines`) and **`pnpm@9.15.0`**
- **Rust** (`rustc` / `cargo`) + `wasm32-unknown-unknown` target + `wasm-pack` (only needed when modifying `packages/rust-core`)
- **Flutter SDK** (`^3.50.0` / Dart `^3.14.0`) + Xcode (iOS/macOS) or Android Studio/NDK (Android) for `apps/mobile`

### Setup & Run (Web)

```bash
pnpm install
pnpm --filter @pdf-editor/shared build
pnpm dev
```

The standalone web app runs at `http://localhost:5180`.

### Setup & Run (Mobile / Flutter)

```bash
# 1. Build native Rust library for host/macOS (or pass `android` / `ios`)
./apps/mobile/scripts/build_rust_mobile.sh host

# 2. Fetch Flutter packages and run
cd apps/mobile
flutter pub get
flutter run
```

## Commands

| Command | Description |
| --- | --- |
| `pnpm dev` | Start standalone Vite dev server for `apps/web` on port `5180` |
| `pnpm build` | Build `@pdf-editor/shared` and production static bundle for `apps/web` |
| `pnpm build:wasm` | Recompile `packages/rust-core` into `apps/web/src/wasm/pdf_editor_core` |
| `pnpm lint` | Run Biome formatting and lint checks across JS/TS/JSON packages |
| `pnpm test` | Run Vitest suite in `packages/shared` and Cargo tests in `packages/rust-core` |
| `pnpm mobile:analyze` | Run `flutter analyze` on `apps/mobile` |
| `pnpm mobile:test` | Run Flutter unit, FFI roundtrip, SQLite, and widget tests in `apps/mobile` |

## Project Structure

```text
.
├── apps/
│   ├── mobile/             # Native Flutter app (Android, iOS, macOS) using dart:ffi + pdfrx + sqflite
│   └── web/                # Standalone React 19 + Vite 8 web app using Rust WASM + IndexedDB
└── packages/
    ├── rust-core/          # Shared Rust PDF content-stream editor (lopdf) & Indonesian payroll engine
    └── shared/             # TypeScript Zod schemas, payroll calculator, and HTML print templates
```

## Testing

- **Rust Core (`packages/rust-core`):** `cargo test --manifest-path packages/rust-core/Cargo.toml` verifies numeric right-alignment detection, `Tj`/`TJ` stream replacement, `Td`/`Tm` glyph-width shifting, targeted `matchIndex` edits, PPh 21 TER/BPJS brackets, and C-ABI FFI memory roundtrips.
- **TypeScript Shared (`packages/shared`):** `pnpm --filter @pdf-editor/shared test` runs Vitest payroll calculation tests.
- **Flutter Mobile (`apps/mobile`):** `cd apps/mobile && flutter test` executes real C-ABI FFI calls against `libpdf_editor_core`, vector PDF generation + stream edit roundtrips, in-memory SQLite CRUD + JSON backup/restore, and navigation widget tests.

## Deployment

- **Web (`apps/web` — Cloudflare Pages):**
  - **Build command:** `pnpm build`
  - **Build output directory:** `apps/web/dist`
  - **Environment variables:** None required (optional `NODE_VERSION=20` if using a legacy build image)
  - SPA fallback (`apps/web/public/_redirects`) and immutable asset cache headers (`apps/web/public/_headers`) are bundled automatically into `apps/web/dist/`.
- **Mobile (`apps/mobile`):** Build native Rust binaries via `./apps/mobile/scripts/build_rust_mobile.sh android` or `ios`, then run `flutter build apk` / `flutter build appbundle` / `flutter build ipa`.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Failed to open DynamicLibrary` in `flutter test` | Native Rust library has not been built yet | Run `./apps/mobile/scripts/build_rust_mobile.sh host` (or `cargo build --manifest-path packages/rust-core/Cargo.toml --release`) |
| Changes in `packages/rust-core` not reflected in `apps/web` | Prebuilt WASM bundle in `apps/web/src/wasm/` is stale | Run `pnpm build:wasm` |
