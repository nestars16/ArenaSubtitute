//! File-based effect packages. Defaults and user packages share this loader.
use serde::{Deserialize, Serialize};
use std::{
    path::{Path, PathBuf},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

#[derive(Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Parameter {
    pub name: String,
    pub min: f32,
    pub max: f32,
    pub default: f32,
    pub step: f32,
}
#[derive(Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Manifest {
    pub id: String,
    pub name: String,
    pub version: u32,
    pub parameters: Vec<Parameter>,
}
#[derive(Clone, Serialize)]
pub struct Effect {
    #[serde(flatten)]
    pub manifest: Manifest,
    pub shader: String,
}

pub fn validate(m: &Manifest) -> Result<(), String> {
    if m.version != 1
        || m.id.is_empty()
        || !m.id.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-')
        || m.name.trim().is_empty()
    {
        return Err("Expected version 1, a name, and an alphanumeric/hyphen id".into());
    }
    if m.parameters.len() > 4 {
        return Err("At most four parameters (p0–p3) are supported".into());
    }
    for p in &m.parameters {
        if p.name.is_empty()
            || ![p.min, p.max, p.default, p.step]
                .iter()
                .all(|v| v.is_finite())
            || p.min >= p.max
            || p.default < p.min
            || p.default > p.max
            || p.step <= 0.0
        {
            return Err(format!("Invalid range/default for {}", p.name));
        }
    }
    Ok(())
}
fn hash(bytes: &[u8]) -> u64 {
    bytes.iter().fold(0xcbf29ce484222325, |h, b| {
        (h ^ u64::from(*b)).wrapping_mul(0x100000001b3)
    })
}
fn compiler() -> PathBuf {
    std::env::var_os("QSB")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            let debian = PathBuf::from("/usr/lib/qt6/bin/qsb");
            if debian.is_file() {
                debian
            } else {
                PathBuf::from("qsb")
            }
        })
}
fn shader(dir: &Path, cache: &Path) -> Result<String, String> {
    let source = dir.join("effect.frag");
    let bytes = std::fs::read(&source).map_err(|e| e.to_string())?;
    if bytes.len() > 1024 * 1024 {
        return Err("Shader exceeds 1 MiB".into());
    }
    let bundled = dir.join("effect.frag.qsb");
    if bundled.is_file()
        && std::fs::read(dir.join("compiled-source.frag"))
            .ok()
            .as_ref()
            == Some(&bytes)
    {
        return Ok(url::Url::from_file_path(bundled)
            .map_err(|_| "Invalid package path")?
            .to_string());
    }
    let qsb = compiler();
    let version = Command::new(&qsb)
        .arg("--version")
        .output()
        .map_err(|e| format!("Cannot start qsb: {e}"))?;
    let key = hash(
        &[
            bytes.as_slice(),
            &version.stdout,
            &version.stderr,
            b"abi1-glsl100es120150-hlsl50-msl12",
        ]
        .concat(),
    );
    std::fs::create_dir_all(cache).map_err(|e| e.to_string())?;
    let output = cache.join(format!("{key:016x}.qsb"));
    if !output.exists() {
        let temp = cache.join(format!("{key:016x}-{}.partial.qsb", std::process::id()));
        let log = cache.join(format!("{key:016x}-{}.log", std::process::id()));
        let err_file = std::fs::File::create(&log).map_err(|e| e.to_string())?;
        let mut child = Command::new(qsb)
            .args([
                "--glsl",
                "100 es,120,150",
                "--hlsl",
                "50",
                "--msl",
                "12",
                "-o",
            ])
            .arg(&temp)
            .arg(&source)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(err_file)
            .spawn()
            .map_err(|e| e.to_string())?;
        let deadline = Instant::now() + Duration::from_secs(15);
        let success = loop {
            if let Some(status) = child.try_wait().map_err(|e| e.to_string())? {
                break status.success();
            }
            if Instant::now() > deadline {
                let _ = child.kill();
                let _ = child.wait();
                break false;
            }
            std::thread::sleep(Duration::from_millis(20));
        };
        let message = std::fs::read_to_string(&log).unwrap_or_default();
        let _ = std::fs::remove_file(&log);
        if !success {
            let _ = std::fs::remove_file(temp);
            return Err(format!(
                "Shader compilation failed or timed out: {}",
                message.chars().take(1500).collect::<String>()
            ));
        }
        std::fs::rename(temp, &output).map_err(|e| e.to_string())?;
    }
    Ok(url::Url::from_file_path(output)
        .map_err(|_| "Invalid cache path")?
        .to_string())
}
pub fn discover(roots: &[PathBuf], cache: &Path) -> (Vec<Effect>, Vec<String>) {
    let mut effects = Vec::new();
    let mut errors = Vec::new();
    for root in roots {
        let entries = match std::fs::read_dir(root) {
            Ok(e) => e,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
            Err(e) => {
                errors.push(e.to_string());
                continue;
            }
        };
        let mut dirs: Vec<_> = entries
            .filter_map(Result::ok)
            .map(|e| e.path())
            .filter(|p| p.join("effect.json").is_file())
            .collect();
        dirs.sort();
        for dir in dirs {
            let result = (|| {
                let manifest: Manifest = serde_json::from_slice(
                    &std::fs::read(dir.join("effect.json")).map_err(|e| e.to_string())?,
                )
                .map_err(|e| e.to_string())?;
                validate(&manifest)?;
                let shader = shader(&dir, cache)?;
                Ok::<_, String>(Effect { manifest, shader })
            })();
            match result {
                Ok(effect) => {
                    // A user package can override a default by id.
                    effects.retain(|old: &Effect| old.manifest.id != effect.manifest.id);
                    effects.push(effect);
                }
                Err(e) => errors.push(format!("{}: {e}", dir.display())),
            }
        }
    }
    (effects, errors)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn custom_shader_compiles_caches_and_bad_source_is_reported() {
        let root = std::env::temp_dir().join(format!("visuals-shader-test-{}", std::process::id()));
        let package = root.join("packages/invert");
        let cache = root.join("cache");
        std::fs::create_dir_all(&package).unwrap();
        std::fs::write(
            package.join("effect.json"),
            include_str!("../effects/invert/effect.json"),
        )
        .unwrap();
        std::fs::write(
            package.join("effect.frag"),
            include_str!("../effects/invert/effect.frag"),
        )
        .unwrap();
        let (first, errors) = discover(&[root.join("packages")], &cache);
        assert!(errors.is_empty(), "{errors:?}");
        assert_eq!(first.len(), 1);
        let (second, errors) = discover(&[root.join("packages")], &cache);
        assert!(errors.is_empty());
        assert_eq!(first[0].shader, second[0].shader);
        std::fs::write(package.join("effect.frag"), "this is not GLSL").unwrap();
        let (bad, errors) = discover(&[root.join("packages")], &cache);
        assert!(bad.is_empty());
        assert_eq!(errors.len(), 1);
        assert!(url::Url::parse(&first[0].shader)
            .unwrap()
            .to_file_path()
            .unwrap()
            .exists());
        std::fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn validates_control_ranges_and_version() {
        let mut m = Manifest {
            id: "test".into(),
            name: "Test".into(),
            version: 1,
            parameters: vec![Parameter {
                name: "Size".into(),
                min: 0.,
                max: 1.,
                default: 0.5,
                step: 0.1,
            }],
        };
        assert!(validate(&m).is_ok());
        m.parameters[0].default = 2.;
        assert!(validate(&m).is_err());
        m.parameters.clear();
        m.version = 2;
        assert!(validate(&m).is_err());
    }
}
