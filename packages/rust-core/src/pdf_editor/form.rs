use std::collections::{BTreeMap, HashMap};

use lopdf::content::{Content, Operation};
use lopdf::Encoding;
use lopdf::{Dictionary, Document, Object, ObjectId, Stream, StringFormat};

use super::{extract_font_metrics, get_page_media_box, object_as_f64, FontMetrics, Matrix2D};

const PAGE_CONTENT_LIMIT: usize = 32 * 1024 * 1024;

pub(crate) struct FormPage {
    pub width: f64,
    pub items: Vec<FormText>,
    id: ObjectId,
    content: Content<Vec<Operation>>,
}

#[derive(Clone)]
pub(crate) struct FormText {
    pub text: String,
    pub x: f64,
    pub y: f64,
    pub operator: usize,
    state: TextState,
    advance: f64,
}

#[derive(Clone)]
struct TextState {
    ctm: Matrix2D,
    font: Vec<u8>,
    size: f64,
    char_space: f64,
    word_space: f64,
    stretch: f64,
}

struct FormFont<'a> {
    encoding: Option<Encoding<'a>>,
    metrics: FontMetrics,
    two_byte: bool,
}

impl FormFont<'_> {
    fn decode(&self, bytes: &[u8]) -> Option<String> {
        match &self.encoding {
            Some(encoding) => Document::decode_text(encoding, bytes).ok(),
            None if !self.two_byte => Some(super::decode_latin1(bytes)),
            None => None,
        }
    }

    fn encode(&self, text: &str) -> Option<Vec<u8>> {
        let bytes = match &self.encoding {
            Some(encoding) => Document::encode_text(encoding, text),
            None if !self.two_byte => super::encode_latin1(text),
            None => return None,
        };
        (self.decode(&bytes).as_deref() == Some(text)).then_some(bytes)
    }

    fn units(&self, bytes: &[u8], state: &TextState) -> f64 {
        let code_width = |code: u32| {
            let default = if self.two_byte { 1000.0 } else { 556.0 };
            let width = self
                .metrics
                .widths
                .get(&code)
                .copied()
                .or(self.metrics.default_width)
                .unwrap_or(default);
            let word = if code == 32 && !self.two_byte {
                state.word_space
            } else {
                0.0
            };
            width + (state.char_space + word) * 1000.0 / state.size
        };
        if self.two_byte {
            bytes
                .chunks_exact(2)
                .map(|pair| code_width(u16::from_be_bytes([pair[0], pair[1]]) as u32))
                .sum()
        } else {
            bytes.iter().map(|&byte| code_width(byte as u32)).sum()
        }
    }
}

fn fonts(doc: &Document, id: ObjectId) -> Result<BTreeMap<Vec<u8>, FormFont<'_>>, String> {
    Ok(doc
        .get_page_fonts(id)
        .map_err(|_| "Font PDF tidak dapat dibaca.")?
        .into_iter()
        .map(|(name, dict)| {
            let two_byte = dict.get(b"Subtype").and_then(Object::as_name).ok() == Some(b"Type0");
            (
                name,
                FormFont {
                    encoding: dict
                        .get_font_encoding_with_limit(doc, PAGE_CONTENT_LIMIT)
                        .ok(),
                    metrics: extract_font_metrics(doc, dict),
                    two_byte,
                },
            )
        })
        .collect())
}

fn matrix(values: &[Object]) -> Option<Matrix2D> {
    let [a, b, c, d, e, f] = values else {
        return None;
    };
    Some(Matrix2D([
        object_as_f64(a)?,
        object_as_f64(b)?,
        object_as_f64(c)?,
        object_as_f64(d)?,
        object_as_f64(e)?,
        object_as_f64(f)?,
    ]))
}

fn text_parts(op: &Operation) -> Option<&[Object]> {
    match op.operator.as_str() {
        "Tj" => Some(op.operands.as_slice()),
        "TJ" => op.operands.first()?.as_array().ok().map(Vec::as_slice),
        _ => None,
    }
}

struct PageReader<'a> {
    fonts: BTreeMap<Vec<u8>, FormFont<'a>>,
    state: TextState,
    stack: Vec<TextState>,
    tm: Matrix2D,
    line: Matrix2D,
    leading: f64,
}

