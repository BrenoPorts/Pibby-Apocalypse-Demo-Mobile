use crate::image::Rgba;
use anyhow::{anyhow, Result};
use quick_xml::events::attributes::Attribute;
use quick_xml::events::{BytesStart, Event};
use quick_xml::{Reader, Writer};
use std::collections::HashMap;

const MAXRECTS_LIMIT: usize = 220;
const WIDTH_FACTORS: &[f64] = &[0.6, 0.7, 0.8, 0.9, 1.0, 1.05, 1.1, 1.2, 1.35, 1.5];

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
struct Rect {
    x: u32,
    y: u32,
    width: u32,
    height: u32,
}

struct Placement {
    region: usize,
    left: u32,
    top: u32,
}

struct Packed {
    width: u32,
    height: u32,
    spots: Vec<(u32, u32)>,
}

pub struct Repacked {
    pub image: Rgba,
    pub xml: Vec<u8>,
}

fn decimal(start: &BytesStart, name: &str) -> Result<Option<f64>> {
    for attribute in start.attributes() {
        let attribute = attribute?;
        if attribute.key.as_ref() == name {
            return Ok(Some(attribute.value.as_ref().trim().parse()?));
        }
    }
    Ok(None)
}

fn number(start: &BytesStart, name: &str) -> Result<Option<i64>> {
    Ok(decimal(start, name)?.map(|value| value.trunc() as i64))
}

fn is_rotated(start: &BytesStart) -> bool {
    start.attributes().flatten().any(|a| a.key.as_ref() == "rotated" && a.value.as_ref() == "true")
}

fn read_rect(start: &BytesStart, image: &Rgba) -> Result<Rect> {
    if is_rotated(start) {
        return Err(anyhow!("rotated frame"));
    }
    let get = |name: &str| -> Result<f64> { decimal(start, name)?.ok_or_else(|| anyhow!("missing {name}")) };
    let (x, y, width, height) = (get("x")?, get("y")?, get("width")?, get("height")?);
    let (columns, rows) = (image.width as f64, image.height as f64);
    let (left, top) = (x.floor(), y.floor());
    let (right, bottom) = ((x + width).ceil().min(columns), (y + height).ceil().min(rows));
    if left < 0.0 || top < 0.0 || right <= left || bottom <= top {
        return Err(anyhow!("frame outside of the image"));
    }
    Ok(Rect { x: left as u32, y: top as u32, width: (right - left) as u32, height: (bottom - top) as u32 })
}

fn read_rects(xml: &[u8], image: &Rgba) -> Result<Vec<Rect>> {
    let mut reader = Reader::from_reader(xml);
    let mut buffer = Vec::new();
    let mut rects = Vec::new();
    loop {
        match reader.read_event_into(&mut buffer)? {
            Event::Eof => break,
            Event::Start(start) | Event::Empty(start) if start.name().as_ref() == "SubTexture" => rects.push(read_rect(&start, image)?),
            _ => {}
        }
        buffer.clear();
    }
    Ok(rects)
}

fn visible_bounds(image: &Rgba, rect: Rect) -> Rect {
    let alpha = |x: u32, y: u32| image.pixels[((y as usize * image.width as usize) + x as usize) * 4 + 3];
    let (mut left, mut right, mut top, mut bottom) = (rect.width, 0, rect.height, 0);
    for y in 0..rect.height {
        for x in 0..rect.width {
            if alpha(rect.x + x, rect.y + y) != 0 {
                left = left.min(x);
                right = right.max(x + 1);
                top = top.min(y);
                bottom = bottom.max(y + 1);
            }
        }
    }
    if right == 0 {
        return Rect { x: 0, y: 0, width: 1, height: 1 };
    }
    Rect { x: left, y: top, width: right - left, height: bottom - top }
}

fn copy_region(image: &Rgba, x: u32, y: u32, width: u32, height: u32) -> Vec<u8> {
    let mut pixels = Vec::with_capacity(width as usize * height as usize * 4);
    for row in 0..height {
        let start = ((y + row) as usize * image.width as usize + x as usize) * 4;
        pixels.extend_from_slice(&image.pixels[start..start + width as usize * 4]);
    }
    for pixel in pixels.chunks_exact_mut(4) {
        if pixel[3] == 0 {
            pixel.fill(0);
        }
    }
    pixels
}

