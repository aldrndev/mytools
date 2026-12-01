use std::collections::{HashMap, HashSet};

use serde::{Deserialize, Serialize};

use crate::pdf_editor::{
    edit_pdf_bytes_with_moves, extract_pdf_document, EditOperation, ExtractedPdfDocument,
    ExtractedTextItem, HorizontalMoves,
};

const MAX_AMOUNT: i64 = 99_999_999_999_999; // hundredths of a rupiah
                                            // Keep the MVP UI and the shared preview/export engine disabled together.
const STATEMENT_INCOME_ENABLED: bool = cfg!(feature = "statement-income");

type Cell<'a> = &'a ExtractedTextItem;
type Row<'a> = Vec<Cell<'a>>;
type Result<T> = std::result::Result<T, String>;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StatementEditInput {
    group_id: Option<usize>,
    opening_balance: String,
    debit_multiplier: u64,
    credit_multiplier: u64,
    #[serde(default)]
    incomes: Vec<IncomeInput>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct StatementSelection {
    group_id: usize,
}

#[derive(Deserialize)]
#[serde(untagged)]
enum StatementRequest {
    Edit(StatementEditInput),
    Select(StatementSelection),
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct IncomeInput {
    row_id: usize,
    kind: IncomeKind,
    amount: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
enum IncomeKind {
    #[serde(alias = "youtube")]
    Adsense,
    Salary,
}

impl IncomeKind {
    fn description(&self) -> &'static str {
        match self {
            Self::Adsense => "TRANSFER MASUK GOOGLE ADSENSE",
            Self::Salary => "GAJI",
        }
    }
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct StatementEditPreview {
    original_opening: String,
    new_opening: String,
    original_closing: String,
    new_closing: String,
    total_debit: String,
    total_credit: String,
    rows: Vec<StatementEditRow>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct StatementGroupSummary<'a> {
    id: usize,
    bank: Option<&'a str>,
    account_suffix: Option<String>,
    period: Option<&'a str>,
    currency: &'a str,
    first_page: usize,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct GroupedPreview<'a> {
    group_id: usize,
    groups: Vec<StatementGroupSummary<'a>>,
    #[serde(flatten)]
    preview: StatementEditPreview,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct StatementEditRow {
    id: usize,
    page: usize,
    date: String,
    description: String,
    debit: String,
    credit: String,
    balance: String,
    original_debit: String,
    original_credit: String,
    original_balance: String,
    can_convert_to_income: bool,
    #[serde(skip)]
    income_credit_right: Option<f64>,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Summary {
    Opening,
    Closing,
    Debit,
    Credit,
}

struct Transaction<'a> {
    date: Cell<'a>,
    description: Row<'a>,
    continuation: Row<'a>,
    branch: Row<'a>,
    debit: Option<Cell<'a>>,
    credit: Option<Cell<'a>>,
    credit_placeholder: Option<Cell<'a>>,
    marker: Option<Cell<'a>>,
    credit_offset: Option<f64>,
    balance: Option<Cell<'a>>,
}

#[derive(Default)]
struct Statement<'a> {
    opening: Vec<Cell<'a>>,
    closing: Option<Cell<'a>>,
    totals: Vec<(Summary, Cell<'a>, Option<Cell<'a>>)>,
    rows: Vec<Transaction<'a>>,
}

#[derive(Clone, Default, PartialEq, Eq)]
struct StatementHeader {
    bank: Option<&'static str>,
    account: Option<String>,
    period: Option<String>,
}

struct StatementGroup<'a> {
    header: StatementHeader,
    currency: String,
    first_page: usize,
    statement: Statement<'a>,
}

#[derive(Clone, Copy)]
enum FlowColumns {
    Separate { second: f64, credit_offset: f64 },
    Mutation,
}

#[derive(Clone, Copy)]
struct Columns {
    date_end: f64,
    description_end: f64,
    amounts_start: f64,
    balance_start: f64,
    flow: FlowColumns,
}

fn location(cell: Cell<'_>) -> String {
    format!(
        "Halaman {}, posisi {:.0} pt dari atas",
        cell.page_index + 1,
        cell.y
    )
}

fn decimal_separator(text: &str) -> Option<char> {
    let (index, separator) = text
        .char_indices()
        .rev()
        .find(|&(_, c)| matches!(c, '.' | ','))?;
    (text.len() - index == 3).then_some(separator)
}

fn parse_number(text: &str) -> Option<i64> {
    let text = text.trim();
    if text.len() > 32 {
        return None;
    }
    let (negative, body) = match text.strip_prefix('-') {
        Some(rest) => (true, rest),
        None => (false, text.strip_prefix('+').unwrap_or(text)),
    };
    let decimal = decimal_separator(body);
    let (whole, fraction) = decimal
        .and_then(|separator| body.rsplit_once(separator))
        .unwrap_or((body, "00"));
    let group = match decimal {
        Some('.') => ',',
        Some(',') => '.',
        _ if whole.contains(',') => ',',
        _ => '.',
    };
    let groups: Vec<_> = whole.split(group).collect();
    if !groups.iter().enumerate().all(|(i, part)| {
        !part.is_empty()
            && part.bytes().all(|b| b.is_ascii_digit())
            && (groups.len() == 1 || (i == 0 && part.len() <= 3) || (i != 0 && part.len() == 3))
    }) || fraction.len() != 2
        || !fraction.bytes().all(|b| b.is_ascii_digit())
    {
        return None;
    }
    let integer: i64 = groups.concat().parse().ok()?;
    let value = integer
        .checked_mul(100)?
        .checked_add(fraction.parse().ok()?)?;
    (value <= MAX_AMOUNT).then_some(if negative { -value } else { value })
}

fn parse_opening_input(text: &str) -> Option<i64> {
    let text = text.trim();
    let digits = text.strip_prefix('-').unwrap_or(text);
    let (whole, fraction) = digits.split_once([',', '.']).unwrap_or((digits, "00"));
    if whole.is_empty()
        || whole.len() > 12
        || !whole.bytes().all(|byte| byte.is_ascii_digit())
        || !(1..=2).contains(&fraction.len())
        || !fraction.bytes().all(|byte| byte.is_ascii_digit())
    {
        return None;
    }
    let adjustment = if fraction.len() == 1 { 10 } else { 1 };
    let whole: i64 = whole.parse().ok()?;
    let fraction: i64 = fraction.parse().ok()?;
    let value = whole * 100 + fraction * adjustment;
    Some(if text.starts_with('-') { -value } else { value })
}

fn number(cell: Cell<'_>) -> Result<i64> {
    parse_number(&cell.text).ok_or_else(|| {
        format!(
            "{}: nominal tidak dikenali. Gunakan format rupiah Indonesia.",
            location(cell)
        )
    })
}

fn formatted(value: i64, group: Option<char>, decimal: char, cents: bool) -> String {
    let absolute = value.unsigned_abs();
    let whole = (absolute / 100).to_string();
    let mut text = String::new();
    if value < 0 {
        text.push('-');
    }
    for (i, digit) in whole.chars().enumerate() {
        if let Some(group) = group.filter(|_| i != 0 && (whole.len() - i) % 3 == 0) {
            text.push(group);
        }
        text.push(digit);
    }
    if cents || absolute % 100 != 0 {
        text.push_str(&format!("{decimal}{:02}", absolute % 100));
    }
    text
}

fn money(value: i64) -> String {
    formatted(value, Some('.'), ',', true)
}

fn lines(page: &[ExtractedTextItem]) -> Vec<Row<'_>> {
    let mut ordered: Vec<_> = page
        .iter()
        .filter(|c| c.x.is_finite() && c.y.is_finite())
        .collect();
    ordered.sort_by(|a, b| a.y.total_cmp(&b.y));
    let mut rows: Vec<Row<'_>> = Vec::new();
    for cell in ordered {
        if let Some(last) = rows.last_mut().filter(|r| cell.y - r[0].y <= 2.4) {
            last.push(cell);
        } else {
            rows.push(vec![cell]);
        }
    }
    for row in &mut rows {
        row.sort_by(|a, b| a.x.total_cmp(&b.x));
    }
    rows
}

fn center(cell: Cell<'_>) -> f64 {
    cell.x + cell.width / 2.0
}

fn matches_label(cell: Cell<'_>, names: &[&str]) -> bool {
    names
        .iter()
        .any(|name| cell.text.eq_ignore_ascii_case(name))
}

fn header(row: &Row<'_>, nearby: &[Row<'_>]) -> Option<Columns> {
    let find = |names: &[&str]| {
        row.iter()
            .copied()
            .find(|&cell| matches_label(cell, names))
            .map(center)
    };
    let description = find(&[
        "Keterangan",
        "Deskripsi",
        "Uraian",
        "Description",
        "Details",
    ])?;
    let balance = find(&["Saldo", "Balance", "Running Balance"])?;
    let date = nearby
        .iter()
        .flatten()
        .copied()
        .filter(|cell| (cell.y - row[0].y).abs() <= 9.0 && center(cell) < description)
        .find(|&cell| {
            matches_label(
                cell,
                &["Tanggal", "Tgl", "Date", "Trans", "Transaction Date"],
            )
        })
        .map(center)?;
    let (first, last, flow) = match (
        find(&["Debit", "Debet", "Penarikan", "Withdrawal"]),
        find(&["Kredit", "Credit", "Setoran", "Deposit"]),
        find(&["Mutasi"]),
    ) {
        (Some(debit), Some(credit), _) if debit != credit => (
            debit.min(credit),
            debit.max(credit),
            FlowColumns::Separate {
                second: (debit + credit) / 2.0,
                credit_offset: credit - debit,
            },
        ),
        (None, None, Some(movement)) => (movement, movement, FlowColumns::Mutation),
        _ => return None,
    };
    let preceding_amounts = match find(&["CBG", "Cabang", "Branch"]) {
        Some(branch) if description < branch && branch < first => branch,
        _ => description,
    };
    (date < description && description < first && last < balance).then_some(Columns {
        date_end: (date + description) / 2.0,
        description_end: if preceding_amounts > description {
            preceding_amounts - 14.0
        } else {
            (preceding_amounts + first) / 2.0
        },
        amounts_start: (preceding_amounts + first) / 2.0,
        balance_start: (last + balance) / 2.0,
        flow,
    })
}

