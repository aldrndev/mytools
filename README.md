# DigiTools — Offline PDF Editor & Indonesian Salary Slip Generator

Offline-first document toolkit for editing financial/bank statement PDFs while preserving original embedded fonts and table alignment, and generating Indonesian payroll slips (PPh 21 TER & BPJS) across **Mobile (Flutter Native)** and **Web (React + WebAssembly)** with **zero backend servers**.

## Features

- **In-Place PDF Content-Stream Editor:** Modifies PDF operators (`Tj`, `TJ`, `Td`, `TD`, `Tm`, `T*`) directly in memory via `lopdf`, reading embedded font `/Widths` so right-aligned currency amounts stay anchored to their decimal column without whiteout overlays.
- **Automatic statement editing:** Updates transaction amounts and balances using an opening balance and separate debit and credit multipliers.
- **SPT Tahunan and Bukti Potong A1:** Recalculate annual tax from one income input and update the numeric fields directly in the uploaded Coretax SPT or 1721-A1/BPA1 PDF.
- **Password-Protected PDF Support:** Unlocks and edits encrypted PDFs locally in memory without uploading files over the network.
- **Indonesian Salary Slip Generator (PP 58/2023):** Calculates gross pay, PPh 21 TER (Categories A, B, C across PTKP `TK/0`–`K/I/3`), BPJS Kesehatan, and BPJS Ketenagakerjaan (JKK, JKM, JHT, JP) with 3 formal A4 layouts (`Standar Umum`, `Slip Rahasia`, `Korporat`) in portrait or landscape.
- **100% Offline History & Cross-Platform Backup:** Persists salary slip history locally in SQLite (`apps/mobile`) and IndexedDB (`apps/web`), with compatible JSON backup/import files between Web and Mobile.

Use the Liquid Glass navigation to open **Bank Statement**, create a salary slip, or browse saved slips. The mobile app opens on Beranda, with shortcuts to open Bank Statement, start the salary slip wizard, or browse history. The bottom dock switches tools and the PDF editor shows document actions while a file is open. The mobile salary slip wizard guides you through company details, employee details, and pay. In company details, choose an optional PNG or JPG logo up to 2 MB. The logo is stored locally and appears in the preview and exported PDF. Expand the optional sections to enter employee details, allowances, or deductions. The preview opens full-screen. Use Atur tampilan to change the template or paper orientation, and use the bottom controls to print, share, or save the slip. Saving to history stores the slip on the device.

### Automatic statement editing

Open a PDF in **Bank Statement** and choose **Edit transaksi otomatis**. On mobile, the action is in **Opsi**. Enter the opening balance and separate debit and credit multipliers, then select **Pratinjau di PDF**. Review the result on the editor canvas and use **Ubah pengaturan** to revise the same inputs. Download the displayed PDF from the web toolbar or select **Simpan PDF** on mobile.

When a PDF contains several accounts, periods, or currencies, select the group to edit. The canvas and export contain the full PDF with edits applied to the selected group. Enter an opening balance without thousands separators, such as `1500000` or `4085,99`. The form shows the formatted amount for that currency as you type.

<!--
Income conversion is reserved for further development. The shared Rust core
enables its controls and preview/export logic only with the statement-income
Cargo feature. Test it with
cargo test --manifest-path packages/rust-core/Cargo.toml --features statement-income
-->

The editor supports text-based transaction tables with separate debit and credit columns or a **Mutasi** column with **DB** markers. Existing running-balance cells and recognized transaction summaries are updated. Blank balance cells remain blank in the exported file.

### Annual income tax

Open **SPT Tahunan** or **Bukti Potong A1** in the web navigation or on mobile **Beranda**. Choose the matching digital PDF. Enter annual net employment income for SPT or annual gross income for A1 without thousands separators. Other calculation inputs come from the source PDF.

The calculator uses the standard individual rates for a permanent employee with one employer. The SPT calculation uses the PTKP and withholding in the source and updates the tax difference on the second page. For A1, the difference in gross income is applied to base salary, and the calculation updates job expenses, net income, and annual PPh 21. The amount already withheld stays as recorded. Use **Pratinjau di PDF** to see the changed figures on the source pages. **Ubah isian** in SPT and **Ubah penghasilan** in A1 return to the same inputs, and the toolbar exports the previewed file as a separate PDF.

In **SPT Tahunan**, expand **Harta & utang akhir tahun** to edit the existing totals on page 2 of the uploaded Coretax main form. Empty optional fields keep the source values. Enter `0` to set a total to zero. The debt answer follows the new debt total, and these totals are separate from the income tax calculation.

Use **Penghasilan lainnya** for optional domestic other net income (1c) and foreign net income (1d). The editor updates their answers, total net income, taxable income, tax, and the payment balance. Enter the eligible foreign tax credit in rupiah if applicable. The editor checks its proportional ceiling and includes it in 10a. If the source already has foreign income and a combined credit, enter the previously included PPh 24 portion to preserve the domestic credit. Empty amount fields use the source amounts, and `0` clears an amount.

The SPT preview shows **PPh terutang** from the recalculated Induk PDF. Keep the original Coretax PDF and its BPE for the filing record.

In either tax tool, **Edit manual** opens the selected digital PDF in the text editor. It is also available from the automatic preview to refine the calculated copy. Manual text edits are applied individually. The automatic form uses the document's recognized tax fields and is available when the source format is supported.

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
