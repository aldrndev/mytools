pub mod payroll;
pub mod pdf_editor;
mod statement;
mod tax;

pub use payroll::{
    calculate_all_deductions, calculate_gross_salary, calculate_net_salary, calculate_pph21_ter,
    get_ter_category, CalculatedDeductions, CustomAmountItem, DeductionsConfig, Earnings,
    JkkRiskLevel, PtkpStatus, TerCategory,
};
pub use pdf_editor::{
    edit_pdf_bytes, extract_pdf_document, is_numeric_text, EditOperation, ExtractedPdfDocument,
    ExtractedPdfPage, ExtractedTextItem, PdfEditError, PdfEditResult,
};

#[derive(serde::Deserialize)]
#[serde(rename_all = "camelCase")]
struct PayrollJsonInput {
    earnings: Earnings,
    deductions_config: DeductionsConfig,
    ptkp_status: PtkpStatus,
}

#[derive(serde::Serialize)]
#[serde(rename_all = "camelCase")]
struct PayrollJsonOutput {
    gross_salary: i64,
    net_salary: i64,
    deductions: CalculatedDeductions,
}

pub fn calculate_payroll_from_json(input_json: &str) -> Result<String, String> {
    let input: PayrollJsonInput =
        serde_json::from_str(input_json).map_err(|e| format!("Invalid payroll JSON: {e}"))?;

    let gross_salary = calculate_gross_salary(&input.earnings);
    let deductions =
        calculate_all_deductions(&input.earnings, &input.deductions_config, input.ptkp_status);
    let net_salary = calculate_net_salary(gross_salary, &deductions);

    serde_json::to_string(&PayrollJsonOutput {
        gross_salary,
        net_salary,
        deductions,
    })
    .map_err(|e| format!("Serialization error: {e}"))
}

#[cfg(target_arch = "wasm32")]
mod wasm_api {
    use wasm_bindgen::prelude::*;

    use crate::calculate_payroll_from_json;
    use crate::pdf_editor::{edit_pdf_bytes, extract_pdf_document, EditOperation};

    #[wasm_bindgen(js_name = inspectTaxPdf)]
    pub fn wasm_inspect_tax_pdf(bytes: &[u8], kind: &str) -> Result<String, JsValue> {
        crate::tax::read_json(bytes, kind).map_err(|error| JsValue::from_str(&error))
    }

    #[wasm_bindgen(js_name = editTaxPdf)]
    pub fn wasm_edit_tax_pdf(bytes: &[u8], input: &str) -> Result<Vec<u8>, JsValue> {
        crate::tax::edit_pdf(bytes, input).map_err(|error| JsValue::from_str(&error))
    }

    /// Edit a PDF buffer in-memory by mutating raw PDF content streams (`Tj`, `TJ`, `Td`, `Tm`)
    /// while preserving embedded fonts, vector graphics, and right-aligned numeric anchors.
    #[wasm_bindgen(js_name = editPdfBytes)]
    pub fn wasm_edit_pdf_bytes(
        pdf_bytes: &[u8],
        edits_json: &str,
        password: Option<String>,
    ) -> Result<Vec<u8>, JsValue> {
        let edits: Vec<EditOperation> = serde_json::from_str(edits_json)
            .map_err(|e| JsValue::from_str(&format!("Invalid edits JSON: {e}")))?;

        let result = edit_pdf_bytes(pdf_bytes, &edits, password.as_deref())
            .map_err(|e| JsValue::from_str(&e.to_string()))?;

        Ok(result.pdf_bytes)
    }

    /// Extract editable PDF text items and viewport coordinates directly via `lopdf`.
    #[wasm_bindgen(js_name = extractPdfDocumentJson)]
    pub fn wasm_extract_pdf_document_json(
        pdf_bytes: &[u8],
        password: Option<String>,
    ) -> Result<String, JsValue> {
        let doc = extract_pdf_document(pdf_bytes, password.as_deref())
            .map_err(|e| JsValue::from_str(&e.to_string()))?;

        serde_json::to_string(&doc).map_err(|e| JsValue::from_str(&e.to_string()))
    }

