mod atlas;
mod image;
mod media;
mod store;
mod text;

use anyhow::{anyhow, Result};
use clap::Parser;
use globset::{Glob, GlobSet, GlobSetBuilder};
use rayon::prelude::*;
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;
use std::time::Instant;

#[derive(Parser, Clone)]
#[command(name = "pibby-optimizer", version, about = "Asset optimizer for the mobile builds of Pibby Apocalypse")]
pub struct Args {
    #[arg(default_values_t = vec!["assets".to_string()])]
    pub paths: Vec<String>,
    #[arg(long, help = "Allow visually lossless re-encoding of PNG, OGG and video files")]
    pub lossy: bool,
    #[arg(long, help = "Glob of files that keep their size and colors (repeatable)")]
    pub keep: Vec<String>,
    #[arg(long, help = "Glob of atlases that keep their frame layout (repeatable)")]
    pub freeze: Vec<String>,
    #[arg(long, help = "Glob of files removed from the build (repeatable)")]
    pub drop: Vec<String>,
    #[arg(long, default_value_t = 4096, help = "Largest side of a texture")]
    pub max_side: u32,
    #[arg(long, default_value_t = 16_777_216, help = "Largest pixel count of an atlas")]
    pub max_pixels: u64,
    #[arg(long, default_value_t = 8_294_400, help = "Largest pixel count of an image without an atlas")]
    pub max_background_pixels: u64,
    #[arg(long, help = "Smaller pixel count for soft or noisy images, as glob=pixels (repeatable)")]
    pub limit: Vec<String>,
    #[arg(long, default_value_t = 4, help = "Empty pixels between repacked frames")]
    pub padding: u32,
    #[arg(long, default_value_t = 2, value_parser = clap::value_parser!(u8).range(0..=6), help = "oxipng level (0-6)")]
    pub level: u8,
    #[arg(long, default_value_t = 4, value_parser = clap::value_parser!(i32).range(1..=10), help = "Quantization speed (1 = best, 10 = fastest)")]
    pub png_speed: i32,
    #[arg(long, default_value_t = 40.0, help = "Reject quantized PNG files below this PSNR (dB)")]
    pub png_min_psnr: f64,
    #[arg(long, default_value_t = 1024, help = "PNG files below this many bytes are never quantized")]
    pub quantize_min_bytes: usize,
    #[arg(long, default_value_t = 4.0, help = "Vorbis quality (-1 to 10) used with --lossy")]
    pub ogg_quality: f32,
    #[arg(long, help = "Vorbis quality for files with \"voice\" in the name")]
    pub ogg_voice_quality: Option<f32>,
    #[arg(long, default_value_t = 144000, help = "Leave OGG files at or below this bitrate untouched")]
    pub ogg_skip_bitrate: u64,
    #[arg(long, help = "Never turn stereo OGG files with identical channels into mono")]
    pub no_mono: bool,
    #[arg(long, default_value_t = 26)]
    pub video_crf: u32,
    #[arg(long, default_value = "medium")]
    pub video_preset: String,
    #[arg(long, default_value_t = 720)]
    pub video_height: u32,
    #[arg(long, default_value_t = 0)]
    pub video_fps_max: u32,
    #[arg(long, default_value = "128k")]
    pub video_audio_bitrate: String,
    #[arg(long, default_value_t = 5.0, help = "Minimum percent a lossy audio or video result must save")]
    pub min_gain: f64,
    #[arg(long, help = "JSON file that receives the original size of every scaled texture")]
    pub manifest: Option<PathBuf>,
    #[arg(long, help = "Folder renamed inside the build, as from=to (repeatable)")]
    pub rename: Vec<String>,
    #[arg(long, help = "Folder that keeps results by content so later runs reuse them")]
    pub store: Option<PathBuf>,
    #[arg(long, help = "Remove store entries that were not used in this run")]
    pub prune: bool,
    #[arg(long, help = "Append a Markdown summary table to this file")]
    pub summary: Option<PathBuf>,
    #[arg(long, help = "List every optimized file")]
    pub verbose: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
enum Kind {
    Texture,
    Json,
    Xml,
    Audio,
    Video,
}

impl Kind {
    fn name(self) -> &'static str {
        match self {
            Kind::Texture => "Textures",
            Kind::Json => "JSON",
            Kind::Xml => "XML",
            Kind::Audio => "Audio",
            Kind::Video => "Video",
        }
    }
}

pub struct Settings {
    pub args: Args,
    pub tools: media::Tools,
    keep: GlobSet,
    freeze: GlobSet,
    limits: Vec<(GlobSet, u64)>,
}

impl Settings {
    pub fn kept(&self, path: &Path) -> bool {
        matches(&self.keep, path)
    }

    pub fn frozen(&self, path: &Path) -> bool {
        matches(&self.freeze, path)
    }