impl PageReader<'_> {
    fn read(&mut self, op: &Operation) -> Option<(String, Matrix2D, f64)> {
        let number = |index: usize| op.operands.get(index).and_then(object_as_f64);
        match op.operator.as_str() {
            "q" => self.stack.push(self.state.clone()),
            "Q" => {
                if let Some(state) = self.stack.pop() {
                    self.state = state;
                }
            }
            "cm" => {
                if let Some(m) = matrix(&op.operands) {
                    self.state.ctm = m.mul(self.state.ctm);
                }
            }
            "BT" => {
                self.tm = Matrix2D::default();
                self.line = self.tm;
            }
            "Tm" => {
                if let Some(m) = matrix(&op.operands) {
                    self.tm = m;
                    self.line = m;
                }
            }
            "Td" | "TD" => {
                if let (Some(x), Some(y)) = (number(0), number(1)) {
                    if op.operator == "TD" {
                        self.leading = -y;
                    }
                    self.line = Matrix2D::translate(x, y).mul(self.line);
                    self.tm = self.line;
                }
            }
            "TL" => {
                if let Some(value) = number(0) {
                    self.leading = value;
                }
            }
            "T*" => {
                self.line = Matrix2D::translate(0.0, -self.leading).mul(self.line);
                self.tm = self.line;
            }
            "Tf" => {
                if let (Some(font), Some(size)) = (
                    op.operands.first().and_then(|v| v.as_name().ok()),
                    number(1),
                ) {
                    self.state.font = font.to_vec();
                    self.state.size = size;
                }
            }
            "Tc" => {
                if let Some(value) = number(0) {
                    self.state.char_space = value;
                }
            }
            "Tw" => {
                if let Some(value) = number(0) {
                    self.state.word_space = value;
                }
            }
            "Tz" => {
                if let Some(value) = number(0) {
                    self.state.stretch = value / 100.0;
                }
            }
            "Tj" | "TJ" => return self.show(op),
            _ => {}
        }
        None
    }

    fn show(&mut self, op: &Operation) -> Option<(String, Matrix2D, f64)> {
        if self.state.size <= 0.0 {
            return None;
        }
        let font = self.fonts.get(&self.state.font)?;
        let mut text = String::new();
        let mut advance = 0.0;
        for part in text_parts(op)? {
            if let Ok(bytes) = part.as_str() {
                advance += font.units(bytes, &self.state);
                if let Some(decoded) = font.decode(bytes) {
                    text.push_str(&decoded);
                }
            } else if let Some(shift) = object_as_f64(part) {
                advance -= shift;
            }
        }
        let origin = self.tm.mul(self.state.ctm);
        let delta = advance * self.state.size * self.state.stretch / 1000.0;
        self.tm = Matrix2D::translate(delta, 0.0).mul(self.tm);
        (!text.trim().is_empty()).then_some((text, origin, advance))
    }
}

pub(crate) fn read_page(doc: &Document, id: ObjectId) -> Result<FormPage, String> {
    let data = doc
        .get_page_content_with_limit(id, PAGE_CONTENT_LIMIT)
        .map_err(|_| "Isi halaman PDF tidak dapat dibaca.")?;
    let content = Content::decode(&data).map_err(|_| "Isi halaman PDF tidak dapat dibaca.")?;
    let (x0, y0, width, height) = get_page_media_box(doc, id);
    let mut reader = PageReader {
        fonts: fonts(doc, id)?,
        stack: Vec::new(),
        tm: Matrix2D::default(),
        line: Matrix2D::default(),
        leading: 0.0,
        state: TextState {
            ctm: Matrix2D::default(),
            font: Vec::new(),
            size: 0.0,
            char_space: 0.0,
            word_space: 0.0,
            stretch: 1.0,
        },
    };
    let mut items = Vec::new();
    for (operator, op) in content.operations.iter().enumerate() {
        if let Some((text, origin, advance)) = reader.read(op) {
            items.push(FormText {
                text,
                x: origin.0[4] - x0,
                y: height - (origin.0[5] - y0),
                operator,
                state: reader.state.clone(),
                advance,
            });
        }
    }
    Ok(FormPage {
        width,
        items,
        id,
        content,
    })
}

pub(crate) fn write_page(
    doc: &mut Document,
    mut page: FormPage,
    edits: HashMap<usize, String>,
) -> Result<(), String> {
    if edits.is_empty() {
        return Ok(());
    }
    let fonts = fonts(doc, page.id)?;
    for (idx, new) in &edits {
        let source = page
            .items
            .iter()
            .find(|item| item.operator == *idx)
            .ok_or("Letak angka pada PDF sumber tidak dapat dikonfirmasi.")?;
        if source.text.trim() == new {
            continue;
        }
        let font = fonts
            .get(&source.state.font)
            .ok_or("Font angka PDF tidak tersedia.")?;
        let bytes = font
            .encode(new)
            .ok_or("Font pada PDF tidak memuat semua karakter angka yang dibutuhkan.")?;
        // A leading TJ adjustment keeps the right edge fixed and preserves the next text position.
        let adjustment = font.units(&bytes, &source.state) - source.advance;
        let replacement = vec![
            Object::Real(adjustment as f32),
            Object::String(bytes, StringFormat::Hexadecimal),
        ];
        page.content.operations[*idx] = Operation::new("TJ", vec![Object::Array(replacement)]);
    }
    let content = page
        .content
        .encode()
        .map_err(|_| "Gagal menulis angka ke halaman PDF.")?;
    let mut stream = Stream::new(Dictionary::new(), content);
    stream
        .compress()
        .map_err(|_| "Gagal menulis halaman PDF.")?;
    let stream_id = doc.add_object(stream);
    doc.get_dictionary_mut(page.id)
        .map_err(|_| "Gagal membuka halaman PDF.")?
        .set("Contents", stream_id);
    Ok(())
}