    #[wasm_bindgen(js_name = previewStatementJson)]
    pub fn wasm_preview_statement(
        bytes: &[u8],
        options: &str,
        password: Option<String>,
    ) -> Result<String, JsValue> {
        crate::statement::preview_json(bytes, password.as_deref(), options)
            .map_err(|e| JsValue::from_str(&e))
    }

    #[wasm_bindgen(js_name = exportStatementEdits)]
    pub fn wasm_export_statement(
        bytes: &[u8],
        options: &str,
        password: Option<String>,
    ) -> Result<Vec<u8>, JsValue> {
        crate::statement::export(bytes, password.as_deref(), options)
            .map_err(|e| JsValue::from_str(&e))
    }

    /// Calculate gross salary, Indonesian PPh 21 TER + BPJS deductions, and net salary.
    #[wasm_bindgen(js_name = calculatePayrollJson)]
    pub fn wasm_calculate_payroll_json(input_json: &str) -> Result<String, JsValue> {
        calculate_payroll_from_json(input_json).map_err(|e| JsValue::from_str(&e))
    }
}

#[cfg(not(target_arch = "wasm32"))]
pub mod ffi {
    use std::ffi::{CStr, CString};
    use std::os::raw::c_char;
    use std::ptr;
    use std::slice;

    use crate::calculate_payroll_from_json;
    use crate::pdf_editor::{edit_pdf_bytes, extract_pdf_document, EditOperation};

    #[repr(C)]
    pub struct FfiByteResult {
        pub data: *mut u8,
        pub len: usize,
        pub cap: usize,
        pub error: *mut c_char,
    }

    #[repr(C)]
    pub struct FfiStringResult {
        pub json: *mut c_char,
        pub error: *mut c_char,
    }

    fn into_c_string(msg: String) -> *mut c_char {
        CString::new(msg.replace('\0', " "))
            .unwrap_or_else(|_| CString::new("FFI string conversion error").unwrap())
            .into_raw()
    }

    unsafe fn opt_cstr<'a>(ptr_val: *const c_char) -> Result<Option<&'a str>, String> {
        if ptr_val.is_null() {
            return Ok(None);
        }
        CStr::from_ptr(ptr_val)
            .to_str()
            .map(Some)
            .map_err(|e| format!("Invalid UTF-8 string argument: {e}"))
    }

