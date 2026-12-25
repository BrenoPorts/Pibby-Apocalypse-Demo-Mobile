use crate::{atlas, Settings};
use anyhow::{anyhow, Result};
use std::io::Cursor;
use std::path::Path;

const SOFT_PSNR_MARGIN: f64 = 12.0;

pub struct Rgba {
    pub pixels: Vec<u8>,
    pub width: u32,
    pub height: u32,
}

#[derive(Default)]
pub struct Texture {
    pub png: Option<Vec<u8>>,
    pub xml: Option<Vec<u8>>,
    pub logical: Option<(u32, u32)>,
}

fn is_animated(data: &[u8]) -> bool {
    data.windows(4).take(4096).any(|w| w == b"acTL")
}

fn decode(data: &[u8]) -> Result<Rgba> {
    let mut decoder = png::Decoder::new_with_limits(Cursor::new(data), png::Limits { bytes: usize::MAX });
    decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16 | png::Transformations::ALPHA);
    let mut reader = decoder.read_info()?;
    let size = reader.output_buffer_size().ok_or_else(|| anyhow!("image is too large"))?;
    let mut buffer = vec![0; size];
    let info = reader.next_frame(&mut buffer)?;
    buffer.truncate(info.buffer_size());
    let pixels = match info.color_type {
        png::ColorType::Rgba => buffer,
        png::ColorType::GrayscaleAlpha => buffer.chunks_exact(2).flat_map(|c| [c[0], c[0], c[0], c[1]]).collect(),
        png::ColorType::Rgb => buffer.chunks_exact(3).flat_map(|c| [c[0], c[1], c[2], 255]).collect(),
        png::ColorType::Grayscale => buffer.iter().flat_map(|&g| [g, g, g, 255]).collect(),
        png::ColorType::Indexed => return Err(anyhow!("unexpanded palette")),
    };
    Ok(Rgba { pixels, width: info.width, height: info.height })
}

fn encode(image: &Rgba) -> Result<Vec<u8>> {
    let mut encoded = Vec::new();
    let mut encoder = png::Encoder::new(&mut encoded, image.width, image.height);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    encoder.set_compression(png::Compression::Fast);
    let mut writer = encoder.write_header()?;
    writer.write_image_data(&image.pixels)?;
    writer.finish()?;
    Ok(encoded)
}

fn compress(data: &[u8], settings: &Settings) -> Vec<u8> {
    let mut options = oxipng::Options::from_preset(settings.args.level);
    options.strip = oxipng::StripChunks::Safe;
    options.optimize_alpha = true;
    oxipng::optimize_from_memory(data, &options).unwrap_or_else(|_| data.to_vec())
}

fn psnr(original: &[u8], palette: &[imagequant::RGBA], indices: &[u8]) -> f64 {
    let mut error = 0f64;
    for (pixel, &index) in original.chunks_exact(4).zip(indices) {
        let mapped = palette[index as usize];
        let before = pixel[3] as f64 / 255.0;
        let after = mapped.a as f64 / 255.0;
        for (x, y) in [
            (pixel[0] as f64 * before, mapped.r as f64 * after),
            (pixel[1] as f64 * before, mapped.g as f64 * after),
            (pixel[2] as f64 * before, mapped.b as f64 * after),
            (pixel[3] as f64, mapped.a as f64),
        ] {
            error += (x - y) * (x - y);
        }
    }
    let mse = error / (indices.len() * 4).max(1) as f64;
    if mse <= 0.0 { f64::INFINITY } else { 10.0 * (255.0f64 * 255.0 / mse).log10() }
}

fn quantize(image: &Rgba, min_psnr: f64, settings: &Settings) -> Result<Option<Vec<u8>>> {
    let mut attributes = imagequant::Attributes::new();
    attributes.set_speed(settings.args.png_speed)?;
    attributes.set_quality(0, 100)?;
    let pixels: Vec<imagequant::RGBA> =
        image.pixels.chunks_exact(4).map(|c| imagequant::RGBA::new(c[0], c[1], c[2], c[3])).collect();
    let mut source = attributes.new_image(pixels, image.width as usize, image.height as usize, 0.0)?;
    let mut result = attributes.quantize(&mut source)?;
    result.set_dithering_level(1.0)?;
    let (palette, indices) = result.remapped(&mut source)?;
    if psnr(&image.pixels, &palette, &indices) < min_psnr {
        return Ok(None);
    }

    let rgb: Vec<u8> = palette.iter().flat_map(|c| [c.r, c.g, c.b]).collect();
    let alpha: Vec<u8> = palette.iter().map(|c| c.a).collect();
    let mut encoded = Vec::new();
    let mut encoder = png::Encoder::new(&mut encoded, image.width, image.height);
    encoder.set_color(png::ColorType::Indexed);
    encoder.set_depth(png::BitDepth::Eight);
    encoder.set_palette(rgb);
    encoder.set_trns(alpha);
    encoder.set_compression(png::Compression::Fast);
    let mut writer = encoder.write_header()?;
    writer.write_image_data(&indices)?;
    writer.finish()?;
    Ok(Some(encoded))
}

