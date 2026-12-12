//! Pure-Rust helpers for ranked ladders, rolling 7/30/365-day leaderboard windows,
//! HTTP base URL derivation from WebSocket server URLs, UUID validation, and
//! human-friendly TR/EN restriction error localization.
//!
//! Never exposes or references Shadow Queue status or trust scores anywhere.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::core_logic::parse_godot_json;

/// Metadata describing one of the 4 official competitive ranked ladders.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct RankedLadderMeta {
    /// Stable API ladder key (`classic_solo`, `classic_partnership`, `okey101_solo`, `okey101_partnership`).
    pub key: &'static str,
    /// Variant slug (`"classic"` or `"okey101"`).
    pub variant_id: &'static str,
    /// Play mode (`"solo"` or `"partnership"`).
    pub play_mode: &'static str,
    /// Whether Pre-Made Duo partner queue is supported on this ladder.
    pub allows_duo: bool,
    /// Turkish display label.
    pub label_tr: &'static str,
    /// English display label.
    pub label_en: &'static str,
}

/// All 4 competitive ranked ladders in canonical display order.
pub const RANKED_LADDERS: [RankedLadderMeta; 4] = [
    RankedLadderMeta {
        key: "classic_solo",
        variant_id: "classic",
        play_mode: "solo",
        allows_duo: false,
        label_tr: "Klasik Tekli",
        label_en: "Classic Solo",
    },
    RankedLadderMeta {
        key: "classic_partnership",
        variant_id: "classic",
        play_mode: "partnership",
        allows_duo: true,
        label_tr: "Klasik 2v2 Ortili",
        label_en: "Classic 2v2 Partnership",
    },
    RankedLadderMeta {
        key: "okey101_solo",
        variant_id: "okey101",
        play_mode: "solo",
        allows_duo: false,
        label_tr: "101 Tekli",
        label_en: "101 Solo",
    },
    RankedLadderMeta {
        key: "okey101_partnership",
        variant_id: "okey101",
        play_mode: "partnership",
        allows_duo: true,
        label_tr: "101 2v2 Ortili",
        label_en: "101 2v2 Partnership",
    },
];

/// Metadata describing one of the 3 rolling leaderboard windows (`7d`, `30d`, `365d`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct LeaderboardWindowMeta {
    /// Stable API window key (`"7d"`, `"30d"`, `"365d"`).
    pub key: &'static str,
    /// Rolling window duration in days.
    pub days: u32,
    /// Minimum completed ranked matches required within the window (`3`, `10`, or `30`).
    pub min_matches: u32,
    /// Turkish display label.
    pub label_tr: &'static str,
    /// English display label.
    pub label_en: &'static str,
}

/// All 3 rolling leaderboard windows matching `libreokey/server`.
pub const LEADERBOARD_WINDOWS: [LeaderboardWindowMeta; 3] = [
    LeaderboardWindowMeta {
        key: "7d",
        days: 7,
        min_matches: 3,
        label_tr: "Son 7 Gün",
        label_en: "Last 7 Days",
    },
    LeaderboardWindowMeta {
        key: "30d",
        days: 30,
        min_matches: 10,
        label_tr: "Son 30 Gün",
        label_en: "Last 30 Days",
    },
    LeaderboardWindowMeta {
        key: "365d",
        days: 365,
        min_matches: 30,
        label_tr: "Son 365 Gün",
        label_en: "Last 365 Days",
    },
];

/// Looks up a [`RankedLadderMeta`] by canonical key.
pub fn find_ranked_ladder(raw: &str) -> Option<&'static RankedLadderMeta> {
    let normalized = raw.trim().to_ascii_lowercase();
    RANKED_LADDERS
        .iter()
        .find(|ladder| ladder.key == normalized)
}

/// Looks up a [`LeaderboardWindowMeta`] by canonical key (`"7d"`, `"30d"`, `"365d"`).
pub fn find_leaderboard_window(raw: &str) -> Option<&'static LeaderboardWindowMeta> {
    let normalized = raw.trim().to_ascii_lowercase();
    LEADERBOARD_WINDOWS
        .iter()
        .find(|window| window.key == normalized)
}

