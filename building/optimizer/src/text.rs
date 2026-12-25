use quick_xml::events::{BytesStart, Event};
use quick_xml::{Reader, Writer};

pub fn strip_bom(data: &[u8]) -> &[u8] {
    data.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(data)
}

pub fn optimize_json(data: &[u8]) -> Option<Vec<u8>> {
    let value: serde_json::Value = serde_json::from_slice(strip_bom(data)).ok()?;
    let minified = serde_json::to_vec(&value).ok()?;
    let check: serde_json::Value = serde_json::from_slice(&minified).ok()?;
    if check != value {
        return None;
    }
    Some(minified)
}

fn normalized_start(start: &BytesStart) -> Option<BytesStart<'static>> {
    let name = start.name().0.to_string();
    let mut element = BytesStart::new(name);
    for attribute in start.attributes() {
        let attribute = attribute.ok()?;
        element.push_attribute(quick_xml::events::attributes::Attribute {
            key: attribute.key,
            value: attribute.value.into_owned().into(),
        });
    }
    Some(element.into_owned())
}

fn parses(data: &[u8]) -> bool {
    let mut reader = Reader::from_reader(data);
    let mut depth: i64 = 0;
    let mut buffer = Vec::new();
    loop {
        match reader.read_event_into(&mut buffer) {
            Ok(Event::Eof) => return depth == 0,
            Ok(Event::Start(_)) => depth += 1,
            Ok(Event::End(_)) => {
                depth -= 1;
                if depth < 0 {
                    return false;
                }
            }
            Ok(_) => {}
            Err(_) => return false,
        }
        buffer.clear();
    }
}

pub fn optimize_xml(data: &[u8]) -> Option<Vec<u8>> {
    let data = strip_bom(data);
    if !parses(data) {
        return None;
    }
    let mut reader = Reader::from_reader(data);
    let mut writer = Writer::new(Vec::with_capacity(data.len()));
    let mut buffer = Vec::new();
    loop {
        let event = reader.read_event_into(&mut buffer).ok()?;
        match event {
            Event::Eof => break,
            Event::Comment(_) => {}
            Event::Text(text) => {
                if text.contains('\n') && text.chars().all(char::is_whitespace) {
                    buffer.clear();
                    continue;
                }
                writer.write_event(Event::Text(text)).ok()?;
            }
            Event::Start(start) => writer.write_event(Event::Start(normalized_start(&start)?)).ok()?,
            Event::Empty(start) => writer.write_event(Event::Empty(normalized_start(&start)?)).ok()?,
            other => writer.write_event(other).ok()?,
        }
        buffer.clear();
    }
    let result = writer.into_inner();
    if !parses(&result) {
        return None;
    }
    Some(result)
}
