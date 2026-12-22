use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use url::Url;

#[derive(Clone, Serialize, Deserialize)]
pub struct Folder {
    pub name: String,
    pub url: String,
}

pub fn storage_dir(args: &[String]) -> PathBuf {
    if let Some(path) = args
        .iter()
        .position(|a| a == "--data-dir")
        .and_then(|i| args.get(i + 1))
    {
        return PathBuf::from(path);
    }
    if args.iter().any(|a| a == "--release") {
        let home = std::env::var_os("HOME").or_else(|| std::env::var_os("USERPROFILE"));
        return PathBuf::from(home.unwrap_or_else(|| ".".into())).join(".visuals");
    }
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(".dev-data")
}

pub fn load(dir: &Path) -> Result<Vec<Folder>, String> {
    match std::fs::read(dir.join("folders.json")) {
        Ok(bytes) => serde_json::from_slice(&bytes).map_err(|e| e.to_string()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Vec::new()),
        Err(e) => Err(e.to_string()),
    }
}

pub fn save(dir: &Path, folders: &[Folder]) -> Result<(), String> {
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let bytes = serde_json::to_vec_pretty(folders).map_err(|e| e.to_string())?;
    std::fs::write(dir.join("folders.json"), bytes).map_err(|e| e.to_string())
}

pub fn folder(value: &str) -> Result<Folder, String> {
    let path = local_path(value)?
        .canonicalize()
        .map_err(|e| e.to_string())?;
    if !path.is_dir() {
        return Err("Choose an existing folder".into());
    }
    Ok(Folder {
        name: path
            .file_name()
            .unwrap_or(path.as_os_str())
            .to_string_lossy()
            .into_owned(),
        url: Url::from_directory_path(path)
            .map_err(|_| "Invalid folder")?
            .to_string(),
    })
}

pub fn local_path(value: &str) -> Result<PathBuf, String> {
    if value.starts_with("file:") {
        Url::parse(value)
            .map_err(|e| e.to_string())?
            .to_file_path()
            .map_err(|_| "Choose a local folder".into())
    } else {
        Ok(PathBuf::from(value))
    }
}

pub fn browse(value: &str) -> Result<String, String> {
    let path = local_path(value)?
        .canonicalize()
        .map_err(|e| e.to_string())?;
    let mut entries = Vec::new();
    for entry in path.read_dir().map_err(|e| e.to_string())? {
        let entry = entry.map_err(|e| e.to_string())?;
        let p = entry.path();
        let name = entry.file_name().to_string_lossy().into_owned();
        if name.starts_with('.') {
            continue;
        }
        let directory = p.is_dir();
        let ext = p
            .extension()
            .unwrap_or_default()
            .to_string_lossy()
            .to_lowercase();
        if !directory
            && !matches!(
                ext.as_str(),
                "gif" | "mp4" | "mov" | "mkv" | "webm" | "avi" | "m4v"
            )
        {
            continue;
        }
        if let Ok(url) = Url::from_file_path(&p) {
            entries.push(
                serde_json::json!({"name": name, "url": url.as_str(), "directory": directory}),
            );
        }
    }
    entries.sort_by_key(|e| {
        (
            !e["directory"].as_bool().unwrap_or(false),
            e["name"].as_str().unwrap_or("").to_lowercase(),
        )
    });
    Ok(serde_json::json!({"path":path.to_string_lossy(), "url":Url::from_directory_path(&path).unwrap().as_str(), "parent":path.parent().unwrap_or(&path).to_string_lossy(), "entries":entries}).to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn saved_folders_round_trip_and_browse_filters_files() {
        let dir = std::env::temp_dir().join(format!("visuals-presets-{}", std::process::id()));
        std::fs::create_dir_all(dir.join("clips")).unwrap();
        std::fs::write(dir.join("clips/test.GIF"), b"test").unwrap();
        std::fs::write(dir.join("clips/ignored.txt"), b"test").unwrap();
        let item = folder(dir.join("clips").to_str().unwrap()).unwrap();
        save(&dir, &[item.clone()]).unwrap();
        assert_eq!(load(&dir).unwrap()[0].url, item.url);
        let listing: serde_json::Value = serde_json::from_str(&browse(&item.url).unwrap()).unwrap();
        assert_eq!(listing["entries"].as_array().unwrap().len(), 1);
        save(&dir, &[]).unwrap();
        assert!(load(&dir).unwrap().is_empty());
        assert!(browse(dir.join("missing").to_str().unwrap()).is_err());
        std::fs::remove_dir_all(dir).unwrap();
    }
}