fn summary<'a>(row: &Row<'a>) -> Result<Option<(Summary, Cell<'a>, Option<Cell<'a>>)>> {
    let start = usize::from(row.first().is_some_and(|cell| is_date(&cell.text)));
    let Some(label) = row.get(start) else {
        return Ok(None);
    };
    let normalize = |text: &str| {
        text.trim_end_matches(':')
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ")
            .to_ascii_lowercase()
    };
    let first = normalize(&label.text);
    let (name, consumed) =
        if ["saldo", "total", "mutasi", "opening", "closing"].contains(&first.as_str()) {
            let Some(next) = row.get(start + 1) else {
                return Ok(None);
            };
            (format!("{first} {}", normalize(&next.text)), 2)
        } else {
            (first, 1)
        };
    let (role, count_allowed) = match name.as_str() {
        "saldo awal" | "opening balance" | "beginning balance" => (Summary::Opening, false),
        "saldo akhir" | "closing balance" | "ending balance" => (Summary::Closing, false),
        "total debit" | "total debet" => (Summary::Debit, false),
        "total kredit" | "total credit" => (Summary::Credit, false),
        "mutasi db" => (Summary::Debit, true),
        "mutasi cr" => (Summary::Credit, true),
        _ => return Ok(None),
    };
    let mut cells = row
        .iter()
        .skip(start + consumed)
        .copied()
        .filter(|c| c.text != ":");
    let value = cells.next().filter(|c| parse_number(&c.text).is_some());
    let count = cells.next();
    if let Some(value) = value.filter(|_| {
        count.is_none_or(|c| count_allowed && c.text.bytes().all(|b| b.is_ascii_digit()))
            && cells.next().is_none()
    }) {
        Ok(Some((role, value, count)))
    } else {
        Err(format!(
            "{}: nominal ringkasan tidak dapat dikenali.",
            location(label)
        ))
    }
}

fn is_date(value: &str) -> bool {
    let groups: Vec<_> = value.split(['/', '-', '.']).collect();
    match groups.as_slice() {
        [day, month] | [day, month, _] => {
            (1..=2).contains(&day.len())
                && (1..=2).contains(&month.len())
                && day.parse::<u8>().is_ok_and(|n| (1..=31).contains(&n))
                && month.parse::<u8>().is_ok_and(|n| (1..=12).contains(&n))
                && groups.get(2).is_none_or(|year| {
                    matches!(year.len(), 2 | 4) && year.bytes().all(|c| c.is_ascii_digit())
                })
        }
        _ => false,
    }
}

fn date_cell<'a>(row: &Row<'a>, cols: Columns) -> Option<Cell<'a>> {
    row.first()
        .copied()
        .filter(|&cell| center(cell) < cols.date_end && is_date(&cell.text))
}

fn transaction<'a>(row: &Row<'a>, cols: Columns, date: Cell<'a>) -> Result<Transaction<'a>> {
    let mut debit = None;
    let mut credit = None;
    let mut movement = None;
    let mut balance = None;
    let mut marker = None;
    let mut credit_placeholder = None;
    let mut description = Vec::new();
    let mut branch = Vec::new();
    for cell in row.iter().skip(1).copied() {
        let x = center(cell);
        let target = if x < cols.amounts_start {
            if !is_date(&cell.text) || x >= cols.date_end {
                if x < cols.description_end {
                    description.push(cell);
                } else {
                    branch.push(cell);
                }
            }
            continue;
        } else if x >= cols.balance_start {
            &mut balance
        } else {
            match cols.flow {
                FlowColumns::Separate {
                    second,
                    credit_offset,
                } => {
                    if (x < second) == (credit_offset > 0.0) {
                        &mut debit
                    } else {
                        if matches!(cell.text.as_str(), "-" | "—") {
                            credit_placeholder = Some(cell);
                            continue;
                        }
                        &mut credit
                    }
                }
                FlowColumns::Mutation => {
                    if matches_label(cell, &["DB", "DR", "CR"]) {
                        if marker.replace(cell).is_some() {
                            return Err(format!("{}: arah mutasi ambigu.", location(cell)));
                        }
                        continue;
                    }
                    &mut movement
                }
            }
        };
        if matches!(cell.text.as_str(), "-" | "—") {
            continue;
        }
        if target.replace(cell).is_some() {
            return Err(format!(
                "{}: beberapa potongan teks menempati satu sel.",
                location(cell)
            ));
        }
    }
    if let Some(movement) = movement {
        if marker.is_some_and(|c| !c.text.eq_ignore_ascii_case("CR")) {
            debit = Some(movement);
        } else {
            credit = Some(movement);
        }
    }
    if debit.is_none() && credit.is_none() {
        return Err(format!(
            "{}: nominal transaksi tidak ditemukan.",
            location(date)
        ));
    }
    if balance.is_none() && matches!(cols.flow, FlowColumns::Separate { .. }) {
        return Err(format!(
            "{}: saldo transaksi tidak ditemukan.",
            location(date)
        ));
    }
    Ok(Transaction {
        date,
        description,
        continuation: Vec::new(),
        branch,
        debit,
        credit,
        credit_placeholder,
        marker,
        credit_offset: match cols.flow {
            FlowColumns::Separate { credit_offset, .. } => Some(credit_offset),
            FlowColumns::Mutation => None,
        },
        balance,
    })
}

