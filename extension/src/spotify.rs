//! Spotify (phase 8), through librespot.
//!
//! - **Host device**: a speaker set to Spotify becomes a Spotify Connect device. It shows up in the
//!   Spotify app's device list (through the account once it is linked, and on the same Wi-Fi
//!   through zeroconf). Its audio goes into the 3D mixer as a stream voice with the speaker's id.
//! - **Link**: a one-time browser login (OAuth). librespot keeps reusable credentials in
//!   `%LOCALAPPDATA%\BluetoothSpeaker\spotify`, so later sessions log in by themselves.
//! - **Listen Together**: other players never get the host's audio. The server shares the track
//!   and position, and each player with a linked Premium account plays it from their own account
//!   (`follow`).
//!
//! Callbacks (function | data, fields split by `|`):
//!   `sp_status` id|state|detail     state = waiting, connected, client, error, unavailable, stopped
//!   `sp_track`  id|uri|title|artist|duration_ms
//!   `sp_state`  id|uri|playing(0/1)|position_ms
//!   `sp_linked` ok|user  or  error|reason

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use futures_util::StreamExt;
use librespot_connect::{ConnectConfig, LoadRequest, LoadRequestOptions, Spirc};
use librespot_core::authentication::Credentials;
use librespot_core::cache::Cache;
use librespot_core::config::{DeviceType, SessionConfig};
use librespot_core::session::Session;
use librespot_core::SpotifyUri;
use librespot_discovery::Discovery;
use librespot_metadata::audio::UniqueFields;
use librespot_playback::audio_backend::{Sink, SinkResult};
use librespot_playback::config::PlayerConfig;
use librespot_playback::convert::Converter;
use librespot_playback::decoder::AudioPacket;
use librespot_playback::mixer::softmixer::SoftMixer;
use librespot_playback::mixer::{Mixer, MixerConfig};
use librespot_playback::player::{Player, PlayerEvent};
use tokio::runtime::Runtime;
use tokio::sync::Notify;

use crate::mixer::{StreamBuffer, VoiceParams};
use crate::{emit, engine};

/// Audio queued ahead of the mixer (seconds). Short, so pause and skip feel immediate.
const QUEUE_SECONDS: f32 = 0.25;
/// Where the browser login sends you back to (the port librespot itself uses).
const OAUTH_REDIRECT: &str = "http://127.0.0.1:5588/login";
const OAUTH_SCOPES: &[&str] = &[
    "app-remote-control",
    "playlist-read",
    "playlist-read-collaborative",
    "playlist-read-private",
    "streaming",
    "user-library-read",
    "user-modify-playback-state",
    "user-read-currently-playing",
    "user-read-playback-position",
    "user-read-playback-state",
    "user-read-private",
    "user-read-recently-played",
    "user-top-read",
];

fn runtime() -> &'static Runtime {
    static RUNTIME: OnceLock<Runtime> = OnceLock::new();
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .thread_name("btspk-spotify")
            .enable_all()
            .build()
            .expect("tokio runtime")
    })
}

fn cache_dir() -> PathBuf {
    std::env::var_os("LOCALAPPDATA")
        .map(PathBuf::from)
        .unwrap_or_else(std::env::temp_dir)
        .join("BluetoothSpeaker")
        .join("spotify")
}

fn cache() -> Option<Cache> {
    let dir = cache_dir();
    // Audio cache: up to 1 GB of recently played tracks, so replays and skips load fast
    Cache::new(Some(dir.clone()), Some(dir.clone()), Some(dir.join("audio")), Some(1 << 30)).ok()
}

pub fn is_linked() -> bool {
    cache().and_then(|c| c.credentials()).is_some()
}

/// Forgets the linked account on this PC.
pub fn unlink() {
    let _ = std::fs::remove_file(cache_dir().join("credentials.json"));
}

/// Stable id per device name, so the phone remembers the speaker between missions.
fn device_id(name: &str) -> String {
    // FNV-1a, twice with different seeds: 32 hex characters
    let hash = |seed: u64| {
        name.bytes().fold(seed, |h, b| (h ^ b as u64).wrapping_mul(0x0100_0000_01b3))
    };
    format!("{:016x}{:016x}", hash(0xcbf2_9ce4_8422_2325), hash(0x8422_2325_cbf2_9ce4 ^ 0x6274_7370_6b))
}

