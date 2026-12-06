use anyhow::{bail, ensure, Context, Result};
use std::{ffi::OsString, fs, io, io::Write, path::Path, thread};
use whisper_rs::{FullParams, SamplingStrategy, WhisperContext, WhisperContextParameters};

const SAMPLE_RATE: u32 = 16_000;
const MAX_AUDIO_MINUTES: u32 = 30;
const MAX_SAMPLES: u32 = SAMPLE_RATE * 60 * MAX_AUDIO_MINUTES;
const MAX_WAV_BYTES: u64 = MAX_SAMPLES as u64 * 2 + 1024 * 1024;
const MAX_MODEL_BYTES: u64 = 512 * 1024 * 1024;

pub fn run(args: &[OsString]) -> Result<()> {
    let [model_path, wav_path, language] = args else {
        bail!("usage: scrollable voice-local MODEL_PATH WAV_PATH LANGUAGE");
    };
    let language = match language.to_str() {
        Some(language @ ("auto" | "en" | "es" | "fr" | "de" | "hi")) => language,
        _ => bail!("language must be auto, en, es, fr, de, or hi"),
    };
    let model_path = Path::new(model_path);
    let wav_path = Path::new(wav_path);
    check_file(model_path, "Whisper model", MAX_MODEL_BYTES)?;
    let samples = read_wav(wav_path)?;

    let threads = thread::available_parallelism().map_or(1, |count| count.get().min(4));
    // Set the Accelerate thread limit before Whisper starts worker threads.
    std::env::set_var("VECLIB_MAXIMUM_THREADS", "1");
    let mut context_params = WhisperContextParameters::default();
    context_params.use_gpu(false);
    let model = WhisperContext::new_with_params(model_path, context_params)
        .with_context(|| format!("load Whisper model {}", model_path.display()))?;
    let language = match (language, model.is_multilingual()) {
        ("auto", true) => None,
        ("auto" | "en", false) => Some("en"),
        (language, true) => Some(language),
        _ => bail!("language {language} requires a multilingual Whisper model"),
    };

    let mut params = FullParams::new(SamplingStrategy::Greedy { best_of: 1 });
    params.set_n_threads(threads as i32);
    params.set_language(language);
    params.set_print_special(false);
    params.set_print_progress(false);
    params.set_print_realtime(false);
    params.set_print_timestamps(false);

    let mut state = model.create_state().context("initialize Whisper decoder")?;
    state.full(params, &samples).context("transcribe WAV")?;
    let mut transcript = Vec::new();
    for segment in state.as_iter() {
        transcript.extend_from_slice(segment.to_bytes().context("read transcript segment")?);
    }
    let text = std::str::from_utf8(&transcript)
        .context("decode transcript as UTF-8")?
        .trim();
    let mut stdout = io::stdout().lock();
    if !text.is_empty() {
        writeln!(stdout, "{text}").context("write transcript")?;
    }
    stdout.flush().context("flush transcript")
}

fn read_wav(path: &Path) -> Result<Vec<f32>> {
    check_file(path, "WAV", MAX_WAV_BYTES)?;
    let mut wav =
        hound::WavReader::open(path).with_context(|| format!("open WAV {}", path.display()))?;
    let spec = wav.spec();
    ensure!(
        spec.channels == 1
            && spec.sample_rate == SAMPLE_RATE
            && spec.bits_per_sample == 16
            && spec.sample_format == hound::SampleFormat::Int,
        "WAV must contain 16 kHz mono signed 16-bit PCM"
    );
    ensure!(wav.duration() > 0, "WAV contains no samples");
    ensure!(
        wav.duration() <= MAX_SAMPLES,
        "WAV exceeds {MAX_AUDIO_MINUTES} minutes"
    );
    wav.samples::<i16>()
        .map(|sample| sample.map(|sample| f32::from(sample) / 32_768.0))
        .collect::<Result<Vec<_>, _>>()
        .context("read WAV samples")
}

fn check_file(path: &Path, label: &str, max_bytes: u64) -> Result<()> {
    let metadata =
        fs::metadata(path).with_context(|| format!("read {label} {}", path.display()))?;
    ensure!(metadata.is_file(), "{label} must be a regular file");
    ensure!(metadata.len() > 0, "{label} is empty");
    ensure!(
        metadata.len() <= max_bytes,
        "{label} exceeds {max_bytes} bytes"
    );
    Ok(())
}
