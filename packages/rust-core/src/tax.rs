use std::collections::HashMap;

use lopdf::Document;
use serde::{Deserialize, Serialize};

use crate::pdf_editor::form::{read_page, write_page, FormPage, FormText};

const MAX_AMOUNT: i64 = 1_000_000_000_000_000;
const MAX_PDF: usize = 50 * 1024 * 1024;
const OTHER_INCOME: &str = "menerima penghasilan dalam negeri lainnya";
const FOREIGN_INCOME: &str = "menerima penghasilan luar negeri";
const TAX_CREDIT: &str = "terdapat pph yang telah dipotong/dipungut";
const TAX_AFTER_DEDUCTIONS: &str = "pph terutang setelah pengurang";
const TAX_BANDS: [(i64, i64); 5] = [
    (60_000_000, 5),
    (250_000_000, 15),
    (500_000_000, 25),
    (5_000_000_000, 30),
    (MAX_AMOUNT, 35),
];

#[derive(Clone, Copy, Deserialize, PartialEq)]
#[serde(rename_all = "lowercase")]
enum Kind {
    Spt,
    A1,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Info {
    form: &'static str,
    income: i64,
    total_pages: usize,
    assets: Option<i64>,
    debt: Option<i64>,
    other_income: Option<i64>,
    foreign_income: Option<i64>,
    tax_credit: Option<i64>,
    tax_payable: Option<i64>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct EditInput {
    kind: Kind,
    income: String,
    assets: Option<String>,
    debt: Option<String>,
    other_income: Option<String>,
    foreign_income: Option<String>,
    foreign_credit: Option<String>,
    original_foreign_credit: Option<String>,
}

#[derive(Default)]
struct YearEndAmounts {
    assets: Option<i64>,
    debt: Option<i64>,
}

#[derive(Default)]
struct ExtraIncome {
    other: Option<i64>,
    foreign: Option<i64>,
    foreign_credit: Option<i64>,
    original_foreign_credit: Option<i64>,
}

#[derive(Clone, Copy)]
struct Cell<'a> {
    item: &'a FormText,
    amount: i64,
}

impl Cell<'_> {
    fn set(self, edits: &mut HashMap<usize, String>, amount: i64) {
        if self.amount == amount {
            return;
        }
        let separator = if self.item.text.contains(',') {
            ','
        } else {
            '.'
        };
        let digits = amount.unsigned_abs().to_string();
        let mut value = if amount < 0 {
            String::from("-")
        } else {
            String::new()
        };
        for (i, digit) in digits.chars().enumerate() {
            if i > 0 && (digits.len() - i) % 3 == 0 {
                value.push(separator);
            }
            value.push(digit);
        }
        edits.insert(self.item.operator, value);
    }
}

fn parse_amount(text: &str) -> Option<i64> {
    let text = text.trim();
    if matches!(text, "-" | "–" | "—") {
        return Some(0);
    }
    let (sign, digits) = text
        .strip_prefix('-')
        .map_or((1, text), |rest| (-1, rest.trim()));
    let groups: Vec<_> = digits.split(['.', ',']).collect();
    if groups.len() > 1 && (groups[0].len() > 3 || groups[1..].iter().any(|g| g.len() != 3)) {
        return None;
    }
    if groups
        .iter()
        .any(|g| g.is_empty() || !g.bytes().all(|b| b.is_ascii_digit()))
    {
        return None;
    }
    let amount = groups.concat().parse::<i64>().ok()?;
    (amount <= MAX_AMOUNT).then_some(sign * amount)
}

struct Row<'a> {
    y: f64,
    label: String,
    items: Vec<&'a FormText>,
}

struct Fields<'a> {
    width: f64,
    rows: Vec<Row<'a>>,
}

impl<'a> Fields<'a> {
    fn new(page: &'a FormPage) -> Self {
        let mut items: Vec<_> = page.items.iter().collect();
        items.sort_by(|a, b| a.y.total_cmp(&b.y));
        let mut rows: Vec<Row> = Vec::new();
        for item in items {
            if let Some(row) = rows.last_mut().filter(|row| item.y - row.y <= 3.3) {
                row.items.push(item);
            } else {
                rows.push(Row {
                    y: item.y,
                    label: String::new(),
                    items: vec![item],
                });
            }
        }
        for row in &mut rows {
            row.items.sort_by(|a, b| a.x.total_cmp(&b.x));
            row.label = row
                .items
                .iter()
                .filter(|item| item.x < page.width * 0.65)
                .flat_map(|item| item.text.split_whitespace())
                .collect::<Vec<_>>()
                .join(" ")
                .to_ascii_lowercase();
        }
        Self {
            width: page.width,
            rows,
        }
    }