/// Separators in titles would break the `|` fields.
fn clean(text: &str) -> String {
    text.replace('|', "/")
}

/// `https://open.spotify.com/intl-de/album/ID?si=...` or `spotify:album:ID` -> `spotify:album:ID`.
pub fn parse_link(link: &str) -> Option<String> {
    let link = link.trim();
    if let Some(rest) = link.strip_prefix("spotify:") {
        return (rest.split(':').count() >= 2).then(|| link.to_string());
    }
    let path = link.split("open.spotify.com/").nth(1)?;
    let path = path.split(['?', '#']).next()?;
    let mut parts = path.split('/').filter(|p| !p.is_empty() && !p.starts_with("intl-"));
    let kind = parts.next()?;
    let id = parts.next()?;
    let kinds = ["track", "album", "playlist", "artist", "episode", "show"];
    (kinds.contains(&kind) && id.chars().all(|c| c.is_ascii_alphanumeric())).then(|| format!("spotify:{kind}:{id}"))
}

// ---------------------------------------------------------------------------------------------
// Audio from librespot into the mixer

/// librespot's audio output: stereo 44.1 kHz in, mono at the mixer's rate out, into a stream
/// buffer. Blocks while enough is queued, which keeps librespot playing in real time.
struct MixerSink {
    buffer: Arc<StreamBuffer>,
    step: f64,
    /// Position in the input between the previous sample and the next chunk (linear resampling).
    time: f64,
    previous: f32,
    max_queue: usize,
}

impl MixerSink {
    fn new(buffer: Arc<StreamBuffer>, rate: u32) -> Self {
        Self {
            buffer,
            step: librespot_playback::SAMPLE_RATE as f64 / rate as f64,
            time: 0.0,
            previous: 0.0,
            max_queue: (QUEUE_SECONDS * rate as f32) as usize,
        }
    }
}

impl Sink for MixerSink {
    fn write(&mut self, packet: AudioPacket, _: &mut Converter) -> SinkResult<()> {
        let AudioPacket::Samples(samples) = packet else {
            return Ok(());
        };
        if self.buffer.is_closed() {
            return Ok(()); // nobody listens any more: drop it
        }
        let mut input = Vec::with_capacity(samples.len() / 2 + 1);
        input.push(self.previous);
        input.extend(samples.chunks_exact(2).map(|lr| ((lr[0] + lr[1]) * 0.5) as f32));
        let mut out = Vec::with_capacity((input.len() as f64 / self.step) as usize + 2);
        while self.time + 1.0 < input.len() as f64 {
            let i = self.time as usize;
            let fraction = (self.time - i as f64) as f32;
            out.push(input[i] + (input[i + 1] - input[i]) * fraction);
            self.time += self.step;
        }
        self.time -= (input.len() - 1) as f64;
        self.previous = *input.last().unwrap_or(&0.0);

        while self.buffer.len() > self.max_queue && !self.buffer.is_closed() {
            std::thread::sleep(Duration::from_millis(5));
        }
        self.buffer.push(&out);
        Ok(())
    }
}

fn new_player(session: Session, buffer: Arc<StreamBuffer>, rate: u32, volume: &Arc<SoftMixer>) -> Arc<Player> {
    let config = PlayerConfig { normalisation: true, ..PlayerConfig::default() };
    Player::new(config, session, volume.get_soft_volume(), move || Box::new(MixerSink::new(buffer, rate)))
}