    pub fn limit_for(&self, path: &Path) -> Option<u64> {
        self.limits.iter().find(|limit| matches(&limit.0, path)).map(|limit| limit.1)
    }

    pub fn lossy_for(&self, path: &Path) -> bool {
        self.args.lossy && !self.kept(path)
    }

    pub fn worth(&self, original: usize, candidate: usize) -> bool {
        (candidate as f64) < original as f64 * (1.0 - self.args.min_gain / 100.0)
    }

    fn fingerprint(&self, kind: Kind, path: &Path) -> String {
        let a = &self.args;
        let detail = match kind {
            Kind::Texture => format!(
                "{}|{}|{}|{:?}|{}|{}|{}|{}|{}|{}|{}|{}",
                self.lossy_for(path), self.kept(path), self.frozen(path), self.limit_for(path), a.max_side, a.max_pixels, a.max_background_pixels,
                a.padding, a.level, a.png_speed, a.png_min_psnr, a.quantize_min_bytes
            ),
            Kind::Audio => format!("{}|{}|{}|{}|{}", self.lossy_for(path), media::ogg_quality(self, path), a.ogg_skip_bitrate, a.no_mono, a.min_gain),
            Kind::Video => format!(
                "{}|{}|{}|{}|{}|{}|{}",
                self.lossy_for(path), a.video_crf, a.video_preset, a.video_height, a.video_fps_max, a.video_audio_bitrate, a.min_gain
            ),
            Kind::Json | Kind::Xml => String::new(),
        };
        format!("{}|{}|{}", env!("CARGO_PKG_VERSION"), kind.name(), detail)
    }
}

fn matches(set: &GlobSet, path: &Path) -> bool {
    let full = path.to_string_lossy().replace('\\', "/").to_lowercase();
    let name = path.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
    set.is_match(&full) || set.is_match(&name)
}

fn glob_set(patterns: &[String]) -> Result<GlobSet> {
    let mut builder = GlobSetBuilder::new();
    for pattern in patterns {
        builder.add(Glob::new(&pattern.to_lowercase())?);
    }
    Ok(builder.build()?)
}

struct Task {
    kind: Kind,
    files: Vec<(PathBuf, Option<PathBuf>)>,
    hash: blake3::Hash,
    size: u64,
}

#[derive(Default)]
struct Output {
    main: Option<Vec<u8>>,
    xml: Option<Vec<u8>>,
    logical: Option<(u32, u32)>,
}

impl Output {
    fn is_empty(&self) -> bool {
        self.main.is_none() && self.xml.is_none() && self.logical.is_none()
    }

    fn pack(&self) -> Vec<u8> {
        let (width, height) = self.logical.unwrap_or((0, 0));
        let mut data = Vec::new();
        data.extend_from_slice(&width.to_le_bytes());
        data.extend_from_slice(&height.to_le_bytes());
        for part in [&self.main, &self.xml] {
            let part = part.as_deref().unwrap_or_default();
            data.extend_from_slice(&(part.len() as u64).to_le_bytes());
            data.extend_from_slice(part);
        }
        data
    }

    fn unpack(data: &[u8]) -> Option<Output> {
        let (width, rest) = data.split_first_chunk::<4>()?;
        let (height, mut rest) = rest.split_first_chunk::<4>()?;
        let mut parts = Vec::new();
        for _ in 0..2 {
            let (length, tail) = rest.split_first_chunk::<8>()?;
            let (part, tail) = tail.split_at_checked(u64::from_le_bytes(*length) as usize)?;
            parts.push((!part.is_empty()).then(|| part.to_vec()));
            rest = tail;
        }
        let size = (u32::from_le_bytes(*width), u32::from_le_bytes(*height));
        let xml = parts.pop()?;
        Some(Output { main: parts.pop()?, xml, logical: (size.0 > 0).then_some(size) })
    }
}

#[derive(Default, Clone, Copy)]
struct Total {
    files: usize,
    optimized: usize,
    before: u64,
    after: u64,
}

fn extension(path: &Path) -> String {
    path.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default()
}

fn stem_key(path: &Path) -> String {
    path.with_extension("").to_string_lossy().to_lowercase()
}

fn format_size(size: u64) -> String {
    let mut value = size as f64;
    for unit in ["B", "KB", "MB"] {
        if value < 1024.0 {
            return format!("{value:.1} {unit}");
        }
        value /= 1024.0;
    }
    format!("{value:.2} GB")
}

fn collect(roots: &[String]) -> Vec<PathBuf> {
    let mut files: Vec<PathBuf> = roots
        .iter()
        .flat_map(|root| walkdir::WalkDir::new(root).into_iter().flatten())
        .filter(|entry| entry.file_type().is_file())
        .map(|entry| entry.into_path())
        .collect();
    files.sort();
    files
}