    fn fields_at(
        &self,
        label: &str,
        offset: f64,
        mut better: impl FnMut(&FormText) -> bool,
    ) -> Option<Cell<'a>> {
        self.rows
            .iter()
            .filter(|row| row.label.contains(label))
            .find_map(|row| {
                let target = row.y + offset;
                let candidates: &[Row] = if offset == 0.0 {
                    std::slice::from_ref(row)
                } else {
                    &self.rows
                };
                candidates
                    .iter()
                    .filter(|r| (r.y - target).abs() <= 4.0)
                    .flat_map(|r| r.items.iter().rev().copied())
                    .filter(|item| better(item))
                    .filter_map(|item| {
                        Some(Cell {
                            item,
                            amount: parse_amount(&item.text)?,
                        })
                    })
                    .min_by(|a, b| {
                        (a.item.y - target)
                            .abs()
                            .total_cmp(&(b.item.y - target).abs())
                            .then_with(|| b.item.x.total_cmp(&a.item.x))
                    })
            })
    }

    fn amount(&self, label: &str, offset: f64) -> Option<Cell<'a>> {
        self.fields_at(label, offset, |item| item.x >= self.width * 0.75)
    }

    fn choice(&self, label: &str, offset: f64) -> Option<Cell<'a>> {
        self.fields_at(label, offset, |item| {
            (self.width * 0.65..self.width * 0.74).contains(&item.x)
        })
        .filter(|cell| matches!(cell.amount, 1 | 2))
    }

    fn optional_line(&self, label: &str) -> Option<AmountWithChoice<'a>> {
        Some(AmountWithChoice {
            total: self.amount(label, 8.0)?,
            answer: self.choice(label, 8.0)?,
        })
    }

    fn require(&self, label: &str, offset: f64, field: &str) -> Result<Cell<'a>, String> {
        self.amount(label, offset)
            .ok_or_else(|| format!("Kolom {field} belum dapat dipetakan pada PDF ini."))
    }

    fn has_text(&self, label: &str) -> bool {
        self.rows.iter().any(|row| row.label.contains(label))
    }
}

#[derive(Clone, Copy)]
struct AmountWithChoice<'a> {
    total: Cell<'a>,
    answer: Cell<'a>,
}

impl AmountWithChoice<'_> {
    fn set(self, edits: &mut PageEdits, amount: i64) {
        self.total.set(edits, amount);
        self.answer.set(edits, if amount > 0 { 2 } else { 1 });
    }
}

fn taxable(net: i64, ptkp: i64) -> i64 {
    (net - ptkp).max(0) / 1000 * 1000
}

fn annual_tax(pkp: i64) -> i64 {
    let mut lower = 0;
    let mut tax = 0;
    for (upper, rate) in TAX_BANDS {
        tax += (pkp.min(upper) - lower).max(0) * rate / 100;
        lower = upper;
    }
    tax
}

fn is_standard_ptkp(ptkp: i64) -> bool {
    [54_000_000, 58_500_000, 63_000_000, 67_500_000, 72_000_000].contains(&ptkp)
}

fn reject_nonzero(fields: &Fields, targets: &[(&str, f64)]) -> Result<(), String> {
    if targets.iter().any(|(label, offset)| {
        fields
            .amount(label, *offset)
            .is_some_and(|cell| cell.amount != 0)
    }) {
        return Err("Dokumen ini memuat perhitungan khusus di luar cakupan pegawai tetap dengan satu pemberi kerja.".into());
    }
    Ok(())
}

type PageEdits = HashMap<usize, String>;
type TaxPlan = (&'static str, i64, Vec<PageEdits>);

fn year_end_cells<'a>(fields: &Fields<'a>) -> (Option<Cell<'a>>, Option<(Cell<'a>, Cell<'a>)>) {
    const DEBT_LABEL: &str = "memiliki utang pada akhir tahun pajak";
    let assets = fields
        .amount("harta pada akhir tahun pajak", 0.0)
        .filter(|cell| cell.amount >= 0);
    let debt = fields
        .amount(DEBT_LABEL, 8.0)
        .filter(|cell| cell.amount >= 0)
        .zip(fields.choice(DEBT_LABEL, 8.0));
    (assets, debt)
}