/// Turns player events into callbacks. Pause, seek and new tracks drop the queued audio.
fn forward_events(id: String, player: &Arc<Player>, buffer: Arc<StreamBuffer>) {
    let mut events = player.get_player_event_channel();
    runtime().spawn(async move {
        let mut playing = false;
        let mut uri = String::new();
        let state = |id: &str, uri: &str, playing: bool, position: u32| {
            emit("sp_state", format!("{id}|{uri}|{}|{position}", playing as u8));
        };
        while let Some(event) = events.recv().await {
            match event {
                PlayerEvent::TrackChanged { audio_item } => {
                    let artist = match &audio_item.unique_fields {
                        UniqueFields::Track { artists, .. } => artists.iter().map(|a| a.name.as_str()).collect::<Vec<_>>().join(", "),
                        UniqueFields::Episode { show_name, .. } => show_name.clone(),
                        UniqueFields::Local { artists, .. } => artists.clone().unwrap_or_default(),
                    };
                    uri = audio_item.uri.clone();
                    emit("sp_track", format!("{id}|{}|{}|{}|{}", audio_item.uri, clean(&audio_item.name), clean(&artist), audio_item.duration_ms));
                }
                PlayerEvent::Loading { track_id, .. } => {
                    buffer.clear();
                    uri = track_id.to_uri().unwrap_or_default();
                }
                PlayerEvent::Playing { track_id, position_ms, .. } => {
                    playing = true;
                    uri = track_id.to_uri().unwrap_or(uri);
                    state(&id, &uri, true, position_ms);
                }
                PlayerEvent::Paused { track_id, position_ms, .. } => {
                    buffer.clear();
                    playing = false;
                    uri = track_id.to_uri().unwrap_or(uri);
                    state(&id, &uri, false, position_ms);
                }
                PlayerEvent::Stopped { .. } => {
                    buffer.clear();
                    playing = false;
                    state(&id, &uri, false, 0);
                }
                PlayerEvent::Seeked { position_ms, .. } => {
                    buffer.clear();
                    state(&id, &uri, playing, position_ms);
                }
                PlayerEvent::PositionCorrection { position_ms, .. } => state(&id, &uri, playing, position_ms),
                PlayerEvent::Unavailable { track_id, .. } => {
                    emit("sp_status", format!("{id}|unavailable|{}", track_id.to_uri().unwrap_or_default()));
                }
                PlayerEvent::SessionConnected { user_name, .. } => emit("sp_status", format!("{id}|connected|{}", clean(&user_name))),
                PlayerEvent::SessionClientChanged { client_name, .. } => emit("sp_status", format!("{id}|client|{}", clean(&client_name))),
                _ => {}
            }
        }
    });
}

// ---------------------------------------------------------------------------------------------
// Host devices (Spotify Connect)

struct Device {
    name: String,
    buffer: Arc<StreamBuffer>,
    stop: Arc<Notify>,
    stopped: Arc<AtomicBool>,
    spirc: Arc<Mutex<Option<Spirc>>>,
}

fn devices() -> &'static Mutex<HashMap<String, Device>> {
    static DEVICES: OnceLock<Mutex<HashMap<String, Device>>> = OnceLock::new();
    DEVICES.get_or_init(Default::default)
}

/// Starts the Connect device for a speaker (or keeps the one already running with that name).
pub fn start(id: &str, name: &str, params: VoiceParams) -> Result<(), String> {
    let engine = engine::engine()?;
    let mut devices = devices().lock().unwrap();
    if let Some(device) = devices.get(id) {
        // Same device and its voice still in the mixer: nothing to do. Otherwise (renamed, or the
        // voice was cleared and its buffer closed) the device is rebuilt below.
        if device.name == name && !device.stopped.load(Ordering::Relaxed) && engine.mixer().has_voice(id) {
            return Ok(());
        }
    }
    if let Some(old) = devices.remove(id) {
        shutdown(old);
    }
    stop_follow(id);

    let buffer = Arc::new(StreamBuffer::default());
    engine.mixer().play_stream(id, buffer.clone(), params);
    let device = Device {
        name: name.to_string(),
        buffer: buffer.clone(),
        stop: Arc::new(Notify::new()),
        stopped: Arc::new(AtomicBool::new(false)),
        spirc: Arc::new(Mutex::new(None)),
    };
    let task = (id.to_string(), name.to_string(), buffer, device.stop.clone(), device.stopped.clone(), device.spirc.clone(), engine.sample_rate);
    devices.insert(id.to_string(), device);
    runtime().spawn(async move {
        let (id, name, buffer, stop, stopped, spirc, rate) = task;
        run_device(&id, &name, buffer, stop, spirc, rate).await;
        stopped.store(true, Ordering::Relaxed);
    });
    Ok(())
}

fn shutdown(device: Device) {
    device.stopped.store(true, Ordering::Relaxed);
    device.buffer.close();
    device.stop.notify_one();
}

