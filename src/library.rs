use serde::Serialize;
use std::io::Read;
use std::path::Path;
use url::Url;

#[derive(Clone, Serialize)]
pub struct Clip {
    pub url: String,
    pub name: String,
    pub kind: String,
    pub thumbnail: String,
}

pub fn clip_from_url(value: &str) -> Result<Clip, String> {
    let url = Url::parse(value).map_err(|_| "Invalid file URL")?;
    let path = url.to_file_path().map_err(|_| "Import local files only")?;
    if !path.is_file() {
        return Err("File is missing or is not a regular file".into());
    }
    let extension = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_lowercase();
    let kind = classify_extension(&extension).ok_or("Choose a GIF or video file")?;
    if kind == "GIF" {
        validate_gif_header(&path).map_err(|reason| {
            format!(
                "{}: {reason}",
                path.file_name().unwrap_or_default().to_string_lossy()
            )
        })?;
    }
    let canonical = path.canonicalize().map_err(|e| e.to_string())?;
    let name = Path::new(&path)
        .file_name()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned();
    Ok(Clip {
        url: Url::from_file_path(canonical)
            .map_err(|_| "Invalid file path")?
            .to_string(),
        name,
        kind: kind.into(),
        thumbnail: String::new(),
    })
}

// Reject missing/corrupt GIF headers before Qt or the thumbnail decoder sees them.
// This is a basic format check, not a guarantee that every frame is decodable.
fn validate_gif_header(path: &Path) -> Result<(), String> {
    let mut header = [0u8; 13];
    std::fs::File::open(path)
        .and_then(|mut file| file.read_exact(&mut header))
        .map_err(|_| "Incomplete GIF header; download or copy this file again".to_string())?;
    if &header[..6] != b"GIF87a" && &header[..6] != b"GIF89a" {
        return Err("Invalid GIF data; download or copy this file again".into());
    }
    if u16::from_le_bytes([header[6], header[7]]) == 0
        || u16::from_le_bytes([header[8], header[9]]) == 0
    {
        return Err("Invalid GIF dimensions".into());
    }
    Ok(())
}

fn classify_extension(extension: &str) -> Option<&'static str> {
    match extension {
        "gif" => Some("GIF"),
        "mp4" | "mov" | "mkv" | "webm" | "avi" | "m4v" => Some("VIDEO"),
        _ => None,
    }
}

pub fn folder_clips(value: &str) -> Result<Vec<String>, String> {
    let path = Url::parse(value)
        .map_err(|e| e.to_string())?
        .to_file_path()
        .map_err(|_| "Choose a local folder")?;
    let mut pending = vec![path];
    let mut clips = Vec::new();
    while let Some(directory) = pending.pop() {
        for entry in directory.read_dir().map_err(|e| e.to_string())? {
            let entry = entry.map_err(|e| e.to_string())?;
            let kind = entry.file_type().map_err(|e| e.to_string())?;
            if kind.is_symlink() {
                continue;
            }
            if kind.is_dir() {
                pending.push(entry.path());
            } else if kind.is_file() {
                let extension = entry
                    .path()
                    .extension()
                    .and_then(|s| s.to_str())
                    .unwrap_or("")
                    .to_lowercase();
                if classify_extension(&extension).is_some() {
                    if let Ok(url) = Url::from_file_path(entry.path()) {
                        clips.push(url.to_string());
                    }
                }
            }
        }
    }
    clips.sort();
    Ok(clips)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_remote_sources_and_missing_files() {
        assert!(clip_from_url("https://example.com/movie.mp4").is_err());
        assert!(clip_from_url("file:///missing-arena-test.mp4").is_err());
    }

    #[test]
    fn rejects_zero_filled_truncated_and_zero_dimension_gifs() {
        let path = std::env::temp_dir().join(format!("arena-invalid-{}.gif", std::process::id()));
        for bytes in [
            vec![0; 4096],
            b"GIF89a".to_vec(),
            b"GIF89a\0\0\0\0\0\0\0".to_vec(),
        ] {
            std::fs::write(&path, bytes).unwrap();
            assert!(clip_from_url(Url::from_file_path(&path).unwrap().as_str()).is_err());
        }
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn accepts_encoded_paths_and_uppercase_extensions() {
        let path = std::env::temp_dir().join(format!("arena # clip {}.GIF", std::process::id()));
        std::fs::write(&path, b"GIF89a\x01\x00\x01\x00\x00\x00\x00\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02\x44\x01\x00\x3b").unwrap();
        let clip = clip_from_url(Url::from_file_path(&path).unwrap().as_str()).unwrap();
        assert_eq!(clip.kind, "GIF");
        assert!(clip.url.contains("%23"));
        std::fs::remove_file(path).unwrap();
    }
}