fn apply_year_end(
    fields: &Fields,
    input: YearEndAmounts,
    edits: &mut PageEdits,
) -> Result<(), String> {
    let (assets, debt) = year_end_cells(fields);
    if let Some(value) = input.assets {
        assets
            .ok_or("Kolom harta akhir tahun belum dapat dipetakan pada PDF ini.")?
            .set(edits, value);
    }
    if let Some(value) = input.debt {
        let (total, answer) =
            debt.ok_or("Kolom utang akhir tahun belum dapat dipetakan pada PDF ini.")?;
        total.set(edits, value);
        answer.set(edits, if value > 0 { 2 } else { 1 });
    }
    Ok(())
}

fn spt_plan(
    pages: &[FormPage],
    income: Option<i64>,
    year_end: YearEndAmounts,
    extras: ExtraIncome,
) -> Result<TaxPlan, String> {
    let [first, second, ..] = pages else {
        return Err("Pilih PDF SPT Tahunan Coretax dengan kedua halaman induk.".into());
    };
    let fields = Fields::new(first);
    let continuation = Fields::new(second);
    let heading: String = fields
        .rows
        .iter()
        .take_while(|row| row.y < 120.0)
        .flat_map(|row| row.label.chars())
        .filter(|ch| !ch.is_whitespace())
        .collect();
    if !heading.contains("spttahunan") || !fields.has_text("ikhtisar penghasilan neto") {
        return Err("Pilih PDF SPT Tahunan Orang Pribadi dari Coretax.".into());
    }
    reject_nonzero(
        &fields,
        &[
            ("angsuran pph pasal", 0.0),
            ("stp pph pasal", 0.0),
            ("terdapat pengurang pph terutang", 8.0),
            ("terdapat pengembalian/pengurangan kredit", 8.0),
            ("penghasilan neto dari usaha", 4.0),
        ],
    )?;
    reject_nonzero(
        &continuation,
        &[
            ("surat keputusan persetujuan pengangsuran", 7.0),
            ("pada spt yang dibetulkan", 0.0),
            ("kurang/lebih bayar karena pembetulan", 0.0),
        ],
    )?;
    let employment_label = "menerima penghasilan dalam negeri dari pekerjaan";
    let employment = fields.require(employment_label, 8.0, "penghasilan pekerjaan")?;
    let answer = fields
        .choice(employment_label, 8.0)
        .ok_or("Pilihan sumber penghasilan pada SPT tidak dapat dipetakan.")?;
    let other = fields.optional_line(OTHER_INCOME);
    let foreign = fields.optional_line(FOREIGN_INCOME);
    let source_other = original_income(other);
    let source_foreign = original_income(foreign);
    let net = fields.require("penghasilan neto setahun", 0.0, "neto setahun")?;
    let net_after = fields.require(
        "penghasilan neto setelah pengurang",
        0.0,
        "neto setelah pengurang",
    )?;
    let ptkp = fields
        .require("penghasilan tidak kena pajak", 0.0, "PTKP")?
        .amount;
    let pkp = fields.require("penghasilan kena pajak (", 0.0, "PKP")?;
    let tax = fields
        .rows
        .iter()
        .find(|row| {
            row.label
                .trim_start_matches(|ch: char| ch.is_ascii_digit() || ch == ' ' || ch == '.')
                == "pph terutang"
        })
        .and_then(|row| {
            row.items
                .iter()
                .rev()
                .filter(|item| item.x >= first.width * 0.75)
                .find_map(|item| {
                    Some(Cell {
                        item,
                        amount: parse_amount(&item.text)?,
                    })
                })
        })
        .ok_or("Kolom PPh terutang belum dapat dipetakan pada PDF ini.")?;
    let tax_after = fields.require(TAX_AFTER_DEDUCTIONS, 0.0, "PPh terutang setelah pengurang")?;
    let credit = fields.require(TAX_CREDIT, 8.0, "kredit pajak")?;
    let balance = continuation.require(
        "pph kurang/lebih bayar (9-10a",
        0.0,
        "PPh kurang/lebih bayar",
    )?;
    let balance_final = continuation.require(
        "pph yang masih harus dibayar",
        0.0,
        "PPh yang masih harus dibayar",
    )?;
    if !is_standard_ptkp(ptkp)
        || credit.amount < 0
        || source_other < 0
        || source_foreign < 0
        || net.amount != employment.amount + source_other + source_foreign
        || net_after.amount > net.amount
    {
        return Err(
            "Total penghasilan pada SPT ini belum dapat direkonsiliasi dalam cakupan penghitungan tarif umum.".into(),
        );
    }
    let mut edits = PageEdits::new();
    let mut second_edits = PageEdits::new();
    let wages = income.unwrap_or(employment.amount);
    let new_other = extras.other.unwrap_or(source_other);
    let new_foreign = extras.foreign.unwrap_or(source_foreign);
    let income_changed =
        wages != employment.amount || new_other != source_other || new_foreign != source_foreign;
    if income_changed || extras.foreign_credit.is_some() {
        let new_net = wages + new_other + new_foreign;
        if new_net > MAX_AMOUNT {
            return Err("Jumlah penghasilan melebihi batas perhitungan.".into());
        }
        let deduction = net.amount - net_after.amount;
        if new_net < deduction {
            return Err(
                "Penghasilan neto lebih rendah dari pengurang yang tercantum pada SPT.".into(),
            );
        }
        let new_net_after = new_net - deduction;
        let new_pkp = taxable(new_net_after, ptkp);
        let new_tax = annual_tax(new_pkp);
        let new_credit = total_tax_credit(
            &extras,
            credit.amount,
            source_foreign,
            new_foreign,
            new_pkp,
            new_tax,
        )?;
        if wages != employment.amount {
            AmountWithChoice {
                total: employment,
                answer,
            }
            .set(&mut edits, wages);
        }
        if extras.other.is_some() {
            other
                .ok_or("Kolom penghasilan dalam negeri lainnya tidak dapat dipetakan.")?
                .set(&mut edits, new_other);
        }
        if extras.foreign.is_some() {
            foreign
                .ok_or("Kolom penghasilan luar negeri tidak dapat dipetakan.")?
                .set(&mut edits, new_foreign);
        }
        if new_credit != credit.amount {
            fields
                .optional_line(TAX_CREDIT)
                .ok_or("Pilihan kredit pajak pada SPT tidak dapat dipetakan.")?
                .set(&mut edits, new_credit);
        }
        net.set(&mut edits, new_net);
        net_after.set(&mut edits, new_net_after);
        pkp.set(&mut edits, new_pkp);
        tax.set(&mut edits, new_tax);
        tax_after.set(&mut edits, new_tax);
        balance.set(&mut second_edits, new_tax - new_credit);
        balance_final.set(&mut second_edits, new_tax - new_credit);
    }
    apply_year_end(&continuation, year_end, &mut second_edits)?;
    Ok((
        "SPT Tahunan Coretax",
        employment.amount,
        vec![edits, second_edits],
    ))
}