fn build_tasks(files: Vec<PathBuf>) -> Result<Vec<Task>> {
    let sheets: HashMap<String, PathBuf> = files.iter().filter(|p| extension(p) == "xml").map(|p| (stem_key(p), p.clone())).collect();
    let mut used = HashSet::new();
    let mut entries = Vec::new();
    for path in &files {
        if extension(path) == "png" {
            let sheet = sheets.get(&stem_key(path)).cloned();
            if let Some(sheet) = &sheet {
                used.insert(sheet.clone());
            }
            entries.push((Kind::Texture, path.clone(), sheet));
        }
    }
    for path in files {
        let kind = match extension(&path).as_str() {
            "json" => Kind::Json,
            "xml" if !used.contains(&path) => Kind::Xml,
            "ogg" => Kind::Audio,
            "mp4" => Kind::Video,
            _ => continue,
        };
        entries.push((kind, path, None));
    }

    let hashed: Vec<(Kind, PathBuf, Option<PathBuf>, blake3::Hash, u64)> = entries
        .into_par_iter()
        .map(|(kind, path, sheet)| {
            let data = fs::read(&path)?;
            let mut size = data.len() as u64;
            let mut hasher = blake3::Hasher::new();
            hasher.update(&data);
            if let Some(sheet) = &sheet {
                let xml = fs::read(sheet)?;
                size += xml.len() as u64;
                hasher.update(&(data.len() as u64).to_le_bytes());
                hasher.update(&xml);
            }
            Ok((kind, path, sheet, hasher.finalize(), size))
        })
        .collect::<Result<_>>()?;

    let mut tasks: BTreeMap<(Kind, [u8; 32]), Task> = BTreeMap::new();
    for (kind, path, sheet, hash, size) in hashed {
        tasks
            .entry((kind, *hash.as_bytes()))
            .or_insert_with(|| Task { kind, files: Vec::new(), hash, size })
            .files
            .push((path, sheet));
    }
    let mut tasks: Vec<Task> = tasks.into_values().collect();
    tasks.sort_by_key(|task| std::cmp::Reverse(task.size));
    Ok(tasks)
}

fn process(task: &Task, settings: &Settings) -> Result<Output> {
    let (path, sheet) = &task.files[0];
    let data = fs::read(path)?;
    let shrunk = |result: Option<Vec<u8>>| Output { main: result.filter(|r| r.len() < data.len()), ..Output::default() };
    Ok(match task.kind {
        Kind::Texture => {
            let xml = sheet.as_ref().map(fs::read).transpose()?;
            let texture = image::optimize(path, &data, xml.as_deref(), settings)?;
            Output { main: texture.png, xml: texture.xml, logical: texture.logical }
        }
        Kind::Json => shrunk(text::optimize_json(&data)),
        Kind::Xml => shrunk(text::optimize_xml(&data)),
        Kind::Audio => shrunk(media::optimize_ogg(path, &data, settings)?),
        Kind::Video => shrunk(media::optimize_video(path, &data, settings)?),
    })
}

fn run_task(task: &Task, settings: &Settings, store: Option<&store::Store>) -> Result<(Output, bool)> {
    let fingerprint = settings.fingerprint(task.kind, &task.files[0].0);
    let cached = store.and_then(|store| store.get(&task.hash, &fingerprint)).and_then(|entry| match entry {
        store::Entry::Unchanged => Some(Output::default()),
        store::Entry::Optimized(data) => Output::unpack(&data),
    });
    let reused = cached.is_some();
    let output = match cached {
        Some(output) => output,
        None => {
            let output = process(task, settings)?;
            if let Some(store) = store {
                store.put(&task.hash, &fingerprint, (!output.is_empty()).then(|| output.pack()).as_deref());
            }
            output
        }
    };
    for (path, sheet) in &task.files {
        if let Some(data) = &output.main {
            fs::write(path, data)?;
        }
        if let (Some(sheet), Some(xml)) = (sheet, &output.xml) {
            fs::write(sheet, xml)?;
        }
    }
    Ok((output, reused))
}

fn asset_id(path: &Path, renames: &[(String, String)]) -> String {
    let name = path.to_string_lossy().replace('\\', "/");
    let name = name.trim_start_matches("./");
    for (from, to) in renames {
        if let Some(rest) = name.strip_prefix(from.as_str()).and_then(|r| r.strip_prefix('/')) {
            return format!("{to}/{rest}");
        }
    }
    name.to_string()
}