fn header_value(rows: &[Row<'_>], labels: &[&str]) -> Option<String> {
    for row in rows {
        for (index, cell) in row.iter().enumerate() {
            let (key, inline) = cell.text.split_once(':').unwrap_or((&cell.text, ""));
            if labels
                .iter()
                .any(|label| key.trim().eq_ignore_ascii_case(label))
            {
                let value = std::iter::once(inline)
                    .chain(row[index + 1..].iter().map(|cell| cell.text.as_str()))
                    .map(|part| part.trim().trim_start_matches(':').trim())
                    .filter(|part| !part.is_empty())
                    .collect::<Vec<_>>()
                    .join(" ");
                if !value.is_empty() {
                    return Some(value);
                }
            }
        }
    }
    None
}

fn currency_code(value: String) -> Option<String> {
    (value.len() == 3 && value.bytes().all(|byte| byte.is_ascii_alphabetic()))
        .then(|| value.to_ascii_uppercase())
}

fn statement_header(rows: &[Row<'_>], footer: &[Row<'_>]) -> StatementHeader {
    let bank = rows
        .iter()
        .flatten()
        .chain(footer.iter().flatten())
        .find_map(|cell| {
            let text = cell.text.to_ascii_uppercase().replace("PT. ", "PT ");
            if text.starts_with("REKENING TAHAPAN") || text == "BCA" {
                return Some("BCA");
            }
            ["OCBC", "MANDIRI", "BRI", "BNI", "CIMB NIAGA"]
                .into_iter()
                .find(|name| text == *name || text.starts_with(&format!("PT BANK {name}")))
        });
    StatementHeader {
        bank,
        account: header_value(
            rows,
            &[
                "NO. REKENING",
                "NO REKENING",
                "NOMOR REKENING",
                "ACCOUNT NUMBER",
                "ACCOUNT NO.",
            ],
        )
        .filter(|value| value.bytes().any(|byte| byte.is_ascii_digit())),
        period: header_value(rows, &["PERIODE", "PERIOD", "STATEMENT PERIOD"]),
    }
}

fn is_new_statement<T: PartialEq>(old: &Option<T>, new: &Option<T>) -> bool {
    matches!((old, new), (Some(old), Some(new)) if old != new)
}

fn parse_groups(document: &ExtractedPdfDocument) -> Result<Vec<StatementGroup<'_>>> {
    let mut groups: Vec<StatementGroup<'_>> = Vec::new();
    let mut group_by_currency = HashMap::<String, usize>::new();
    let mut scope = StatementHeader::default();
    let mut previous_columns = None;
    let mut header_currency = None;
    let mut active_currency = "IDR".to_owned();
    for page in &document.pages {
        let rows = lines(&page.text_items);
        let detected = rows.iter().enumerate().find_map(|(index, row)| {
            let nearby = &rows[index.saturating_sub(2)..(index + 3).min(rows.len())];
            header(row, nearby).map(|columns| (index, columns))
        });
        let Some((start, cols)) = detected else {
            if previous_columns.is_some_and(|columns| {
                page.text_items.iter().any(|cell| {
                    let label = cell.text.to_ascii_uppercase();
                    label.starts_with("SALDO DALAM MATA UANG ")
                        || label.starts_with("TOTAL SALDO DALAM ")
                }) && !rows.iter().any(|row| date_cell(row, columns).is_some())
            }) {
                continue;
            }
            let page = page.page_index + 1;
            return Err(if rows.is_empty() {
                format!("Halaman {page}: tidak ada teks PDF yang dapat dibaca.")
            } else {
                format!("Halaman {page}: struktur tabel transaksi tidak dikenali. Gunakan PDF dengan kolom debit dan kredit atau kolom mutasi.")
            });
        };
        let headers = &rows[..start];
        let footer_start = rows.partition_point(|row| row[0].y < page.height * 0.85);
        let meta = statement_header(headers, &rows[footer_start..]);
        let bank_changed = is_new_statement(&scope.bank, &meta.bank);
        let page_number = header_value(headers, &["HALAMAN", "PAGE"]).and_then(|value| {
            value
                .split(|c: char| !c.is_ascii_digit())
                .next()?
                .parse::<usize>()
                .ok()
        });
        let page_currency =
            header_value(headers, &["MATA UANG", "CURRENCY"]).and_then(currency_code);
        if bank_changed
            || is_new_statement(&scope.account, &meta.account)
            || is_new_statement(&scope.period, &meta.period)
            || page_number == Some(1)
        {
            group_by_currency.clear();
            header_currency = None;
            active_currency = "IDR".to_owned();
            if bank_changed {
                scope = StatementHeader::default();
            }
        }
        scope.bank = meta.bank.or(scope.bank);
        scope.account = meta.account.or(scope.account);
        scope.period = meta.period.or(scope.period);
        if let Some(currency) =
            page_currency.filter(|currency| Some(currency) != header_currency.as_ref())
        {
            active_currency.clone_from(&currency);
            header_currency = Some(currency);
        }
        previous_columns = Some(cols);
        let last_transaction = rows.iter().rposition(|row| date_cell(row, cols).is_some());
        let first_transaction = rows
            .iter()
            .enumerate()
            .skip(start + 1)
            .find_map(|(index, row)| date_cell(row, cols).map(|_| index));
        for (index, row) in rows.iter().enumerate() {
            if let Some(currency) = header_value(
                std::slice::from_ref(row),
                &["KODE MATA UANG", "CURRENCY CODE"],
            )
            .and_then(currency_code)
            {
                active_currency = currency;
                continue;
            }
            let summary = summary(row)?;
            let date = (index > start).then(|| date_cell(row, cols)).flatten();
            if summary.is_some() || date.is_some() {
                let group = *group_by_currency
                    .entry(active_currency.clone())
                    .or_insert_with(|| {
                        let index = groups.len();
                        groups.push(StatementGroup {
                            header: scope.clone(),
                            currency: active_currency.clone(),
                            first_page: page.page_index + 1,
                            statement: Statement::default(),
                        });
                        index
                    });
                let statement = &mut groups[group].statement;
                if let Some((role, cell, count)) = summary {
                    match role {
                        Summary::Opening => statement.opening.push(cell),
                        Summary::Closing if statement.closing.is_none() => {
                            statement.closing = Some(cell)
                        }
                        Summary::Debit | Summary::Credit
                            if !statement.totals.iter().any(|(seen, _, _)| *seen == role) =>
                        {
                            statement.totals.push((role, cell, count));
                        }
                        _ => return Err(format!("{}: ringkasan duplikat.", location(cell))),
                    }
                } else if let Some(date) = date {
                    if statement.closing.is_some() {
                        return Err(format!(
                            "{}: transaksi ditemukan setelah saldo akhir.",
                            location(date)
                        ));
                    }
                    statement.rows.push(transaction(row, cols, date)?);
                }
                continue;
            }
            if index <= start {
                continue;
            }
            if first_transaction
                .zip(last_transaction)
                .is_some_and(|(first, last)| index > first && index < last)
                && row.iter().any(|&cell| {
                    center(cell) >= cols.amounts_start && parse_number(&cell.text).is_some()
                })
            {
                return Err(format!(
                    "{}: baris bernominal tidak memiliki tanggal yang dikenali.",
                    location(row[0])
                ));
            }
            if let Some(transaction) = group_by_currency
                .get(&active_currency)
                .and_then(|&group| groups[group].statement.rows.last_mut())
                .filter(|transaction| {
                    let previous = transaction
                        .continuation
                        .last()
                        .copied()
                        .unwrap_or(transaction.date);
                    previous.page_index == page.page_index
                        && row[0].y - previous.y <= transaction.date.font_size * 2.3
                        && row.iter().all(|cell| {
                            center(cell) >= cols.date_end && center(cell) < cols.description_end
                        })
                })
            {
                transaction.continuation.extend(row.iter().copied());
            }
        }
    }
    if groups.iter().all(|group| group.statement.rows.is_empty()) {
        return Err("Tidak ada transaksi yang dapat dihitung ulang.".into());
    }
    for group in &groups {
        if group.statement.opening.is_empty() {
            return Err(format!(
                "Halaman {}: saldo awal kelompok {} tidak ditemukan.",
                group.first_page, group.currency
            ));
        }
        if group.statement.closing.is_none()
            && group
                .statement
                .rows
                .last()
                .is_some_and(|row| row.balance.is_none())
        {
            return Err(format!(
                "Halaman {}: saldo akhir kelompok {} tidak ditemukan.",
                group.first_page, group.currency
            ));
        }
    }
    Ok(groups)
}