fn original_income(line: Option<AmountWithChoice>) -> i64 {
    line.map_or(0, |line| line.total.amount)
}

fn total_tax_credit(
    extras: &ExtraIncome,
    original_total: i64,
    original_foreign_income: i64,
    foreign_income: i64,
    pkp: i64,
    tax: i64,
) -> Result<i64, String> {
    let previous = if original_total > 0 && original_foreign_income > 0 {
        extras.original_foreign_credit.ok_or("Isi kredit PPh 24 yang sudah tercakup dalam PDF. Masukkan 0 bila kredit lama tidak ada.")?
    } else {
        0
    };
    if previous > original_total {
        return Err("Kredit PPh 24 lama melebihi total kredit pajak di PDF.".into());
    }
    let eligible = extras.foreign_credit.unwrap_or(previous);
    let ceiling = if pkp == 0 {
        0
    } else {
        ((i128::from(foreign_income.min(pkp)) * i128::from(tax)) / i128::from(pkp)) as i64
    };
    if eligible > ceiling {
        return Err("Kredit PPh 24 melebihi batas berdasarkan penghasilan luar negeri dan PPh terutang. Periksa nominal yang dapat dikreditkan.".into());
    }
    let total = original_total - previous + eligible;
    if total > MAX_AMOUNT {
        return Err("Jumlah kredit pajak melebihi batas perhitungan.".into());
    }
    Ok(total)
}

