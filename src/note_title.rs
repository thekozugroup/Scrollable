use pulldown_cmark::{Event, Options, Parser, Tag, TagEnd};
use unicode_segmentation::UnicodeSegmentation;

pub(super) fn from_markdown(body: &str) -> String {
    let mut start = 0;
    // Build 144 ends a title at a bare LF but keeps CRLF and other line separators.
    for end in body
        .match_indices('\n')
        .map(|(offset, _)| offset)
        .filter(|&offset| !body[..offset].ends_with('\r'))
        .chain(std::iter::once(body.len()))
    {
        let block = body[start..end].trim();
        start = end.saturating_add(1);
        if block.is_empty() {
            continue;
        }
        if block.starts_with("```") || block.starts_with("~~~") {
            break;
        }
        let separator = |character| matches!(character, '\r' | '\n' | '\u{2028}' | '\u{2029}');
        let end = block.find(separator).unwrap_or(block.len());
        let Some(mut text) = visible_text(&block[..end]) else {
            continue;
        };
        let mut rest = &block[end..];
        while !rest.is_empty() {
            let separators = rest.trim_start_matches(separator);
            text.push_str(&rest[..rest.len() - separators.len()]);
            let end = separators.find(separator).unwrap_or(separators.len());
            if end > 0 {
                let inline = format!("x {}", &separators[..end]);
                if let Some(value) = visible_text(&inline) {
                    text.push_str(value.strip_prefix("x ").unwrap_or_default());
                }
            }
            rest = &separators[end..];
        }
        if text.chars().all(|character| {
            matches!(character, '*' | '_' | '~' | '=') || character.is_whitespace()
        }) {
            break;
        }
        return match text.grapheme_indices(true).nth(80) {
            Some((offset, _)) => format!("{}…", &text[..offset]),
            None => text,
        };
    }
    String::new()
}

fn visible_text(line: &str) -> Option<String> {
    let line = line.trim_start_matches('#').trim_start();
    let line = ["[ ]", "[x]", "[X]"]
        .iter()
        .find_map(|mark| line.strip_prefix(mark))
        .map_or(line, str::trim_start);
    let options = Options::ENABLE_STRIKETHROUGH | Options::ENABLE_TASKLISTS;
    let mut text = String::new();
    let mut images = 0;
    let mut in_image = false;
    let mut other_text = false;
    for (event, range) in Parser::new_ext(line, options).into_offset_iter() {
        match event {
            Event::Text(value) => {
                let source = &line[range];
                text.push_str(if source.starts_with('&') && source.ends_with(';') {
                    source
                } else {
                    &value
                });
                other_text |= !in_image && !value.trim().is_empty();
            }
            Event::Code(value) => {
                text.push_str(&value);
                other_text |= !in_image;
            }
            Event::Start(Tag::Image { .. }) => {
                images += 1;
                in_image = true;
            }
            Event::End(TagEnd::Image) => in_image = false,
            _ => {}
        }
    }
    (images != 1 || other_text).then(|| text.split_whitespace().collect::<Vec<_>>().join(" "))
}