#[cfg(test)]
fn parse(document: &ExtractedPdfDocument) -> Result<Statement<'_>> {
    let mut groups = parse_groups(document)?;
    if groups.len() != 1 {
        return Err("PDF uji memiliki lebih dari satu kelompok.".into());
    }
    Ok(groups.remove(0).statement)
}

fn amount(cell: Option<Cell<'_>>) -> Result<i64> {
    let Some(cell) = cell else {
        return Ok(0);
    };
    let value = number(cell)?;
    if value < 0 {
        return Err(format!(
            "{}: debit dan kredit harus bernilai positif.",
            location(cell)
        ));
    }
    Ok(value)
}

fn bounded(value: i64) -> Result<i64> {
    if value.abs() <= MAX_AMOUNT {
        Ok(value)
    } else {
        Err("Hasil perubahan melebihi batas nominal yang didukung.".into())
    }
}

fn scaled(value: i64, multiplier: u64) -> Result<i64> {
    bounded(
        value
            .checked_mul(i64::try_from(multiplier).map_err(|_| "Pengali terlalu besar.")?)
            .ok_or("Pengali menghasilkan nominal di luar batas.")?,
    )
}

fn format_like(cell: Cell<'_>, value: i64) -> String {
    let original_decimal = decimal_separator(&cell.text);
    let decimal =
        original_decimal.unwrap_or_else(|| if cell.text.contains(',') { '.' } else { ',' });
    let group = if decimal == '.' { ',' } else { '.' };
    formatted(
        value,
        cell.text.contains(group).then_some(group),
        decimal,
        original_decimal.is_some(),
    )
}

#[derive(Default)]
struct StatementEdits {
    operations: Vec<EditOperation>,
    moves: HorizontalMoves,
}

impl StatementEdits {
    fn replace(&mut self, cell: Cell<'_>, new_text: String, numeric: bool, offset: f64) {
        if cell.text == new_text && offset == 0.0 {
            return;
        }
        if offset != 0.0 {
            self.moves.insert(
                (cell.page_index, cell.text.clone(), cell.match_index),
                offset,
            );
        }
        self.operations.push(EditOperation {
            page_index: cell.page_index,
            original_text: cell.text.clone(),
            new_text,
            is_numeric: Some(numeric),
            match_index: Some(cell.match_index),
        });
    }

    fn number(&mut self, cell: Cell<'_>, value: i64) {
        self.replace(cell, format_like(cell, value), true, 0.0);
    }
}

fn right(cell: Cell<'_>) -> f64 {
    cell.x + cell.width
}

fn description(row: &Transaction<'_>) -> String {
    row.description
        .iter()
        .map(|cell| cell.text.as_str())
        .collect::<Vec<_>>()
        .join(" ")
}

fn income_edits(
    edits: &mut StatementEdits,
    row: &Transaction<'_>,
    debit: Cell<'_>,
    label: &str,
    value: i64,
    credit_rights: &HashMap<usize, f64>,
) -> f64 {
    let (first, remaining) = row.description.split_at(1);
    edits.replace(first[0], label.to_owned(), false, 0.0);
    for &cell in remaining.iter().chain(&row.continuation) {
        edits.replace(cell, String::new(), false, 0.0);
    }
    if let Some(marker) = row.marker {
        edits.replace(marker, "CR".to_owned(), false, 0.0);
        edits.number(debit, value);
        return right(debit);
    }
    if let Some(credit) = row.credit.or(row.credit_placeholder) {
        edits.replace(debit, String::new(), false, 0.0);
        let format = row.credit.unwrap_or(debit);
        let target = credit_rights
            .get(&debit.page_index)
            .copied()
            .unwrap_or_else(|| {
                if row.credit.is_some() {
                    right(credit)
                } else {
                    right(debit) + row.credit_offset.unwrap_or_default()
                }
            });
        edits.replace(
            credit,
            format_like(format, value),
            true,
            target - right(credit),
        );
        return target;
    }
    let target = credit_rights
        .get(&debit.page_index)
        .copied()
        .unwrap_or(right(debit) + row.credit_offset.unwrap_or_default());
    edits.replace(
        debit,
        format_like(debit, value),
        true,
        target - right(debit),
    );
    target
}

fn plan(
    statement: &Statement<'_>,
    request: Option<StatementEditInput>,
) -> Result<(StatementEditPreview, StatementEdits)> {
    let original_opening = number(statement.opening[0])?;
    let (opening, debit_multiplier, credit_multiplier, incomes) = match request {
        Some(request) => {
            let opening = if request.group_id.is_some() {
                parse_opening_input(&request.opening_balance)
            } else {
                parse_number(&request.opening_balance)
            }
            .ok_or("Masukkan saldo awal tanpa pemisah ribuan, misalnya 1500000 atau 4085,99.")?;
            (
                opening,
                request.debit_multiplier,
                request.credit_multiplier,
                request.incomes,
            )
        }
        None => (original_opening, 1, 1, Vec::new()),
    };
    let mut selected = HashMap::new();
    for income in incomes {
        let id = income.row_id;
        if id == 0 || id > statement.rows.len() || selected.insert(id, income).is_some() {
            return Err("Pilih satu baris debit yang berbeda untuk tiap penghasilan.".into());
        }
    }
    let mut credit_rights = HashMap::new();
    if !selected.is_empty() {
        for row in &statement.rows {
            if let Some(credit) = row.credit.filter(|_| row.credit_offset.is_some()) {
                credit_rights
                    .entry(credit.page_index)
                    .or_insert_with(|| right(credit));
            }
        }
    }
    let converted = selected.len() as i64;
    let mut edits = StatementEdits::default();
    for &cell in &statement.opening {
        edits.number(cell, opening);
    }
    let mut after = opening;
    let (mut new_debit, mut new_credit) = (0, 0);
    let mut rows = Vec::new();
    for row in &statement.rows {
        let debit = amount(row.debit)?;
        let credit = amount(row.credit)?;
        let original_balance = row.balance.map(number).transpose()?.map(money);
        let id = rows.len() + 1;
        let candidate = row.debit.filter(|_| {
            STATEMENT_INCOME_ENABLED
                && debit > 0
                && credit == 0
                && !row.description.is_empty()
                && (row.marker.is_some() || row.credit_offset.is_some())
        });
        let (next_debit, next_credit, description, income_credit_right) = if let Some(income) =
            selected.remove(&id)
        {
            let debit = candidate.ok_or_else(|| {
                format!(
                    "{}: pilih baris debit yang dapat diubah menjadi penghasilan.",
                    location(row.date)
                )
            })?;
            let value = parse_number(&income.amount)
                .filter(|&value| value > 0)
                .ok_or_else(|| {
                    format!(
                        "{}: nominal final penghasilan harus lebih dari Rp0.",
                        location(row.date)
                    )
                })?;
            let label = income.kind.description();
            let credit_right = income_edits(&mut edits, row, debit, label, value, &credit_rights);
            (0, value, label.to_owned(), Some(credit_right))
        } else {
            let next_debit = scaled(debit, debit_multiplier)?;
            let next_credit = scaled(credit, credit_multiplier)?;
            if let Some(cell) = row.debit {
                edits.number(cell, next_debit);
            }
            if let Some(cell) = row.credit {
                edits.number(cell, next_credit);
            }
            let original_description = row
                .description
                .iter()
                .chain(&row.branch)
                .map(|cell| cell.text.as_str())
                .collect::<Vec<_>>()
                .join(" ");
            (next_debit, next_credit, original_description, None)
        };
        after = bounded(after + next_credit - next_debit)?;
        new_debit = bounded(new_debit + next_debit)?;
        new_credit = bounded(new_credit + next_credit)?;
        if let Some(balance) = row.balance {
            edits.number(balance, after);
        }
        rows.push(StatementEditRow {
            id,
            page: row.date.page_index + 1,
            date: row.date.text.clone(),
            description,
            debit: money(next_debit),
            credit: money(next_credit),
            balance: money(after),
            original_debit: money(debit),
            original_credit: money(credit),
            original_balance: original_balance.unwrap_or_else(|| "—".to_owned()),
            can_convert_to_income: candidate.is_some(),
            income_credit_right,
        });
    }
    let closing_cell = statement.closing.unwrap_or_else(|| {
        statement
            .rows
            .last()
            .and_then(|row| row.balance)
            .unwrap_or(statement.opening[0])
    });
    let original_closing = number(closing_cell)?;
    if let Some(cell) = statement.closing {
        edits.number(cell, after);
    }
    for &(role, cell, count) in &statement.totals {
        let new = if role == Summary::Debit {
            new_debit
        } else {
            new_credit
        };
        edits.number(cell, new);
        if let Some(count) = count.filter(|_| converted > 0) {
            let delta = if role == Summary::Debit {
                -converted
            } else {
                converted
            };
            let new_count = count
                .text
                .parse::<i64>()
                .ok()
                .and_then(|value| value.checked_add(delta))
                .filter(|&value| value >= 0)
                .ok_or_else(|| {
                    format!(
                        "{}: jumlah mutasi tidak sesuai dengan baris yang dipilih.",
                        location(count)
                    )
                })?;
            edits.replace(count, new_count.to_string(), true, 0.0);
        }
    }
    Ok((
        StatementEditPreview {
            original_opening: money(original_opening),
            new_opening: money(opening),
            original_closing: money(original_closing),
            new_closing: money(after),
            total_debit: money(new_debit),
            total_credit: money(new_credit),
            rows,
        },
        edits,
    ))
}