fn a1_plan(page: &FormPage, income: Option<i64>) -> Result<TaxPlan, String> {
    let fields = Fields::new(page);
    let legacy = page.items.iter().any(|item| {
        let text = item.text.to_ascii_lowercase();
        text.contains("1721 - a1") || text.contains("1721-a1")
    });
    let current = page
        .items
        .iter()
        .any(|item| item.text.trim().eq_ignore_ascii_case("bpa1"));
    if !(legacy || current) || !fields.has_text("rincian penghasilan dan penghitungan") {
        return Err("Pilih PDF bukti potong 1721-A1 atau BPA1.".into());
    }
    if legacy && legacy_a1_outside_scope(&fields) {
        return Err(
            "Perhitungan A1 ini tersedia untuk pegawai tetap dengan masa kerja setahun penuh."
                .into(),
        );
    }
    reject_nonzero(
        &fields,
        &[
            ("penghasilan neto masa pajak sebelumnya", 0.0),
            ("penghasilan neto dari pemotong sebelumnya", 0.0),
            ("dipotong dari bukti pemotongan sebelumnya", 0.0),
            ("dipotong masa pajak sebelumnya", 0.0),
        ],
    )?;
    let require = |label, name| fields.require(label, 0.0, name);
    let salary = require(
        if legacy {
            "gaji/pensiunan"
        } else {
            "gaji atau uang pensiun"
        },
        "gaji",
    )?;
    let gross = require("jumlah penghasilan bruto", "jumlah penghasilan bruto")?;
    let fee = require("biaya jabatan", "biaya jabatan")?;
    let deduction = require("jumlah pengurangan", "jumlah pengurangan")?;
    let net = require(
        if legacy {
            "jumlah penghasilan netto"
        } else {
            "jumlah penghasilan neto ("
        },
        "penghasilan neto",
    )?;
    let annual_net = require(
        "jumlah penghasilan neto untuk",
        "neto untuk penghitungan PPh 21",
    )?;
    let ptkp = require("penghasilan tidak kena pajak", "PTKP")?.amount;
    let pkp = require("penghasilan kena pajak setahun/disetahunkan (", "PKP")?;
    let annual = require("atas penghasilan kena pajak setahun", "PPh 21 atas PKP")?;
    let due = require("pph pasal 21 terutang", "PPh 21 terutang")?;
    if !is_standard_ptkp(ptkp)
        || annual_net.amount != net.amount
        || salary.amount > gross.amount
        || fee.amount > deduction.amount
    {
        return Err(
            "Bukti potong ini belum sesuai cakupan penghasilan setahun dari satu pemberi kerja."
                .into(),
        );
    }
    let mut edits = PageEdits::new();
    if let Some(income) = income {
        let other_income = gross.amount - salary.amount;
        let new_fee = (income / 20).min(6_000_000);
        let new_deduction = deduction.amount - fee.amount + new_fee;
        if income < other_income || income < new_deduction {
            return Err("Penghasilan bruto lebih rendah dari komponen penghasilan lain atau pengurang yang tercantum pada A1.".into());
        }
        let new_net = income - new_deduction;
        let new_pkp = taxable(new_net, ptkp);
        let new_tax = annual_tax(new_pkp);
        salary.set(&mut edits, income - other_income);
        gross.set(&mut edits, income);
        fee.set(&mut edits, new_fee);
        deduction.set(&mut edits, new_deduction);
        net.set(&mut edits, new_net);
        annual_net.set(&mut edits, new_net);
        pkp.set(&mut edits, new_pkp);
        annual.set(&mut edits, new_tax);
        due.set(&mut edits, new_tax);
        if current && !legacy {
            let credit = require(
                "terutang pada bukti pemotongan ini",
                "PPh 21 pada bukti potong",
            )?;
            let paid = require(
                "yang telah dipotong / ditanggung pemerintah",
                "PPh 21 yang sudah dipotong",
            )?
            .amount;
            let last = require(
                "kurang bayar/lebih bayar masa pajak",
                "PPh 21 masa pajak terakhir",
            )?;
            credit.set(&mut edits, new_tax);
            last.set(&mut edits, new_tax - paid);
        }
    }
    Ok((
        if legacy { "1721-A1" } else { "BPA1" },
        gross.amount,
        vec![edits],
    ))
}