fn skyline(sizes: &[(u32, u32)], order: &[usize], width: u32, limit: u32) -> Option<Vec<(u32, u32)>> {
    let mut nodes = vec![(0u32, 0u32, width)];
    let mut spots = vec![(0, 0); sizes.len()];
    for &index in order {
        let (w, h) = sizes[index];
        let mut best: Option<(u32, u32, usize)> = None;
        for start in 0..nodes.len() {
            let x = nodes[start].0;
            if x + w > width {
                break;
            }
            let mut y = 0;
            let mut covered = 0;
            let mut cursor = start;
            while covered < w {
                y = y.max(nodes[cursor].1);
                covered += nodes[cursor].2;
                cursor += 1;
            }
            if best.is_none_or(|(by, bx, _)| (y + h, x) < (by, bx)) {
                best = Some((y + h, x, start));
            }
        }
        let (bottom, x, start) = best?;
        if bottom > limit {
            return None;
        }
        spots[index] = (x, bottom - h);
        nodes.insert(start, (x, bottom, w));
        let end = x + w;
        let cursor = start + 1;
        while cursor < nodes.len() && nodes[cursor].0 < end {
            let overlap = end - nodes[cursor].0;
            if overlap >= nodes[cursor].2 {
                nodes.remove(cursor);
            } else {
                nodes[cursor].0 += overlap;
                nodes[cursor].2 -= overlap;
                break;
            }
        }
        nodes.dedup_by(|next, previous| {
            if next.1 == previous.1 {
                previous.2 += next.2;
                true
            } else {
                false
            }
        });
    }
    Some(spots)
}

fn maxrects(sizes: &[(u32, u32)], order: &[usize], width: u32, limit: u32) -> Option<Vec<(u32, u32)>> {
    let mut free = vec![(0u32, 0u32, width, limit)];
    let mut spots = vec![(0, 0); sizes.len()];
    for &index in order {
        let (w, h) = sizes[index];
        let (x, y) = free
            .iter()
            .filter(|f| w <= f.2 && h <= f.3)
            .min_by_key(|f| (f.1 + h, (f.2 - w).min(f.3 - h), f.0))
            .map(|f| (f.0, f.1))?;
        spots[index] = (x, y);
        let mut split = Vec::with_capacity(free.len() + 4);
        for f in free {
            if x >= f.0 + f.2 || x + w <= f.0 || y >= f.1 + f.3 || y + h <= f.1 {
                split.push(f);
                continue;
            }
            if x > f.0 {
                split.push((f.0, f.1, x - f.0, f.3));
            }
            if x + w < f.0 + f.2 {
                split.push((x + w, f.1, f.0 + f.2 - x - w, f.3));
            }
            if y > f.1 {
                split.push((f.0, f.1, f.2, y - f.1));
            }
            if y + h < f.1 + f.3 {
                split.push((f.0, y + h, f.2, f.1 + f.3 - y - h));
            }
        }
        split.sort_by_key(|r| std::cmp::Reverse(r.2 as u64 * r.3 as u64));
        free = Vec::with_capacity(split.len());
        for r in split {
            let contained = free.iter().any(|o: &(u32, u32, u32, u32)| {
                r.0 >= o.0 && r.1 >= o.1 && r.0 + r.2 <= o.0 + o.2 && r.1 + r.3 <= o.1 + o.3
            });
            if !contained {
                free.push(r);
            }
        }
    }
    Some(spots)
}

fn pack(sizes: &[(u32, u32)], padding: u32, side: u32) -> Option<Packed> {
    let padded: Vec<(u32, u32)> = sizes.iter().map(|s| (s.0 + padding, s.1 + padding)).collect();
    let area: u64 = padded.iter().map(|s| s.0 as u64 * s.1 as u64).sum();
    let widest = padded.iter().map(|s| s.0).max()?;
    let ideal = (area as f64).sqrt();
    let mut widths: Vec<u32> = WIDTH_FACTORS.iter().map(|f| ((ideal * f) as u32).max(widest)).collect();
    widths.push(side.max(widest));
    widths.push((side / 2).max(widest));
    widths.sort_unstable();
    widths.dedup();

    let mut by_height: Vec<usize> = (0..sizes.len()).collect();
    by_height.sort_by_key(|&i| std::cmp::Reverse((padded[i].1, padded[i].0)));
    let mut by_area = by_height.clone();
    by_area.sort_by_key(|&i| std::cmp::Reverse(padded[i].0 as u64 * padded[i].1 as u64));

    let limit = 65535;
    let mut best: Option<(u32, u64, Packed)> = None;
    for &width in &widths {
        for order in [&by_height, &by_area] {
            let mut attempts = vec![skyline(&padded, order, width, limit)];
            if sizes.len() <= MAXRECTS_LIMIT {
                attempts.push(maxrects(&padded, order, width, limit));
            }
            for spots in attempts.into_iter().flatten() {
                let used_width = spots.iter().zip(sizes).map(|(p, s)| p.0 + s.0).max().unwrap_or(1);
                let used_height = spots.iter().zip(sizes).map(|(p, s)| p.1 + s.1).max().unwrap_or(1);
                let excess = used_width.max(used_height).saturating_sub(side);
                let pixels = used_width as u64 * used_height as u64;
                if best.as_ref().is_none_or(|b| (excess, pixels) < (b.0, b.1)) {
                    best = Some((excess, pixels, Packed { width: used_width, height: used_height, spots }));
                }
            }
        }
    }
    best.map(|b| b.2)
}