    unsafe fn tax_arguments<'a>(
        pdf: *const u8,
        len: usize,
        input: *const c_char,
    ) -> Result<(&'a [u8], &'a str), String> {
        if pdf.is_null() || len == 0 {
            return Err("PDF kosong.".into());
        }
        Ok((slice::from_raw_parts(pdf, len), opt_cstr(input)?.ok_or("Data pajak kosong.")?))
    }

    /// # Safety
    /// The PDF buffer and C string must be readable. Free the result with `pdf_core_free_string_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_inspect_tax_pdf(pdf: *const u8, len: usize, kind: *const c_char) -> FfiStringResult {
        match tax_arguments(pdf, len, kind).and_then(|(pdf, kind)| crate::tax::read_json(pdf, kind)) {
            Ok(json) => FfiStringResult {
                json: into_c_string(json),
                error: ptr::null_mut(),
            },
            Err(error) => FfiStringResult {
                json: ptr::null_mut(),
                error: into_c_string(error),
            },
        }
    }

    /// # Safety
    /// The PDF buffer and C string must be readable. Free the result with `pdf_core_free_byte_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_edit_tax_pdf(pdf: *const u8, len: usize, input: *const c_char) -> FfiByteResult {
        match tax_arguments(pdf, len, input).and_then(|(pdf, input)| crate::tax::edit_pdf(pdf, input)) {
            Ok(bytes) => {
                let mut bytes = std::mem::ManuallyDrop::new(bytes);
                FfiByteResult {
                    data: bytes.as_mut_ptr(),
                    len: bytes.len(),
                    cap: bytes.capacity(),
                    error: ptr::null_mut(),
                }
            }
            Err(error) => FfiByteResult {
                data: ptr::null_mut(),
                len: 0,
                cap: 0,
                error: into_c_string(error),
            },
        }
    }

    /// Extract editable PDF text items and page dimensions as JSON for native Flutter overlay.
    ///
    /// # Safety
    /// `pdf_ptr` must be valid for `pdf_len` bytes. Returned result must be freed via
    /// `pdf_core_free_string_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_extract_document(
        pdf_ptr: *const u8,
        pdf_len: usize,
        password_ptr: *const c_char,
    ) -> FfiStringResult {
        if pdf_ptr.is_null() || pdf_len == 0 {
            return FfiStringResult {
                json: ptr::null_mut(),
                error: into_c_string("Empty PDF buffer".to_string()),
            };
        }
        let pdf_bytes = slice::from_raw_parts(pdf_ptr, pdf_len);
        let password = match opt_cstr(password_ptr) {
            Ok(pw) => pw,
            Err(e) => {
                return FfiStringResult {
                    json: ptr::null_mut(),
                    error: into_c_string(e),
                }
            }
        };

        match extract_pdf_document(pdf_bytes, password) {
            Ok(doc) => match serde_json::to_string(&doc) {
                Ok(json) => FfiStringResult {
                    json: into_c_string(json),
                    error: ptr::null_mut(),
                },
                Err(e) => FfiStringResult {
                    json: ptr::null_mut(),
                    error: into_c_string(e.to_string()),
                },
            },
            Err(e) => FfiStringResult {
                json: ptr::null_mut(),
                error: into_c_string(e.to_string()),
            },
        }
    }

    /// Edit PDF content streams in-place and return modified PDF bytes.
    ///
    /// # Safety
    /// `pdf_ptr` must be valid for `pdf_len` bytes, and `edits_json_ptr` must be a valid
    /// NUL-terminated UTF-8 JSON string. Returned result must be freed via `pdf_core_free_byte_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_edit_bytes(
        pdf_ptr: *const u8,
        pdf_len: usize,
        edits_json_ptr: *const c_char,
        password_ptr: *const c_char,
    ) -> FfiByteResult {
        if pdf_ptr.is_null() || pdf_len == 0 {
            return FfiByteResult {
                data: ptr::null_mut(),
                len: 0,
                cap: 0,
                error: into_c_string("Empty PDF buffer".to_string()),
            };
        }
        let pdf_bytes = slice::from_raw_parts(pdf_ptr, pdf_len);
        let edits_str = match opt_cstr(edits_json_ptr) {
            Ok(Some(s)) => s,
            Ok(None) => {
                return FfiByteResult {
                    data: ptr::null_mut(),
                    len: 0,
                    cap: 0,
                    error: into_c_string("Missing edits JSON".to_string()),
                }
            }
            Err(e) => {
                return FfiByteResult {
                    data: ptr::null_mut(),
                    len: 0,
                    cap: 0,
                    error: into_c_string(e),
                }
            }
        };
        let password = match opt_cstr(password_ptr) {
            Ok(pw) => pw,
            Err(e) => {
                return FfiByteResult {
                    data: ptr::null_mut(),
                    len: 0,
                    cap: 0,
                    error: into_c_string(e),
                }
            }
        };

        let edits: Vec<EditOperation> = match serde_json::from_str(edits_str) {
            Ok(v) => v,
            Err(e) => {
                return FfiByteResult {
                    data: ptr::null_mut(),
                    len: 0,
                    cap: 0,
                    error: into_c_string(format!("Invalid edits JSON: {e}")),
                }
            }
        };

        match edit_pdf_bytes(pdf_bytes, &edits, password) {
            Ok(res) => {
                let mut vec = std::mem::ManuallyDrop::new(res.pdf_bytes);
                FfiByteResult {
                    data: vec.as_mut_ptr(),
                    len: vec.len(),
                    cap: vec.capacity(),
                    error: ptr::null_mut(),
                }
            }
            Err(e) => FfiByteResult {
                data: ptr::null_mut(),
                len: 0,
                cap: 0,
                error: into_c_string(e.to_string()),
            },
        }
    }

    unsafe fn statement_arguments<'a>(
        pdf: *const u8,
        len: usize,
        options: *const c_char,
        password: *const c_char,
    ) -> Result<(&'a [u8], &'a str, Option<&'a str>), String> {
        if pdf.is_null() || len == 0 {
            return Err("PDF kosong.".into());
        }
        let options = opt_cstr(options)?.ok_or("Pengaturan perubahan kosong.")?;
        Ok((
            slice::from_raw_parts(pdf, len),
            options,
            opt_cstr(password)?,
        ))
    }

    /// # Safety
    /// The PDF buffer and non-null strings must be readable. Free the result with
    /// `pdf_core_free_string_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_preview_statement(
        pdf: *const u8,
        len: usize,
        options: *const c_char,
        password: *const c_char,
    ) -> FfiStringResult {
        match statement_arguments(pdf, len, options, password).and_then(
            |(pdf, options, password)| crate::statement::preview_json(pdf, password, options),
        ) {
            Ok(json) => FfiStringResult {
                json: into_c_string(json),
                error: ptr::null_mut(),
            },
            Err(error) => FfiStringResult {
                json: ptr::null_mut(),
                error: into_c_string(error),
            },
        }
    }

    /// # Safety
    /// The PDF buffer and non-null strings must be readable. Free the result with
    /// `pdf_core_free_byte_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_export_statement(
        pdf: *const u8,
        len: usize,
        options: *const c_char,
        password: *const c_char,
    ) -> FfiByteResult {
        match statement_arguments(pdf, len, options, password)
            .and_then(|(pdf, options, password)| crate::statement::export(pdf, password, options))
        {
            Ok(mut bytes) => {
                let result = FfiByteResult {
                    data: bytes.as_mut_ptr(),
                    len: bytes.len(),
                    cap: bytes.capacity(),
                    error: ptr::null_mut(),
                };
                std::mem::forget(bytes);
                result
            }
            Err(error) => FfiByteResult {
                data: ptr::null_mut(),
                len: 0,
                cap: 0,
                error: into_c_string(error),
            },
        }
    }

    /// Calculate Indonesian payroll (gross, PPh 21 TER + BPJS deductions, net) via JSON.
    ///
    /// # Safety
    /// `input_json_ptr` must be a valid NUL-terminated UTF-8 string. Free via `pdf_core_free_string_result`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_calculate_payroll(
        input_json_ptr: *const c_char,
    ) -> FfiStringResult {
        let input_str = match opt_cstr(input_json_ptr) {
            Ok(Some(s)) => s,
            Ok(None) => {
                return FfiStringResult {
                    json: ptr::null_mut(),
                    error: into_c_string("Missing payroll JSON".to_string()),
                }
            }
            Err(e) => {
                return FfiStringResult {
                    json: ptr::null_mut(),
                    error: into_c_string(e),
                }
            }
        };

        match calculate_payroll_from_json(input_str) {
            Ok(json) => FfiStringResult {
                json: into_c_string(json),
                error: ptr::null_mut(),
            },
            Err(e) => FfiStringResult {
                json: ptr::null_mut(),
                error: into_c_string(e),
            },
        }
    }

    /// # Safety
    /// Must only be called once with a `FfiByteResult` returned from `pdf_core_edit_bytes`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_free_byte_result(res: FfiByteResult) {
        if !res.data.is_null() && res.cap > 0 {
            let _ = Vec::from_raw_parts(res.data, res.len, res.cap);
        }
        if !res.error.is_null() {
            let _ = CString::from_raw(res.error);
        }
    }

    /// # Safety
    /// Must only be called once with a `FfiStringResult` returned from `pdf_core_*`.
    #[no_mangle]
    pub unsafe extern "C" fn pdf_core_free_string_result(res: FfiStringResult) {
        if !res.json.is_null() {
            let _ = CString::from_raw(res.json);
        }
        if !res.error.is_null() {
            let _ = CString::from_raw(res.error);
        }
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        use std::ffi::{CStr, CString};

        #[test]
        fn ffi_payroll_and_memory_roundtrip() {
            let payload = CString::new(
                r#"{"earnings":{"basicSalary":15000000},"deductionsConfig":{"jkkRiskLevel":"LOW","includeBpjsKesehatan":true,"includeBpjsKetenagakerjaan":true,"customDeductions":[]},"ptkpStatus":"K/1"}"#,
            )
            .unwrap();

            unsafe {
                let res = pdf_core_calculate_payroll(payload.as_ptr());
                assert!(res.error.is_null());
                assert!(!res.json.is_null());
                let json_str = CStr::from_ptr(res.json).to_str().unwrap();
                assert!(json_str.contains(r#""grossSalary":15000000"#));
                assert!(json_str.contains(r#""pph21":675000"#));
                pdf_core_free_string_result(res);
            }
        }
    }
}
