use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PtkpStatus {
    #[serde(rename = "TK/0")]
    Tk0,
    #[serde(rename = "TK/1")]
    Tk1,
    #[serde(rename = "TK/2")]
    Tk2,
    #[serde(rename = "TK/3")]
    Tk3,
    #[serde(rename = "K/0")]
    K0,
    #[serde(rename = "K/1")]
    K1,
    #[serde(rename = "K/2")]
    K2,
    #[serde(rename = "K/3")]
    K3,
    #[serde(rename = "K/I/0")]
    KI0,
    #[serde(rename = "K/I/1")]
    KI1,
    #[serde(rename = "K/I/2")]
    KI2,
    #[serde(rename = "K/I/3")]
    KI3,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum TerCategory {
    A,
    B,
    C,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum JkkRiskLevel {
    VeryLow,
    Low,
    Medium,
    High,
    VeryHigh,
}

impl Default for JkkRiskLevel {
    fn default() -> Self {
        Self::Low
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CustomAmountItem {
    pub name: String,
    pub amount: i64,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Earnings {
    pub basic_salary: i64,
    #[serde(default)]
    pub position_allowance: i64,
    #[serde(default)]
    pub transport_allowance: i64,
    #[serde(default)]
    pub meal_allowance: i64,
    #[serde(default)]
    pub housing_allowance: i64,
    #[serde(default)]
    pub communication_allowance: i64,
    #[serde(default)]
    pub overtime: i64,
    #[serde(default)]
    pub bonus: i64,
    #[serde(default)]
    pub thr: i64,
    #[serde(default)]
    pub other_earnings: Vec<CustomAmountItem>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DeductionsConfig {
    #[serde(default)]
    pub jkk_risk_level: JkkRiskLevel,
    #[serde(default = "default_true")]
    pub include_bpjs_kesehatan: bool,
    #[serde(default = "default_true")]
    pub include_bpjs_ketenagakerjaan: bool,
    #[serde(default)]
    pub custom_deductions: Vec<CustomAmountItem>,
}

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CalculatedDeductions {
    pub pph21: i64,
    pub bpjs_kesehatan_employee: i64,
    pub bpjs_kesehatan_employer: i64,
    pub bpjs_jkk_employer: i64,
    pub bpjs_jkm_employer: i64,
    pub bpjs_jht_employee: i64,
    pub bpjs_jht_employer: i64,
    pub bpjs_jp_employee: i64,
    pub bpjs_jp_employer: i64,
    pub custom_deductions: Vec<CustomAmountItem>,
    pub total_employee_deductions: i64,
    pub total_employer_contributions: i64,
}

pub const BPJS_KESEHATAN_MAX_SALARY_BASE: i64 = 12_000_000;
pub const BPJS_JP_MAX_SALARY_BASE: i64 = 10_547_400;

const TER_RATES_A: &[(i64, f64)] = &[
    (5_400_000, 0.0),
    (5_650_000, 0.0025),
    (5_950_000, 0.005),
    (6_300_000, 0.0075),
    (6_750_000, 0.01),
    (7_500_000, 0.0125),
    (8_550_000, 0.015),
    (9_650_000, 0.0175),
    (10_050_000, 0.02),
    (10_350_000, 0.0225),
    (10_700_000, 0.025),
    (11_050_000, 0.03),
    (11_600_000, 0.035),
    (12_500_000, 0.04),
    (13_750_000, 0.045),
    (15_100_000, 0.05),
    (16_950_000, 0.055),
    (19_750_000, 0.06),
    (24_150_000, 0.07),
    (26_450_000, 0.075),
    (28_000_000, 0.08),
    (30_050_000, 0.085),
    (32_400_000, 0.09),
    (35_400_000, 0.095),
    (39_100_000, 0.10),
    (43_850_000, 0.11),
    (47_800_000, 0.12),
    (51_400_000, 0.13),
    (56_300_000, 0.14),
    (62_200_000, 0.15),
    (68_600_000, 0.16),
    (77_500_000, 0.17),
    (89_000_000, 0.18),
    (103_000_000, 0.19),
    (125_000_000, 0.20),
    (157_000_000, 0.21),
    (206_000_000, 0.22),
    (337_000_000, 0.23),
    (454_000_000, 0.24),
    (550_000_000, 0.25),
    (695_000_000, 0.26),
    (910_000_000, 0.27),
    (1_400_000_000, 0.28),
];

const TER_RATES_B: &[(i64, f64)] = &[
    (6_200_000, 0.0),
    (6_500_000, 0.0025),
    (6_850_000, 0.005),
    (7_300_000, 0.0075),
    (9_200_000, 0.01),
    (10_750_000, 0.015),
    (11_250_000, 0.02),
    (11_600_000, 0.025),
    (12_600_000, 0.03),
    (13_600_000, 0.035),
    (14_950_000, 0.04),
    (16_400_000, 0.045),
    (18_450_000, 0.05),
    (21_850_000, 0.055),
    (26_000_000, 0.06),
    (27_700_000, 0.07),
    (29_350_000, 0.075),
    (31_450_000, 0.08),
    (33_950_000, 0.085),
    (37_100_000, 0.09),
    (41_100_000, 0.095),
    (45_800_000, 0.10),
    (49_500_000, 0.11),
    (53_800_000, 0.12),
    (58_500_000, 0.13),
    (64_000_000, 0.14),
    (71_000_000, 0.15),
    (80_000_000, 0.16),
    (93_000_000, 0.17),
    (109_000_000, 0.18),
    (129_000_000, 0.19),
    (163_000_000, 0.20),
    (211_000_000, 0.21),
    (374_000_000, 0.22),
    (459_000_000, 0.23),
    (555_000_000, 0.24),
    (704_000_000, 0.25),
    (957_000_000, 0.26),
    (1_405_000_000, 0.27),
];

const TER_RATES_C: &[(i64, f64)] = &[
    (6_600_000, 0.0),
    (6_950_000, 0.0025),
    (7_350_000, 0.005),
    (7_800_000, 0.0075),
    (8_850_000, 0.01),
    (9_800_000, 0.0125),
    (10_950_000, 0.015),
    (11_200_000, 0.0175),
    (12_050_000, 0.02),
    (12_950_000, 0.025),
    (14_150_000, 0.03),
    (15_550_000, 0.035),
    (17_050_000, 0.04),
    (19_500_000, 0.045),
    (22_700_000, 0.05),
    (26_600_000, 0.055),
    (28_100_000, 0.06),
    (30_100_000, 0.07),
    (32_600_000, 0.08),
    (35_400_000, 0.085),
    (38_900_000, 0.09),
    (43_000_000, 0.095),
    (47_400_000, 0.10),
    (51_200_000, 0.11),
    (55_800_000, 0.12),
    (60_400_000, 0.13),
    (66_700_000, 0.14),
    (74_500_000, 0.15),
    (83_200_000, 0.16),
    (95_600_000, 0.17),
    (110_000_000, 0.18),
    (134_000_000, 0.19),
    (169_000_000, 0.20),
    (221_000_000, 0.21),
    (390_000_000, 0.22),
    (463_000_000, 0.23),
    (561_000_000, 0.24),
    (709_000_000, 0.25),
    (965_000_000, 0.26),
    (1_419_000_000, 0.27),
];

/// Match JavaScript `Math.round(x)` semantics for non-negative currency amounts (`floor(x + 0.5)`).
#[inline]
fn js_round(val: f64) -> i64 {
    (val + 0.5).floor() as i64
}

pub fn get_ter_category(status: PtkpStatus) -> TerCategory {
    match status {
        PtkpStatus::Tk0 | PtkpStatus::Tk1 | PtkpStatus::K0 | PtkpStatus::KI0 => TerCategory::A,
        PtkpStatus::Tk2
        | PtkpStatus::Tk3
        | PtkpStatus::K1
        | PtkpStatus::K2
        | PtkpStatus::KI1
        | PtkpStatus::KI2 => TerCategory::B,
        PtkpStatus::K3 | PtkpStatus::KI3 => TerCategory::C,
    }
}

pub fn calculate_gross_salary(earnings: &Earnings) -> i64 {
    let other_sum: i64 = earnings.other_earnings.iter().map(|e| e.amount).sum();
    earnings.basic_salary
        + earnings.position_allowance
        + earnings.transport_allowance
        + earnings.meal_allowance
        + earnings.housing_allowance
        + earnings.communication_allowance
        + earnings.overtime
        + earnings.bonus
        + earnings.thr
        + other_sum
}

pub fn calculate_pph21_ter(gross_salary: i64, ptkp_status: PtkpStatus) -> i64 {
    let brackets = match get_ter_category(ptkp_status) {
        TerCategory::A => TER_RATES_A,
        TerCategory::B => TER_RATES_B,
        TerCategory::C => TER_RATES_C,
    };

    for &(max_income, rate) in brackets {
        if gross_salary <= max_income {
            return js_round(gross_salary as f64 * rate);
        }
    }

    js_round(gross_salary as f64 * 0.34)
}

pub fn calculate_bpjs_kesehatan(gross_salary: i64) -> (i64, i64) {
    let base = gross_salary.min(BPJS_KESEHATAN_MAX_SALARY_BASE);
    (js_round(base as f64 * 0.01), js_round(base as f64 * 0.04))
}

pub fn calculate_bpjs_jkk(gross_salary: i64, risk: JkkRiskLevel) -> i64 {
    let rate = match risk {
        JkkRiskLevel::VeryLow => 0.0024,
        JkkRiskLevel::Low => 0.0054,
        JkkRiskLevel::Medium => 0.0089,
        JkkRiskLevel::High => 0.0127,
        JkkRiskLevel::VeryHigh => 0.0174,
    };
    js_round(gross_salary as f64 * rate)
}

pub fn calculate_bpjs_jkm(gross_salary: i64) -> i64 {
    js_round(gross_salary as f64 * 0.003)
}

pub fn calculate_bpjs_jht(gross_salary: i64) -> (i64, i64) {
    (
        js_round(gross_salary as f64 * 0.02),
        js_round(gross_salary as f64 * 0.037),
    )
}

pub fn calculate_bpjs_jp(gross_salary: i64) -> (i64, i64) {
    let base = gross_salary.min(BPJS_JP_MAX_SALARY_BASE);
    (js_round(base as f64 * 0.01), js_round(base as f64 * 0.02))
}

pub fn calculate_all_deductions(
    earnings: &Earnings,
    config: &DeductionsConfig,
    ptkp_status: PtkpStatus,
) -> CalculatedDeductions {
    let gross_salary = calculate_gross_salary(earnings);
    let pph21 = calculate_pph21_ter(gross_salary, ptkp_status);

    let (bpjs_kes_emp, bpjs_kes_er) = if config.include_bpjs_kesehatan {
        calculate_bpjs_kesehatan(gross_salary)
    } else {
        (0, 0)
    };

    let (bpjs_jkk_er, bpjs_jkm_er, (bpjs_jht_emp, bpjs_jht_er), (bpjs_jp_emp, bpjs_jp_er)) =
        if config.include_bpjs_ketenagakerjaan {
            (
                calculate_bpjs_jkk(gross_salary, config.jkk_risk_level),
                calculate_bpjs_jkm(gross_salary),
                calculate_bpjs_jht(gross_salary),
                calculate_bpjs_jp(gross_salary),
            )
        } else {
            (0, 0, (0, 0), (0, 0))
        };

    let custom_total: i64 = config.custom_deductions.iter().map(|d| d.amount).sum();

    let total_employee_deductions =
        pph21 + bpjs_kes_emp + bpjs_jht_emp + bpjs_jp_emp + custom_total;
    let total_employer_contributions =
        bpjs_kes_er + bpjs_jkk_er + bpjs_jkm_er + bpjs_jht_er + bpjs_jp_er;

    CalculatedDeductions {
        pph21,
        bpjs_kesehatan_employee: bpjs_kes_emp,
        bpjs_kesehatan_employer: bpjs_kes_er,
        bpjs_jkk_employer: bpjs_jkk_er,
        bpjs_jkm_employer: bpjs_jkm_er,
        bpjs_jht_employee: bpjs_jht_emp,
        bpjs_jht_employer: bpjs_jht_er,
        bpjs_jp_employee: bpjs_jp_emp,
        bpjs_jp_employer: bpjs_jp_er,
        custom_deductions: config.custom_deductions.clone(),
        total_employee_deductions,
        total_employer_contributions,
    }
}

pub fn calculate_net_salary(gross_salary: i64, deductions: &CalculatedDeductions) -> i64 {
    gross_salary - deductions.total_employee_deductions
}

#[cfg(test)]
mod tests {
    use super::*;

    fn basic_earnings(basic_salary: i64) -> Earnings {
        Earnings {
            basic_salary,
            ..Default::default()
        }
    }

    fn default_config() -> DeductionsConfig {
        DeductionsConfig {
            jkk_risk_level: JkkRiskLevel::Low,
            include_bpjs_kesehatan: true,
            include_bpjs_ketenagakerjaan: true,
            custom_deductions: vec![],
        }
    }

    #[test]
    fn matches_typescript_payroll_test_suite() {
        assert_eq!(get_ter_category(PtkpStatus::Tk0), TerCategory::A);
        assert_eq!(get_ter_category(PtkpStatus::K1), TerCategory::B);
        assert_eq!(get_ter_category(PtkpStatus::K3), TerCategory::C);
        assert_eq!(get_ter_category(PtkpStatus::KI0), TerCategory::A);

        assert_eq!(calculate_pph21_ter(5_000_000, PtkpStatus::Tk0), 0);
        assert_eq!(calculate_pph21_ter(6_000_000, PtkpStatus::Tk0), 45_000);
        assert_eq!(calculate_pph21_ter(15_000_000, PtkpStatus::K1), 675_000);
        assert_eq!(calculate_pph21_ter(10_000_000, PtkpStatus::K3), 150_000);
        assert_eq!(calculate_pph21_ter(50_000_000, PtkpStatus::Tk0), 6_500_000);

        let res = calculate_all_deductions(&basic_earnings(15_000_000), &default_config(), PtkpStatus::K1);
        assert_eq!(res.pph21, 675_000);
        assert_eq!(res.bpjs_kesehatan_employee, 120_000);
        assert_eq!(res.bpjs_kesehatan_employer, 480_000);
        assert_eq!(res.bpjs_jht_employee, 300_000);
        assert_eq!(res.bpjs_jht_employer, 555_000);
        assert_eq!(res.bpjs_jkk_employer, 81_000);
        assert_eq!(res.bpjs_jkm_employer, 45_000);
        assert_eq!(res.bpjs_jp_employee, 105_474);
        assert_eq!(res.bpjs_jp_employer, 210_948);

        let net = calculate_net_salary(15_000_000, &res);
        assert_eq!(net, 15_000_000 - res.total_employee_deductions);
    }
}