fn legacy_a1_outside_scope(fields: &Fields) -> bool {
    let pension = fields.rows.iter().any(|row| {
        let code = row.items.iter().find(|item| item.text.trim() == "21-100-01");
        let pension_code = row.items.iter().find(|item| item.text.trim() == "21-100-02");
        matches!((code, pension_code), (Some(employee), Some(pension)) if row.items.iter().any(|item| {
            item.text.trim().eq_ignore_ascii_case("x") && employee.x < item.x && item.x < pension.x
        }))
    });
    let partial = fields
        .rows
        .iter()
        .find(|row| {
            row.items
                .iter()
                .any(|item| item.text.to_ascii_lowercase().contains("masa perolehan"))
        })
        .and_then(|header| {
            fields
                .rows
                .iter()
                .filter(|row| (header.y + 16.0..=header.y + 27.0).contains(&row.y))
                .map(|row| {
                    row.items
                        .iter()
                        .filter(|item| item.x >= fields.width * 0.84)
                        .filter_map(|item| item.text.trim().parse::<u8>().ok())
                        .filter(|month| (1..=12).contains(month))
                        .collect::<Vec<_>>()
                })
                .find(|months| months.len() == 2)
        })
        .is_some_and(|months| months != [1, 12]);
    pension || partial
}

fn open(bytes: &[u8], kind: Kind) -> Result<(Document, Vec<FormPage>, usize), String> {
    if bytes.len() > MAX_PDF {
        return Err("Ukuran PDF maksimal 50 MB.".into());
    }
    let document = Document::load_mem(bytes)
        .map_err(|_| "PDF tidak dapat dibuka. Pilih PDF digital yang dapat dibaca.")?;
    if document.is_encrypted() {
        return Err("Buka proteksi PDF terlebih dahulu, lalu pilih kembali filenya.".into());
    }
    let page_ids = document.get_pages();
    let count = page_ids.len();
    let pages = page_ids
        .into_values()
        .take(if kind == Kind::Spt { 2 } else { 1 })
        .map(|id| read_page(&document, id))
        .collect::<Result<Vec<_>, _>>()?;
    if pages.first().is_none_or(|page| page.items.is_empty()) {
        return Err(
            "Teks PDF tidak dapat dibaca. Pilih PDF digital dari Coretax atau pemberi kerja."
                .into(),
        );
    }
    Ok((document, pages, count))
}

fn plan(
    kind: Kind,
    pages: &[FormPage],
    income: Option<i64>,
    year_end: YearEndAmounts,
    extras: ExtraIncome,
) -> Result<TaxPlan, String> {
    match kind {
        Kind::Spt => spt_plan(pages, income, year_end, extras),
        Kind::A1 => a1_plan(pages.first().ok_or("PDF tidak memiliki halaman.")?, income),
    }
}

pub fn read_json(bytes: &[u8], kind: &str) -> Result<String, String> {
    let kind = match kind {
        "spt" => Kind::Spt,
        "a1" => Kind::A1,
        _ => return Err("Jenis dokumen pajak tidak dikenali.".into()),
    };
    let (_, pages, total_pages) = open(bytes, kind)?;
    let (form, income, _) = plan(
        kind,
        &pages,
        None,
        YearEndAmounts::default(),
        ExtraIncome::default(),
    )?;
    let (other_income, foreign_income, tax_credit, tax_payable) = if kind == Kind::Spt {
        let fields = Fields::new(&pages[0]);
        let value = |label| fields.optional_line(label).map(|line| line.total.amount);
        (
            value(OTHER_INCOME),
            value(FOREIGN_INCOME),
            value(TAX_CREDIT),
            fields
                .amount(TAX_AFTER_DEDUCTIONS, 0.0)
                .map(|cell| cell.amount),
        )
    } else {
        (None, None, None, None)
    };
    let (assets, debt) = if let Some(second) = pages.get(1) {
        let fields = Fields::new(second);
        let (assets, debt) = year_end_cells(&fields);
        (
            assets.map(|cell| cell.amount),
            debt.map(|(cell, _)| cell.amount),
        )
    } else {
        (None, None)
    };
    serde_json::to_string(&Info {
        form,
        income,
        total_pages,
        assets,
        debt,
        other_income,
        foreign_income,
        tax_credit,
        tax_payable,
    })
    .map_err(|_| "Hasil pembacaan PDF gagal disiapkan.".into())
}

