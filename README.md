# File Converter

A native Mac app that converts files on your Mac, without uploading them.

This version converts images: JPG, PNG, HEIC, TIFF, WebP, AVIF, GIF, BMP and camera RAW files
into JPG, PNG, HEIC, TIFF, WebP or PDF. Converted copies are saved next to the original,
which is never changed. Animated GIFs convert their first frame.

## Install

Needs macOS 14 or later and Apple's developer tools (`xcode-select --install`).

```
git clone https://github.com/Som401/file-converter.git
cd file-converter
./install.sh
```

Saving as WebP needs one extra tool: `brew install webp`.

## Update

```
cd file-converter
git pull
./install.sh
```