pub fn stop(id: &str) {
    if let Some(device) = devices().lock().unwrap().remove(id) {
        shutdown(device);
    }
    stop_follow(id);
    if let Ok(e) = engine::engine() {
        e.mixer().stop(id);
    }
}

pub fn stop_all() {
    let ids: Vec<String> = devices().lock().unwrap().keys().cloned().collect();
    let followers: Vec<String> = followers().lock().unwrap().keys().cloned().collect();
    for id in ids.iter().chain(followers.iter()) {
        stop(id);
    }
}

/// Phone-style controls from the game: play, pause, next, prev, load (arg = link or URI).
pub fn control(id: &str, action: &str, arg: &str) -> Result<(), String> {
    let devices = devices().lock().unwrap();
    let device = devices.get(id).ok_or("no Spotify device for this speaker")?;
    let spirc = device.spirc.lock().unwrap();
    let spirc = spirc.as_ref().ok_or("not connected to Spotify yet")?;
    let result = match action {
        "play" => spirc.activate().and_then(|_| spirc.play()),
        "pause" => spirc.pause(),
        "next" => spirc.next(),
        "prev" => spirc.prev(),
        "load" => {
            let uri = parse_link(arg).ok_or("not a Spotify link")?;
            let options = LoadRequestOptions { start_playing: true, ..Default::default() };
            let request = if uri.starts_with("spotify:track:") || uri.starts_with("spotify:episode:") {
                LoadRequest::from_tracks(vec![uri], options)
            } else {
                LoadRequest::from_context_uri(uri, options)
            };
            spirc.activate().and_then(|_| spirc.load(request))
        }
        other => return Err(format!("unknown action {other}")),
    };
    result.map_err(|e| e.to_string())
}

async fn run_device(id: &str, name: &str, buffer: Arc<StreamBuffer>, stop: Arc<Notify>, spirc_slot: Arc<Mutex<Option<Spirc>>>, rate: u32) {
    let device_id = device_id(name);
    let session_config = SessionConfig { device_id: device_id.clone(), ..SessionConfig::default() };
    let connect_config = ConnectConfig { name: name.to_string(), device_type: DeviceType::Speaker, ..ConnectConfig::default() };
    let cache = cache();
    let mut credentials = cache.as_ref().and_then(Cache::credentials);

    // Zeroconf: the phone finds the speaker on the same network even before the account is linked
    let mut discovery = match Discovery::builder(device_id.clone(), session_config.client_id.clone())
        .name(name.to_string())
        .device_type(DeviceType::Speaker)
        .launch()
    {
        Ok(d) => Some(d),
        Err(e) => {
            emit("sp_status", format!("{id}|nodiscovery|{}", clean(&e.to_string())));
            None
        }
    };
    if credentials.is_none() {
        emit("sp_status", format!("{id}|waiting|{}", clean(name)));
    }

    let volume = match SoftMixer::open(MixerConfig::default()) {
        Ok(m) => Arc::new(m),
        Err(e) => {
            emit("sp_status", format!("{id}|error|{}", clean(&e.to_string())));
            return;
        }
    };
    // The game sets the loudness; the phone's slider starts at full
    volume.set_volume(u16::MAX);
    let mut session = Session::new(session_config.clone(), cache.clone());
    let player = new_player(session.clone(), buffer.clone(), rate, &volume);
    forward_events(id.to_string(), &player, buffer.clone());

    let mut connecting = credentials.is_some();
    let mut spirc_task: Option<std::pin::Pin<Box<dyn std::future::Future<Output = ()> + Send>>> = None;
    let mut failures = 0u32;

    loop {
        tokio::select! {
            _ = stop.notified() => break,
            new = async { discovery.as_mut().unwrap().next().await }, if discovery.is_some() => {
                match new {
                    Some(c) => {
                        if let Some(cache) = &cache { cache.save_credentials(&c); }
                        credentials = Some(c);
                        if let Some(s) = spirc_slot.lock().unwrap().take() { let _ = s.shutdown(); }
                        if let Some(task) = spirc_task.take() { tokio::spawn(task); }
                        if !session.is_invalid() { session.shutdown(); }
                        failures = 0;
                        connecting = true;
                    }
                    None => discovery = None,
                }
            },
            _ = async {}, if connecting => {
                connecting = false;
                if session.is_invalid() {
                    session = Session::new(session_config.clone(), cache.clone());
                    player.set_session(session.clone());
                }
                let creds = credentials.clone().unwrap_or_default();
                match Spirc::new(connect_config.clone(), session.clone(), creds, player.clone(), volume.clone()).await {
                    Ok((spirc, task)) => {
                        *spirc_slot.lock().unwrap() = Some(spirc);
                        spirc_task = Some(Box::pin(task));
                        failures = 0;
                        emit("sp_status", format!("{id}|connected|{}", clean(&session.username())));
                    }
                    Err(e) => {
                        failures += 1;
                        emit("sp_status", format!("{id}|error|{}", clean(&e.to_string())));
                        if failures < 4 {
                            tokio::time::sleep(Duration::from_secs(3 * failures as u64)).await;
                            session = Session::new(session_config.clone(), cache.clone());
                            player.set_session(session.clone());
                            connecting = true;
                        } else if discovery.is_some() {
                            emit("sp_status", format!("{id}|waiting|{}", clean(name)));
                        }
                    }
                }
            },
            _ = async { spirc_task.as_mut().unwrap().await }, if spirc_task.is_some() => {
                // Connection lost: reconnect a few times, then wait for the phone
                spirc_task = None;
                spirc_slot.lock().unwrap().take();
                failures += 1;
                if failures < 6 && credentials.is_some() {
                    tokio::time::sleep(Duration::from_secs(2)).await;
                    if !session.is_invalid() { session.shutdown(); }
                    connecting = true;
                }
            },
        }
    }

    if let Some(s) = spirc_slot.lock().unwrap().take() {
        let _ = s.shutdown();
    }
    if let Some(task) = spirc_task.take() {
        let _ = tokio::time::timeout(Duration::from_secs(3), task).await;
    }
    player.stop();
    if !session.is_invalid() {
        session.shutdown();
    }
    if let Some(d) = discovery {
        let _ = tokio::time::timeout(Duration::from_secs(2), d.shutdown()).await;
    }
    emit("sp_status", format!("{id}|stopped|"));
}