pub fn edit_pdf(bytes: &[u8], input: &str) -> Result<Vec<u8>, String> {
    let EditInput {
        kind,
        income,
        assets,
        debt,
        other_income,
        foreign_income,
        foreign_credit,
        original_foreign_credit,
    } = serde_json::from_str(input).map_err(|_| "Data perhitungan tidak valid.")?;
    let income = requested_amount(&income, "penghasilan")?;
    let year_end = YearEndAmounts {
        assets: optional_amount(assets.as_deref(), "harta akhir tahun")?,
        debt: optional_amount(debt.as_deref(), "utang akhir tahun")?,
    };
    let extras = ExtraIncome {
        other: optional_amount(other_income.as_deref(), "penghasilan dalam negeri lainnya")?,
        foreign: optional_amount(foreign_income.as_deref(), "penghasilan luar negeri")?,
        foreign_credit: optional_amount(foreign_credit.as_deref(), "kredit PPh 24")?,
        original_foreign_credit: optional_amount(
            original_foreign_credit.as_deref(),
            "kredit PPh 24 lama",
        )?,
    };
    let (mut document, pages, _) = open(bytes, kind)?;
    let (_, _, edits) = plan(kind, &pages, Some(income), year_end, extras)?;
    if edits.iter().all(HashMap::is_empty) {
        return Ok(bytes.to_vec());
    }
    for (page, changes) in pages.into_iter().zip(edits) {
        write_page(&mut document, page, changes)?;
    }
    document.prune_objects();
    let mut output = Vec::with_capacity(bytes.len());
    document
        .save_to(&mut output)
        .map_err(|_| "Gagal menyimpan perubahan PDF.")?;
    Ok(output)
}

fn optional_amount(value: Option<&str>, label: &str) -> Result<Option<i64>, String> {
    value
        .map(str::trim)
        .filter(|text| !text.is_empty())
        .map(|text| requested_amount(text, label))
        .transpose()
}