/// Serialized catalog returned by [`list_ranked_metadata_json`].
#[derive(Debug, Serialize)]
struct RankedMetadataResponse {
    ok: bool,
    ladders: &'static [RankedLadderMeta],
    windows: &'static [LeaderboardWindowMeta],
}

/// Returns JSON describing all 4 ranked ladders and 3 rolling leaderboard windows.
pub fn list_ranked_metadata_json() -> String {
    serde_json::to_string(&RankedMetadataResponse {
        ok: true,
        ladders: &RANKED_LADDERS,
        windows: &LEADERBOARD_WINDOWS,
    })
    .expect("ranked metadata serializes")
}

/// Validates a canonical hyphenated UUID (`8-4-4-4-12` hex characters) for optional duo partner input.
pub fn is_valid_uuid(raw: &str) -> bool {
    let s = raw.trim();
    if s.len() != 36 {
        return false;
    }
    let bytes = s.as_bytes();
    for (idx, &ch) in bytes.iter().enumerate() {
        if matches!(idx, 8 | 13 | 18 | 23) {
            if ch != b'-' {
                return false;
            }
        } else if !ch.is_ascii_hexdigit() {
            return false;
        }
    }
    true
}

/// Derives the HTTP(S) REST API base URL from a configured WebSocket server URL.
///
/// Examples:
/// - `ws://127.0.0.1:8080/ws` -> `http://127.0.0.1:8080`
/// - `wss://play.libreokey.org/ws` -> `https://play.libreokey.org`
/// - `wss://example.com/okey/ws` -> `https://example.com/okey`
/// - `https://play.libreokey.org/` -> `https://play.libreokey.org`
pub fn derive_http_base_url(ws_url: &str) -> Result<String, String> {
    let trimmed = ws_url.trim();
    if trimmed.is_empty() {
        return Err("server URL is empty".to_owned());
    }

    // Strip query string and fragment if present.
    let without_fragment = trimmed.split('#').next().unwrap_or(trimmed);
    let without_query = without_fragment
        .split('?')
        .next()
        .unwrap_or(without_fragment);

    let (http_scheme, rest) = if let Some(r) = without_query.strip_prefix("wss://") {
        ("https://", r)
    } else if let Some(r) = without_query.strip_prefix("ws://") {
        ("http://", r)
    } else if let Some(r) = without_query.strip_prefix("https://") {
        ("https://", r)
    } else if let Some(r) = without_query.strip_prefix("http://") {
        ("http://", r)
    } else {
        return Err(format!("unsupported server URL scheme in '{trimmed}'"));
    };

    let rest = rest.trim_end_matches('/');
    if rest.is_empty() {
        return Err("server URL is missing host".to_owned());
    }

    let (authority, path) = match rest.find('/') {
        Some(slash_idx) => (&rest[..slash_idx], &rest[slash_idx..]),
        None => (rest, ""),
    };
    if authority.is_empty() {
        return Err("server URL is missing host".to_owned());
    }

    let clean_path = if path == "/ws" {
        ""
    } else if let Some(prefix) = path.strip_suffix("/ws") {
        prefix.trim_end_matches('/')
    } else {
        path.trim_end_matches('/')
    };

    Ok(format!("{http_scheme}{authority}{clean_path}"))
}

/// Bridge helper returning the derived HTTP base URL or empty string if invalid.
pub fn derive_http_base_url_or_empty(ws_url: &str) -> String {
    derive_http_base_url(ws_url).unwrap_or_default()
}

/// Unified input structure accepting either `RankedApiErrorBody` (HTTP REST) or
/// `ProtocolErrorPayload` (WebSocket).
#[derive(Debug, Default, Deserialize)]
struct OnlineErrorInput {
    #[serde(default)]
    code: Option<String>,
    #[serde(default)]
    error: Option<String>,
    #[serde(default)]
    message: Option<String>,
    #[serde(default)]
    i18n_key: Option<String>,
    #[serde(default)]
    fallback_tr: Option<String>,
    #[serde(default)]
    fallback_en: Option<String>,
    #[serde(default)]
    details: BTreeMap<String, String>,
}