// ---------------------------------------------------------------------------------------------
// Listen Together: play the host's track from this player's own account

struct Follower {
    player: Arc<Player>,
    uri: String,
}

fn followers() -> &'static Mutex<HashMap<String, Follower>> {
    static FOLLOWERS: OnceLock<Mutex<HashMap<String, Follower>>> = OnceLock::new();
    FOLLOWERS.get_or_init(Default::default)
}

/// One session for all followed speakers, logged in with this PC's linked account.
fn follow_session() -> Result<Session, String> {
    static SESSION: Mutex<Option<Session>> = Mutex::new(None);
    let mut slot = SESSION.lock().unwrap();
    if let Some(s) = slot.as_ref().filter(|s| !s.is_invalid()) {
        return Ok(s.clone());
    }
    let cache = cache();
    let credentials = cache.as_ref().and_then(Cache::credentials).ok_or("Spotify is not linked on this PC")?;
    let session = Session::new(SessionConfig::default(), cache);
    runtime().block_on(session.connect(credentials, true)).map_err(|e| e.to_string())?;
    *slot = Some(session.clone());
    Ok(session)
}

/// Plays `uri` from `position_ms` (paused if `playing` is false) for a speaker someone else hosts.
pub fn follow(id: &str, uri: &str, position_ms: u32, playing: bool, params: VoiceParams) -> Result<(), String> {
    let engine = engine::engine()?;
    let track = SpotifyUri::from_uri(uri).map_err(|e| e.to_string())?;
    {
        let mut followers = followers().lock().unwrap();
        if let Some(f) = followers.get_mut(id) {
            if engine.mixer().has_voice(id) {
                if f.uri == uri {
                    f.player.seek(position_ms);
                    if playing { f.player.play() } else { f.player.pause() }
                } else {
                    f.uri = uri.to_string();
                    f.player.load(track, playing, position_ms);
                }
                return Ok(());
            }
            let old = followers.remove(id).unwrap();
            old.player.stop();
        }
    }
    let id = id.to_string();
    let uri = uri.to_string();
    // Logging in takes a moment: do it off the game's thread
    std::thread::spawn(move || {
        let started = std::time::Instant::now();
        let session = match follow_session() {
            Ok(s) => s,
            Err(e) => return emit("sp_status", format!("{id}|error|{}", clean(&e))),
        };
        let buffer = Arc::new(StreamBuffer::default());
        let Ok(volume) = SoftMixer::open(MixerConfig::default()) else { return };
        let volume = Arc::new(volume);
        volume.set_volume(u16::MAX);
        let _guard = runtime().enter();
        let player = new_player(session, buffer.clone(), engine.sample_rate, &volume);
        forward_events(id.clone(), &player, buffer.clone());
        engine.mixer().play_stream(&id, buffer, params);
        // Catch up for the time the login took
        let position = if playing { position_ms + started.elapsed().as_millis() as u32 } else { position_ms };
        player.load(track, playing, position);
        followers().lock().unwrap().insert(id, Follower { player, uri });
    });
    Ok(())
}

