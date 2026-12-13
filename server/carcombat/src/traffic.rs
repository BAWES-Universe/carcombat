//! Cheap input bounds before identifier lookups, error formatting and public row writes.
//! The server still has to decode requests. This cannot limit transport or subscription costs.

/// Far longer than the longest generated pickup, map object, upgrade or loadout key.
/// Unknown short keys are handled by the normal catalog checks.
pub fn check_key(key: &str) -> Result<(), String> {
    if key.len() > 128 {
        return Err("identifier too long".into());
    }
    Ok(())
}

/// Preserve Arabic shaping (including ZWNJ and ZWJ), accents and emoji. Don't let a
/// display name change the direction or line layout of the surrounding scoreboard.
pub fn clean_name(name: &str) -> Result<String, String> {
    if name.len() > 256 {
        return Err("name too long".into());
    }
    let clean: String = name
        .chars()
        .filter(|c| {
            !c.is_control()
                && !matches!(c, '\u{061c}' | '\u{200b}' | '\u{200e}'..='\u{200f}'
                    | '\u{2028}'..='\u{202e}' | '\u{2060}'..='\u{206f}' | '\u{feff}')
        })
        .collect();
    let clipped: String = clean.trim().chars().take(20).collect();
    let clipped = clipped.trim_end();
    if clipped.chars().all(|c| {
        c.is_whitespace() || matches!(c, '\u{200c}' | '\u{200d}' | '\u{fe00}'..='\u{fe0f}')
    }) {
        return Err("name cannot be empty".into());
    }
    Ok(clipped.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preserve_local_names_and_shape_text() {
        assert_eq!(clean_name("  مشاري 🇰🇼  ").unwrap(), "مشاري 🇰🇼");
        assert_eq!(clean_name("ن\u{200c}وْر").unwrap(), "ن\u{200c}وْر");
        assert_eq!(clean_name("🧑‍🚀").unwrap(), "🧑‍🚀");
        assert_eq!(clean_name(&"ك".repeat(21)).unwrap(), "ك".repeat(20));
    }

    #[test]
    fn keep_public_labels_on_one_line_and_remove_overrides() {
        assert_eq!(clean_name("\u{202e}Crew\u{2069}\u{2028}\r\n965").unwrap(), "Crew965");
        assert!(clean_name("\u{200b} \u{200d}\u{feff}\t").is_err());
    }

    #[test]
    fn bound_inputs_before_echo_or_query() {
        assert!(clean_name(&"a".repeat(257)).is_err());
        assert!(check_key(&"a".repeat(128)).is_ok());
        assert!(check_key(&"a".repeat(129)).is_err());
    }
}