fn requested_amount(input: &str, label: &str) -> Result<i64, String> {
    let input = input.trim();
    if input.is_empty() || !input.bytes().all(|byte| byte.is_ascii_digit()) {
        return Err(format!("Isi {label} dengan angka tanpa titik atau koma."));
    }
    input
        .parse::<i64>()
        .ok()
        .filter(|amount| *amount <= MAX_AMOUNT)
        .ok_or_else(|| format!("Nominal {label} melebihi batas perhitungan."))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn annual_tax_uses_rounded_pkp_and_marginal_bands() {
        assert_eq!(taxable(134_000_999, 54_000_000), 80_000_000);
        assert_eq!(annual_tax(80_000_000), 6_000_000);
        assert_eq!(annual_tax(5_100_000_000), 1_479_000_000);
        assert_eq!(taxable(50_000_000, 54_000_000), 0);
    }

    #[test]
    fn foreign_credit_replaces_its_previous_share_without_changing_domestic_credit() {
        let mut extras = ExtraIncome {
            foreign_credit: Some(1_000_000),
            original_foreign_credit: Some(2_000_000),
            ..ExtraIncome::default()
        };
        assert_eq!(
            total_tax_credit(&extras, 7_000_000, 30_000_000, 20_000_000, 80_000_000, 6_000_000),
            Ok(6_000_000)
        );
        extras.foreign_credit = Some(1_500_001);
        assert!(total_tax_credit(
            &extras, 7_000_000, 30_000_000, 20_000_000, 80_000_000, 6_000_000
        )
        .is_err());
        extras.foreign_credit = Some(0);
        assert_eq!(
            total_tax_credit(&extras, 7_000_000, 30_000_000, 0, 60_000_000, 3_000_000),
            Ok(5_000_000)
        );
        extras.original_foreign_credit = None;
        assert!(
            total_tax_credit(&extras, 7_000_000, 30_000_000, 0, 60_000_000, 3_000_000).is_err()
        );
    }

    #[test]
    fn reads_printed_rupiah() {
        assert_eq!(parse_amount("17.724.473"), Some(17_724_473));
        assert_eq!(parse_amount("-6,000,000"), Some(-6_000_000));
        assert_eq!(parse_amount("-"), Some(0));
        assert_eq!(parse_amount("1.20"), None);
    }

    #[test]
    fn changes_a1_numbers_in_place_and_preserves_the_tax_already_withheld() {
        use lopdf::content::{Content, Operation};
        use lopdf::{dictionary, Object, Stream};

        let mut pdf = Document::with_version("1.4");
        let pages = pdf.new_object_id();
        let font = pdf
            .add_object(dictionary! {"Type"=>"Font", "Subtype"=>"Type1", "BaseFont"=>"Helvetica"});
        let mut operations = Vec::new();
        let mut text = |x: i64, y: i64, value: &str| {
            operations.extend([
                Operation::new("BT", vec![]),
                Operation::new("Tf", vec![Object::Name(b"F1".to_vec()), 8.into()]),
                Operation::new(
                    "Tm",
                    vec![1.into(), 0.into(), 0.into(), 1.into(), x.into(), y.into()],
                ),
                Operation::new("Tj", vec![Object::string_literal(value)]),
                Operation::new("ET", vec![]),
            ]);
        };
        text(474, 786, "FORMULIR 1721 - A1");
        text(
            32,
            560,
            "B. RINCIAN PENGHASILAN DAN PENGHITUNGAN PPh PASAL 21",
        );
        let cells = [
            ("GAJI/PENSIUNAN", "100.000.000"),
            ("JUMLAH PENGHASILAN BRUTO", "110.000.000"),
            ("BIAYA JABATAN", "5.500.000"),
            ("JUMLAH PENGURANGAN", "7.500.000"),
            ("JUMLAH PENGHASILAN NETTO", "102.500.000"),
            ("JUMLAH PENGHASILAN NETO UNTUK", "102.500.000"),
            ("PENGHASILAN TIDAK KENA PAJAK", "54.000.000"),
            (
                "PENGHASILAN KENA PAJAK SETAHUN/DISETAHUNKAN (14-15)",
                "48.500.000",
            ),
            (
                "PPH PASAL 21 ATAS PENGHASILAN KENA PAJAK SETAHUN",
                "2.425.000",
            ),
            ("PPH PASAL 21 TERUTANG", "2.425.000"),
            ("PPH PASAL 21 YANG TELAH DIPOTONG DAN DILUNASI", "2.425.000"),
        ];
        for (i, (label, amount)) in cells.iter().enumerate() {
            let y = 540 - i as i64 * 14;
            text(32, y, label);
            text(510, y, amount);
        }
        let content = Content { operations }.encode().unwrap();
        let contents = pdf.add_object(Stream::new(dictionary! {}, content));
        let page = pdf.add_object(
            dictionary! {"Type"=>"Page","Parent"=>pages,"Contents"=>contents,
            "MediaBox"=>vec![0.into(), 0.into(), 595.into(), 842.into()],
            "Resources"=>dictionary! {"Font"=>dictionary! {"F1"=>font}}},
        );
        pdf.objects.insert(
            pages,
            dictionary! {"Type"=>"Pages","Kids"=>vec![page.into()],"Count"=>1}.into(),
        );
        let catalog = pdf.add_object(dictionary! {"Type"=>"Catalog","Pages"=>pages});
        pdf.trailer.set("Root", catalog);
        let mut source = Vec::new();
        pdf.save_to(&mut source).unwrap();

        let edited = edit_pdf(&source, r#"{"kind":"a1","income":"172600999"}"#).unwrap();
        let (_, page, count) = open(&edited, Kind::A1).unwrap();
        assert_eq!(count, 1);
        let form = Fields::new(&page[0]);
        let value = |label| form.amount(label, 0.0).unwrap().amount;
        assert_eq!(value("gaji/pensiunan"), 162_600_999);
        assert_eq!(value("jumlah penghasilan bruto"), 172_600_999);
        assert_eq!(value("biaya jabatan"), 6_000_000);
        assert_eq!(value("jumlah pengurangan"), 8_000_000);
        assert_eq!(value("pph pasal 21 terutang"), 10_590_000);
        assert_eq!(value("yang telah dipotong dan dilunasi"), 2_425_000);
        assert!(edit_pdf(&source, r#"{"kind":"a1","income":"17.000.000,50"}"#).is_err());
    }
}
