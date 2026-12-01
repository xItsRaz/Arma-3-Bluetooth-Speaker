//! Starts a Spotify Connect device through the extension, outside Arma, and prints every callback.
//! `cargo run --release --example spotify_probe -- "Device name" [seconds] [link]`
//! With "link" it opens the browser login first.
use arma_rs::testing::Result as Handled;
use std::time::{Duration, Instant};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let name = args.get(1).cloned().unwrap_or_else(|| "Arma Speaker probe".into());
    let seconds: u64 = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(60);
    let ext = btspk_speaker_x64::init().testing();
    println!("init: {:?}", ext.call("init", None).0);
    println!("linked: {:?}", ext.call("spotify_linked", None).0);
    if args.get(3).map(String::as_str) == Some("link") {
        println!("link: {:?}", ext.call("spotify_link", None).0);
    }
    let a = |v: &[&str]| Some(v.iter().map(|s| s.to_string()).collect::<Vec<_>>());
    let _ = ext.call("listener", a(&["0", "0", "0", "0", "1", "0"]));
    println!("start: {:?}", ext.call("spotify_start", a(&["\"probe\"", &format!("\"{name}\""), "0.5", "75", "0", "2", "0"])));
    println!("cmd before connect: {:?}", ext.call("spotify_cmd", a(&["\"probe\"", "\"play\"", "\"\""])).0);
    println!("start again (same name): {:?}", ext.call("spotify_start", a(&["\"probe\"", &format!("\"{name}\""), "0.5", "75", "0", "2", "0"])).0);
    println!("follow: {:?}", ext.call("spotify_follow", a(&["\"other\"", "\"spotify:track:4uLU6hMCjMI75M1A2tKUQC\"", "1000", "true", "0.5", "75", "0", "2", "0"])).0);
    let end = Instant::now() + Duration::from_secs(seconds);
    while Instant::now() < end {
        let r: Handled<(), ()> = ext.callback_handler(
            |name, function, data| {
                println!("[{:>5.1}s] {name} {function} {data:?}", seconds as f32 - (end - Instant::now()).as_secs_f32());
                Handled::Continue
            },
            end - Instant::now(),
        );
        let _ = r;
        let level = ext.call("level", a(&["\"probe\""])).0;
        println!("level {level}");
    }
    println!("stop: {:?}", ext.call("spotify_stop", a(&["\"probe\""])).0);
    let _: Handled<(), ()> = ext.callback_handler(|_, f, d| { println!("after stop: {f} {d:?}"); Handled::Continue }, Duration::from_secs(4));
}