fn stop_follow(id: &str) {
    if let Some(f) = followers().lock().unwrap().remove(id) {
        f.player.stop();
    }
}

// ---------------------------------------------------------------------------------------------
// Linking the account

/// Opens the Spotify login in the browser; the answer comes back as the `sp_linked` callback.
pub fn link() {
    static BUSY: AtomicBool = AtomicBool::new(false);
    if BUSY.swap(true, Ordering::SeqCst) {
        return;
    }
    std::thread::spawn(|| {
        let result = (|| -> Result<String, String> {
            let config = SessionConfig::default();
            let page = "<html><body style=\"font-family:sans-serif;text-align:center;margin-top:20%\"><h2>Spotify is linked.</h2><p>You can close this tab and go back to Arma.</p></body></html>";
            let client = librespot_oauth::OAuthClientBuilder::new(&config.client_id, OAUTH_REDIRECT, OAUTH_SCOPES.to_vec())
                .open_in_browser()
                .with_custom_message(page)
                .build()
                .map_err(|e| e.to_string())?;
            let token = client.get_access_token().map_err(|e| e.to_string())?;
            let session = Session::new(config, cache());
            runtime()
                .block_on(session.connect(Credentials::with_access_token(token.access_token), true))
                .map_err(|e| e.to_string())?;
            let user = session.username();
            session.shutdown();
            Ok(user)
        })();
        match result {
            Ok(user) => emit("sp_linked", format!("ok|{}", clean(&user))),
            Err(e) => emit("sp_linked", format!("error|{}", clean(&e))),
        }
        BUSY.store(false, Ordering::SeqCst);
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn links_become_uris() {
        assert_eq!(parse_link("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=abc").as_deref(), Some("spotify:track:4uLU6hMCjMI75M1A2tKUQC"));
        assert_eq!(parse_link("https://open.spotify.com/intl-de/album/1DFixLWuPkv3KT3TnV35m3").as_deref(), Some("spotify:album:1DFixLWuPkv3KT3TnV35m3"));
        assert_eq!(parse_link(" spotify:playlist:37i9dQZF1DXcBWIGoYBM5M ").as_deref(), Some("spotify:playlist:37i9dQZF1DXcBWIGoYBM5M"));
        assert_eq!(parse_link("https://example.com/track/x"), None);
        assert_eq!(parse_link("https://open.spotify.com/user/abc"), None);
    }

    #[test]
    fn device_ids_are_stable_and_differ_by_name() {
        assert_eq!(device_id("Arma Speaker"), device_id("Arma Speaker"));
        assert_ne!(device_id("Arma Speaker"), device_id("Arma Speaker 2"));
        assert_eq!(device_id("x").len(), 32);
    }

    #[test]
    fn sink_resamples_to_the_mixer_rate() {
        let buffer = Arc::new(StreamBuffer::default());
        let mut sink = MixerSink::new(buffer.clone(), 48000);
        sink.max_queue = usize::MAX;
        let mut converter = Converter::new(None);
        // One second of stereo at 44.1 kHz, in packets
        for _ in 0..10 {
            sink.write(AudioPacket::Samples(vec![0.5; 8820]), &mut converter).unwrap();
        }
        let len = buffer.len() as i64;
        assert!((len - 48000).abs() < 10, "{len}");
    }
}