fn request(json: &str) -> Result<Option<StatementRequest>> {
    let input: Option<StatementRequest> = serde_json::from_str(json).map_err(|_| {
        if STATEMENT_INCOME_ENABLED {
            "Periksa saldo awal, pengali, dan isian penghasilan."
        } else {
            "Periksa saldo awal dan pengali."
        }
    })?;
    if !STATEMENT_INCOME_ENABLED
        && matches!(&input, Some(StatementRequest::Edit(input)) if !input.incomes.is_empty())
    {
        return Err("Fitur tambah penghasilan belum tersedia.".into());
    }
    Ok(input)
}

fn verify_layout(
    source: &Statement<'_>,
    output: &Statement<'_>,
    preview: &StatementEditPreview,
    document: &ExtractedPdfDocument,
) -> Result<()> {
    let unchanged_error = "Angka baru tidak dapat ditempatkan dengan aman pada tata letak PDF ini.";
    if source.rows.len() != output.rows.len()
        || source.opening.len() != output.opening.len()
        || source.closing.is_some() != output.closing.is_some()
        || source.totals.len() != output.totals.len()
    {
        return Err(unchanged_error.into());
    }
    let check_at = |before: Cell<'_>, after: Cell<'_>, right_edge: Option<f64>| -> Result<()> {
        let right = after.x + after.width;
        let page = &document.pages[after.page_index];
        if before.page_index != after.page_index
            || (before.y - after.y).abs() > 1.5
            || right_edge.is_some_and(|edge| (edge - right).abs() > 2.1)
            || after.x < 0.0
            || right > page.width
            || page.text_items.iter().any(|other| {
                other.id != after.id
                    && (other.y - after.y).abs() <= 2.4
                    && after.x < other.x + other.width - 0.4
                    && right > other.x + 0.4
            })
        {
            return Err(format!(
                "{}: perubahan keluar dari sel atau menimpa teks lain.",
                location(before)
            ));
        }
        Ok(())
    };
    let check = |before: Cell<'_>, after: Cell<'_>| check_at(before, after, Some(right(before)));
    let texts = |cells: &[Cell<'_>]| {
        cells
            .iter()
            .map(|cell| cell.text.clone())
            .collect::<Vec<_>>()
    };
    for (&old, &new) in source.opening.iter().zip(&output.opening) {
        if number(new).map(money)? != preview.new_opening {
            return Err(unchanged_error.into());
        }
        check(old, new)?;
    }
    if let (Some(old), Some(new)) = (source.closing, output.closing) {
        if number(new).map(money)? != preview.new_closing {
            return Err(unchanged_error.into());
        }
        check(old, new)?;
    }
    let converted = preview
        .rows
        .iter()
        .filter(|row| row.income_credit_right.is_some())
        .count() as i64;
    for (&(role, before, old_count), &(new_role, after, new_count)) in
        source.totals.iter().zip(&output.totals)
    {
        let value = if role == Summary::Debit {
            &preview.total_debit
        } else {
            &preview.total_credit
        };
        if role != new_role || &number(after).map(money)? != value {
            return Err(unchanged_error.into());
        }
        check(before, after)?;
        match (old_count, new_count) {
            (Some(old), Some(new)) => {
                let delta = if role == Summary::Debit {
                    -converted
                } else {
                    converted
                };
                if old
                    .text
                    .parse::<i64>()
                    .ok()
                    .and_then(|value| value.checked_add(delta))
                    != new.text.parse::<i64>().ok()
                {
                    return Err(unchanged_error.into());
                }
                check(old, new)?;
            }
            (None, None) => {}
            _ => return Err(unchanged_error.into()),
        }
    }
    for ((before, after), row) in source.rows.iter().zip(&output.rows).zip(&preview.rows) {
        if before.date.text != after.date.text
            || texts(&before.branch) != texts(&after.branch)
            || money(amount(after.debit)?) != row.debit
            || money(amount(after.credit)?) != row.credit
            || after
                .balance
                .map(number)
                .transpose()?
                .map(money)
                .is_some_and(|balance| balance != row.balance)
        {
            return Err(format!("{}: {unchanged_error}", location(before.date)));
        }
        let check_optional = |old: Option<Cell<'_>>, new: Option<Cell<'_>>| match (old, new) {
            (Some(old), Some(new)) => check(old, new),
            (None, None) => Ok(()),
            _ => Err(unchanged_error.into()),
        };
        check_optional(before.balance, after.balance)?;
        if let Some(right_edge) = row.income_credit_right {
            let (Some(debit), None, Some(credit)) = (before.debit, after.debit, after.credit)
            else {
                return Err(unchanged_error.into());
            };
            if description(after) != row.description || !after.continuation.is_empty() {
                return Err(format!(
                    "{}: keterangan penghasilan tidak cocok.",
                    location(before.date)
                ));
            }
            check_at(debit, credit, Some(right_edge))?;
            check_at(before.description[0], after.description[0], None)?;
            if let Some(old_marker) = before.marker {
                let Some(new_marker) = after.marker.filter(|cell| cell.text == "CR") else {
                    return Err(unchanged_error.into());
                };
                check_at(old_marker, new_marker, None)?;
            }
        } else {
            if texts(&before.description) != texts(&after.description)
                || texts(&before.continuation) != texts(&after.continuation)
            {
                return Err(unchanged_error.into());
            }
            check_optional(before.debit, after.debit)?;
            check_optional(before.credit, after.credit)?;
        }
    }
    Ok(())
}