/// Response returned by [`format_online_error_json`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FormattedOnlineErrorResponse {
    /// Always `true` when formatting completed (even for unknown codes via safe fallback).
    pub ok: bool,
    /// Normalized snake_case error code if present.
    pub code: String,
    /// Resolved `i18n_key` if present.
    pub i18n_key: String,
    /// Human-friendly localized message in the requested locale (`"tr"` or `"en"`).
    pub message: String,
}

/// Formats a serialized `RankedApiErrorBody` or `ProtocolErrorPayload` into a localized
/// TR or EN human-friendly message with parameter interpolation for training match counts.
///
/// Explicitly handles all ranked, network, device, training-tier, and duo matchmaking error codes
/// without ever surfacing or inferring Shadow Queue or trust score concepts.
pub fn format_online_error_json(error_json: &str, locale: &str) -> String {
    let is_en = locale.trim().to_ascii_lowercase().starts_with("en");
    let parsed: OnlineErrorInput = parse_godot_json(error_json).unwrap_or_default();

    let raw_code = parsed
        .code
        .as_deref()
        .or(parsed.error.as_deref())
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let raw_key = parsed
        .i18n_key
        .as_deref()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();

    let localized = resolve_known_error_message(&raw_code, &raw_key, &parsed.details, is_en);

    let message = localized
        .or_else(|| {
            let preferred = if is_en {
                parsed.fallback_en.as_deref()
            } else {
                parsed.fallback_tr.as_deref()
            };
            preferred
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .or_else(|| {
            let alt = if is_en {
                parsed.fallback_tr.as_deref()
            } else {
                parsed.fallback_en.as_deref()
            };
            alt.map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .or_else(|| {
            parsed
                .message
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| {
            if is_en {
                "An unexpected server error occurred. Please try again.".to_owned()
            } else {
                "Sunucuda beklenmeyen bir hata oluştu. Lütfen tekrar deneyin.".to_owned()
            }
        });

    serde_json::to_string(&FormattedOnlineErrorResponse {
        ok: true,
        code: raw_code,
        i18n_key: raw_key,
        message,
    })
    .expect("formatted online error serializes")
}

fn resolve_known_error_message(
    code: &str,
    i18n_key: &str,
    details: &BTreeMap<String, String>,
    is_en: bool,
) -> Option<String> {
    let matches_key = |expected_code: &str, expected_key: &str| {
        code == expected_code || (!expected_key.is_empty() && i18n_key == expected_key)
    };

    if matches_key(
        "same_network_ranked_restricted",
        "error.ranked.same_network_restricted",
    ) {
        return Some(if is_en {
            "Players on the same network cannot play together at ranked tables. To play on the same Wi-Fi, create a private Friend Table (OKY-XXXX).".to_owned()
        } else {
            "Aynı ağdaki oyuncular sıralamalı masalarda birlikte oynayamaz. Aynı Wi-Fi üzerinden birlikte oynamak için Arkadaş Masası (OKY-XXXX) kurabilirsiniz.".to_owned()
        });
    }

    if matches_key(
        "same_device_ranked_restricted",
        "error.ranked.same_device_restricted",
    ) {
        return Some(if is_en {
            "Accounts on the same device cannot play together at ranked tables. Use a private Friend Table (OKY-XXXX) or Hotseat mode instead.".to_owned()
        } else {
            "Aynı cihazdaki hesaplar sıralamalı masalarda birlikte oynayamaz. Bunun yerine Arkadaş Masası (OKY-XXXX) veya aynı cihazda Hotseat modunu kullanabilirsiniz.".to_owned()
        });
    }

    if matches_key(
        "training_matches_required",
        "error.ranked.training_matches_required",
    ) {
        let required = details
            .get("required_matches")
            .and_then(|v| v.parse::<u32>().ok())
            .unwrap_or(10);
        let remaining = details
            .get("remaining_matches")
            .and_then(|v| v.parse::<u32>().ok());
        let completed = details
            .get("completed_matches")
            .and_then(|v| v.parse::<u32>().ok());
        let is_partner = details
            .get("affected_player")
            .is_some_and(|v| v.eq_ignore_ascii_case("partner"));

        return Some(format_training_required_message(
            required, completed, remaining, is_partner, is_en,
        ));
    }

    if matches_key(
        "matchmaking_restricted",
        "error.ranked.matchmaking_restricted",
    ) {
        return Some(if is_en {
            "Your account is currently restricted from ranked matchmaking. You can still play casual public tables or Friend Tables.".to_owned()
        } else {
            "Hesabınız şu anda sıralamalı eşleştirme için kısıtlı. Açık dostluk masalarında veya Arkadaş Masalarında oynamaya devam edebilirsiniz.".to_owned()
        });
    }

    if matches_key("duo_not_allowed_on_solo_ladder", "") {
        return Some(if is_en {
            "Pre-made Duo queue is only available on 2v2 Partnership ladders.".to_owned()
        } else {
            "İkili (Duo) eşleştirme yalnızca 2v2 Ortili sıralamalı masalarda kullanılabilir."
                .to_owned()
        });
    }

    if matches_key("invalid_duo_partner", "") {
        return Some(if is_en {
            "You cannot select your own account as a Duo partner. Please enter a different player's Account ID.".to_owned()
        } else {
            "Kendi hesabınızı ikili (Duo) ortak olarak seçemezsiniz. Lütfen başka bir oyuncunun Hesap Kimliğini girin.".to_owned()
        });
    }

    if matches_key("partner_not_found", "") {
        return Some(if is_en {
            "The requested Duo partner account could not be found. Check the Account UUID and try again.".to_owned()
        } else {
            "Girilen ikili (Duo) ortak hesabı bulunamadı. Hesap UUID bilgisini kontrol edip tekrar deneyin.".to_owned()
        });
    }

    if matches_key("already_in_queue", "") {
        return Some(if is_en {
            "You are already waiting in a ranked queue.".to_owned()
        } else {
            "Zaten bir sıralamalı kuyrukta bekliyorsunuz.".to_owned()
        });
    }

    if matches_key("partner_already_in_queue", "") {
        return Some(if is_en {
            "Your selected Duo partner is already waiting in a ranked queue.".to_owned()
        } else {
            "Seçtiğiniz ikili ortak zaten bir sıralamalı kuyrukta bekliyor.".to_owned()
        });
    }

    if matches_key("already_in_table", "error.lobby.already_in_table") {
        return Some(if is_en {
            "You are already seated at an active table. Leave or finish that match first."
                .to_owned()
        } else {
            "Zaten aktif bir masada oturuyorsunuz. Önce o masadan ayrılın veya maçı tamamlayın."
                .to_owned()
        });
    }

    if matches_key("partner_already_in_table", "") {
        return Some(if is_en {
            "Your selected Duo partner is currently seated at another active table.".to_owned()
        } else {
            "Seçtiğiniz ikili ortak şu anda başka bir aktif masada oturuyor.".to_owned()
        });
    }

    if matches_key("unauthorized", "error.auth.unauthorized")
        || matches_key("session_expired", "error.auth.session_expired")
    {
        return Some(if is_en {
            "Your session has expired or is unauthorized. Please sign in again.".to_owned()
        } else {
            "Oturumunuzun süresi doldu veya yetkisiz. Lütfen yeniden giriş yapın.".to_owned()
        });
    }

    if matches_key("rate_limited", "error.protocol.rate_limited") {
        return Some(if is_en {
            "Too many requests. Please wait a moment and try again.".to_owned()
        } else {
            "Çok fazla istek gönderdiniz. Lütfen biraz bekleyip tekrar deneyin.".to_owned()
        });
    }

    None
}

fn format_training_required_message(
    required: u32,
    completed: Option<u32>,
    remaining: Option<u32>,
    is_partner: bool,
    is_en: bool,
) -> String {
    let eff_remaining = remaining.unwrap_or_else(|| {
        completed
            .map(|c| required.saturating_sub(c))
            .unwrap_or(required)
    });
    let eff_completed = completed.unwrap_or_else(|| required.saturating_sub(eff_remaining));

    if is_partner {
        if is_en {
            format!(
                "Your Duo partner must complete {required} clean training matches before joining ranked tables ({eff_completed}/{required} completed, {eff_remaining} remaining)."
            )
        } else {
            format!(
                "İkili ortağınız sıralamalı masalara katılmadan önce {required} temiz hazırlık maçı tamamlamalıdır ({eff_completed}/{required} tamamlandı, kalan: {eff_remaining})."
            )
        }
    } else if is_en {
        format!(
            "You must complete {required} clean training matches before joining ranked tables ({eff_completed}/{required} completed, {eff_remaining} remaining)."
        )
    } else {
        format!(
            "Sıralamalı masalara katılmak için {required} temiz hazırlık maçı tamamlamalısınız ({eff_completed}/{required} tamamlandı, kalan: {eff_remaining})."
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn derives_http_base_url_for_ws_wss_and_custom_paths() {
        assert_eq!(
            derive_http_base_url("ws://127.0.0.1:8080/ws").unwrap(),
            "http://127.0.0.1:8080"
        );
        assert_eq!(
            derive_http_base_url("wss://play.libreokey.org/ws").unwrap(),
            "https://play.libreokey.org"
        );
        assert_eq!(
            derive_http_base_url("wss://play.libreokey.org/ws/").unwrap(),
            "https://play.libreokey.org"
        );
        assert_eq!(
            derive_http_base_url("wss://example.org/okey/ws").unwrap(),
            "https://example.org/okey"
        );
        assert_eq!(
            derive_http_base_url("ws://localhost:9000/custom/api/ws?v=1").unwrap(),
            "http://localhost:9000/custom/api"
        );
        assert_eq!(
            derive_http_base_url("https://selfhosted.example.net:8443/").unwrap(),
            "https://selfhosted.example.net:8443"
        );
        assert!(derive_http_base_url("").is_err());
        assert!(derive_http_base_url("ftp://invalid.example").is_err());
    }

    #[test]
    fn ladder_and_window_metadata_matches_server_contract() {
        assert_eq!(RANKED_LADDERS.len(), 4);
        assert!(!find_ranked_ladder("classic_solo").unwrap().allows_duo);
        assert!(
            find_ranked_ladder("classic_partnership")
                .unwrap()
                .allows_duo
        );
        assert!(!find_ranked_ladder("okey101_solo").unwrap().allows_duo);
        assert!(
            find_ranked_ladder("okey101_partnership")
                .unwrap()
                .allows_duo
        );
        assert!(find_ranked_ladder("invalid_ladder").is_none());

        assert_eq!(find_leaderboard_window("7d").unwrap().min_matches, 3);
        assert_eq!(find_leaderboard_window("30d").unwrap().min_matches, 10);
        assert_eq!(find_leaderboard_window("365d").unwrap().min_matches, 30);
        assert!(find_leaderboard_window("90d").is_none());

        let meta_raw = list_ranked_metadata_json();
        let val: serde_json::Value = serde_json::from_str(&meta_raw).unwrap();
        assert_eq!(val["ok"], true);
        assert_eq!(val["ladders"].as_array().unwrap().len(), 4);
        assert_eq!(val["windows"].as_array().unwrap().len(), 3);
    }

    #[test]
    fn validates_canonical_uuids() {
        assert!(is_valid_uuid("550e8400-e29b-41d4-a716-446655440000"));
        assert!(is_valid_uuid("  550E8400-E29B-41D4-A716-446655440000 "));
        assert!(!is_valid_uuid("not-a-uuid"));
        assert!(!is_valid_uuid("550e8400e29b41d4a716446655440000"));
        assert!(!is_valid_uuid("550e8400-e29b-41d4-a716-44665544000g"));
    }

    #[test]
    fn formats_ranked_and_network_restriction_errors_in_tr_and_en() {
        let same_net = r#"{
            "error": "same_network_ranked_restricted",
            "i18n_key": "error.ranked.same_network_restricted",
            "fallback_tr": "Aynı ağdaki oyuncular sıralamalı masalarda birlikte oynayamaz",
            "fallback_en": "Players on the same network cannot play together at ranked tables"
        }"#;
        let tr_res: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(same_net, "tr")).unwrap();
        assert!(tr_res.message.contains("Aynı ağdaki oyuncular"));
        assert!(tr_res.message.contains("OKY-XXXX"));

        let en_res: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(same_net, "en")).unwrap();
        assert!(en_res.message.contains("same network"));
        assert!(en_res.message.contains("OKY-XXXX"));

        let training_err = r#"{
            "error": "training_matches_required",
            "i18n_key": "error.ranked.training_matches_required",
            "details": {
                "required_matches": "10",
                "completed_matches": "6",
                "remaining_matches": "4",
                "affected_player": "self"
            }
        }"#;
        let tr_train: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(training_err, "tr")).unwrap();
        assert!(tr_train.message.contains("6/10"));
        assert!(tr_train.message.contains("4"));

        let en_train: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(training_err, "en")).unwrap();
        assert!(en_train.message.contains("6/10"));
        assert!(en_train.message.contains("4 remaining"));

        let partner_training_err = r#"{
            "code": "training_matches_required",
            "i18n_key": "error.ranked.training_matches_required",
            "details": {
                "required_matches": "10",
                "completed_matches": "2",
                "remaining_matches": "8",
                "affected_player": "partner"
            }
        }"#;
        let en_partner: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(partner_training_err, "en")).unwrap();
        assert!(en_partner.message.contains("Duo partner"));
        assert!(en_partner.message.contains("2/10"));

        // Cover every required restriction / queue error code in both locales
        let codes = [
            "same_device_ranked_restricted",
            "matchmaking_restricted",
            "duo_not_allowed_on_solo_ladder",
            "invalid_duo_partner",
            "partner_not_found",
            "already_in_queue",
            "partner_already_in_queue",
            "already_in_table",
            "partner_already_in_table",
        ];
        for code in codes {
            let payload = format!(r#"{{"error": "{code}"}}"#);
            let tr_out: FormattedOnlineErrorResponse =
                serde_json::from_str(&format_online_error_json(&payload, "tr")).unwrap();
            let en_out: FormattedOnlineErrorResponse =
                serde_json::from_str(&format_online_error_json(&payload, "en")).unwrap();
            assert!(!tr_out.message.is_empty(), "TR empty for {code}");
            assert!(!en_out.message.is_empty(), "EN empty for {code}");
            assert_ne!(tr_out.message, en_out.message, "TR/EN identical for {code}");
            assert!(!tr_out.message.to_ascii_lowercase().contains("shadow"));
            assert!(!en_out.message.to_ascii_lowercase().contains("shadow"));
            assert!(!tr_out.message.to_ascii_lowercase().contains("trust"));
            assert!(!en_out.message.to_ascii_lowercase().contains("trust"));
        }

        // Unknown error falls back to server fallback_tr/fallback_en
        let unknown = r#"{
            "error": "custom_server_rule",
            "fallback_tr": "Özel sunucu kuralı.",
            "fallback_en": "Custom server rule."
        }"#;
        let fb_tr: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(unknown, "tr")).unwrap();
        let fb_en: FormattedOnlineErrorResponse =
            serde_json::from_str(&format_online_error_json(unknown, "en")).unwrap();
        assert_eq!(fb_tr.message, "Özel sunucu kuralı.");
        assert_eq!(fb_en.message, "Custom server rule.");
    }
}