fn rewrite(start: &BytesStart, values: &[(&str, i64)]) -> Result<BytesStart<'static>> {
    let mut element = BytesStart::new(start.name().0.to_string());
    let mut written = vec![false; values.len()];
    for attribute in start.attributes() {
        let attribute = attribute?;
        let position = values.iter().position(|v| v.0 == attribute.key.as_ref());
        match position {
            Some(index) => {
                written[index] = true;
                element.push_attribute((values[index].0, values[index].1.to_string().as_str()));
            }
            None => element.push_attribute(Attribute { key: attribute.key, value: attribute.value.into_owned().into() }),
        }
    }
    for (index, value) in values.iter().enumerate() {
        if !written[index] {
            element.push_attribute((value.0, value.1.to_string().as_str()));
        }
    }
    Ok(element.into_owned())
}

pub fn repack(image: &Rgba, xml: &[u8], side: u32, padding: u32) -> Result<Option<Repacked>> {
    let xml = crate::text::strip_bom(xml);
    let rects = read_rects(xml, image)?;
    if rects.is_empty() {
        return Ok(None);
    }

    let mut unique: HashMap<blake3::Hash, usize> = HashMap::new();
    let mut regions: Vec<(u32, u32, Vec<u8>)> = Vec::new();
    let mut placements: HashMap<Rect, Placement> = HashMap::new();
    for rect in &rects {
        if placements.contains_key(rect) {
            continue;
        }
        let bounds = visible_bounds(image, *rect);
        let pixels = copy_region(image, rect.x + bounds.x, rect.y + bounds.y, bounds.width, bounds.height);
        let mut hasher = blake3::Hasher::new();
        hasher.update(&bounds.width.to_le_bytes());
        hasher.update(&pixels);
        let region = *unique.entry(hasher.finalize()).or_insert_with(|| {
            regions.push((bounds.width, bounds.height, pixels));
            regions.len() - 1
        });
        placements.insert(*rect, Placement { region, left: bounds.x, top: bounds.y });
    }

    let sizes: Vec<(u32, u32)> = regions.iter().map(|r| (r.0, r.1)).collect();
    let Some(packed) = pack(&sizes, padding, side) else { return Ok(None) };
    let old_side = image.width.max(image.height);
    let old_area = image.width as u64 * image.height as u64;
    let new_side = packed.width.max(packed.height);
    let new_area = packed.width as u64 * packed.height as u64;
    let smaller_area = new_area * 100 <= old_area * 97;
    if !(new_side < old_side && old_side > side) && !(smaller_area && new_side <= side.max(old_side)) {
        return Ok(None);
    }

    let mut pixels = vec![0u8; packed.width as usize * packed.height as usize * 4];
    for (region, spot) in regions.iter().zip(&packed.spots) {
        let row_bytes = region.0 as usize * 4;
        for row in 0..region.1 as usize {
            let target = ((spot.1 as usize + row) * packed.width as usize + spot.0 as usize) * 4;
            pixels[target..target + row_bytes].copy_from_slice(&region.2[row * row_bytes..(row + 1) * row_bytes]);
        }
    }

    let mut reader = Reader::from_reader(xml);
    let mut writer = Writer::new(Vec::with_capacity(xml.len()));
    let mut buffer = Vec::new();
    loop {
        let event = reader.read_event_into(&mut buffer)?;
        let (start, empty) = match event {
            Event::Eof => break,
            Event::Start(start) if start.name().as_ref() == "SubTexture" => (start, false),
            Event::Empty(start) if start.name().as_ref() == "SubTexture" => (start, true),
            other => {
                writer.write_event(other)?;
                buffer.clear();
                continue;
            }
        };
        let rect = read_rect(&start, image)?;
        let placement = &placements[&rect];
        let region = &regions[placement.region];
        let spot = packed.spots[placement.region];
        let trimmed = number(&start, "frameX")?.is_some();
        let size = |name: &str| -> Result<i64> { Ok(decimal(&start, name)?.unwrap_or(1.0).ceil() as i64) };
        let source = |name: &str, fallback: i64| -> Result<i64> {
            Ok(if trimmed { number(&start, name)?.unwrap_or(fallback) } else { fallback })
        };
        let element = rewrite(
            &start,
            &[
                ("x", spot.0 as i64),
                ("y", spot.1 as i64),
                ("width", region.0 as i64),
                ("height", region.1 as i64),
                ("frameX", source("frameX", 0)? - placement.left as i64),
                ("frameY", source("frameY", 0)? - placement.top as i64),
                ("frameWidth", source("frameWidth", size("width")?)?),
                ("frameHeight", source("frameHeight", size("height")?)?),
            ],
        )?;
        writer.write_event(if empty { Event::Empty(element) } else { Event::Start(element) })?;
        buffer.clear();
    }

    Ok(Some(Repacked { image: Rgba { pixels, width: packed.width, height: packed.height }, xml: writer.into_inner() }))
}