fn target_size(image: &Rgba, side: u32, pixels: u64) -> Option<(u32, u32)> {
    let longest = image.width.max(image.height);
    let area = image.width as u64 * image.height as u64;
    if longest <= side && area <= pixels {
        return None;
    }
    let scale = (side as f64 / longest as f64).min((pixels as f64 / area as f64).sqrt());
    let width = ((image.width as f64 * scale).floor() as u32).max(1);
    let exact = width as f64 / image.width as f64;
    let height = ((image.height as f64 * exact).ceil() as u32).clamp(1, side);
    Some((width, height))
}

fn resize(image: Rgba, width: u32, height: u32) -> Result<Rgba> {
    use fast_image_resize as fir;
    let scale = width as f64 / image.width as f64;
    let needed = height as f64 / scale;
    let rows = (needed.ceil() as u32).max(image.height);
    let mut pixels = image.pixels;
    let stride = image.width as usize * 4;
    let last = pixels[pixels.len() - stride..].to_vec();
    for _ in image.height..rows {
        pixels.extend_from_slice(&last);
    }
    let source = fir::images::ImageRef::new(image.width, rows, &pixels, fir::PixelType::U8x4)?;
    let mut target = fir::images::Image::new(width, height, fir::PixelType::U8x4);
    let options = fir::ResizeOptions::new()
        .crop(0.0, 0.0, image.width as f64, needed.min(rows as f64))
        .resize_alg(fir::ResizeAlg::Convolution(fir::FilterType::CatmullRom))
        .use_alpha(true);
    fir::Resizer::new().resize(&source, &mut target, &options)?;
    Ok(Rgba { pixels: target.into_vec(), width, height })
}

pub fn optimize(path: &Path, data: &[u8], xml: Option<&[u8]>, settings: &Settings) -> Result<Texture> {
    let args = &settings.args;
    let plain_xml = || xml.and_then(crate::text::optimize_xml);
    if is_animated(data) || settings.kept(path) {
        let png = compress(data, settings);
        return Ok(Texture { png: (png.len() < data.len()).then_some(png), xml: plain_xml(), logical: None });
    }

    let mut image = decode(data)?;
    let mut new_xml = None;
    if let (Some(xml), false) = (xml, settings.frozen(path)) {
        match atlas::repack(&image, xml, args.max_side, args.padding) {
            Ok(Some(repacked)) => {
                new_xml = Some(repacked.xml);
                image = repacked.image;
            }
            Ok(None) => {}
            Err(error) => eprintln!("Kept the layout of {}: {error:#}", path.display()),
        }
    }

    let custom = settings.limit_for(path);
    let default = if xml.is_some() || path.with_extension("txt").exists() { args.max_pixels } else { args.max_background_pixels };
    let limit = custom.unwrap_or(default).min(default);
    let min_psnr = args.png_min_psnr - if custom.is_some() { SOFT_PSNR_MARGIN } else { 0.0 };
    let logical = (image.width, image.height);
    let resized = target_size(&image, args.max_side, limit);
    if let Some((width, height)) = resized {
        image = resize(image, width, height)?;
    }

    let changed = new_xml.is_some() || resized.is_some();
    let lossy = if args.lossy && data.len() >= args.quantize_min_bytes { quantize(&image, min_psnr, settings)? } else { None };
    let encoded = match lossy {
        Some(quantized) => compress(&quantized, settings),
        None if changed => compress(&encode(&image)?, settings),
        None => compress(data, settings),
    };
    let xml = match new_xml {
        Some(xml) => Some(crate::text::optimize_xml(&xml).unwrap_or(xml)),
        None => plain_xml(),
    };
    Ok(Texture {
        png: (changed || encoded.len() < data.len()).then_some(encoded),
        xml,
        logical: resized.map(|_| logical),
    })
}
