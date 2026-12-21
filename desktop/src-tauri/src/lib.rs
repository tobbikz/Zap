use serde_json::{json, Value};
use std::io::{BufRead, BufReader, Write};
use std::net::TcpStream;
use std::time::Duration;

#[tauri::command]
fn lattice_intent(host: String, port: u16, message: Value) -> Result<Value, String> {
    let addr = format!("{host}:{port}");
    let mut stream = TcpStream::connect_timeout(
        &addr
            .parse()
            .map_err(|e| format!("bad address {addr}: {e}"))?,
        Duration::from_secs(3),
    )
    .map_err(|e| {
        format!(
            "cannot reach Lattice daemon at {addr} ({e}). Start: lattice daemon --port {port}"
        )
    })?;
    stream
        .set_read_timeout(Some(Duration::from_secs(30)))
        .ok();
    stream
        .set_write_timeout(Some(Duration::from_secs(10)))
        .ok();

    let line = serde_json::to_string(&message).map_err(|e| e.to_string())?;
    stream
        .write_all(format!("{line}\n").as_bytes())
        .map_err(|e| format!("write: {e}"))?;
    stream.flush().map_err(|e| format!("flush: {e}"))?;

    let mut reader = BufReader::new(stream);
    let mut reply = String::new();
    reader
        .read_line(&mut reply)
        .map_err(|e| format!("read: {e}"))?;
    if reply.trim().is_empty() {
        return Err("empty reply from latticed".into());
    }
    serde_json::from_str(reply.trim()).map_err(|e| format!("bad JSON reply: {e} · {reply}"))
}

#[tauri::command]
fn lattice_ping(host: String, port: u16) -> Result<Value, String> {
    lattice_intent(host, port, json!({"kind": "chat.ping"}))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_shell::init())
        .invoke_handler(tauri::generate_handler![lattice_intent, lattice_ping])
        .run(tauri::generate_context!())
        .expect("error while running Zap desktop");
}
