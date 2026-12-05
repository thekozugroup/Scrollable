# Image preview helper

`scrollable-preview <max-edge-pixels> [--png]` reads encoded image or PDF bytes from stdin. Sizes 128 through 4096 are accepted. Image inputs produce JPEG; PDF input renders the first page as PNG. JPEG quality is 0.9; this is a local choice, not a measured reference setting. The first image frame and EXIF orientation are honored, aspect ratio is preserved, and images are not enlarged. PDF rasterization treats one PDF point as one pixel before downscaling. For a stored PDF thumbnail image, pass `--png` to retain PNG output. PDF source bytes always produce PNG.

Success is exit 0. Preview input is limited to 64 MiB and output to 8 MiB. Image dimensions are limited to 32,768 per edge and 100 million pixels. Rust owns attachment authorization, original-byte delivery for size 0, and Get and Read response limits. The release build packages the helper beside `scrollable` for both architectures.

The internal `--extract-text KIND PATH MILLISECONDS` mode takes a staged local file from Rust. It uses the app's PDFKit and Vision extraction and writes at most 2 MiB of UTF-8. The source limit is 256 MiB. Both modes run locally.
