//! One background worker keeps imports responsive and bounds decoder concurrency.
use std::{
    collections::hash_map::DefaultHasher,
    hash::{Hash, Hasher},
    process::{Command, Stdio},
    sync::{mpsc, OnceLock},
    time::{Duration, Instant},
};

type Job = Box<dyn FnOnce() + Send>;
static WORKER: OnceLock<mpsc::Sender<Job>> = OnceLock::new();

pub fn enqueue(job: impl FnOnce() + Send + 'static) {
    let sender = WORKER.get_or_init(|| {
        let (sender, receiver) = mpsc::channel::<Job>();
        std::thread::spawn(move || {
            for job in receiver {
                job();
            }
        });
        sender
    });
    let _ = sender.send(Box::new(job));
}

pub fn generate(source: &str) -> Option<String> {
    let path = url::Url::parse(source).ok()?.to_file_path().ok()?;
    let metadata = path.metadata().ok()?;
    let mut hash = DefaultHasher::new();
    source.hash(&mut hash);
    metadata.len().hash(&mut hash);
    metadata.modified().ok()?.hash(&mut hash);
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(std::env::temp_dir)
        .join("arena-thumbnails");
    std::fs::create_dir_all(&cache).ok()?;
    let output = cache.join(format!("{:016x}.png", hash.finish()));
    if output.is_file() {
        return url::Url::from_file_path(output)
            .ok()
            .map(|url| url.to_string());
    }
    let temporary = output.with_extension("partial.png");
    let mut child = Command::new("ffmpeg")
        .args(["-nostdin", "-v", "error", "-y", "-threads", "1", "-i"])
        .arg(path)
        .args([
            "-frames:v",
            "1",
            "-vf",
            "scale=320:180:force_original_aspect_ratio=decrease,pad=320:180:(ow-iw)/2:(oh-ih)/2",
            "-threads",
            "1",
        ])
        .arg(&temporary)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let start = Instant::now();
    let success = loop {
        match child.try_wait() {
            Ok(Some(status)) => break status.success(),
            Ok(None) if start.elapsed() < Duration::from_secs(10) => {
                std::thread::sleep(Duration::from_millis(25))
            }
            _ => {
                let _ = child.kill();
                let _ = child.wait();
                break false;
            }
        }
    };
    if !success {
        let _ = std::fs::remove_file(temporary);
        return None;
    }
    std::fs::rename(temporary, &output).ok()?;
    url::Url::from_file_path(output)
        .ok()
        .map(|url| url.to_string())
}