fn validated_edit(
    bytes: &[u8],
    password: Option<&str>,
    document: &ExtractedPdfDocument,
    groups: &[StatementGroup<'_>],
    group_id: usize,
    preview: &StatementEditPreview,
    edits: &StatementEdits,
) -> Result<Vec<u8>> {
    let edited = edit_pdf_bytes_with_moves(bytes, &edits.operations, password, &edits.moves)
        .map_err(|e| e.to_string())?;
    if edited.applied_edits != edits.operations.len() {
        return Err("Sebagian teks tidak dapat diedit di PDF ini.".into());
    }
    let output = extract_pdf_document(&edited.pdf_bytes, password).map_err(|e| e.to_string())?;
    let parsed = parse_groups(&output)?;
    if groups.len() != parsed.len()
        || groups.iter().zip(&parsed).any(|(before, after)| {
            before.header != after.header
                || before.currency != after.currency
                || before.first_page != after.first_page
        })
    {
        return Err("Struktur kelompok dalam PDF berubah saat diedit.".into());
    }
    if groups.len() > 1 {
        verify_untouched_text(document, &output, edits)?;
    }
    verify_layout(
        &groups[group_id - 1].statement,
        &parsed[group_id - 1].statement,
        preview,
        &output,
    )?;
    Ok(edited.pdf_bytes)
}

fn verify_untouched_text(
    original: &ExtractedPdfDocument,
    output: &ExtractedPdfDocument,
    edits: &StatementEdits,
) -> Result<()> {
    let targets: HashSet<_> = edits
        .operations
        .iter()
        .map(|op| (op.page_index, op.original_text.as_str(), op.match_index))
        .collect();
    // Occurrence indices may change when a replacement matches the text of another cell.
    fn identity(cell: Cell<'_>) -> (usize, &str, &str, u64, u64, u64, u64) {
        (
            cell.page_index,
            &cell.text,
            &cell.font_name,
            cell.x.to_bits(),
            cell.y.to_bits(),
            cell.width.to_bits(),
            cell.height.to_bits(),
        )
    }
    let mut remaining = HashMap::new();
    for cell in output.pages.iter().flat_map(|page| &page.text_items) {
        *remaining.entry(identity(cell)).or_insert(0usize) += 1;
    }
    for cell in original.pages.iter().flat_map(|page| &page.text_items) {
        if targets.contains(&(cell.page_index, cell.text.as_str(), Some(cell.match_index))) {
            continue;
        }
        let entry = remaining.entry(identity(cell)).or_default();
        if *entry == 0 {
            return Err(format!(
                "{}: teks di luar sel yang dipilih ikut berubah.",
                location(cell)
            ));
        }
        *entry -= 1;
    }
    Ok(())
}

fn select_group(
    groups: &[StatementGroup<'_>],
    group_id: Option<usize>,
    editing: bool,
) -> Result<usize> {
    if editing && group_id.is_none() && groups.len() > 1 {
        return Err("Pilih satu kelompok rekening, periode, dan mata uang terlebih dahulu.".into());
    }
    let id = group_id.unwrap_or(1);
    if id == 0 || id > groups.len() {
        return Err("Kelompok yang dipilih tidak ditemukan pada PDF ini.".into());
    }
    Ok(id)
}

pub fn preview_json(bytes: &[u8], password: Option<&str>, json: &str) -> Result<String> {
    let (input, group_id) = match request(json)? {
        Some(StatementRequest::Edit(input)) => {
            let group_id = input.group_id;
            (Some(input), group_id)
        }
        Some(StatementRequest::Select(selection)) => (None, Some(selection.group_id)),
        None => (None, None),
    };
    let document = extract_pdf_document(bytes, password).map_err(|e| e.to_string())?;
    let groups = parse_groups(&document)?;
    let has_changes = input.is_some();
    let group_id = select_group(&groups, group_id, has_changes)?;
    let (preview, edits) = plan(&groups[group_id - 1].statement, input)?;
    if has_changes {
        validated_edit(
            bytes, password, &document, &groups, group_id, &preview, &edits,
        )?;
    }
    let summaries = groups
        .iter()
        .enumerate()
        .map(|(index, group)| StatementGroupSummary {
            id: index + 1,
            bank: group.header.bank,
            account_suffix: group.header.account.as_ref().map(|account| {
                let suffix: Vec<_> = account
                    .chars()
                    .rev()
                    .filter(char::is_ascii_digit)
                    .take(4)
                    .collect();
                suffix.into_iter().rev().collect()
            }),
            period: group.header.period.as_deref(),
            currency: &group.currency,
            first_page: group.first_page,
        })
        .collect();
    serde_json::to_string(&GroupedPreview {
        group_id,
        groups: summaries,
        preview,
    })
    .map_err(|error| error.to_string())
}

pub fn export(bytes: &[u8], password: Option<&str>, json: &str) -> Result<Vec<u8>> {
    let Some(StatementRequest::Edit(request)) = request(json)? else {
        return Err("Pratinjau perubahan sebelum mengekspor.".into());
    };
    let document = extract_pdf_document(bytes, password).map_err(|e| e.to_string())?;
    let groups = parse_groups(&document)?;
    let group_id = select_group(&groups, request.group_id, true)?;
    let (preview, edits) = plan(&groups[group_id - 1].statement, Some(request))?;
    validated_edit(
        bytes, password, &document, &groups, group_id, &preview, &edits,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use lopdf::{dictionary, Document, Object, Stream};

    fn pdf_with_pages(contents: &[Vec<(i32, i32, &str)>]) -> Vec<u8> {
        let mut doc = Document::with_version("1.5");
        let pages = doc.new_object_id();
        let font = doc.add_object(dictionary! {
            "Type" => "Font", "Subtype" => "Type1", "BaseFont" => "Courier",
            "FirstChar" => 32, "LastChar" => 126,
            "Widths" => vec![Object::Integer(600); 95]
        });
        let mut kids = Vec::new();
        for rows in contents {
            let mut data = String::new();
            for &(x, y, value) in rows {
                data.push_str(&format!(
                    "BT /F1 10 Tf 1 0 0 1 {x} {y} Tm ({value}) Tj ET\n"
                ));
            }
            let stream = doc.add_object(Stream::new(Default::default(), data.into_bytes()));
            let id = doc.add_object(dictionary! {
                "Type" => "Page", "Parent" => pages,
                "Resources" => dictionary! { "Font" => dictionary! { "F1" => font } },
                "MediaBox" => vec![0.into(), 0.into(), 595.into(), 842.into()], "Contents" => stream,
            });
            kids.push(Object::Reference(id));
        }
        let count = kids.len() as i64;
        doc.objects.insert(
            pages,
            dictionary! { "Type" => "Pages", "Kids" => kids, "Count" => count }.into(),
        );
        let root = doc.add_object(dictionary! { "Type" => "Catalog", "Pages" => pages });
        doc.trailer.set("Root", root);
        let mut bytes = Vec::new();
        doc.save_to(&mut bytes).unwrap();
        bytes
    }

    fn digital_statement(closing: &str, description: &str) -> Vec<u8> {
        let mut pages = Vec::new();
        for index in 0..2 {
            let mut rows = Vec::new();
            let mut text = |x, y, value| rows.push((x, y, value));
            if index == 0 {
                text(42, 739, "Saldo Awal");
                text(489, 739, "1.000.000");
            }
            for (x, value) in [
                (42, "Tanggal"),
                (120, "Keterangan"),
                (315, "Debit"),
                (398, "Kredit"),
                (507, "Saldo"),
            ] {
                text(x, 713, value);
            }
            if index == 0 {
                text(42, 686, "01/04/2026");
                text(120, 686, description);
                text(307, 686, "100.000");
                text(501, 686, "900.000");
            } else {
                text(42, 686, "02/04/2026");
                text(120, 686, "Transaksi contoh B");
                text(390, 686, "100.000");
                text(489, 686, "1.000.000");
                text(42, 650, "Total Debit");
                text(501, 650, "100.000");
                text(42, 625, "Total Kredit");
                text(501, 625, "100.000");
                text(42, 600, "Saldo Akhir");
                text(489, 600, closing);
            }
            pages.push(rows);
        }
        pdf_with_pages(&pages)
    }

    #[test]
    fn updates_single_mutation_column_and_preserves_branch_codes_and_blank_balances() {
        let source = pdf_with_pages(&[vec![
            (25, 820, "TANGGAL"),
            (114, 820, "KETERANGAN"),
            (275, 820, "CBG"),
            (345, 820, "MUTASI"),
            (475, 820, "SALDO"),
            (25, 790, "01/04"),
            (95, 790, "SALDO AWAL"),
            (460, 790, "1,000.00"),
            (25, 750, "01/04"),
            (95, 750, "Tarik"),
            (150, 750, "Keterangan lama"),
            (275, 750, "0123"),
            (360, 750, "50.00"),
            (420, 750, "DB"),
            (150, 739, "Rincian lama"),
            (25, 720, "02/04"),
            (95, 720, "Setor"),
            (360, 720, "99.50"),
            (460, 720, "1,049.50"),
            (180, 650, "SALDO AWAL"),
            (250, 650, ":"),
            (335, 650, "1,000.00"),
            (180, 620, "MUTASI DB"),
            (250, 620, ":"),
            (335, 620, "50.00"),
            (410, 620, "1"),
            (180, 590, "MUTASI CR"),
            (250, 590, ":"),
            (335, 590, "99.50"),
            (410, 590, "1"),
            (180, 560, "SALDO AKHIR"),
            (250, 560, ":"),
            (335, 560, "1,049.50"),
        ]]);
        let options = r#"{"openingBalance":"2.000","debitMultiplier":2,"creditMultiplier":3}"#;
        let preview: serde_json::Value =
            serde_json::from_str(&preview_json(&source, None, options).unwrap()).unwrap();
        assert_eq!(preview["rows"][0]["originalBalance"], "—");
        assert_eq!(preview["rows"][0]["debit"], "100,00");
        assert_eq!(preview["rows"][1]["credit"], "298,50");
        assert_eq!(preview["newClosing"], "2.198,50");

        let edited = extract_pdf_document(&export(&source, None, options).unwrap(), None).unwrap();
        let parsed = parse(&edited).unwrap();
        assert_eq!(
            parsed
                .opening
                .iter()
                .map(|c| c.text.as_str())
                .collect::<Vec<_>>(),
            ["2,000.00", "2,000.00"]
        );
        assert!(parsed.rows[0].balance.is_none());
        assert!(edited.pages[0].text_items.iter().any(|c| c.text == "0123"));
        assert_eq!(parsed.closing.unwrap().text, "2,198.50");

        #[cfg(feature = "statement-income")]
        {
            let income = r#"{"openingBalance":"2.000","debitMultiplier":2,"creditMultiplier":3,
                         "incomes":[{"rowId":1,"kind":"adsense","amount":"500,00"}]}"#;
            let edited =
                extract_pdf_document(&export(&source, None, income).unwrap(), None).unwrap();
            let parsed = parse(&edited).unwrap();
            assert_eq!(
                description(&parsed.rows[0]),
                "TRANSFER MASUK GOOGLE ADSENSE"
            );
            assert!(parsed.rows[0].continuation.is_empty());
            assert_eq!(parsed.rows[0].marker.unwrap().text, "CR");
            assert_eq!(parsed.rows[0].credit.unwrap().text, "500.00");
            assert_eq!(parsed.rows[0].branch[0].text, "0123");
            assert_eq!(parsed.totals[0].2.unwrap().text, "0");
            assert_eq!(parsed.totals[1].2.unwrap().text, "2");
            assert_eq!(parsed.closing.unwrap().text, "2,798.50");
        }
    }

    #[test]
    fn detects_split_header_and_accepts_a_summary_only_page() {
        let source = pdf_with_pages(&[
            vec![
                (25, 810, "TRANS"),
                (95, 810, "VALUTA"),
                (157, 816, "URAIAN"),
                (325, 816, "DEBET"),
                (397, 816, "KREDIT"),
                (500, 816, "SALDO"),
                (157, 780, "Saldo Awal"),
                (460, 780, "1,000.00"),
                (25, 750, "01/04/2026"),
                (95, 750, "01/04/2026"),
                (157, 750, "Tarik"),
                (326, 750, "50.00"),
                (410, 750, "0.00"),
                (472, 750, "950.00"),
            ],
            vec![
                (210, 790, "Saldo Dalam Mata Uang IDR"),
                (31, 760, "IDR"),
                (480, 760, "950.00"),
            ],
        ]);
        let options = r#"{"openingBalance":"2.000","debitMultiplier":2,"creditMultiplier":3}"#;
        let edited = extract_pdf_document(&export(&source, None, options).unwrap(), None).unwrap();
        let parsed = parse(&edited).unwrap();
        assert_eq!(parsed.rows[0].balance.unwrap().text, "1900.00");
        assert_eq!(parsed.rows[0].debit.unwrap().text, "100.00");
        assert_eq!(edited.pages[1].text_items.last().unwrap().text, "950.00");
        #[cfg(feature = "statement-income")]
        {
            let income = r#"{"openingBalance":"2.000","debitMultiplier":2,"creditMultiplier":3,
                         "incomes":[{"rowId":1,"kind":"salary","amount":"500"}]}"#;
            let edited =
                extract_pdf_document(&export(&source, None, income).unwrap(), None).unwrap();
            let parsed = parse(&edited).unwrap();
            assert!(parsed.rows[0].debit.is_none());
            assert_eq!(parsed.rows[0].credit.unwrap().text, "500.00");
            assert_eq!(parsed.rows[0].balance.unwrap().text, "2500.00");
        }
    }

    #[test]
    fn checks_original_and_updates_duplicate_amounts_across_pages() {
        let bytes = digital_statement("1.000.000", "Transaksi contoh A");
        let options =
            r#"{"openingBalance":"1.000.000.000","debitMultiplier":2,"creditMultiplier":3}"#;
        let preview: serde_json::Value =
            serde_json::from_str(&preview_json(&bytes, None, options).unwrap()).unwrap();
        assert_eq!(preview["rows"][0]["balance"], "999.800.000,00");
        assert_eq!(preview["rows"][1]["credit"], "300.000,00");
        assert_eq!(preview["newClosing"], "1.000.100.000,00");

        let out = export(&bytes, None, options).unwrap();
        let document = extract_pdf_document(&out, None).unwrap();
        assert_eq!(document.pages.len(), 2);
        let source = extract_pdf_document(&bytes, None).unwrap();
        for (page, source_page) in document.pages.iter().zip(&source.pages) {
            assert_eq!(page.width, source_page.width);
            assert_eq!(page.height, source_page.height);
            assert_eq!(page.text_items.len(), source_page.text_items.len());
        }
        assert_eq!(
            number(parse(&document).unwrap().closing.unwrap()).unwrap(),
            100_010_000_000
        );
        assert_eq!(
            number(
                parse(&extract_pdf_document(&bytes, None).unwrap())
                    .unwrap()
                    .closing
                    .unwrap()
            )
            .unwrap(),
            100_000_000
        );
    }

    #[test]
    fn edits_only_the_selected_currency_and_period_in_a_combined_pdf() {
        let columns = [
            (25, 715, "Tanggal"),
            (120, 715, "Keterangan"),
            (315, 715, "Debet"),
            (398, 715, "Kredit"),
            (507, 715, "Saldo"),
        ];
        let mut first = vec![
            (25, 810, "PERIODE: JANUARI 2026"),
            (25, 795, "NOMOR REKENING: 1234567890"),
            (25, 780, "HALAMAN: 1/1"),
            (25, 765, "MATA UANG: IDR"),
            (120, 690, "Kode Mata Uang : IDR"),
            (120, 670, "Saldo Awal"),
            (470, 670, "1,000.00"),
            (25, 644, "01/01"),
            (120, 644, "Transaksi IDR"),
            (318, 644, "50.00"),
            (482, 644, "950.00"),
            (120, 615, "Kode Mata Uang : USD"),
            (120, 585, "Saldo Awal"),
            (470, 585, "2,000.00"),
            (25, 559, "02/01"),
            (120, 559, "Transaksi USD"),
            (403, 559, "25.00"),
            (470, 559, "2,025.00"),
            (25, 45, "PT. Bank OCBC NISP Tbk"),
        ];
        first.extend(columns);
        let mut second = vec![
            (25, 810, "PERIODE: FEBRUARI 2026"),
            (25, 795, "NOMOR REKENING: 1234567890"),
            (25, 780, "HALAMAN: 1/1"),
            (25, 765, "MATA UANG: IDR"),
            (120, 670, "Saldo Awal"),
            (482, 670, "950.00"),
            (25, 644, "01/02"),
            (120, 644, "Periode lain"),
            (318, 644, "50.00"),
            (482, 644, "900.00"),
        ];
        second.extend(columns);
        let bytes = pdf_with_pages(&[first, second]);
        let read = |pdf: &[u8], selection| {
            serde_json::from_str::<serde_json::Value>(&preview_json(pdf, None, selection).unwrap())
                .unwrap()
        };
        let initial = read(&bytes, "null");
        assert_eq!(initial["groups"].as_array().unwrap().len(), 3);
        assert_eq!(initial["groups"][0]["bank"], "OCBC");
        assert_eq!(initial["groups"][0]["accountSuffix"], "7890");
        assert_eq!(initial["groups"][1]["currency"], "USD");
        assert_eq!(initial["groups"][2]["period"], "FEBRUARI 2026");
        assert_eq!(initial["originalClosing"], "950,00");
        assert_eq!(
            read(&bytes, r#"{"groupId":2}"#)["originalClosing"],
            "2.025,00"
        );
        let input =
            r#"{"groupId":2,"openingBalance":"4085,99","debitMultiplier":1,"creditMultiplier":2}"#;
        let output = export(&bytes, None, input).unwrap();
        assert_eq!(read(&output, "null"), initial);
        assert_eq!(
            read(&output, r#"{"groupId":3}"#),
            read(&bytes, r#"{"groupId":3}"#)
        );
        assert_eq!(
            read(&output, r#"{"groupId":2}"#)["originalClosing"],
            "4.135,99"
        );
        for invalid in [
            r#"{"openingBalance":"1500","debitMultiplier":1,"creditMultiplier":1}"#,
            r#"{"groupId":2,"openingBalance":"1.500","debitMultiplier":1,"creditMultiplier":1}"#,
            r#"{"groupId":7,"openingBalance":"1500","debitMultiplier":1,"creditMultiplier":1}"#,
        ] {
            assert!(export(&bytes, None, invalid).is_err());
        }
    }

    #[test]
    #[cfg(feature = "statement-income")]
    fn converts_a_debit_in_a_sparse_split_table_and_uses_the_final_amount() {
        let bytes = digital_statement("1.000.000", "Transaksi contoh A");
        let options = r#"{"openingBalance":"1.000.000","debitMultiplier":2,"creditMultiplier":3,
                          "incomes":[{"rowId":1,"kind":"youtube","amount":"250.000"}]}"#;
        let preview: serde_json::Value =
            serde_json::from_str(&preview_json(&bytes, None, options).unwrap()).unwrap();
        assert_eq!(preview["rows"][0]["debit"], "0,00");
        assert_eq!(preview["rows"][0]["credit"], "250.000,00");
        assert_eq!(preview["rows"][1]["credit"], "300.000,00");
        assert_eq!(preview["newClosing"], "1.550.000,00");
        let edited_bytes = export(&bytes, None, options).unwrap();
        let combined = options.replace("\"youtube\"", "\"adsense\"");
        assert_eq!(export(&bytes, None, &combined).unwrap(), edited_bytes);
        let invalid_kind = options.replace("\"youtube\"", "\"other\"");
        assert!(export(&bytes, None, &invalid_kind).is_err());
        let edited = extract_pdf_document(&edited_bytes, None).unwrap();
        let parsed = parse(&edited).unwrap();
        assert!(parsed.rows[0].debit.is_none());
        assert_eq!(
            description(&parsed.rows[0]),
            "TRANSFER MASUK GOOGLE ADSENSE"
        );
        assert_eq!(parsed.rows[0].credit.unwrap().text, "250.000");
        assert_eq!(parsed.rows[0].balance.unwrap().text, "1.250.000");
        assert_eq!(parsed.closing.unwrap().text, "1.550.000");

        for (row_id, amount) in [(0, "250.000"), (2, "250.000"), (1, "0"), (1, "-1")] {
            let mut invalid: serde_json::Value = serde_json::from_str(options).unwrap();
            invalid["incomes"][0]["rowId"] = row_id.into();
            invalid["incomes"][0]["amount"] = amount.into();
            assert!(export(&bytes, None, &invalid.to_string()).is_err());
        }
        let mut duplicate: serde_json::Value = serde_json::from_str(options).unwrap();
        let incomes = duplicate["incomes"].as_array_mut().unwrap();
        incomes.push(incomes[0].clone());
        assert!(export(&bytes, None, &duplicate.to_string()).is_err());
    }

    #[test]
    #[cfg(not(feature = "statement-income"))]
    fn hides_income_candidates_and_rejects_income_edits_in_the_mvp() {
        let bytes = digital_statement("1.000.000", "Transaksi contoh A");
        let preview: serde_json::Value =
            serde_json::from_str(&preview_json(&bytes, None, "null").unwrap()).unwrap();
        assert_eq!(preview["rows"][0]["canConvertToIncome"], false);

        let adjustment =
            r#"{"openingBalance":"2.000.000","debitMultiplier":2,"creditMultiplier":3}"#;
        let empty_incomes = r#"{"openingBalance":"2.000.000","debitMultiplier":2,"creditMultiplier":3,"incomes":[]}"#;
        assert_eq!(
            export(&bytes, None, adjustment).unwrap(),
            export(&bytes, None, empty_incomes).unwrap(),
        );

        let with_income = r#"{"openingBalance":"2.000.000","debitMultiplier":2,"creditMultiplier":3,
                              "incomes":[{"rowId":1,"kind":"salary","amount":"250.000"}]}"#;
        assert_eq!(
            preview_json(&bytes, None, with_income).unwrap_err(),
            "Fitur tambah penghasilan belum tersedia.",
        );
        assert_eq!(
            export(&bytes, None, with_income).unwrap_err(),
            "Fitur tambah penghasilan belum tersedia.",
        );
    }

    #[test]
    fn recalculates_inconsistent_balances_and_rejects_overlapping_amounts() {
        let out = preview_json(
            &digital_statement("999.999", "Transaksi contoh A"),
            None,
            r#"{"openingBalance":"1.000.000","debitMultiplier":1,"creditMultiplier":1}"#,
        )
        .unwrap();
        let preview: serde_json::Value = serde_json::from_str(&out).unwrap();
        assert_eq!(preview["originalClosing"], "999.999,00");
        assert_eq!(preview["newClosing"], "1.000.000,00");
        let narrow =
            r#"{"openingBalance":"1.000.000","debitMultiplier":1000,"creditMultiplier":0}"#;
        assert!(export(
            &digital_statement("1.000.000", "Keterangan transaksi dengan teks panjang"),
            None,
            narrow
        )
        .is_err());
        assert!(export(
            &digital_statement("1.000.000", "Transaksi contoh A"),
            None,
            "null"
        )
        .is_err());
    }
}
