use std::collections::HashMap;

use lopdf::content::{Content, Operation};
use lopdf::{Dictionary, Document, Object, ObjectId, StringFormat};
use serde::{Deserialize, Serialize};
use thiserror::Error;

pub(crate) mod form;

#[derive(Debug, Error)]
pub enum PdfEditError {
    #[error("Invalid PDF or password: {0}")]
    InvalidPdfOrPassword(String),
    #[error("Failed to process PDF structure: {0}")]
    ProcessingError(String),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EditOperation {
    #[serde(rename = "pageIndex", alias = "page_index", default)]
    pub page_index: usize,
    #[serde(rename = "originalText", alias = "original_text")]
    pub original_text: String,
    #[serde(rename = "newText", alias = "new_text")]
    pub new_text: String,
    #[serde(rename = "isNumeric", alias = "is_numeric", default)]
    pub is_numeric: Option<bool>,
    /// Optional 0-based occurrence index when the same `original_text` appears multiple times
    /// on the same page. When `None`, every matching occurrence on that page is updated.
    #[serde(rename = "matchIndex", alias = "match_index", default)]
    pub match_index: Option<usize>,
}

#[derive(Debug, Clone)]
pub struct PdfEditResult {
    pub pdf_bytes: Vec<u8>,
    pub modified_streams: usize,
    pub applied_edits: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ExtractedTextItem {
    pub id: String,
    pub text: String,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    pub font_size: f64,
    pub font_name: String,
    pub page_index: usize,
    pub match_index: usize,
    pub is_numeric: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ExtractedPdfPage {
    pub page_index: usize,
    pub width: f64,
    pub height: f64,
    pub text_items: Vec<ExtractedTextItem>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ExtractedPdfDocument {
    pub total_pages: usize,
    pub pages: Vec<ExtractedPdfPage>,
}

#[derive(Debug, Clone, Default)]
struct FontMetrics {
    widths: HashMap<u32, f64>,
    default_width: Option<f64>,
}

/// Returns `true` if `text` represents a purely numeric/currency amount that is right-aligned
/// in financial statements (e.g. `"50,000.00"`, `"1.250.000,00"`, `"100.00 CR"`, `"-1,500.00"`).
///
/// Dates (`"17/04/2026"`, `"30 April 2026"`), codes (`"04/26-4/4-9302"`), and labels (`"AGUNG"`)
/// return `false` so their left X-anchor stays untouched.
pub fn is_numeric_text(text: &str) -> bool {
    let cleaned = text.trim();
    if cleaned.is_empty() {
        return false;
    }
    if !cleaned.bytes().any(|b| b.is_ascii_digit()) {
        return false;
    }
    if cleaned.contains('/') || has_three_consecutive_ascii_alpha(cleaned) {
        return false;
    }

    // Strip optional leading sign
    let rest = cleaned
        .strip_prefix('+')
        .or_else(|| cleaned.strip_prefix('-'))
        .unwrap_or(cleaned);

    // Strip optional trailing CR / DB / DR suffix (case-insensitive)
    let body = strip_accounting_suffix(rest).trim_end();
    if body.is_empty() {
        return false;
    }

    body.chars()
        .all(|c| c.is_ascii_digit() || c == '.' || c == ',' || c.is_whitespace())
}

fn has_three_consecutive_ascii_alpha(s: &str) -> bool {
    let mut run = 0usize;
    for b in s.bytes() {
        if b.is_ascii_alphabetic() {
            run += 1;
            if run >= 3 {
                return true;
            }
        } else {
            run = 0;
        }
    }
    false
}

fn strip_accounting_suffix(s: &str) -> &str {
    let trimmed = s.trim_end();
    if trimmed.len() >= 2 {
        let tail = &trimmed[trimmed.len() - 2..];
        if tail.eq_ignore_ascii_case("CR")
            || tail.eq_ignore_ascii_case("DB")
            || tail.eq_ignore_ascii_case("DR")
        {
            return &trimmed[..trimmed.len() - 2];
        }
    }
    trimmed
}

fn decode_latin1(raw: &[u8]) -> String {
    raw.iter().map(|&b| b as char).collect()
}

fn encode_latin1(text: &str) -> Vec<u8> {
    text.chars()
        .map(|ch| {
            let code = ch as u32;
            if code <= 0xFF {
                code as u8
            } else {
                b'?'
            }
        })
        .collect()
}

fn object_as_f64(obj: &Object) -> Option<f64> {
    match obj {
        Object::Integer(i) => Some(*i as f64),
        Object::Real(r) => Some(*r as f64),
        _ => None,
    }
}

fn resolve_object<'a>(doc: &'a Document, obj: &'a Object) -> &'a Object {
    let mut current = obj;
    // Guard against cyclic indirect references
    for _ in 0..8 {
        if let Object::Reference(id) = current {
            if let Ok(target) = doc.get_object(*id) {
                current = target;
            } else {
                break;
            }
        } else {
            break;
        }
    }
    current
}

fn extract_font_metrics(doc: &Document, font_dict: &Dictionary) -> FontMetrics {
    let mut metrics = FontMetrics::default();

    // 1. Simple font (/Type1, /TrueType, /MMType1, /Type3): /FirstChar + /Widths
    if let Ok(widths_obj) = font_dict.get(b"Widths") {
        if let Object::Array(widths_arr) = resolve_object(doc, widths_obj) {
            let first_char = font_dict
                .get(b"FirstChar")
                .ok()
                .and_then(|o| match resolve_object(doc, o) {
                    Object::Integer(v) => Some(*v),
                    _ => None,
                })
                .unwrap_or(0);

            for (idx, w_obj) in widths_arr.iter().enumerate() {
                if let Some(w) = object_as_f64(resolve_object(doc, w_obj)) {
                    let code = first_char + idx as i64;
                    if code >= 0 {
                        metrics.widths.insert(code as u32, w);
                    }
                }
            }
        }
    }

    // 2. Composite Type0 / CIDFont fallback (/DescendantFonts -> /W and /DW)
    if metrics.widths.is_empty() {
        if let Ok(desc_obj) = font_dict.get(b"DescendantFonts") {
            if let Object::Array(desc_arr) = resolve_object(doc, desc_obj) {
                if let Some(first_desc) = desc_arr.first() {
                    if let Object::Dictionary(cid_dict) = resolve_object(doc, first_desc) {
                        if let Ok(dw_obj) = cid_dict.get(b"DW") {
                            metrics.default_width = object_as_f64(resolve_object(doc, dw_obj));
                        }
                        if let Ok(w_obj) = cid_dict.get(b"W") {
                            if let Object::Array(w_arr) = resolve_object(doc, w_obj) {
                                parse_cid_w_array(doc, w_arr, &mut metrics.widths);
                            }
                        }
                    }
                }
            }
        }
    }

    metrics
}

fn parse_cid_w_array(doc: &Document, w_arr: &[Object], out: &mut HashMap<u32, f64>) {
    let mut i = 0usize;
    while i + 1 < w_arr.len() {
        let Some(c_first) = object_as_f64(resolve_object(doc, &w_arr[i])).map(|v| v as i64) else {
            i += 1;
            continue;
        };
        let second = resolve_object(doc, &w_arr[i + 1]);
        match second {
            Object::Array(list) => {
                for (offset, item) in list.iter().enumerate() {
                    if let Some(w) = object_as_f64(resolve_object(doc, item)) {
                        let cid = c_first + offset as i64;
                        if cid >= 0 {
                            out.insert(cid as u32, w);
                        }
                    }
                }
                i += 2;
            }
            _ => {
                if i + 2 < w_arr.len() {
                    if let (Some(c_last), Some(w)) = (
                        object_as_f64(second).map(|v| v as i64),
                        object_as_f64(resolve_object(doc, &w_arr[i + 2])),
                    ) {
                        if c_first >= 0 && c_last >= c_first && (c_last - c_first) <= 65535 {
                            for cid in c_first..=c_last {
                                out.insert(cid as u32, w);
                            }
                        }
                        i += 3;
                        continue;
                    }
                }
                i += 1;
            }
        }
    }
}

fn collect_page_fonts(doc: &Document, page_id: ObjectId) -> HashMap<Vec<u8>, FontMetrics> {
    let mut fonts = HashMap::new();

    let Ok((direct_res, resource_ids)) = doc.get_page_resources(page_id) else {
        return fonts;
    };

    let mut inspect_resources_dict = |res_dict: &Dictionary| {
        if let Ok(font_entry) = res_dict.get(b"Font") {
            if let Object::Dictionary(font_map_dict) = resolve_object(doc, font_entry) {
                for (font_name, font_ref_or_dict) in font_map_dict.iter() {
                    if fonts.contains_key(font_name) {
                        continue;
                    }
                    if let Object::Dictionary(font_dict) = resolve_object(doc, font_ref_or_dict) {
                        fonts.insert(font_name.clone(), extract_font_metrics(doc, font_dict));
                    }
                }
            }
        }
    };

    if let Some(res_dict) = direct_res {
        inspect_resources_dict(res_dict);
    }
    for res_id in resource_ids {
        if let Ok(res_dict) = doc.get_dictionary(res_id) {
            inspect_resources_dict(res_dict);
        }
    }

    fonts
}

fn calculate_text_width_in_units(text: &str, metrics: &FontMetrics) -> f64 {
    let fallback = metrics
        .widths
        .get(&32)
        .copied()
        .or(metrics.default_width)
        .unwrap_or(500.0);

    text.chars()
        .map(|ch| {
            let code = ch as u32;
            metrics.widths.get(&code).copied().unwrap_or(fallback)
        })
        .sum()
}

fn extract_raw_bytes_from_text_op(op_name: &str, operands: &[Object]) -> Option<Vec<u8>> {
    match op_name {
        "Tj" | "'" => match operands.first()? {
            Object::String(bytes, _) => Some(bytes.clone()),
            _ => None,
        },
        "\"" => match operands.get(2)? {
            Object::String(bytes, _) => Some(bytes.clone()),
            _ => None,
        },
        "TJ" => {
            let Object::Array(items) = operands.first()? else {
                return None;
            };
            let mut acc = Vec::new();
            for item in items {
                if let Object::String(bytes, _) = item {
                    acc.extend_from_slice(bytes);
                }
            }
            Some(acc)
        }
        _ => None,
    }
}

pub(crate) type HorizontalMoves = HashMap<(usize, String, usize), f64>;

fn process_operations_and_shift(
    operations: Vec<Operation>,
    page_ops: &[EditOperation],
    page_fonts: &HashMap<Vec<u8>, FontMetrics>,
    occurrence_counters: &mut HashMap<String, usize>,
    moves: &HorizontalMoves,
) -> (Vec<Operation>, usize) {
    let mut new_instructions: Vec<Operation> = Vec::with_capacity(operations.len());
    let mut applied_count = 0usize;

    let mut current_font_size: f64 = 10.0;
    let empty_metrics = FontMetrics::default();
    let mut current_metrics: &FontMetrics = &empty_metrics;

    for op in operations {
        let op_name = op.operator.as_str();

        // 1. Track active font and size: `/F1 12 Tf`
        if op_name == "Tf" && op.operands.len() >= 2 {
            if let Object::Name(ref font_name) = op.operands[0] {
                current_metrics = page_fonts.get(font_name).unwrap_or(&empty_metrics);
            }
            if let Some(size) = object_as_f64(&op.operands[1]) {
                current_font_size = size;
            }
        }

        // 2. Inspect text-showing operators (`Tj`, `TJ`, `'`, `"`)
        if matches!(op_name, "Tj" | "TJ" | "'" | "\"") {
            if let Some(raw_bytes) = extract_raw_bytes_from_text_op(op_name, &op.operands) {
                let decoded = decode_latin1(&raw_bytes);
                let trimmed = decoded.trim();

                if !trimmed.is_empty() {
                    let current_occ = {
                        let entry = occurrence_counters.entry(trimmed.to_string()).or_insert(0);
                        let occ = *entry;
                        *entry += 1;
                        occ
                    };

                    // Match either a targeted `match_index` operation or a wildcard (`None`) edit
                    let matched_edit = page_ops
                        .iter()
                        .find(|edit| {
                            edit.original_text.trim() == trimmed
                                && edit.match_index == Some(current_occ)
                        })
                        .or_else(|| {
                            page_ops.iter().find(|edit| {
                                edit.original_text.trim() == trimmed && edit.match_index.is_none()
                            })
                        });

                    if let Some(edit_op) = matched_edit {
                        let should_shift = edit_op
                            .is_numeric
                            .unwrap_or_else(|| is_numeric_text(&edit_op.original_text));

                        let width_change = if should_shift {
                            let old_w = calculate_text_width_in_units(
                                &edit_op.original_text,
                                current_metrics,
                            );
                            let new_w =
                                calculate_text_width_in_units(&edit_op.new_text, current_metrics);
                            ((new_w - old_w) / 1000.0) * current_font_size
                        } else {
                            0.0
                        };
                        let move_x = moves
                            .get(&(
                                edit_op.page_index,
                                edit_op.original_text.clone(),
                                current_occ,
                            ))
                            .copied()
                            .unwrap_or_default();
                        let shift_amount = width_change - move_x;

                        if shift_amount.abs() > f64::EPSILON {
                            apply_backward_shift(&mut new_instructions, shift_amount);
                        }

                        let new_bytes = encode_latin1(&edit_op.new_text);
                        let new_str_obj = Object::String(new_bytes, StringFormat::Literal);

                        if op_name == "'" || op_name == "\"" {
                            // Preserve implicit newline before showing text
                            new_instructions.push(Operation::new("T*", vec![]));
                            new_instructions.push(Operation::new("Tj", vec![new_str_obj]));
                        } else {
                            new_instructions.push(Operation::new("Tj", vec![new_str_obj]));
                        }

                        applied_count += 1;
                        continue;
                    }
                }
            }
        }

        new_instructions.push(op);
    }

    (new_instructions, applied_count)
}

fn apply_backward_shift(new_instructions: &mut Vec<Operation>, shift_amount: f64) {
    let mut found_pos = false;

    for j in (0..new_instructions.len()).rev() {
        let prev_op = new_instructions[j].operator.as_str();
        match prev_op {
            "Td" | "TD" => {
                if new_instructions[j].operands.len() >= 2 {
                    if let (Some(old_tx), Some(old_ty)) = (
                        object_as_f64(&new_instructions[j].operands[0]),
                        object_as_f64(&new_instructions[j].operands[1]),
                    ) {
                        new_instructions[j].operands[0] =
                            Object::Real((old_tx - shift_amount) as f32);
                        new_instructions[j].operands[1] = Object::Real(old_ty as f32);
                        found_pos = true;
                        break;
                    }
                }
            }
            "Tm" => {
                if new_instructions[j].operands.len() >= 6 {
                    if let Some(old_e) = object_as_f64(&new_instructions[j].operands[4]) {
                        new_instructions[j].operands[4] =
                            Object::Real((old_e - shift_amount) as f32);
                        found_pos = true;
                        break;
                    }
                }
            }
            "T*" => {
                new_instructions.insert(
                    j + 1,
                    Operation::new(
                        "Td",
                        vec![Object::Real((-shift_amount) as f32), Object::Integer(0)],
                    ),
                );
                found_pos = true;
                break;
            }
            "BT" => {
                break;
            }
            _ => {}
        }
    }

    if !found_pos {
        new_instructions.push(Operation::new(
            "Td",
            vec![Object::Real((-shift_amount) as f32), Object::Integer(0)],
        ));
    }
}

/// Opens `pdf_bytes` (decrypting if protected), mutates matching text-showing operators in each
/// targeted page's content streams while preserving embedded fonts and right-aligned numeric
/// coordinates, and returns the updated PDF bytes.
pub fn edit_pdf_bytes(
    pdf_bytes: &[u8],
    edits: &[EditOperation],
    password: Option<&str>,
) -> Result<PdfEditResult, PdfEditError> {
    edit_pdf_bytes_with_moves(pdf_bytes, edits, password, &HorizontalMoves::new())
}

pub(crate) fn edit_pdf_bytes_with_moves(
    pdf_bytes: &[u8],
    edits: &[EditOperation],
    password: Option<&str>,
    moves: &HorizontalMoves,
) -> Result<PdfEditResult, PdfEditError> {
    let mut doc = match password.filter(|p| !p.is_empty()) {
        Some(pw) => {
            let mut opts = lopdf::LoadOptions::default();
            opts.password = Some(pw.to_string());
            Document::load_mem_with_options(pdf_bytes, opts)
                .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?
        }
        None => Document::load_mem(pdf_bytes)
            .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?,
    };

    if doc.is_encrypted() {
        let pw = password.unwrap_or("");
        doc.decrypt(pw)
            .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?;
    }

    // Group edits by 0-based page_index
    let mut edits_by_page: HashMap<usize, Vec<EditOperation>> = HashMap::new();
    for edit in edits {
        edits_by_page
            .entry(edit.page_index)
            .or_default()
            .push(edit.clone());
    }

    let pages = doc.get_pages(); // 1-based page_number -> ObjectId
    let mut modified_streams = 0usize;
    let mut applied_edits = 0usize;

    for (page_idx, page_ops) in edits_by_page {
        let page_num = (page_idx + 1) as u32;
        let Some(&page_id) = pages.get(&page_num) else {
            continue;
        };

        let page_fonts = collect_page_fonts(&doc, page_id);
        let content_ids = doc.get_page_contents(page_id);
        let mut occurrence_counters: HashMap<String, usize> = HashMap::new();

        for content_id in content_ids {
            let raw_stream_bytes = {
                let Ok(obj) = doc.get_object(content_id) else {
                    continue;
                };
                let Object::Stream(ref stream) = *obj else {
                    continue;
                };
                match stream.decompressed_content() {
                    Ok(bytes) => bytes,
                    Err(_) => stream.content.clone(),
                }
            };

            let Ok(parsed_content) = Content::decode(&raw_stream_bytes) else {
                continue;
            };

            let (new_ops, count) = process_operations_and_shift(
                parsed_content.operations,
                &page_ops,
                &page_fonts,
                &mut occurrence_counters,
                moves,
            );

            if count > 0 {
                let encoded = Content {
                    operations: new_ops,
                }
                .encode()
                .map_err(|e| PdfEditError::ProcessingError(e.to_string()))?;

                if let Ok(Object::Stream(ref mut stream)) = doc.get_object_mut(content_id) {
                    stream.set_plain_content(encoded);
                    let _ = stream.compress();
                    modified_streams += 1;
                    applied_edits += count;
                }
            }
        }
    }

    let mut out = Vec::with_capacity(pdf_bytes.len());
    doc.save_to(&mut out)
        .map_err(|e| PdfEditError::ProcessingError(e.to_string()))?;

    Ok(PdfEditResult {
        pdf_bytes: out,
        modified_streams,
        applied_edits,
    })
}

#[derive(Debug, Clone, Copy)]
struct Matrix2D([f64; 6]);

impl Default for Matrix2D {
    fn default() -> Self {
        Self([1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
    }
}

impl Matrix2D {
    /// Multiply `self * rhs` using standard PDF 3x3 affine row-vector convention:
    /// `[a b 0; c d 0; e f 1]`
    fn mul(self, rhs: Self) -> Self {
        let [a1, b1, c1, d1, e1, f1] = self.0;
        let [a2, b2, c2, d2, e2, f2] = rhs.0;
        Self([
            a1 * a2 + b1 * c2,
            a1 * b2 + b1 * d2,
            c1 * a2 + d1 * c2,
            c1 * b2 + d1 * d2,
            e1 * a2 + f1 * c2 + e2,
            e1 * b2 + f1 * d2 + f2,
        ])
    }

    fn translate(tx: f64, ty: f64) -> Self {
        Self([1.0, 0.0, 0.0, 1.0, tx, ty])
    }
}

fn get_page_media_box(doc: &Document, page_id: ObjectId) -> (f64, f64, f64, f64) {
    let mut current_id = Some(page_id);
    for _ in 0..8 {
        let Some(id) = current_id else { break };
        let Ok(dict) = doc.get_dictionary(id) else {
            break;
        };
        if let Ok(mb_obj) = dict.get(b"CropBox").or_else(|_| dict.get(b"MediaBox")) {
            if let Object::Array(arr) = resolve_object(doc, mb_obj) {
                if arr.len() >= 4 {
                    let x0 = object_as_f64(resolve_object(doc, &arr[0])).unwrap_or(0.0);
                    let y0 = object_as_f64(resolve_object(doc, &arr[1])).unwrap_or(0.0);
                    let x1 = object_as_f64(resolve_object(doc, &arr[2])).unwrap_or(595.0);
                    let y1 = object_as_f64(resolve_object(doc, &arr[3])).unwrap_or(842.0);
                    return (x0, y0, (x1 - x0).abs(), (y1 - y0).abs());
                }
            }
        }
        current_id = dict
            .get(b"Parent")
            .ok()
            .and_then(|p| match p {
                Object::Reference(pid) => Some(*pid),
                _ => None,
            });
    }
    (0.0, 0.0, 595.0, 842.0)
}

/// Extracts all editable text-showing operators (`Tj`, `TJ`, `'`, `"`) per page along with
/// top-left viewport coordinates `(x, y, width, height)` and exact `match_index` so mobile/native
/// viewers can overlay 1:1 interactive tap targets without needing a browser DOM.
pub fn extract_pdf_document(
    pdf_bytes: &[u8],
    password: Option<&str>,
) -> Result<ExtractedPdfDocument, PdfEditError> {
    let mut doc = match password.filter(|p| !p.is_empty()) {
        Some(pw) => {
            let mut opts = lopdf::LoadOptions::default();
            opts.password = Some(pw.to_string());
            Document::load_mem_with_options(pdf_bytes, opts)
                .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?
        }
        None => Document::load_mem(pdf_bytes)
            .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?,
    };

    if doc.is_encrypted() {
        let pw = password.unwrap_or("");
        doc.decrypt(pw)
            .map_err(|e| PdfEditError::InvalidPdfOrPassword(e.to_string()))?;
    }

    let pages_map = doc.get_pages();
    let mut extracted_pages = Vec::with_capacity(pages_map.len());

    for (idx, (&_page_num, &page_id)) in pages_map.iter().enumerate() {
        let (x0, y0, page_width, page_height) = get_page_media_box(&doc, page_id);
        let page_fonts = collect_page_fonts(&doc, page_id);
        let empty_metrics = FontMetrics::default();

        let content_bytes = doc.get_page_content(page_id);
        let mut text_items = Vec::new();
        let mut occurrence_counters: HashMap<String, usize> = HashMap::new();

        if let Ok(parsed) = Content::decode(&content_bytes) {
            let mut ctm = Matrix2D::default();
            let mut ctm_stack: Vec<Matrix2D> = Vec::new();
            let mut tm = Matrix2D::default();
            let mut tlm = Matrix2D::default();
            let mut leading: f64 = 0.0;
            let mut font_size: f64 = 10.0;
            let mut font_name_str = String::from("Helvetica");
            let mut current_metrics: &FontMetrics = &empty_metrics;

            for (op_idx, op) in parsed.operations.iter().enumerate() {
                match op.operator.as_str() {
                    "q" => ctm_stack.push(ctm),
                    "Q" => {
                        if let Some(prev) = ctm_stack.pop() {
                            ctm = prev;
                        }
                    }
                    "cm" if op.operands.len() >= 6 => {
                        if let (Some(a), Some(b), Some(c), Some(d), Some(e), Some(f)) = (
                            object_as_f64(&op.operands[0]),
                            object_as_f64(&op.operands[1]),
                            object_as_f64(&op.operands[2]),
                            object_as_f64(&op.operands[3]),
                            object_as_f64(&op.operands[4]),
                            object_as_f64(&op.operands[5]),
                        ) {
                            ctm = Matrix2D([a, b, c, d, e, f]).mul(ctm);
                        }
                    }
                    "BT" => {
                        tm = Matrix2D::default();
                        tlm = Matrix2D::default();
                    }
                    "TL" if !op.operands.is_empty() => {
                        if let Some(tl) = object_as_f64(&op.operands[0]) {
                            leading = tl;
                        }
                    }
                    "Tf" if op.operands.len() >= 2 => {
                        if let Object::Name(ref name_bytes) = op.operands[0] {
                            font_name_str = String::from_utf8_lossy(name_bytes).into_owned();
                            current_metrics = page_fonts.get(name_bytes).unwrap_or(&empty_metrics);
                        }
                        if let Some(sz) = object_as_f64(&op.operands[1]) {
                            font_size = sz;
                        }
                    }
                    "Td" if op.operands.len() >= 2 => {
                        if let (Some(tx), Some(ty)) = (
                            object_as_f64(&op.operands[0]),
                            object_as_f64(&op.operands[1]),
                        ) {
                            tlm = Matrix2D::translate(tx, ty).mul(tlm);
                            tm = tlm;
                        }
                    }
                    "TD" if op.operands.len() >= 2 => {
                        if let (Some(tx), Some(ty)) = (
                            object_as_f64(&op.operands[0]),
                            object_as_f64(&op.operands[1]),
                        ) {
                            leading = -ty;
                            tlm = Matrix2D::translate(tx, ty).mul(tlm);
                            tm = tlm;
                        }
                    }
                    "Tm" if op.operands.len() >= 6 => {
                        if let (Some(a), Some(b), Some(c), Some(d), Some(e), Some(f)) = (
                            object_as_f64(&op.operands[0]),
                            object_as_f64(&op.operands[1]),
                            object_as_f64(&op.operands[2]),
                            object_as_f64(&op.operands[3]),
                            object_as_f64(&op.operands[4]),
                            object_as_f64(&op.operands[5]),
                        ) {
                            tlm = Matrix2D([a, b, c, d, e, f]);
                            tm = tlm;
                        }
                    }
                    "T*" => {
                        tlm = Matrix2D::translate(0.0, -leading).mul(tlm);
                        tm = tlm;
                    }
                    op_name @ ("Tj" | "TJ" | "'" | "\"") => {
                        if op_name == "'" || op_name == "\"" {
                            tlm = Matrix2D::translate(0.0, -leading).mul(tlm);
                            tm = tlm;
                        }
                        if let Some(raw_bytes) = extract_raw_bytes_from_text_op(op_name, &op.operands) {
                            let decoded = decode_latin1(&raw_bytes);
                            let trimmed = decoded.trim();
                            if !trimmed.is_empty() {
                                let match_index = {
                                    let entry = occurrence_counters
                                        .entry(trimmed.to_string())
                                        .or_insert(0);
                                    let current = *entry;
                                    *entry += 1;
                                    current
                                };

                                let m = tm.mul(ctm);
                                let scale_y = (m.0[2].hypot(m.0[3])).max(0.001);
                                let scale_x = (m.0[0].hypot(m.0[1])).max(0.001);
                                let rendered_font_size = (font_size.abs() * scale_y).max(4.0);
                                let width_units =
                                    calculate_text_width_in_units(trimmed, current_metrics);
                                let rendered_width =
                                    ((width_units / 1000.0) * font_size.abs() * scale_x).max(6.0);

                                let pdf_x = m.0[4] - x0;
                                let pdf_y = m.0[5] - y0;
                                // Convert baseline PDF Y (bottom-up) to top-down viewport baseline Y
                                let viewport_y = page_height - pdf_y;

                                text_items.push(ExtractedTextItem {
                                    id: format!("p{idx}-op{op_idx}"),
                                    text: trimmed.to_string(),
                                    x: pdf_x,
                                    y: viewport_y,
                                    width: rendered_width,
                                    height: rendered_font_size,
                                    font_size: rendered_font_size,
                                    font_name: font_name_str.clone(),
                                    page_index: idx,
                                    match_index,
                                    is_numeric: is_numeric_text(trimmed),
                                });

                                // Advance Tm horizontally in case consecutive Tj ops share one line without Td
                                let advance_tx = (width_units / 1000.0) * font_size;
                                tm = Matrix2D::translate(advance_tx, 0.0).mul(tm);
                            }
                        }
                    }
                    _ => {}
                }
            }
        }

        extracted_pages.push(ExtractedPdfPage {
            page_index: idx,
            width: page_width,
            height: page_height,
            text_items,
        });
    }

    Ok(ExtractedPdfDocument {
        total_pages: extracted_pages.len(),
        pages: extracted_pages,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use lopdf::Stream;

    fn build_sample_bank_pdf() -> Vec<u8> {
        let mut doc = Document::with_version("1.5");
        let pages_id = doc.new_object_id();

        // Font /F1 with explicit /FirstChar 32 and /Widths so digit width is deterministic (600 units, ',' = 300, '.' = 300)
        let mut widths = vec![Object::Integer(500); 96]; // ASCII 32..=127
        widths[(b' ' - 32) as usize] = Object::Integer(250);
        widths[(b',' - 32) as usize] = Object::Integer(300);
        widths[(b'.' - 32) as usize] = Object::Integer(300);
        for d in b'0'..=b'9' {
            widths[(d - 32) as usize] = Object::Integer(600);
        }
        let widths_id = doc.add_object(Object::Array(widths));

        let mut font_dict = Dictionary::new();
        font_dict.set("Type", Object::Name(b"Font".to_vec()));
        font_dict.set("Subtype", Object::Name(b"Type1".to_vec()));
        font_dict.set("BaseFont", Object::Name(b"Helvetica".to_vec()));
        font_dict.set("FirstChar", Object::Integer(32));
        font_dict.set("LastChar", Object::Integer(127));
        font_dict.set("Widths", Object::Reference(widths_id));
        let font_id = doc.add_object(Object::Dictionary(font_dict));

        let mut fonts_dict = Dictionary::new();
        fonts_dict.set("F1", Object::Reference(font_id));

        let mut resources_dict = Dictionary::new();
        resources_dict.set("Font", Object::Dictionary(fonts_dict));
        let resources_id = doc.add_object(Object::Dictionary(resources_dict));

        // Page content stream simulating a bank statement:
        // 1) Left-aligned account holder name ("AGUNG") at (50, 750)
        // 2) First right-aligned amount ("50,000.00") via Td at (450, 700)
        // 3) Duplicate right-aligned amount ("50,000.00") via Tm at (450, 680)
        // 4) Kerning TJ array amount ("[(100) -10 (.00 CR)] TJ") at (450, 660)
        let content = Content {
            operations: vec![
                Operation::new("BT", vec![]),
                Operation::new(
                    "Tf",
                    vec![Object::Name(b"F1".to_vec()), Object::Integer(10)],
                ),
                Operation::new("Td", vec![Object::Integer(50), Object::Integer(750)]),
                Operation::new(
                    "Tj",
                    vec![Object::String(b"AGUNG".to_vec(), StringFormat::Literal)],
                ),
                Operation::new("ET", vec![]),
                Operation::new("BT", vec![]),
                Operation::new(
                    "Tf",
                    vec![Object::Name(b"F1".to_vec()), Object::Integer(10)],
                ),
                Operation::new("Td", vec![Object::Integer(450), Object::Integer(700)]),
                Operation::new(
                    "Tj",
                    vec![Object::String(
                        b"50,000.00".to_vec(),
                        StringFormat::Literal,
                    )],
                ),
                Operation::new("ET", vec![]),
                Operation::new("BT", vec![]),
                Operation::new(
                    "Tf",
                    vec![Object::Name(b"F1".to_vec()), Object::Integer(10)],
                ),
                Operation::new(
                    "Tm",
                    vec![
                        Object::Integer(1),
                        Object::Integer(0),
                        Object::Integer(0),
                        Object::Integer(1),
                        Object::Integer(450),
                        Object::Integer(680),
                    ],
                ),
                Operation::new(
                    "Tj",
                    vec![Object::String(
                        b"50,000.00".to_vec(),
                        StringFormat::Literal,
                    )],
                ),
                Operation::new("ET", vec![]),
                Operation::new("BT", vec![]),
                Operation::new(
                    "Tf",
                    vec![Object::Name(b"F1".to_vec()), Object::Integer(10)],
                ),
                Operation::new("Td", vec![Object::Integer(450), Object::Integer(660)]),
                Operation::new(
                    "TJ",
                    vec![Object::Array(vec![
                        Object::String(b"100".to_vec(), StringFormat::Literal),
                        Object::Integer(-10),
                        Object::String(b".00 CR".to_vec(), StringFormat::Literal),
                    ])],
                ),
                Operation::new("ET", vec![]),
            ],
        };

        let mut stream = Stream::new(Dictionary::new(), content.encode().unwrap());
        let _ = stream.compress();
        let content_id = doc.add_object(Object::Stream(stream));

        let mut page_dict = Dictionary::new();
        page_dict.set("Type", Object::Name(b"Page".to_vec()));
        page_dict.set("Parent", Object::Reference(pages_id));
        page_dict.set(
            "MediaBox",
            Object::Array(vec![
                Object::Integer(0),
                Object::Integer(0),
                Object::Integer(595),
                Object::Integer(842),
            ]),
        );
        page_dict.set("Resources", Object::Reference(resources_id));
        page_dict.set("Contents", Object::Reference(content_id));
        let page_id = doc.add_object(Object::Dictionary(page_dict));

        let mut pages_dict = Dictionary::new();
        pages_dict.set("Type", Object::Name(b"Pages".to_vec()));
        pages_dict.set("Kids", Object::Array(vec![Object::Reference(page_id)]));
        pages_dict.set("Count", Object::Integer(1));
        doc.objects.insert(pages_id, Object::Dictionary(pages_dict));

        let mut catalog_dict = Dictionary::new();
        catalog_dict.set("Type", Object::Name(b"Catalog".to_vec()));
        catalog_dict.set("Pages", Object::Reference(pages_id));
        let catalog_id = doc.add_object(Object::Dictionary(catalog_dict));
        doc.trailer.set("Root", Object::Reference(catalog_id));

        let mut bytes = Vec::new();
        doc.save_to(&mut bytes).unwrap();
        bytes
    }

    #[test]
    fn numeric_detection_matches_python_rules() {
        assert!(is_numeric_text("50,000.00"));
        assert!(is_numeric_text("1.250.000,00"));
        assert!(is_numeric_text("100.00 CR"));
        assert!(is_numeric_text("50.00 DB"));
        assert!(is_numeric_text("-1,500.00"));
        assert!(is_numeric_text("25000"));

        assert!(!is_numeric_text("01 April 2026 - 30 April 2026"));
        assert!(!is_numeric_text("30 April 2026"));
        assert!(!is_numeric_text("17/04/2026"));
        assert!(!is_numeric_text("04/26-4/4-9302"));
        assert!(!is_numeric_text("AGUNG"));
        assert!(!is_numeric_text("TRX_OB Card Monthly Fee 28April2026"));
    }

    #[test]
    fn edits_stream_with_exact_width_shift_and_targeted_match_index() {
        let input_pdf = build_sample_bank_pdf();

        // Replace:
        // 1) "AGUNG" -> "BUDI SANTOSO" (left-aligned, X must remain 50)
        // 2) ONLY the 2nd occurrence (match_index = Some(1)) of "50,000.00" -> "1,250,000.00"
        //    Old width ("50,000.00"): 7 digits * 600 + 1 ',' * 300 + 1 '.' * 300 = 4800 units
        //    New width ("1,250,000.00"): 9 digits * 600 + 2 ',' * 300 + 1 '.' * 300 = 6300 units
        //    Diff = +1500 units -> at font size 10, shift_amount = +15.0 pt -> Tm[4] becomes 450 - 15 = 435.0
        // 3) TJ kerning array "100.00 CR" -> "2,100.00 CR"
        let edits = vec![
            EditOperation {
                page_index: 0,
                original_text: "AGUNG".to_string(),
                new_text: "BUDI SANTOSO".to_string(),
                is_numeric: None,
                match_index: Some(0),
            },
            EditOperation {
                page_index: 0,
                original_text: "50,000.00".to_string(),
                new_text: "1,250,000.00".to_string(),
                is_numeric: None,
                match_index: Some(1),
            },
            EditOperation {
                page_index: 0,
                original_text: "100.00 CR".to_string(),
                new_text: "2,100.00 CR".to_string(),
                is_numeric: None,
                match_index: Some(0),
            },
        ];

        let res = edit_pdf_bytes(&input_pdf, &edits, None).expect("PDF edit should succeed");
        assert_eq!(res.modified_streams, 1);
        assert_eq!(res.applied_edits, 3);

        // Reload output PDF and inspect resulting content stream instructions
        let out_doc = Document::load_mem(&res.pdf_bytes).expect("Edited PDF must be valid");
        let page_id = *out_doc.get_pages().get(&1).unwrap();
        let content_bytes = out_doc.get_page_content(page_id);
        let decoded = Content::decode(&content_bytes).unwrap();

        // Check left-aligned "BUDI SANTOSO" kept Td X = 50
        let td_first = decoded
            .operations
            .iter()
            .find(|op| op.operator == "Td")
            .unwrap();
        assert_eq!(object_as_f64(&td_first.operands[0]).unwrap(), 50.0);

        // Check 1st "50,000.00" remained untouched while 2nd became "1,250,000.00" at Tm X = 435.0
        let shown_strings: Vec<String> = decoded
            .operations
            .iter()
            .filter(|op| op.operator == "Tj")
            .filter_map(|op| extract_raw_bytes_from_text_op("Tj", &op.operands))
            .map(|b| decode_latin1(&b))
            .collect();

        assert_eq!(
            shown_strings,
            vec![
                "BUDI SANTOSO".to_string(),
                "50,000.00".to_string(),
                "1,250,000.00".to_string(),
                "2,100.00 CR".to_string(),
            ]
        );

        let tm_op = decoded
            .operations
            .iter()
            .find(|op| op.operator == "Tm")
            .unwrap();
        let shifted_x = object_as_f64(&tm_op.operands[4]).unwrap();
        assert!(
            (shifted_x - 435.0).abs() < 0.01,
            "Expected shifted Tm X = 435.0, got {shifted_x}"
        );
    }

    #[test]
    fn parses_real_workspace_pdfs_when_present() {
        let output_dir = std::path::Path::new("../../output");
        if !output_dir.exists() {
            return;
        }

        let mut checked = 0usize;
        for entry in std::fs::read_dir(output_dir).unwrap().flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("pdf") {
                continue;
            }
            let bytes = std::fs::read(&path).unwrap();
            let doc = Document::load_mem(&bytes).expect("Real PDF should load in lopdf");
            for (&_page_num, &page_id) in doc.get_pages().iter().take(1) {
                let fonts = collect_page_fonts(&doc, page_id);
                let total_widths: usize = fonts.values().map(|f| f.widths.len()).sum();
                let content_bytes = doc.get_page_content(page_id);
                let parsed = Content::decode(&content_bytes).expect("Real PDF stream should decode");
                println!(
                    "Verified PDF structure: pages={}, fonts={}, width_entries={}, stream_ops={}",
                    doc.get_pages().len(),
                    fonts.len(),
                    total_widths,
                    parsed.operations.len()
                );
            }
            checked += 1;
            if checked >= 5 {
                break;
            }
        }
    }
}
