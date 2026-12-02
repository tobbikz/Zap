//! Zap Studio — registers the Zap host kit, then runs the Lyn app under `app/`.
//!
//! Canonical product repo: `~/Projects/zap` (Lyn rewrite). Language alone: `lyn` / `lync`.

use std::env;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

fn main() -> ExitCode {
    zap_host::register();
    let mut args: Vec<String> = env::args().skip(1).collect();
    let mode_check = args.first().map(|s| s.as_str()) == Some("--check");
    if mode_check {
        args.remove(0);
    }

    let default = app_main();
    let path = args
        .first()
        .map(PathBuf::from)
        .unwrap_or(default);

    ExitCode::from(run(&path, mode_check))
}

fn app_main() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../app/app.lyn")
}

fn run(path: &Path, check_only: bool) -> u8 {
    match lyn::check_path(path) {
        Ok(_) => {
            if check_only {
                println!("check ok: {}", path.display());
                return 0;
            }
            let mut out = std::io::stdout();
            match lyn::run_path(path, &mut out) {
                Ok(_) => 0,
                Err(e) => {
                    eprintln!("{e}");
                    1
                }
            }
        }
        Err(e) => {
            eprintln!("{e}");
            1
        }
    }
}
