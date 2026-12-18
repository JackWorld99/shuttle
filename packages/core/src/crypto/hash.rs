use crate::model::transfer::FileContent;
use sha2::{Digest, Sha256};
use tokio_util::sync::CancellationToken;

/// Buffer size used when hashing a file chunk by chunk.
///
/// Shuttle: every read has a fixed cost (on Android, gallery files are read through the FUSE
/// layer), so the reads are big: with 512 KiB reads through tokio's async file, a 2 GiB video
/// took 5–9 s to hash on a Xiaomi 10T Pro and 4.4 s on the PC (measured 2026-12-18).
const HASH_BUFFER_SIZE: usize = 4 * 1024 * 1024;

thread_local! {
    /// The read buffer of a blocking thread, kept there for the next file: a fresh 4 MiB buffer
    /// per file made a batch of photos slower. tokio ends a blocking thread after 10 s without
    /// work, and its buffer with it.
    static HASH_BUFFER: std::cell::RefCell<Vec<u8>> = const { std::cell::RefCell::new(Vec::new()) };
}

#[derive(Debug, thiserror::Error)]
pub enum HashError {
    #[error("Failed to read the file: {0}")]
    Io(#[from] std::io::Error),

    #[error("Hashing has been cancelled")]
    Cancelled,
}

pub fn sha256(data: &[u8]) -> Vec<u8> {
    let mut hasher = Sha256::new();
    hasher.update(data);
    hasher.finalize().to_vec()
}

/// Computes the SHA-256 checksum of `data`, encoded as lowercase hex.
pub fn sha256_hex(data: &[u8]) -> String {
    to_hex(&sha256(data))
}

/// Computes the SHA-256 checksum of a file's content, encoded as lowercase hex.
///
/// `progress` is invoked with the cumulative number of bytes hashed as each
/// chunk is consumed, mirroring the upload progress callback.
pub async fn sha256_file_content(
    content: FileContent,
    cancel_token: &CancellationToken,
    progress: impl Fn(u64),
) -> Result<String, HashError> {
    let mut hasher = Sha256::new();
    match content {
        FileContent::Stream(mut receiver) => {
            let mut hashed = 0_u64;
            loop {
                let chunk = tokio::select! {
                    biased;
                    _ = cancel_token.cancelled() => return Err(HashError::Cancelled),
                    chunk = receiver.recv() => chunk,
                };
                match chunk {
                    Some(chunk) => {
                        hasher.update(&chunk);
                        hashed += chunk.len() as u64;
                        progress(hashed);
                    }
                    None => break,
                }
            }
        }
        FileContent::Path(path) => {
            tracing::info!("Hashing file content from path: {}", path.display());
            let file = tokio::fs::File::open(&path).await?.into_std().await;
            read_and_hash_from_file(&mut hasher, file, cancel_token, progress).await?;
        }
        #[cfg(target_os = "android")]
        FileContent::Fd(fd) => {
            use std::os::fd::FromRawFd;

            tracing::info!("Hashing file content from file descriptor: {fd}");
            // SAFETY: the descriptor is owned by this call; wrapping it in a File
            // transfers that ownership so it is closed once hashing finishes.
            let file = unsafe { std::fs::File::from_raw_fd(fd) };
            read_and_hash_from_file(&mut hasher, file, cancel_token, progress).await?;
        }
    }

    Ok(to_hex(&hasher.finalize()))
}

/// Reads `file` to EOF, feeding every chunk into `hasher`.
///
/// Shuttle: the file is read and hashed on one of tokio's blocking threads in big reads (the
/// idea of the sender in rustyfiles' Ferry, crates/rf-nearby), instead of one trip to a blocking
/// thread plus a copy per read through tokio's async file. Progress still comes once per read.
async fn read_and_hash_from_file(
    hasher: &mut Sha256,
    file: std::fs::File,
    cancel_token: &CancellationToken,
    progress: impl Fn(u64),
) -> Result<(), HashError> {
    let (progress_tx, mut progress_rx) = tokio::sync::mpsc::unbounded_channel();
    let worker = tokio::task::spawn_blocking({
        let hasher = hasher.clone();
        let cancel_token = cancel_token.clone();
        move || hash_on_this_thread(file, hasher, &cancel_token, &progress_tx)
    });
    loop {
        // (returning drops the receiver, which stops the worker after its current read)
        tokio::select! {
            biased;
            _ = cancel_token.cancelled() => return Err(HashError::Cancelled),
            hashed = progress_rx.recv() => match hashed {
                Some(hashed) => progress(hashed),
                None => break,
            },
        }
    }
    *hasher = worker.await.map_err(std::io::Error::other)??;
    Ok(())
}

/// The blocking part of [`read_and_hash_from_file`], with this thread's read buffer.
fn hash_on_this_thread(
    mut file: std::fs::File,
    mut hasher: Sha256,
    cancel_token: &CancellationToken,
    progress_tx: &tokio::sync::mpsc::UnboundedSender<u64>,
) -> Result<Sha256, HashError> {
    let mut buffer = HASH_BUFFER.with(std::cell::RefCell::take);
    buffer.resize(HASH_BUFFER_SIZE, 0);
    let result = read_into_hasher(
        &mut file,
        &mut hasher,
        &mut buffer,
        cancel_token,
        progress_tx,
    );
    HASH_BUFFER.with(|cell| cell.replace(buffer));
    result.map(|()| hasher)
}

fn read_into_hasher(
    file: &mut std::fs::File,
    hasher: &mut Sha256,
    buffer: &mut [u8],
    cancel_token: &CancellationToken,
    progress_tx: &tokio::sync::mpsc::UnboundedSender<u64>,
) -> Result<(), HashError> {
    use std::io::Read;

    let mut hashed = 0_u64;
    loop {
        if cancel_token.is_cancelled() {
            return Err(HashError::Cancelled);
        }
        let read = match file.read(buffer) {
            Ok(read) => read,
            Err(err) if err.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(err) => return Err(err.into()),
        };
        if read == 0 {
            return Ok(());
        }
        hasher.update(&buffer[..read]);
        hashed += read as u64;
        // (nobody waits for the result any more: no point in reading on)
        if progress_tx.send(hashed).is_err() {
            return Err(HashError::Cancelled);
        }
    }
}

pub(crate) fn to_hex(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}