fn write_summary(path: &Path, totals: &BTreeMap<Kind, Total>, scaled: usize, reused: usize, seconds: f64) -> Result<()> {
    let mut out = fs::OpenOptions::new().create(true).append(true).open(path)?;
    writeln!(out, "### Asset optimization\n\n| Kind | Optimized | Before | After |\n| --- | --- | --- | --- |")?;
    for (kind, total) in totals {
        writeln!(out, "| {} | {}/{} | {} | {} |", kind.name(), total.optimized, total.files, format_size(total.before), format_size(total.after))?;
    }
    writeln!(out, "\n{scaled} textures scaled, {reused} results reused, {seconds:.0}s")?;
    Ok(())
}

fn main() -> Result<()> {
    let args = Args::parse();
    let started = Instant::now();
    let limits = args
        .limit
        .iter()
        .map(|limit| {
            let (pattern, pixels) = limit.rsplit_once('=').ok_or_else(|| anyhow!("--limit needs glob=pixels"))?;
            Ok((glob_set(&[pattern.to_string()])?, pixels.parse()?))
        })
        .collect::<Result<_>>()?;
    let settings = Settings { limits, keep: glob_set(&args.keep)?, freeze: glob_set(&args.freeze)?, tools: media::Tools::detect(), args: args.clone() };
    if args.lossy && (settings.tools.ffmpeg.is_none() || settings.tools.ffprobe.is_none()) {
        return Err(anyhow!("ffmpeg and ffprobe are needed with --lossy"));
    }
    let renames: Vec<(String, String)> = args
        .rename
        .iter()
        .map(|r| r.split_once('=').map(|(a, b)| (a.to_string(), b.to_string())).ok_or_else(|| anyhow!("--rename needs from=to")))
        .collect::<Result<_>>()?;

    let drop = glob_set(&args.drop)?;
    let (dropped, files): (Vec<PathBuf>, Vec<PathBuf>) = collect(&args.paths).into_iter().partition(|p| matches(&drop, p));
    for path in &dropped {
        fs::remove_file(path)?;
    }

    let tasks = build_tasks(files)?;
    let store = args.store.as_deref().map(store::Store::open).transpose()?;
    let totals: Mutex<BTreeMap<Kind, Total>> = Mutex::default();
    let manifest: Mutex<BTreeMap<String, (u32, u32)>> = Mutex::default();
    let reused = AtomicUsize::new(0);
    let failed = AtomicUsize::new(0);

    tasks.par_iter().with_max_len(1).for_each(|task| match run_task(task, &settings, store.as_ref()) {
        Ok((output, cached)) => {
            reused.fetch_add(cached as usize, Ordering::Relaxed);
            let after: u64 = task.files[..1]
                .iter()
                .flat_map(|(path, sheet)| std::iter::once(path).chain(sheet))
                .filter_map(|path| fs::metadata(path).ok())
                .map(|m| m.len())
                .sum();
            if args.verbose && !output.is_empty() {
                let scaled = output.logical.map(|(w, h)| format!(", scaled from {w}x{h}")).unwrap_or_default();
                println!("{}: {} -> {}{}", task.files[0].0.display(), format_size(task.size), format_size(after), scaled);
            }
            let copies = task.files.len();
            let mut totals = totals.lock().unwrap();
            let total = totals.entry(task.kind).or_default();
            total.files += copies;
            total.optimized += if output.is_empty() { 0 } else { copies };
            total.before += task.size * copies as u64;
            total.after += after * copies as u64;
            drop_guard(totals);
            if let Some(size) = output.logical {
                let mut manifest = manifest.lock().unwrap();
                for (path, _) in &task.files {
                    manifest.insert(asset_id(path, &renames), size);
                }
            }
        }
        Err(error) => {
            failed.fetch_add(1, Ordering::Relaxed);
            eprintln!("Could not optimize {}: {error:#}", task.files[0].0.display());
        }
    });

    let manifest = manifest.into_inner().unwrap();
    if let Some(path) = &args.manifest {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let sizes: serde_json::Map<String, serde_json::Value> =
            manifest.iter().map(|(name, size)| (name.clone(), serde_json::json!([size.0, size.1]))).collect();
        fs::write(path, serde_json::to_vec(&sizes)?)?;
    }
    if let (Some(store), true) = (&store, args.prune) {
        store.prune();
    }

    let totals = totals.into_inner().unwrap();
    for (kind, total) in &totals {
        println!("{}: {}/{} files, {} -> {}", kind.name(), total.optimized, total.files, format_size(total.before), format_size(total.after));
    }
    let seconds = started.elapsed().as_secs_f64();
    println!("{} textures scaled, {} files removed, {} results reused in {seconds:.0}s", manifest.len(), dropped.len(), reused.load(Ordering::Relaxed));
    if let Some(path) = &args.summary {
        write_summary(path, &totals, manifest.len(), reused.load(Ordering::Relaxed), seconds)?;
    }
    match failed.into_inner() {
        0 => Ok(()),
        count => Err(anyhow!("{count} files failed")),
    }
}

fn drop_guard<T>(guard: T) {
    std::mem::drop(guard);
}
